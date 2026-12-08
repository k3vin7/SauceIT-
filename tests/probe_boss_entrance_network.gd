extends "res://tests/probe_network.gd"
func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64,64)
	root.add_child(viewport)
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.name = world_name
	viewport.add_child(world)
	world.set_process_unhandled_input(false)
	return world
func _run() -> void:
	server_world = _make_world("ServerView","World")
	client_world = _make_world("ClientView","World")
	await physics_frame
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ServerView/World")
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ClientView/World")
	_check(server_world._net.host(24783,true), "entrance host failed")
	_check(client_world._net.join("127.0.0.1",24783), "entrance client failed")
	await _settled(server_world,client_world)
	_check(client_world._net.debug_state_packets > 0,"entrance peers did not connect")
	if not failures.is_empty():
		_finish()
		return
	var server_intro = server_world._boss_entrance
	var client_intro = client_world._boss_entrance
	var at: Vector3 = server_intro.spawn_point() + Vector3.BACK * StreetMap.CELL
	var duration: float = server_intro.DURATION
	server_world.show_combat_warning(at, Vector3.ZERO, duration, server_world.PRESS_KING_RISE_CUE)
	server_intro.set_process(false)
	server_world._net.broadcast_combat_warning(at, Vector3.ZERO, duration, server_world.PRESS_KING_RISE_CUE)
	await _until(func(): return client_intro.active)
	_check(server_intro.active and not server_world._input_enabled, "host entrance did not lock input")
	_check(client_intro.active and not client_world._input_enabled,
		"guest entrance did not lock input (played: %s, elapsed: %s)" % [client_intro.played, client_intro.elapsed])
	if not failures.is_empty():
		_finish()
		return
	client_intro.set_process(false)
	server_world.tutorial_spawn_enemy(MayoTutorial.KIND_PRESS_KING, at)
	await _until(func(): return is_instance_valid(client_world._press_king))
	for world in [server_world, client_world]:
		var intro = world._boss_entrance
		intro.present(duration)
		var boss: MayoEnemy = world._press_king
		_check(is_instance_valid(boss), "combat boss did not arrive on both peers")
		if is_instance_valid(boss):
			var feet := boss.global_position - Vector3.UP * boss.stand_height()
			_check(feet.is_equal_approx(intro.actor.global_position), "combat boss jumped on a peer")
			_check(not boss.visible, "combat boss overlapped a cutscene actor on a peer")
		intro.finish()
		if is_instance_valid(boss):
			_check(boss.visible, "combat boss remained hidden on a peer")
	_check(not client_intro.active and not server_intro.active, "entrance failed to finish")
	_check(client_world._input_enabled and server_world._input_enabled,"controls did not return on both peers")
	_check(client_world._boss_entrance.chunks[0].position.distance_to(client_world._boss_entrance.chunk_rests[0]) > 1.0,"client wall did not break")
	if failures.is_empty(): print("BOSS_ENTRANCE_NETWORK_OK")
	_finish()
