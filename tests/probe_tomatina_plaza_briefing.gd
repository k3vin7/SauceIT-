extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_plaza_walk()
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	world.set_gameplay_input_enabled(false)
	var sectors = preload("res://scripts/tomatina_sectors.gd").new()
	world._tomatina_sectors = sectors
	sectors.world = world
	world.add_child(sectors)
	sectors.configure()
	var door_index := -1
	for i in world._refuge_doors.size():
		var door = world._refuge_doors[i]
		if door.room_index == 2 and not door.is_entrance:
			door_index = i
	assert(door_index >= 0)
	world._local.player.teleport_to(world._tomatina_refuge_spawn(2, 0))
	sectors.receive_begin(1, door_index)
	await process_frame
	await process_frame
	assert(world.plaza_briefing_active() and not world._input_enabled)
	var film = sectors.briefing
	for page in 4:
		assert(film.page == page and film.camera.current)
		assert(not film.LINES[page].contains("압착왕"))
		film._request(100 + page)
		await process_frame
		await process_frame
	assert(not world.plaza_briefing_active() and world._input_enabled and world._camera.current)
	world.set_physics_process(false)
	var sun := world.get_node("KeyLight") as DirectionalLight3D
	var initial_far: float = world._camera.far
	var initial_position: Vector3 = world._local.player.global_position
	world._local.player.teleport_to(TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL) + Vector3.UP * 1.28)
	world._horde_spawned = true
	world._update_plaza_view(sun)
	assert(world._plaza_view_active and not sun.shadow_enabled and world._camera.far < initial_far)
	world._horde_spawned = false
	world._update_plaza_view(sun)
	assert(sun.shadow_enabled and is_equal_approx(world._camera.far, initial_far))
	world.apply_plaza_shadows(sun, false)
	world._horde_spawned = true
	world._update_plaza_view(sun)
	assert(sun.shadow_enabled)
	world._local.player.teleport_to(initial_position)
	world._update_plaza_view(sun)
	world.apply_plaza_shadows(sun, true)
	print("PLAZA_VIEW_OK")
	# The water only comes on when the defence is over, so the game never gets here
	# by itself; the redirect is still held to its rules in case that moves again.
	assert(world.WATER_READY_AT == world.FINALE_DURATION)
	world._finale_elapsed = 9.0
	world._finale_wave = 1
	world._horde_pending = 12
	world._queue_hose_wave()
	assert(world._horde_pending + world._hose_wave_pending == 12 and world._hose_wave_pending > 0)
	var first: int = world._flank
	var reserved: int = world._flank_reserve
	assert(reserved > 0 and reserved < world._hose_wave_pending)
	var start_count: int = world._hose_wave_pending
	world._announce_plaza_side(1, false)
	assert(world._approach_left > 0 and world._flank_left > 0 and world._approach_at != world._flank_at)
	var entry: Vector3 = world._approach_at
	var flank: Vector3 = world._flank_at
	world._flank_left = 1.25
	var sync: PackedFloat64Array = world.tomatina_status()
	world._approach_at = Vector3.INF
	world._flank_at = Vector3.INF
	world._flank_left = 0.0
	world.apply_tomatina_status(sync, false)
	assert(world._approach_at.x == entry.x and world._approach_at.z == entry.z)
	assert(world._flank_at.x == flank.x and world._flank_at.z == flank.z)
	assert(is_equal_approx(world._flank_left, 1.25))
	print("CHECK_APPROACH_SYNC_OK")
	world._queue_hose_wave()
	assert(world._hose_wave_pending == start_count, "reopening the hose added enemies")
	world.debug_clear_enemies()
	world._local.player.teleport_to(TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL) + Vector3.UP * 1.28)
	for tick in 20:
		world._entry_wait = 0.0
		world._plaza_reinforcement_frame = -1
		world._blast_grid_in_tick = true
		var pending: int = world._hose_wave_pending
		world._advance_hose_wave(1.3)
		if pending > world._hose_wave_pending:
			assert(world._hose_wave_pending == pending - 1)
			world._advance_hose_wave(0.5)
			assert(world._hose_wave_pending == pending - 1, "second arrival within a frame")
		world._blast_grid_in_tick = false
		if world._flank_delay > 0.0:
			break
	assert(world._flank_delay > 0 and world._hose_wave_pending == reserved)
	world._advance_hose_wave(0.5)
	assert(world._flank == first and world._hose_wave_pending == reserved)
	world._advance_hose_wave(2.0)
	assert(world._flank != first and world._hose_wave_wait >= 1.0)
	world._advance_hose_wave(0.6)
	assert(world._hose_wave_pending == reserved)
	print("CHECK_SECOND_APPROACH_OK")
	world._hose_wave_pending = 0
	world._finale_wave = 2
	world._finale_elapsed = 23.9
	world._advance_horde_spawn(0.2)
	assert(world._last_push and world._horde_spawn_wait > 0)
	world._finale_elapsed = world.FINALE_DURATION
	world._hose_wave_pending = 0
	world._horde_pending = 4
	world._hose_wave_called = false
	world._queue_hose_wave()
	assert(world._hose_wave_pending == 0 and world._horde_pending == 4)
	var at := TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL)
	var index: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, at)
	var grunt = world._enemies[index]
	grunt.splash_mustard()
	assert(grunt.mustard_factor() < 0.3)
	grunt.skid(Vector3.RIGHT * 6, 0.8)
	assert(grunt._skid_left > 0)
	var before: Vector3 = grunt.scale
	world.show_ketchup_layer(index, Vector3.UP, 5)
	assert(grunt.get_node("KetchupDollop").visible and grunt.scale == before)
	world.show_ketchup_layer(index, Vector3.UP, 0)
	assert(not grunt.get_node("KetchupDollop").visible)
	world._camera.global_position = grunt.global_position + Vector3.BACK * 4
	world._show_tomato_exit(grunt)
	var exit_pivot := world.get_node("TomatoExit") as Node3D
	assert(exit_pivot.visible)
	var exit_rig = exit_pivot.get_child(0)
	assert(exit_rig._skin.mesh == grunt._tomatina_rig._skin.mesh)
	assert(exit_rig._skeleton == null and exit_rig._skin.skeleton.is_empty())
	await create_timer(grunt.fall_duration + 0.15).timeout
	assert(not exit_pivot.visible)
	world._show_tomato_exit(grunt)
	assert(exit_pivot.visible and exit_pivot.can_process())
	assert(world._enemy_index(grunt) == index)
	world._show_tomato_exit(grunt)
	var model = grunt._tomatina_rig.source_model
	await create_timer(grunt.fall_duration + 0.15).timeout
	assert(world._idle_exits[model].size() >= 2)
	# A catch-up tick with no allowance must keep the hit for the next draw.
	world._blast_grid_in_tick = true
	world._plaza_ripples_left = 0
	var health_before: float = grunt.health
	world._splash_ripples.append({"enemy": grunt, "centre": at + Vector3.BACK,
		"damage": grunt.sauce_damage_per_hit, "peer": -1, "sauce": -1, "left": 0.0})
	world._advance_splash_ripples(1.0 / 60.0)
	assert(grunt.health == health_before and world._splash_ripples.size() == 1)
	world._plaza_ripples_left = 1
	world._advance_splash_ripples(1.0 / 60.0)
	assert(world._splash_ripples.is_empty() and world._plaza_ripples_left == 0)
	assert(is_equal_approx(grunt.health, health_before - grunt.sauce_damage_per_hit))
	world._blast_grid_in_tick = false
	grunt.take_sauce_hit(Vector3.INF, grunt.max_health)
	grunt.vanish()
	world._advance_enemies(1.0 / 60.0)
	await process_frame
	assert(not world._active_tomatina_enemies.has(index))
	assert(world._enemies[index] == grunt and world._enemy_index(grunt) == index)
	assert(grunt.get_node("Body").disabled)
	if grunt.has_node("MantleFlank"):
		assert(grunt.get_node("MantleFlank").disabled)
	var flags = world.get_node_or_null("FestivalBunting")
	print("CHECK_DECOR ", world.get_meta("festival_verges", 0), " ", flags)
	assert(int(world.get_meta("festival_verges", 0)) > 0)
	assert(flags != null and flags.get_active_material(0).shader.resource_path.ends_with("tomatina_festival_cloth.gdshader"))
	world.queue_free()
	await process_frame
	print("TOMATINA_PLAZA_BRIEFING_OK")
	quit()


func _check_plaza_walk() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var ground := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 0.5, 12.0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = -0.25
	ground.add_child(shape)
	fixture.add_child(ground)
	var grunt := MayoEnemy.new()
	fixture.add_child(grunt)
	grunt.build_tomato_grunt(0.05, 0.2)
	grunt.plaza_floor = ground
	grunt.position.y = grunt.stand_height()
	grunt.roster_index = 0
	var player := MayoPlayer.new()
	fixture.add_child(player)
	player.set_physics_process(false)
	player.position = Vector3(16, 1.28, 0)
	await physics_frame
	grunt.velocity = Vector3.RIGHT * 3
	assert(grunt._clear_plaza_step(1.0 / 30.0))
	assert(is_equal_approx(grunt.position.x, 0.1))
	grunt._plaza_supported = true
	assert(grunt.plaza_walk_ticks(1, [player]) == 0)
	player.position = Vector3(2, 1.28, 0)
	assert(grunt.plaza_walk_ticks(2, [player]) == 1)
	var obstacle := StaticBody3D.new()
	var wall := CollisionShape3D.new()
	wall.shape = BoxShape3D.new()
	obstacle.add_child(wall)
	obstacle.position = Vector3(1.3, 0.5, 0)
	fixture.add_child(obstacle)
	await physics_frame
	assert(not grunt._clear_plaza_step(1.0 / 30.0))
	assert(is_equal_approx(grunt.position.x, 0.1))
	grunt.position = Vector3(-5.95, grunt.stand_height(), 0.0)
	grunt.velocity = Vector3.LEFT * 3
	assert(not grunt._clear_plaza_step(1.0 / 30.0))
	fixture.queue_free()
	await process_frame
	print("PLAZA_WALK_OK")
