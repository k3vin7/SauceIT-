extends SceneTree

## Stage 2's stranded vans (`TomatinaTruckRescue`): each has a ring of grunts
## standing clear of everything, clearing the ring and walking up lets the
## person out, they run to the refuge behind, and the mission card counts them.

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func _run_for(seconds: float) -> void:
	for step in int(seconds * 60.0):
		await physics_frame


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame
	var rescue: TomatinaTruckRescue = world._truck_rescue
	_check(rescue != null, "stage 2 built no stranded vans")
	if rescue == null:
		_finish()
		return
	_check(rescue.vans.size() == TomatinaTruckRescue.SITES.size(),
		"expected %d stranded vans, found %d" % [TomatinaTruckRescue.SITES.size(), rescue.vans.size()])
	var player: MayoPlayer = world._local.player
	player.damage_grace = 99999.0
	var props: Array[Dictionary] = TomatinaMap.debris_boxes() + TomatinaMap.parked_trucks()
	for number in rescue.vans.size():
		var van: Dictionary = rescue.vans[number]
		var ring: Array = van["ring"]
		print("van %d: leg %d, ring of %d, at %s" % [number, van["leg"], ring.size(), van["at"]])
		_check(ring.size() >= 6, "van %d has a ring of only %d" % [number, ring.size()])
		for index: int in ring:
			var enemy: MayoEnemy = world._enemies[index]
			var gap := Vector2(enemy.global_position.x - van["at"].x, enemy.global_position.z - van["at"].z).length()
			_check(gap < 9.0, "a ring grunt stands %.1f m from its van" % gap)
			for box in props:
				var at: Vector3 = box["position"]
				var size: Vector3 = box["size"]
				if box.get("jumpable", false):
					continue
				_check(absf(enemy.global_position.x - at.x) > size.x * 0.5 + 0.2
					or absf(enemy.global_position.z - at.z) > size.z * 0.5 + 0.2,
					"a ring grunt of van %d stands inside %s" % [number, box["name"]])
		var path: PackedVector3Array = rescue.escape_path(van["door"], van["leg"])
		var room: Rect2i = TomatinaMap.safe_rooms()[int(van["leg"]) - 1]
		_check(room.has_point(StreetMap.cell_at(path[path.size() - 1])),
			"van %d's person does not run to the refuge behind" % number)

	_check(world._stage_objective.text.contains("구조 0/%d" % rescue.vans.size()),
		"the mission card does not count the stranded (%s)" % world._stage_objective.text)

	# Walking up before the ring is gone does nothing but get it pointed out.
	var van: Dictionary = rescue.vans[0]
	var door: Vector3 = van["door"]
	player.global_position = door + Vector3.UP * 1.28
	await _run_for(0.5)
	_check(bool(van["noticed"]), "the doctor did not point the van out")
	_check(int(van["state"]) == TomatinaTruckRescue.State.SIEGED, "the van opened with its ring standing")
	_check(is_instance_valid(rescue._radio) and rescue._radio.visible, "the doctor's line was not shown")

	# Clear the ring from a distance: cleared, but nobody comes out to an empty street.
	player.global_position = door + Vector3(60.0, 1.28, 0.0)
	for index: int in van["ring"]:
		world.retire_tomatina_enemy(index)
	await _run_for(0.5)
	_check(int(van["state"]) == TomatinaTruckRescue.State.CLEARED, "clearing the ring did not clear the van")
	_check(not is_instance_valid(van["person"]), "the person got out with nobody there")

	# Walking up is not enough: the door is opened with the interact key.
	player.global_position = door + Vector3.UP * 1.28
	await _run_for(0.5)
	_check(int(van["state"]) == TomatinaTruckRescue.State.CLEARED, "the van opened without anybody opening it")
	_check(rescue.van_in_reach(player) == 0, "the cleared van is not offered to the player standing at it")
	var offered := false
	for candidate in world.play_support.context_candidates(world._local):
		if candidate.kind == "van_rescue" and int(candidate.id) == 0:
			offered = true
	_check(offered, "no prompt to open the cleared van")
	world.perform_context_action(world._local.peer_id, "van_rescue", 0)
	await _run_for(0.2)
	_check(int(van["state"]) == TomatinaTruckRescue.State.RESCUED, "opening a cleared van did not let anybody out")
	var person := van["person"] as Node3D
	_check(is_instance_valid(person), "nobody got out")
	var shelter = world._refuge_survivors
	shelter._refresh_relief_packs()
	_check(shelter._relief_packs.size() == 2, "missing market or HQ supplies")
	for rack in shelter._relief_packs:
		_check(rack.get_child_count() == 1, "shelter blankets out of sync")
	_check(world._stage_objective.text.contains("구조 1/%d" % rescue.vans.size()),
		"the mission card did not count the rescue (%s)" % world._stage_objective.text)
	if is_instance_valid(person):
		# Sauce shows on them: a stream that finds them is theirs to wear.
		var target := van["stain"] as TomatinaVictimCorpse
		_check(is_instance_valid(target) and world._walls.has(target), "the person has nothing for sauce to land on")
		if is_instance_valid(target):
			await physics_frame
			await physics_frame
			var chest := person.global_position + Vector3.UP * 1.1
			_check(target.global_position.distance_to(chest) < 0.6, "the stain box is not on the person")
			# Aim at the torso in its current rescue animation.
			var rig := target._hit_skeleton
			chest = rig.to_global(rig.get_bone_global_pose(rig.find_bone("Body")) * (Vector3.UP * 0.36))
			var query := PhysicsRayQueryParameters3D.create(chest + Vector3(0.0, 0.0, 4.0), chest, world.CORPSE_LAYER)
			var found: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
			_check(not found.is_empty() and found.collider == target, "a ray at the person misses them")
			var before_paint: int = target.painted_cell_count()
			world._record_splat(target, chest, Vector3.BACK, world._local, true, ContaminationGrid.KIND_KETCHUP)
			_check(target.painted_cell_count() > before_paint, "sauce on the person left no mark")
			var body := person.find_child("GuestBody", true, false) as MeshInstance3D
			await _run_for(0.1)
			_check(body.material_overlay != null, "the mark on the person is not drawn on them")
		var path: PackedVector3Array = van["path"]
		var length := 0.0
		for index in range(1, path.size()):
			length += path[index - 1].distance_to(path[index])
		var start := person.global_position
		await _run_for(3.0)
		_check(person.global_position.distance_to(start) > 6.0, "the person did not run")
		# Process frames are what move them; give the whole run its time.
		var waited := 0.0
		var room: Rect2i = TomatinaMap.safe_rooms()[int(van["leg"]) - 1]
		while waited < length / TomatinaTruckRescue.RUN_SPEED + 8.0 \
				and not room.has_point(StreetMap.cell_at(person.global_position)):
			await _run_for(1.0)
			waited += 1.0
		print("run of %.0f m took about %.0f s more" % [length, waited])
		_check(room.has_point(StreetMap.cell_at(person.global_position)), "the person never reached the refuge")
	# All on the third leg, and down it: van, van, brute truck, brute truck, van, van.
	var order: Array = []
	for other in rescue.vans:
		order.push_back([world._spawner.along_street(other["door"]), "van"])
	var trucks := 0
	for breakout in world._street_breakouts:
		if TomatinaMap.is_truck_ambush(breakout.tag):
			trucks += 1
			order.push_back([world._spawner.along_street(breakout.enemy.global_position), "brute"])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var names: Array = []
	for entry in order:
		names.push_back("%s@%.0fm" % [entry[1], entry[0]])
	print("down the street: ", ", ".join(names))
	_check(trucks == 2, "expected two brute trucks, found %d" % trucks)
	var kinds: Array = []
	for entry in order:
		kinds.push_back(entry[1])
	_check(kinds == ["van", "van", "brute", "brute", "van", "van"], "the trucks are not van, van, brute, brute, van, van")
	for other in rescue.vans:
		_check(int(other["leg"]) == 2, "a stranded van is off the third leg")
	for breakout in world._street_breakouts:
		if TomatinaMap.is_truck_ambush(breakout.tag):
			_check(breakout.leg == 2, "a brute truck is off the third leg")

	# Trying a brute truck's cargo door brings the brute out.
	for index in world._street_breakouts.size():
		var breakout = world._street_breakouts[index]
		if not TomatinaMap.is_truck_ambush(breakout.tag):
			continue
		var beside: Vector3 = breakout.global_position + Vector3(3.6, 0.0, 0.0)
		player.global_position = Vector3(beside.x, TomatinaMap.ground_height(beside) + 1.28, beside.z)
		await _run_for(0.1)
		if breakout.opened or breakout.windup > 0.0:
			# Walking up set it off by itself, which is the truck's own rule.
			break
		_check(world.ambush_truck_in_reach(player) == index, "the brute truck is not offered at its cargo door")
		world.perform_context_action(world._local.peer_id, "ambush_truck", index)
		_check(breakout.windup > 0.0, "trying the cargo door did not start the breakout")
		await _run_for(1.5)
		_check(breakout.opened, "the brute did not come out")
		break

	# The other vans are untouched.
	for number in range(1, rescue.vans.size()):
		_check(int(rescue.vans[number]["state"]) == TomatinaTruckRescue.State.SIEGED,
			"van %d changed state on its own" % number)
	world.queue_free()
	await process_frame
	await process_frame
	_finish()


func _finish() -> void:
	print("TOMATINA_TRUCK_RESCUE_OK" if failures.is_empty() else "TOMATINA_TRUCK_RESCUE_FAILED %d" % failures.size())
	quit(0 if failures.is_empty() else 1)
