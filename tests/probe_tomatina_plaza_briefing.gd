extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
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
	world._horde_spawned = true
	world._finale_elapsed = world.WATER_READY_AT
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
	await create_timer(grunt.fall_duration + 0.15).timeout
	assert(not exit_pivot.visible)
	world._show_tomato_exit(grunt)
	assert(exit_pivot.visible and exit_pivot.can_process())
	var flags = world.get_node_or_null("FestivalBunting")
	print("CHECK_DECOR ", world.get_meta("festival_verges", 0), " ", flags)
	assert(int(world.get_meta("festival_verges", 0)) > 0)
	assert(flags != null and flags.get_active_material(0).shader.resource_path.ends_with("tomatina_festival_cloth.gdshader"))
	world.queue_free()
	await process_frame
	print("TOMATINA_PLAZA_BRIEFING_OK")
	quit()
