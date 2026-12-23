extends SceneTree

const Boss = preload("res://scripts/tomatina_press_king.gd")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	for enemy in world._enemies:
		enemy.collision_layer = 0
	var target: MayoPlayer = world._local.player
	target.frozen = true
	var crate = world._charge_props.filter(func(prop): return prop.box.name == "TomatoCratesPlazaWestFlank")[0]
	var centre: Vector3 = crate.global_position
	var start := centre + Vector3.LEFT * 4.0
	var end := centre + Vector3.RIGHT * 3.0
	target.global_position = Vector3(end.x, TomatinaMap.ground_height(end) + 1.28, end.z)
	var brute := MayoEnemy.new()
	world.add_child(brute)
	brute.build_tomato_brute(0.1, 0.2)
	brute.global_position = Vector3(start.x, TomatinaMap.ground_height(start) + brute.stand_height(), start.z)
	var brute_start := brute.global_position
	var blocker := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.25, 4.0, 4.0)
	collision.shape = shape
	blocker.add_child(collision)
	world.add_child(blocker)
	blocker.global_position = centre + Vector3(-2.1, 1.4, 0.0)
	await physics_frame
	await physics_frame
	_check(brute._advance_brute(1.0 / 60.0, target).is_empty(), "brute targeted through a solid wall")
	brute.begin_breach_charge(Vector3.RIGHT, 10.0)
	for step in 12:
		await physics_frame
		brute.advance(1.0 / 60.0, [target])
	_check(not crate.broken and brute.global_position.x < blocker.global_position.x,
		"charge broke a crate on the far side of a solid wall")
	blocker.queue_free()
	await physics_frame
	brute.global_position = brute_start
	brute._charge_left = 0.0
	brute._charge_cooldown = 0.0
	brute._attack_lock_left = 0.0

	var windup: Dictionary = brute._advance_brute(1.0 / 60.0, target)
	_check(not windup.is_empty(), "crate shielded target from brute windup")
	brute.begin_breach_charge(Vector3.RIGHT, 10.0)
	var hit: MayoPlayer
	for step in 40:
		await physics_frame
		hit = brute.advance(1.0 / 60.0, [target])
		if hit == target:
			break
	_check(crate.broken and crate.wall.collision_layer == 0 and not crate.visible, "crate survived charge")
	_check(hit == target, "brute did not hit its target behind the crate")
	_check(crate.drop_points.size() == 4, "crate did not create four drops")
	_check(world._refill_stations[crate.station].active == false, "broken crate still refills")
	if crate.drop_points.size() == 4:
		_check(crate._tomatoes[0].global_position.distance_to(crate.drop_points[0]) > 0.1,
			"the tomato skipped its bounce")
	brute.queue_free()

	await _probe_press_king_plaza(world, target)

	if not crate.drop_points.is_empty():
		target.reset_state()
		var drop: Vector3 = crate.drop_points[0]
		_check(crate._tomatoes[0].global_position.is_equal_approx(drop),
			"the animated tomato did not reach the interactive spot")
		target.global_position = drop + Vector3.UP
		world._local.sauce = 0.23
		var station: int = world.station_in_reach(target)
		_check(station == crate.drop_stations[0], "loose tomato was not reachable")
		_check(world.play_support.context_candidates(world._local).any(func(candidate):
			return candidate.kind == "refill" and candidate.id == station and candidate.text.contains("토마토")),
			"loose tomato prompt missing")
		world.perform_context_action(target.peer_id, "refill", station)
		_check(not world._item_pickup_audio.playing, "bottle refill played inventory pickup audio")
		_check(world._local.sauce == 1.0 and crate.spent == 1, "pickup did not refill and consume one tomato")
		_check(not world.refill_for(target.peer_id, world.STATION_SAUCE_HERE), "full bottle accepted a refill")
		var snapshot: Array = world.tomatina_prop_break_state()
		world._reset_tomatina_charge_props()
		_check(not crate.broken and crate.visible and crate.wall.collision_layer == 1, "reset did not restore crate")
		for prop in snapshot:
			world.apply_tomatina_prop_break(prop[0], prop[1], prop[2], prop[3], false)
		_check(crate.spent == 1 and not world._refill_stations[crate.drop_stations[0]].active,
			"snapshot respawned consumed tomato")
		_check(world._refill_stations[crate.drop_stations[1]].active, "snapshot lost remaining tomatoes")
		target.global_position = crate.drop_points[1] + Vector3.UP
		var next_station: int = crate.drop_stations[1]
		world._refill_stations.append({
			"position": crate.drop_points[1] + Vector3.RIGHT * 0.6,
			"half_footprint": Vector2(0.4, 0.4),
			"sauce": world._refill_stations[next_station].sauce,
		})
		world._local.aim_pitch = deg_to_rad(-85.0)
		await physics_frame
		_check(world.play_support.context_candidates(world._local).any(func(candidate):
			return candidate.kind == "crate_tomato" and candidate.id == next_station),
			"full bottle hid the loose tomato pickup prompt")
		var interact := InputEventKey.new()
		interact.physical_keycode = KEY_E
		interact.pressed = true
		var chosen: Dictionary = world.play_support.context_target(world._local)
		world._unhandled_input(interact)
		_check(world.local_holds_tomato() and world.item_slots(target.peer_id)[1] == 1 and crate.spent == 3
			and not crate._tomatoes[1].visible, "E did not pick up loose tomato (target %s, input %s)"
			% [chosen.get("kind", ""), world.gameplay_input_enabled()])
		_check(world._item_pickup_audio.playing, "loose tomato pickup was silent")
		world._item_pickup_audio.stop()
		world.perform_context_action(target.peer_id, "crate_tomato", next_station)
		_check(not world._item_pickup_audio.playing, "collected tomato replayed pickup audio")
		_check(world.item_slots(target.peer_id)[2] == 0 and crate.spent == 3,
			"already collected loose tomato was picked up twice")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_CHARGE_PROPS_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func _probe_press_king_plaza(world, target: MayoPlayer) -> void:
	var at := TomatinaMap.at_cell(TomatinaMap.PRESS_KING_CELL)
	world._add_tomatina_enemy(MayoTutorial.KIND_PRESS_KING, at)
	var boss: Boss = world._press_king
	target.set_physics_process(false)
	var hit := await _charge_at(boss, target, Vector3(20.0, 0.0, -269.568), Vector3(34.5, 0.0, -269.568))
	for name in ["PlazaWreckBody", "PlazaWreckCab"]:
		var wreck = world._charge_props.filter(func(prop): return prop.box.name == name)
		_check(wreck.size() == 1 and wreck[0].broken and wreck[0].wall.collision_layer == 0,
			"press king left %s intact" % name)
	_check(hit, "press king did not hit its target behind the plaza wreck")

	var truck = world._charge_props.filter(func(prop):
		return prop.box.name == "LoadedTomatoTruck" and TomatinaMap.in_rect(boss.arena, prop.global_position))[0]
	hit = await _charge_at(boss, target, Vector3(47.0, 0.0, -287.0), Vector3(47.0, 0.0, -297.5))
	_check(truck.broken and not truck.drop_points.is_empty(), "press king did not spill the plaza truck's tomatoes")
	_check(hit, "press king did not hit its target beside the plaza truck")

	var crate = world._charge_props.filter(func(prop): return prop.box.name == "TomatoCratesSupply95")[0]
	hit = await _charge_at(boss, target, Vector3(15.0, 0.0, -288.0), Vector3(25.0, 0.0, -288.0))
	_check(crate.broken and not crate.drop_points.is_empty(), "press king did not spill the plaza crate's tomatoes")
	_check(hit, "press king did not hit its target behind the plaza crate")

	var canopy = world._charge_props.filter(func(prop): return prop.box.name == "PlazaWreckCanopy")
	hit = await _charge_at(boss, target, Vector3(16.0, 0.0, -274.176), Vector3(31.0, 0.0, -274.176))
	_check(canopy.size() == 1 and canopy[0].broken and hit,
		"press king did not break the low truck canopy on its way to the player")
	await create_timer(1.0).timeout
	for prop in [truck, crate]:
		if not prop.broken:
			continue
		for piece: MeshInstance3D in prop._debris.get_children():
			var bounds := piece.global_transform * piece.mesh.get_aabb()
			_check(absf(bounds.position.y - TomatinaMap.ground_height(piece.global_position)) < 0.01,
				"%s debris did not settle on the plaza floor" % prop.box.name)
			if piece.mesh is CylinderMesh:
				_check(piece.global_basis.y.y > 0.99, "truck wheel was left balanced on edge")
	if not crate.drop_points.is_empty():
		target.reset_state()
		target.global_position = crate.drop_points[0] + Vector3.UP
		world._local.sauce = 0.25
		world.perform_context_action(target.peer_id, "refill", crate.drop_stations[0])
		_check(world._local.sauce == 1.0 and crate.spent == 1,
			"a tomato spilled by press king could not refill the player")


func _charge_at(boss: Boss, target: MayoPlayer, start: Vector3, goal: Vector3) -> bool:
	target.reset_state()
	target.global_position = goal + Vector3.UP * (TomatinaMap.ground_height(goal) + 1.28)
	boss.global_position = start + Vector3.UP * (TomatinaMap.ground_height(start) + boss.stand_height())
	boss._set_act(Boss.Act.IDLE)
	boss._cooldown = 0.0
	boss._boss_charge_cooldown = 0.0
	boss._roar_wait = 99.0
	await physics_frame
	for frame in 100:
		await physics_frame
		boss.advance(1.0 / 60.0, [target])
		if boss._wave_hits.has(target.peer_id):
			return true
		if boss.act == Boss.Act.CHARGE_RECOVER:
			break
	return false

