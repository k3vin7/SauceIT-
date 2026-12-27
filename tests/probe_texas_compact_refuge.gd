extends SceneTree
## Static queries in one headless fair. Inspect all four arrival offsets with
## one reusable player capsule, without starting a multiplayer session.
const Fair := preload("res://scripts/texas_fair.gd")
const Hall := preload("res://scripts/texas_fair_refuge.gd")
const Doors := preload("res://scripts/texas_fair_sectors.gd")
const Y := MayoPlayer.CAPSULE_HEIGHT * .5 + .08
var fair: Fair
var space: PhysicsDirectSpaceState3D
var query := PhysicsShapeQueryParameters3D.new()
var failed := false


func _initialize() -> void:
	# Exit even if a dependency fails to instantiate before _run reaches quit.
	create_timer(20.0).timeout.connect(func(): quit(1))
	call_deferred("_run")


func _run() -> void:
	fair = Fair.new()
	fair.stream_sectors = true
	root.add_child(fair)
	await physics_frame
	await physics_frame
	space = fair.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.height = MayoPlayer.CAPSULE_HEIGHT
	body.radius = MayoPlayer.CAPSULE_RADIUS
	query.shape = body
	query.collision_mask = 1 | StageBoundary.GUARD_MASK
	_check_front()
	_check_doors()
	_check_interior()
	fair.queue_free()
	await process_frame
	if not failed:
		print("TEXAS_COMPACT_REFUGE_OK doors=4 arrival_points=16 survivors=18")
	quit(1 if failed else 0)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func _clear(point: Vector3) -> bool:
	query.transform.origin = point
	query.motion = Vector3.ZERO
	return space.intersect_shape(query, 1).is_empty()


func _aisle(start: Vector3, finish: Vector3) -> void:
	for a: Vector3 in [start, finish]:
		var b := finish if a == start else start
		_check(_clear(a), "Blocked aisle endpoint %s" % a)
		if a.is_equal_approx(b):
			continue
		query.motion = b - a
		_check(space.cast_motion(query)[0] >= .999, "Blocked aisle %s to %s" % [a, b])


func _check_front() -> void:
	var facade := fair.art.get_node("Refuge")
	_check(not facade.find_children("*", "MultiMeshInstance3D", false, false).is_empty(), "Missing hall")
	var plaza := fair._details.get_node("PlazaDetails")
	_check(plaza.monument == Vector2(0, 200) and plaza.benches.size() == 6, "Changed Big Tex court")
	var sign: Vector3 = fair.art.get_node("HubSign").global_position
	var eye := Vector3(0, 2.24, 180)
	var sight := PhysicsRayQueryParameters3D.create(eye, sign, 1)
	_check(space.intersect_ray(sight).is_empty(), "Entrance sign obstructed from the plaza benches")
	_aisle(Vector3(0, Y, 185), Vector3(0, Y, 120))
	for x: float in [-5.8, 5.8]:
		_aisle(Vector3(x, Y, 144), Vector3(x, Y, 131))
	_check(fair.contains_refuge_player(Vector3(0, Y, 134)) and
		not fair.contains_refuge_player(Vector3(0, Y, 136)), "Outside plaza counted as shelter")


func _check_doors() -> void:
	for id in range(1, 5):
		var center := Doors.door(0, id)
		var inside := Doors.inside(0, id)
		for slot in 4:
			var point := Doors.arrival(0, id, slot)
			_check(fair.contains_refuge_player(point) and fair.sector_door_near(point) == id,
				"Invalid return point for door %d, slot %d" % [id, slot])
			for other in slot:
				_check(point.distance_to(Doors.arrival(0, id, other)) > 2 * MayoPlayer.CAPSULE_RADIUS,
					"Overlapping arrival slots at door %d" % id)
			var crossing := Vector3(point.x, Y, Doors.SIDE_DOOR_Z)
			_aisle(point, crossing)
			_aisle(crossing, Vector3(0, Y, Doors.SIDE_DOOR_Z))
		for level: float in [1.3, 4.5]:
			var at := center + Vector3.UP * level
			var wall := PhysicsRayQueryParameters3D.create(at + inside * 2.0, at - inside * 2.0, 1)
			_check(not space.intersect_ray(wall).is_empty(), "Unsealed sector door %d" % id)


func _check_interior() -> void:
	for x: float in [3.5, 5.5, 7.5]:
		_aisle(Vector3(x, Y, 120), Vector3(x, Y, 130))
		_check(fair.near_target(Vector3(x, Y, 125.5)) == -1, "Removed desk still active")
	var desk := Vector3(Hall.BOARD_DESK.x, Y, Hall.BOARD_EDGE + .85)
	_aisle(Vector3(desk.x, Y, 129), desk)
	_check(fair.board_in_reach(desk), "Report board not reachable")
	var pot := Vector3(Hall.STOCKPOT_AT.x, Y, Hall.STOCKPOT_AT.z + 1.75)
	_aisle(Vector3(pot.x, Y, 120), pot)
	_check(Hall.stew_point(pot).is_finite(), "Stockpot not reachable")
	var supply := Vector3(fair.points[Fair.HUB_SUPPLY].x, Y, Hall.SERVING_EDGE + .9)
	_check(fair.near_target(supply) == Fair.HUB_SUPPLY, "Shelf refill not reachable")
	_aisle(Vector3(Hall.SHOP_FRONT.x, Y, 120), Vector3(Hall.SHOP_FRONT.x, Y, Hall.SHOP_FRONT.z))
	_check(fair.refuge_shop_in_reach(Hall.SHOP_FRONT), "Workshop not reachable")
	_check(Hall.PEOPLE.size() == 18, "Shelter roster changed")
	for i in Hall.PEOPLE.size():
		var guest := fair._refuge_interior.get_node("ShelterSurvivor%d" % i) as Node3D
		var spot: Vector3 = Hall.PEOPLE[i][3]
		_check(fair.contains_refuge_player(guest.global_position) and guest.position.distance_to(spot) < 1.0,
			"Visitor %d left the shelter or their interaction point" % i)
		var reachable := false
		for j in 16:
			var offset := Vector2.from_angle(j * TAU / 16.0) * 1.65
			var point := Vector3(spot.x + offset.x, Y, spot.z + offset.y)
			if not _clear(point) or fair.near_target(point) >= 0 or fair.sector_door_near(point) >= 0:
				continue
			if not fair.refuge_shop_in_reach(point) and fair.refuge_survivor_near(point) == i:
				reachable = true
				break
		_check(reachable, "No accessible conversation spot for visitor %d" % i)
