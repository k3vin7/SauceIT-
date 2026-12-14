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
	_check(server_world._net.host(24785,true), "entrance host failed")
	_check(client_world._net.join("127.0.0.1",24785), "entrance client failed")
	await _settled(server_world,client_world)
	_check(client_world._net.debug_state_packets > 0,"entrance peers did not connect")
	if not failures.is_empty():
		_finish()
		return
	var player = server_world._local.player
	player.global_position = TomatinaMap.at_cell(TomatinaMap.SIREN_CELL)+Vector3.UP*1.28
	server_world.tomato_action(player.peer_id,0)
	print("generator start server=",server_world._horde_spawned," input=",server_world._input_enabled," normal=",player.state)
	await _until(func(): return client_world._horde_spawned,600)
	print("generator replicated client=",client_world._horde_spawned," server=",server_world._horde_spawned)
	_check(client_world._horde_spawned,"generator power state did not replicate")
	_check(client_world._siren_label.text.contains("발전기"),"client generator name incorrect")
	var remote_peer: int = client_world._local.peer_id
	server_world._shooters[remote_peer].player.global_position = TomatinaMap.at_cell(server_world.TOMATINA_HOSES[0])+Vector3.UP*1.28
	client_world._net.request_tomato_action(0)
	for frame in 8:
		await physics_frame
	_check(server_world._hose_slot_of(remote_peer) < 0 and not client_world._hose_ready(),
		"remote player bypassed the hose countdown")
	server_world._finale_elapsed = server_world.WATER_READY_AT
	await _until(func(): return client_world._hose_ready(),120)
	_check(client_world._hose_ready(), "hose readiness did not replicate")
	server_world._shooters[remote_peer].player.global_position = TomatinaMap.at_cell(server_world.TOMATINA_HOSES[0])+Vector3.UP*1.28
	# A server-side warp and the client's first input can cross. Wait for
	# the same physical position a guest walking up to the reel would see.
	var reel_at: Vector3 = server_world._shooters[remote_peer].player.global_position
	_check(await _until(func(): return client_world._local.player.global_position.distance_to(reel_at) < 2.0, 180),
		"guest never reached the hose stand")
	client_world.debug_set_aim(180.0, 24.0)
	client_world._net.request_tomato_action(0)
	await _until(func(): return server_world._hose_slot_of(remote_peer)==0,120)
	_check(server_world._hose_slot_of(remote_peer)==0,"remote hose stayed locked after pressurization")
	var visible_jet := await _until(func():
		var visual: Dictionary = client_world._hose_visuals.get(0, {})
		return visual.has("flow_path") and visual.flow_path.duration > 0.1, 120)
	_check(visible_jet, "guest did not see the open hose stream (slots %s/%s age %s pos %s)" % [
		server_world._hose_users, client_world._hose_users, client_world._local.hose_flow_age,
		client_world._local.player.global_position])
	if visible_jet:
		server_world._update_stage_objective()
		client_world._update_stage_objective()
		_check(server_world._stage_objective.text.contains("호스 엄호"), "host missing cover role")
		_check(client_world._stage_objective.text.contains("치즈 절단") or client_world._stage_objective.text.contains("돌진 차단"),
			"guest missing hose role")
		var both := await _until(func(): return client_world._flank_at.is_finite() and client_world._approach_at.is_finite(), 90)
		_check(both, "missing warning host %s %s (pending %s, wave %s, sector %s) guest %s %s" % [
			server_world._approach_at, server_world._flank_at, server_world._horde_pending, server_world._finale_wave,
			server_world._tomatina_sectors.active_sector if is_instance_valid(server_world._tomatina_sectors) else -1,
			client_world._approach_at, client_world._flank_at])
		print("CHECK_HOSE_ROLES ", server_world._stage_objective.text, " / ", client_world._stage_objective.text)
	client_world._net.request_tomato_action(0)
	_check(await _until(func(): return server_world._hose_slot_of(remote_peer) < 0, 120),
		"remote player could not close the hose")
	_check(await _until(func(): return not client_world._released_hose_streams.is_empty(), 60),
		"guest water vanished when the host closed the stream")
	var at: Vector3 = server_world._truck_arrival.final_at
	server_world.show_combat_warning(at,Vector3.ZERO,6.2,server_world.TRUCK_ARRIVAL_CUE)
	server_world._net.broadcast_combat_warning(at,Vector3.ZERO,6.2,server_world.TRUCK_ARRIVAL_CUE)
	await _until(func(): return client_world._truck_arrival.active,120)
	_check(client_world._truck_arrival.active and server_world._truck_arrival.active,"arrival did not start on both peers")
	_check(not client_world._input_enabled and not server_world._input_enabled,"arrival controls were not locked")
	_check(await _until(func(): return client_world._truck_arrival.arrived and server_world._truck_arrival.arrived, 720),
		"truck did not arrive on both peers")
	_check(client_world._input_enabled and server_world._input_enabled,"arrival controls did not return")
	_check(client_world._truck_arrival.barrier.collision_layer==0,"client barrier collision remained")
	var report: Dictionary = server_world.mission_report()
	report.players[0].kills = 1234
	server_world._net.broadcast_tomatina_credits(report)
	_check(await _until(func(): return client_world._truck_arrival.escape_active,120),"client missed credits")
	_check(client_world._truck_arrival.pages[1].contains("1234"),"client stats differ from host")
	server_world._truck_arrival.reset_intro()
	await _until(func(): return not client_world._truck_arrival.played,120)
	_check(not client_world._truck_arrival.arrived and client_world._truck_arrival.barrier.collision_layer==1,"checkpoint reset failed on client")
	if failures.is_empty(): print("GENERATOR_TRUCK_NETWORK_OK")
	_finish()
