extends SceneTree
## Compare walkable paths before and after each shutter opens. The grid is
## a one-metre approximation, with a separate continuous sweep for the lanes.
const Fair := preload("res://scripts/texas_fair.gd")
const Areas := [
	Rect2i(), Rect2i(-150, 76, 130, 98),
	Rect2i(-118, -28, 118, 137), Rect2i(21, 74, 125, 105)]
# Food street, shortcut entrances and the two posts behind the generator.
const FORMER_POSTS := [
	[Vector2(4.08, 237), Vector2(7.52, 237)],
	[Vector2(-86, 115), Vector2(-41, 115)],
	[Vector2(-10, 41), Vector2(-10, 83), Vector2(-28.72, 26.5), Vector2(-25.28, 26.5)],
	[Vector2(98, 115), Vector2(46, 115)],
]
# Previous district distances, measured on the same one-metre grid.
const PREVIOUS_WALKS := [Vector2.ZERO, Vector2(363.2, 284.9), Vector2(325.3, 281.3), Vector2(375., 296.2)]
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fair := Fair.new()
	fair.stream_sectors = true
	root.add_child(fair)
	var body := CapsuleShape3D.new()
	body.radius = MayoPlayer.CAPSULE_RADIUS
	body.height = MayoPlayer.CAPSULE_HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1 | StageBoundary.GUARD_MASK
	var space := fair.get_world_3d().direct_space_state
	await physics_frame
	var player := MayoPlayer.new()
	var shape := CollisionShape3D.new()
	shape.shape = body
	player.add_child(shape)
	player.collision_mask = query.collision_mask
	root.add_child(player)
	player.set_physics_process(false)
	query.exclude = [player.get_rid()]
	for sector in Areas.size():
		if sector > 0:
			fair.apply_state(0, 0)
			fair.change_sector(sector, await fair.prepare_sector(sector))
			await physics_frame
		var street: Node3D
		for group in fair._streets.get_children():
			_check(group.is_visible_in_tree() == (group.sector == sector), "Inactive street in view")
			if group.sector == sector:
				street = group
		_check(street.find_children("*", "Label3D", true, false).is_empty(), "Roadside signs in %s" % street.name)
		# Include the baked spray layer so invisible bases or panels also fail.
		for post: Vector2 in FORMER_POSTS[sector]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(post.x, 3.7, post.y),
				Vector3(post.x, .27, post.y), 3)
			_check(space.intersect_ray(ray).is_empty(), "Roadside obstruction at %s" % post)
		for guest: MeshInstance3D in fair.art.find_children("FairGuest_*", "MeshInstance3D", true, false):
			var at := guest.global_transform * guest.get_aabb().get_center()
			_check(Fair.GARDEN_FENCE.contains(sector, at), "Guest outside the playable area: %s" % guest.name)
		_sweep(player, Array(street.outbound))
		if sector == 0:
			var plaza := fair._details.get_node("PlazaDetails")
			var center: Vector2 = plaza.monument
			var loop := []
			for step in 33:
				loop.append(center + Vector2.from_angle(step * TAU / 32) * 13.0)
			_sweep(player, loop)
			_sweep(player, [Vector2(0, 240), center + Vector2(0, 13)])
			_sweep(player, [center - Vector2(0, 13), Vector2(0, 160)])
			var arch := fair.art.get_node("FoodStreetArch") as MeshInstance3D
			var gate_z: float = arch.entrance_z
			_check(absf(arch.get_aabb().position.z - gate_z) < 2.0, "Entrance mesh missed the gate")
			for x in [-8.8, 8.8]:
				var post := Vector3(x, 2, gate_z)
				var ray := PhysicsRayQueryParameters3D.create(post + Vector3.BACK * 2, post, 1)
				_check(not space.intersect_ray(ray).is_empty(), "Missing entrance pillar at %s" % post)
			for slot in 4:
				var spawn := fair.spawn_position(slot) + Vector3.UP * .16
				query.transform = Transform3D(Basis.IDENTITY, spawn)
				_check(space.intersect_shape(query, 1).is_empty(), "Blocked start slot %d" % slot)
				_check(spawn.z > gate_z and spawn.z < gate_z + 20.0, "Spawn outside entrance approach")
				_sweep(player, [Vector2(spawn.x, spawn.z), Vector2(spawn.x, gate_z - 3)])
			continue
		_check_loops(fair, player, sector)
		if sector == 1:
			_check_waterworks(fair, player)
		var grid := AStarGrid2D.new()
		grid.region = Areas[sector]
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		grid.update()
		_sample(grid, space, query, grid.region)
		var arrival := Fair.SECTORS.arrival(sector, 0, 0)
		var goal := fair.points[sector - 1]
		var start := Vector2i(roundi(arrival.x), roundi(arrival.z))
		var end := Vector2i(roundi(goal.x), roundi(goal.z))
		var outward := grid.get_point_path(start, end)
		_check(not outward.is_empty(), "No public access in sector %d" % sector)
		var gate := fair._shortcuts.get_child(sector - 1) as Node3D
		var position := Vector2i(gate.position.x, gate.position.z)
		_check(grid.is_point_solid(position), "Closed gate missing on path")
		fair.apply_state(sector << Fair.MISSION_COUNT, 0)
		await physics_frame
		_sample(grid, space, query, Rect2i(position - Vector2i(6, 6), Vector2i(13, 13)))
		var back := grid.get_point_path(end, start)
		var crosses := false
		for point in back:
			if point.distance_to(Vector2(position)) < 4.0:
				crosses = true
				break
		_check(crosses, "Shortest return missed the open gate in sector %d" % sector)
		_check(_length(back) < _length(outward), "Opening had no benefit in sector %d" % sector)
		var previous: Vector2 = PREVIOUS_WALKS[sector]
		_check(_length(outward) < previous.x and _length(back) < previous.y,
			"Old route length restored in sector %d" % sector)
		var boundary := Fair.GARDEN_FENCE.playable_outline(sector)
		var twice_area := 0.0
		for i in boundary.size():
			twice_area += boundary[i - 1].cross(boundary[i])
		print("District %d enclosed area %.1f m²" % [sector, absf(twice_area) * .5])
		print("Sector %d  closed %.1f m / open %.1f m" % [sector, _length(outward), _length(back)])
		_sweep(player, Array(street.shortcut))
	fair.queue_free()
	player.queue_free()
	await process_frame
	if not failed:
		print("TEXAS_FAIR_ROUTES_OK")
	quit(1 if failed else 0)


func _check_loops(fair: Fair, player: MayoPlayer, sector: int) -> void:
	var prefix: String = ["", "Water", "Stock", "Midway"][sector]
	var loops := {}
	for node in fair.art.get_children():
		if not node.name.contains("Waypoint") or not node.name.begins_with(prefix):
			continue
		var key := node.name.get_slice("Waypoint", 0)
		if not loops.has(key):
			loops[key] = []
		loops[key].append(Vector2(node.position.x, node.position.z))
	_check(loops.size() == [0, 3, 5, 3][sector], "A mission loop or alternate entrance was removed")
	for path in loops.values():
		_sweep(player, path)


func _check_waterworks(fair: Fair, player: MayoPlayer) -> void:
	var works := fair._details.get_node("EsplanadeDetails") as Fair.Objectives.Waterworks
	var frame := works.pose(works.attractions[1])
	# Real player capsule. The centre line catches the post; the offset
	# line can only hit the disk. Check the back and the side as well.
	for x: float in [3.47, 4.18]:
		for side: float in [-1., 1.]:
			var origin := frame * Vector3(x, 1.39, -.44 + 2.15 * side)
			var hit := KinematicCollision3D.new()
			var stop := player.test_move(Transform3D(Basis.IDENTITY, origin), frame.basis.z * (-side * 4.3), hit)
			_check(stop and hit.get_travel().length() < 2.06 and hit.get_collider() is StaticBody3D
				and hit.get_collider().get_parent() == works, "Passed through target x=%s side=%s" % [x, side])
	# This approach starts on the pool coping, .686 m above the bottom.
	for probe: Array in [[Vector3(5.76, 2.01, -.6), Vector3.LEFT * 2.54],
			[Vector3(0., 1.36, 4.2), Vector3.FORWARD * 3.1],
			[Vector3(-5.25, 1.36, 0.), Vector3.RIGHT * 2.42],
			[Vector3(0., 3.66, -4.1), Vector3.BACK * 2.6]]:
		var hit := KinematicCollision3D.new()
		_check(player.test_move(Transform3D(Basis.IDENTITY, frame * (probe[0] as Vector3)),
			frame.basis * (probe[1] as Vector3), hit) and hit.get_collider().get_parent() == works,
			"Tank, post, ladder or rails from %s hit %s" % [probe[0], hit.get_collider() if hit.get_collision_count() else null])
	var ray := PhysicsRayQueryParameters3D.create(frame * Vector3(3.47, 2.87, 1.7),
		frame * Vector3(3.47, 2.87, -.71), 3)
	var ink := fair.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(ink.get("collider") is ContaminableObject, "Solid bullseye no longer takes sauce")
	var main := works.pipeline()
	var last := 0
	for i in Fair.Objectives.VALVE_COUNT:
		var tap := works._junction(i)
		var index := main.find(tap)
		_check(index > last, "Disconnected or out-of-order tap %d" % i)
		last = index
		var wheel := fair.objectives.targets[i]
		_check(wheel.position.is_equal_approx(works.valve_frame(i).origin), "Detached valve %d" % i)
	# Follow the main from the entrance apron past all five handwheels.
	# A party must also be able to walk back through the same gaps.
	_sweep(player, [Vector2(-49.9, 145.7), Vector2(-51., 142.7),
		Vector2(-58.25, 142.7), Vector2(-80.25, 142.7), Vector2(-108., 142.7),
		Vector2(-109.5, 139.), Vector2(-117.6, 139.), Vector2(-117.6, 130.95),
		Vector2(-117.6, 117.15), Vector2(-117.6, 103.), Vector2(-119.6, 102.),
		Vector2(-128., 102.), Vector2(-128., 94.), Vector2(-128., 90.1),
		Vector2(-123.5, 90.1), Vector2(-123.5, 92.6)])
	_sweep(player, [Vector2(-128, 95.), Vector2(-128, 82.)])
	_sweep(player, [Vector2(-76., 103.), Vector2(-76., 84.)])
	# Check both detailed and distant geometry, including foliage outside a
	# wall whose crown used to extend into the room.
	for path: String in [Fair.SECTORS.SCENES + "Court1.res", Fair.SECTORS.OVERVIEW % 1]:
		var arrays := (load(path) as ArrayMesh).surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in vertices.size():
			var at := Vector2(vertices[i].x, vertices[i].z)
			if not (Rect2(-142.1, 79., 28.2, 16.1).has_point(at) or Rect2(-88.55, 86.9, 25.1, 14.2).has_point(at)):
				continue
			if colors[i].to_html(false) in ["657a42", "475e3b", "8b9857", "9b9659", "859653"]:
				_check(false, "Indoor foliage at %s in %s" % [vertices[i], path])
				break


func _sample(grid: AStarGrid2D, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D,
		area: Rect2i) -> void:
	for z in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var at := Vector3(x, MayoPlayer.CAPSULE_HEIGHT * .5 + .16, z)
			query.transform = Transform3D(Basis.IDENTITY, at)
			grid.set_point_solid(Vector2i(x, z), not space.intersect_shape(query, 1).is_empty())


func _sweep(player: MayoPlayer, path: Array) -> void:
	for i in range(1, path.size()):
		for reverse in [true, false]:
			var a: Vector2 = path[i] if reverse else path[i - 1]
			var b: Vector2 = path[i - 1] if reverse else path[i]
			var origin := Vector3(a.x, MayoPlayer.CAPSULE_HEIGHT * .5 + .16, a.y)
			var motion := Vector3(b.x - a.x, 0, b.y - a.y)
			var hit := KinematicCollision3D.new()
			if player.test_move(Transform3D(Basis.IDENTITY, origin), motion, hit):
				_check(false, "Blocked %s -> %s at %s by %s" % [a, b, hit.get_position(), hit.get_collider()])


func _length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
