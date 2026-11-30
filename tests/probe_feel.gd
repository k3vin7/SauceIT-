extends SceneTree

const Parts := preload("res://scripts/tomatina_sauce_parts.gd")
const SCENES := ["res://stage_1_festival.tscn", "res://tutorial_world.tscn"]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame


func _run() -> void:
	for path in SCENES:
		await _probe_scene(path)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("MAYO_FEEL_OK")
	quit(0 if failures.is_empty() else 1)


func _probe_scene(path: String) -> void:
	var world = load(path).instantiate()
	world.muted = true
	root.add_child(world)
	await _ticks(2)
	world._stage_roster_initialized = false
	world.debug_clear_enemies()
	world.catch_chance = 0.0
	world.debug_set_input(Vector2.ZERO, false, false)
	var shooter = world._local
	shooter.player.set_physics_process(false)
	var rack: Node3D = world._sauce_part_racks[0]
	if world.tutorial() != null:
		var tutorial: MayoTutorial = world.tutorial()
		var station: Dictionary = world.refill_stations()[tutorial.station_index()]
		shooter.player.global_position = rack.global_position + Vector3.BACK
		_check(world.sauce_part_picks(shooter).is_empty(), "tutorial let a player fit a part before receiving a bottle")
		shooter.player.global_position = station.position + station.facing * 1.5
		tutorial.advance(1.0)
		_check(world.refill_for(shooter.peer_id, 0), "tutorial starting bottle could not be picked up")
	else:
		shooter.player.global_position = Vector3(0, 20, 0)
		_check(not world.buy_or_equip_sauce_part(shooter.peer_id, Parts.Part.SNIPER),
			"stage 1 accepted a part request away from the rack")
	_check(world._spray_loop_audio != null and world._spray_loop_audio != world._sauce_audio
		and world._spray_edge_audio != null, "%s is missing separate spray audio" % path)

	for part in [Parts.Part.FAN, Parts.Part.FOCUS, Parts.Part.STANDARD, Parts.Part.BURST,
			Parts.Part.ARC, Parts.Part.CANNON, Parts.Part.SNIPER]:
		shooter.sauce = 1.0
		var at: Vector3 = rack.get_child(part).global_position
		shooter.player.global_position = Vector3(at.x, 1.28, at.z + 1.0)
		world.debug_set_aim(0.0, -15.0)
		world.debug_aim_at(at)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		key.pressed = true
		world._unhandled_input(key)
		if shooter.sauce_part != part:
			_check(false, "%s did not equip part %d through E" % [path, part])
			continue
		shooter.player.global_position = Vector3(0.0, 30.0, 0.0)
		shooter.fire_cooldown = 0.0
		shooter.part_cooldown = 0.0
		world.debug_set_aim(0.0, 0.0)
		world._sauce_parts.reset()
		await _ticks(8)
		if part == Parts.Part.ARC:
			_check(not world._crosshair.trajectory_segments.is_empty() and world._crosshair.landing_marker.is_empty(),
				"%s did not show the mortar preview" % path)
		if part == Parts.Part.SNIPER:
			Input.action_press("aim_sniper")
			await _ticks(18)
			_check(world._crosshair.scope > 0.9, "%s did not zoom while holding the scope" % path)
		var initial_pitch: float = shooter.aim_pitch
		if part == Parts.Part.BURST:
			shooter.bottle_charge = 1.0
			shooter.bottle_charge_hold = 1.0
		world.debug_set_input(Vector2.ZERO, false, true)
		await _ticks(24)
		world.debug_set_input(Vector2.ZERO, false, false)
		Input.action_release("aim_sniper")
		if Parts.PROJECTILES.has(part):
			var shots: Array[Dictionary] = world._sauce_parts._projectiles
			var count := Parts.BURST_SHAKEN_SHOTS if part == Parts.Part.BURST else 1
			_check(shots.size() == count and shots.all(func(shot): return shot.part == part),
				"%s part %d fired %d projectiles, expected %d" % [path, part, shots.size(), count])
			_check(shooter.aim_recoil_pitch > 0.0, "%s part %d had no projectile recoil" % [path, part])
		else:
			_check(shooter.stream_recoil_pitch > deg_to_rad(2.0) and not shooter.points.is_empty(),
				"%s part %d had no continuous stream or aim lift" % [path, part])
			if part == Parts.Part.FAN:
				_check(shooter.side_points.size() == 2 and not shooter.side_points[1].is_empty(),
					"%s fan did not fire three lanes" % path)
		_check(is_equal_approx(initial_pitch, shooter.aim_pitch), "%s recoil changed raw aim" % path)
		# Clear the in-flight fixtures before moving back to the rack for the next part.
		world._sauce_parts.reset()
		shooter.aim_recoil_pitch = 0.0
		shooter.aim_recoil_pending = 0.0
		shooter.aim_recoil_hold = 0.0
		await _ticks(20)
	world.queue_free()
	await process_frame
