extends "res://tests/probe_network.gd"

const Encounters := preload("res://scripts/texas_fair_encounters.gd")


func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	var world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.stream_texas_fair_sectors = false
	world.name = world_name
	world.muted = true
	viewport.add_child(world)
	return world


func _run() -> void:
	server_world = _make_world("ServerView", "World")
	client_world = _make_world("ClientView", "World")
	await physics_frame
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ServerView/World")
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ClientView/World")
	var hosted: bool = server_world._net.host(24793, true)
	_check(hosted, "Texas Fair server could not listen")
	if not hosted:
		_finish()
		return
	var joined: bool = client_world._net.join("127.0.0.1", 24793)
	_check(joined, "Texas Fair client could not join")
	if not joined:
		_finish()
		return
	await _settled(server_world, client_world, 360)
	_check(client_world._net.debug_state_packets > 0, "Texas Fair peers did not exchange state")
	var base_count := 0
	for route: Array in Encounters.MissionRoutes.STANDING:
		base_count += route.size()
	_check(server_world._enemies.size() >= base_count and client_world._enemies.size() >= base_count,
		"Standing enemy roster missing after co-op join")
	for i in mini(base_count, mini(server_world._enemies.size(), client_world._enemies.size())):
		var host: MayoEnemy = server_world._enemies[i]
		var peer: MayoEnemy = client_world._enemies[i]
		_check(host.has_meta(&"fair_standing") and peer.has_meta(&"fair_standing")
			and host.get("role") == peer.get("role") and host.get("home") == peer.get("home"),
			"Standing enemy indices differ between peers")
	var site: Dictionary = server_world._texas_encounters._sites[0]
	var at: Vector3 = site.exit
	var kind := Encounters.FIRST_KIND + Encounters.KIND_STRIDE + Encounters.R.PICKLE_CHIP
	var host_index: int = server_world.tutorial_spawn_enemy(kind, at)
	print("Texas Fair network host index=", host_index,
		" stage=", server_world._net.session_phase, " client stage=", client_world._net.session_phase,
		" peers=", server_world._net.multiplayer.get_peers(),
		" client ready=", client_world._net._world_ready(),
		" host history=", server_world.tutorial_spawned().size(),
		" floor compressed bytes=", server_world._floor.snapshot_cells().compress(FileAccess.COMPRESSION_ZSTD).size())
	var mirrored := await _until(func() -> bool:
		return client_world._enemies.size() > host_index, 900)
	_check(host_index >= 0 and mirrored, "The ambush enemy was not replicated (host %d client count %d)"
		% [host_index, client_world._enemies.size()])
	if mirrored and host_index >= 0:
		var enemy: MayoEnemy = client_world._enemies[host_index]
		_check(enemy.get("role") == Encounters.R.PICKLE_CHIP and not enemy.authority,
			"The peer got the wrong enemy role or simulated it locally")
		_check(client_world._texas_encounters._sites[0].opened,
			"The replicated enemy did not open its ambush lid")
		var encounters = server_world._texas_encounters
		var player: MayoPlayer = server_world._local.player
		player.set_physics_process(false)
		var court: Vector2 = Encounters.ROUTES[0][0][0]
		player.global_position = Vector3(court.x, 1.33, court.y)
		encounters._queued.clear()
		encounters._clock = 3.0
		encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
		var start: int = server_world._enemies.size()
		var expected: Array = encounters._queued.duplicate()
		_check(expected.size() == Encounters.ROUTES[0][1].size(), "The route did not schedule its roster on the host")
		encounters.advance(2.4, [player])
		var pack_received := await _until(func() -> bool:
			return client_world._enemies.size() >= start + expected.size(), 360)
		_check(pack_received, "Route pack did not reach the client")
		if pack_received:
			for i in expected.size():
				var role: int = (int(expected[expected.size() - 1 - i].kind) - Encounters.FIRST_KIND) % Encounters.KIND_STRIDE
				_check(client_world._enemies[start + i].get("role") == role,
					"Route pack enemy order differs between peers")
				var from_vendor: int = server_world._enemies[start + i].get_meta(&"fair_spawn_vendor", -1)
				_check(from_vendor >= 0 and from_vendor == client_world._enemies[start + i].get_meta(&"fair_spawn_vendor", -1),
					"The two peers selected different food service windows")
		for i in encounters._stalls.size():
			var stall: Dictionary = encounters._stalls[i]
			if stall.is_empty() or not stall.heavy:
				continue
			player.global_position = stall.at + stall.facing * 7.2
			await physics_frame
			encounters._queued.clear()
			encounters._advance_stalls([player], Encounters.ALIVE_LIMIT)
			_check(stall.started, "Heavy stall did not trigger on the host")
			var end: int = server_world._enemies.size() + encounters._queued.size()
			encounters.advance(2.4, [player])
			var stall_received := await _until(func() -> bool:
				return client_world._enemies.size() >= end, 360)
			var remote: Dictionary = client_world._texas_encounters._stalls[i]
			_check(stall_received and remote.opened and not remote.panel.visible,
				"Client missed the stall pack or broken shutter")
			break
	await _check_replicated_attack()
	_finish()


func _check_replicated_attack() -> void:
	var encounters = server_world._texas_encounters
	var ground: Vector3 = encounters._surface_at(Vector3(0.0, .04, 263.0))
	if not ground.is_finite():
		_check(false, "Missing network attack fixture floor")
		return
	server_world.set_physics_process(false)
	var victim: MayoPlayer = server_world._local.player
	var mirrored: MayoPlayer = client_world._shooters[victim.peer_id].player
	victim.health = victim.max_health
	victim.damage_grace = 0.0
	victim.state = MayoPlayer.State.NORMAL
	victim.global_position = ground + Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5) + Vector3.BACK * 5.0
	var index: int = server_world.tutorial_spawn_enemy(Encounters.FIRST_KIND + Encounters.R.PICKLE, ground)
	if index < 0:
		_check(false, "Missing network attack fixture enemy")
		return
	var attacker := server_world._enemies[index] as Encounters.Enemy
	var initial_received := await _wait_for_health(mirrored, victim.max_health)
	_check(initial_received, "Client missed pre-attack health")
	encounters._hazards.clear()
	encounters.begin_attack(attacker, victim.global_position, .82)
	encounters._clock += .4
	encounters._advance_hazards([victim])
	_check(is_equal_approx(victim.health, victim.max_health), "Host attack hit during windup")
	encounters._clock += .43
	encounters._advance_hazards([victim])
	_check(is_equal_approx(victim.health, victim.max_health - 9.0), "Host attack did not resolve once")
	var damage_received := await _wait_for_health(mirrored, victim.health)
	_check(damage_received, "Client did not receive host attack damage")
	var remote: MayoEnemy = client_world.enemy_at(index)
	if not is_instance_valid(remote):
		var spawned := await _until(func() -> bool: return client_world.enemy_count() > index, 120)
		if not spawned:
			_check(false, "Client missed the defeat fixture enemy")
			return
		remote = client_world.enemy_at(index)
	var prior: PackedFloat32Array = server_world.enemy_state(index, 1)
	var host_debris: int = server_world._debris.size()
	var client_debris: int = client_world._debris.size()
	attacker.take_sauce_hit(Vector3.INF, attacker.health)
	# No state packets are sent here. The burst event must reach the client by itself.
	var burst_received := await _until(func() -> bool: return remote.vanished, 120)
	_check(attacker.vanished and burst_received, "Defeat event did not remove both bodies")
	_check(server_world._debris.size() == host_debris + 1 and client_world._debris.size() == client_debris + 1,
		"Defeat did not create one debris pile on each peer")
	client_world.apply_enemy_state(prior, false, index)
	client_world.apply_enemy_state(server_world.enemy_state(index, 1), false, index)
	_check(not remote.is_alive() and client_world._debris.size() == client_debris + 1,
		"Enemy snapshots revived the body or duplicated the debris")


func _wait_for_health(player: MayoPlayer, expected: float) -> bool:
	for frame in 120:
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if is_equal_approx(player.health, expected):
			return true
	return false
