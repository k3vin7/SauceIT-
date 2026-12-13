extends "res://tests/probe_network.gd"

const Refuge := preload("res://scripts/tomatina_refuge.gd")


func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	set_multiplayer(SceneMultiplayer.new(), NodePath("/root/%s/%s" % [view_name, world_name]))
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.name = world_name
	world.staged_loading = true
	viewport.add_child(world)
	world.set_process_unhandled_input(false)
	return world


func _face_door(door: Refuge.Door) -> void:
	var direction := door.global_basis.z
	server_world._local.aim_yaw = atan2(-direction.x, -direction.z)
	server_world._local.aim_pitch = 0.0
	server_world._player.teleport_to(door.to_global(Vector3(0.0, 1.28, -1.4)))


func _arrived(sector: int) -> bool:
	return server_world._tomatina_sectors.active_sector == sector \
		and client_world._tomatina_sectors.active_sector == sector \
		and not server_world._tomatina_sectors.is_transitioning() \
		and not client_world._tomatina_sectors.is_transitioning()


func _run() -> void:
	await _probe_offline_bot_transition()
	if not failures.is_empty():
		_finish()
		return
	server_world = _make_world("ServerView", "World")
	await _until(func(): return server_world.load_complete)
	client_world = _make_world("ClientView", "World")
	await _until(func(): return client_world.load_complete)
	_check(server_world.load_complete and client_world.load_complete, "sector worlds did not finish loading")
	if not failures.is_empty():
		_finish()
		return
	server_world.set_gameplay_input_enabled(true)
	client_world.set_gameplay_input_enabled(true)
	_check(server_world._net.host(24838, true), "sector host failed")
	_check(client_world._net.join("127.0.0.1", 24838), "sector guest failed")
	await _settled(server_world, client_world)
	_check(client_world._net.debug_state_packets > 0, "sector peers did not connect")
	if not failures.is_empty():
		_finish()
		return
	# Exercise actual RPCs in addition to the solo charge and restart probe.
	var gate = server_world._rubble_gate
	var guest_gate = client_world._rubble_gate
	gate._send(gate.NOTICE_CUE, 0.0)
	_check(await _until(func(): return guest_gate.is_active(), 180), "guest missed rubble notice")
	for step in [1, 2]:
		server_world.crack_tomatina_prop(gate.prop, Vector3.RIGHT)
		_check(await _until(func(): return guest_gate.hits_taken() == step and is_instance_valid(guest_gate.prop._fractures) and guest_gate.prop._fractures.get_child_count() == step, 180),
			"guest missed rubble fracture %d" % step)
		_check(guest_gate.prop.wall.collision_layer != 0, "guest passed the rubble too early")
	server_world.break_tomatina_prop(gate.prop, Vector3.RIGHT)
	gate.advance(0.016)
	_check(await _until(func(): return guest_gate.prop.broken and guest_gate.state == guest_gate.State.DONE, 180),
		"guest did not see the third charge open the passage")
	for cell in guest_gate.prop.nav_cells:
		_check(client_world._nav.is_walkable(cell) == server_world._nav.is_walkable(cell), "gate paths differ")
	var sectors = server_world._tomatina_sectors
	var art: Node3D = server_world.get_node("TomatinaVillageArt")
	_check(art.has_node("TomatinaSector0") and not art.has_node("TomatinaSector1"), "inactive art was mounted")
	var overview: Node3D = art.get_node_or_null("TomatinaOverview")
	_check(overview != null, "the fallback village was not baked")
	if overview != null:
		for index in 4:
			var district := overview.get_node_or_null("Sector%d" % index) as Node3D
			_check(district != null and district.get_child_count() > 0 and district.visible == (index != 0),
				"sector %d has no usable fallback village" % index)
	var entry: Refuge.Door
	var exit: Refuge.Door
	for door: Refuge.Door in server_world._refuge_doors:
		var arrivals: PackedVector3Array = sectors._door_arrivals[door]
		_check(arrivals.size() == 4, "refuge %d %s has too few party positions" % [door.room_index, door.route_label()])
		for slot in arrivals.size():
			var at: Vector3 = sectors._outside(door, slot)
			_check(server_world._nav.is_walkable(StreetMap.cell_at(at))
				and TomatinaMap.sector_at(at) == sectors._destination(door),
				"refuge %d %s cannot place slot %d outside" % [door.room_index, door.route_label(), slot])
		if door.room_index == 0:
			if door.is_entrance:
				entry = door
			else:
				exit = door
	_check(entry != null and exit != null, "the first refuge has no entry or exit")
	if not failures.is_empty():
		_finish()
		return
	var entry_index: int = server_world._refuge_doors.find(entry)
	var exit_index: int = server_world._refuge_doors.find(exit)
	var guest_id: int = client_world._local.peer_id
	var guest: MayoPlayer = server_world._shooters[guest_id].player
	var old_enemy: MayoEnemy
	for enemy: MayoEnemy in server_world._enemies:
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT and enemy.get_meta(&"tomatina_sector", -1) == 0:
			old_enemy = enemy
			break
	_check(old_enemy != null, "no enemy belongs to the entrance sector")
	if not failures.is_empty():
		_finish()
		return
	old_enemy.health = 1.0
	var stain: Vector3 = server_world._player.global_position
	server_world._floor.paint_mayo(stain)
	_face_door(exit)
	server_world.perform_context_action(server_world._local.peer_id, "refuge_door", exit_index)
	_check(not sectors.is_transitioning(), "a player outside the refuge did not block forward travel")
	guest.begin_death()
	_check(sectors.door_prompt(exit) == "대피소 집결 1/2", "the door count left out a rescuable guest")
	server_world.perform_context_action(server_world._local.peer_id, "refuge_door", exit_index)
	_check(not sectors.is_transitioning(), "a rescuable guest outside the refuge did not block travel")
	guest._state_timer = server_world.TOMATINA_RESCUE_WINDOW
	_check(sectors.can_enter(exit, server_world._player), "a guest past the rescue window blocked travel")
	guest.finish_respawn(server_world._tomatina_refuge_spawn(0, 1))
	entry.set_open(true, true)
	server_world.perform_context_action(server_world._local.peer_id, "refuge_door", exit_index)
	_check(not sectors.is_transitioning(), "an open entry did not block forward travel")
	entry.set_open(false, true)
	await physics_frame
	await physics_frame
	_face_door(exit)
	_check(sectors.can_enter(exit, server_world._player), "the staged party could not use the exit: %s" % sectors.door_prompt(exit))
	server_world.perform_context_action(server_world._local.peer_id, "refuge_door", exit_index)
	_check(sectors.is_transitioning(), "using the staged exit did not start loading")
	var client_sectors = client_world._tomatina_sectors
	_check(await _until(func(): return _arrived(1)), "the party did not load the next sector together (host %s/%s, guest %s/%s/%s, ready %s)" % [
		sectors.active_sector, sectors.ticket, client_sectors.active_sector, client_sectors.ticket,
		client_sectors._pending, sectors._ready_peers])
	_check(art.has_node("TomatinaSector1") and not art.has_node("TomatinaSector0"), "the old art was not unmounted")
	if overview != null:
		_check(overview.get_node("Sector0").visible and not overview.get_node("Sector1").visible,
			"the fallback village did not follow the sector swap")
	_check(old_enemy.get_meta(&"tomatina_suspended", false), "an old enemy stayed active")
	_check(exit.to_local(server_world._player.global_position).z > 1.0, "the party did not cross the exit")
	_check(server_world._floor.thickness_at(stain) > 0, "sector travel erased old floor paint")
	var old_enemy_index: int = server_world._enemies.find(old_enemy)
	var active_summons: int = server_world._spawner.alive_count()
	server_world._spawner._spawned.append(old_enemy_index)
	var far_refuge: Vector3 = server_world._tomatina_refuge_spawn(1, 0)
	server_world._player.teleport_to(far_refuge)
	guest.teleport_to(server_world._tomatina_refuge_spawn(1, 1))
	_check(server_world._spawner.alive_count() == active_summons, "a suspended summon used an active spawn slot")
	server_world._spawner._retire_strays()
	_check(old_enemy.is_alive() and server_world._spawner._spawned.has(old_enemy_index),
		"distance cleanup removed a suspended summon")
	var pending := {"origin": stain, "landing": stain, "left": 0.5, "sector": 0}
	server_world._spawner._pending.append(pending)
	server_world._spawner._advance_pending(1.0, [])
	_check(server_world._spawner._pending.has(pending) and pending.left == 0.5,
		"a queued summon kept advancing in a suspended sector")
	server_world._spawner._pending.erase(pending)
	_face_door(entry)
	guest.teleport_to(server_world._tomatina_refuge_spawn(0, 1))
	var old_checkpoint: int = server_world._tomatina_checkpoint
	server_world._tomatina_checkpoint = 1
	var guest_spawn: Vector3 = server_world.waiting_player_spawn(2)
	var respawn: Vector3 = server_world._tomatina_respawn_position(2)
	_check(server_world.can_admit_waiting_player() and TomatinaMap.safe_room_at(StreetMap.cell_at(guest_spawn)) == 0,
		"late join used the later checkpoint while the party was in an earlier refuge")
	_check(TomatinaMap.safe_room_at(StreetMap.cell_at(respawn)) == 1,
		"late join changed the established death respawn point")
	server_world._tomatina_checkpoint = old_checkpoint
	exit.set_open(false, true)
	await physics_frame
	await physics_frame
	server_world.perform_context_action(server_world._local.peer_id, "refuge_door", entry_index)
	_check(await _until(func(): return _arrived(0)), "the party did not return together")
	_check(entry.to_local(server_world._player.global_position).z > 1.0, "return did not use the old entry")
	_check(old_enemy.health == 1.0 and not old_enemy.get_meta(&"tomatina_suspended", false),
		"the old enemy did not retain its health on return (%s, suspended %s)" \
		% [old_enemy.health, old_enemy.get_meta(&"tomatina_suspended", false)])
	for room in TomatinaMap.safe_rooms().size():
		if not failures.is_empty():
			break
		for door_index in server_world._refuge_doors.size():
			var door: Refuge.Door = server_world._refuge_doors[door_index]
			if door.room_index != room or door.is_entrance:
				continue
			_face_door(door)
			guest.teleport_to(server_world._tomatina_refuge_spawn(room, 1))
			for other: Refuge.Door in server_world._refuge_doors:
				if other.room_index == room:
					other.set_open(false, true)
			await physics_frame
			await physics_frame
			server_world.perform_context_action(server_world._local.peer_id, "refuge_door", door_index)
			if room == 2:
				_check(await _until(func(): return server_world.plaza_briefing_active() and client_world.plaza_briefing_active()), "missing plaza briefing")
				for page in 4:
					if not server_world.plaza_briefing_active() or not client_world.plaza_briefing_active():
						break
					var host_film = server_world._tomatina_sectors.briefing
					var guest_film = client_world._tomatina_sectors.briefing
					_check(await _until(func(): return host_film.page == page and guest_film.page == page and host_film.advance.can_advance() and guest_film.advance.can_advance()), "page mismatch")
					_check(not host_film.LINES[page].contains("압착왕"), "revealed the boss")
					host_film._request(100 + page)
					await process_frame
					_check(host_film.page == page, "one player advanced both screens")
					guest_film._request(100 + page)
					_check(await _until(func(): return not server_world.plaza_briefing_active() or server_world._tomatina_sectors.briefing.page != page), "party advance stalled")
			_check(await _until(func(): return _arrived(room + 1)), "the party could not reach sector %d" % (room + 1))
			break
	if failures.is_empty():
		_probe_finale(guest, stain)
	if failures.is_empty():
		print("TOMATINA_SECTORS_OK")
	_finish()


func _probe_offline_bot_transition() -> void:
	var world = _make_world("OfflineView", "World")
	if not await _until(func(): return world.load_complete):
		_check(false, "offline sector world did not finish loading")
		return
	var bot = world.create_avatar(9001, 1, false)
	var exit: Refuge.Door
	for door: Refuge.Door in world._refuge_doors:
		if door.room_index == 0 and not door.is_entrance:
			exit = door
			break
	if exit == null:
		_check(false, "the offline refuge has no exit")
		return
	world.set_gameplay_input_enabled(true)
	var host: MayoPlayer = world._local.player
	host.teleport_to(exit.to_global(Vector3(0.0, 1.28, -1.4)))
	bot.player.teleport_to(exit.to_global(Vector3(1.8, 1.28, -2.4)))
	var sectors = world._tomatina_sectors
	sectors.use_door(world._refuge_doors.find(exit), host)
	var arrived := await _until(func(): return sectors.active_sector == 1 and not sectors.is_transitioning(), 120)
	_check(arrived, "an offline practice bot blocked the local sector load")
	if arrived:
		var team := preload("res://scripts/player_bot_team.gd").new()
		team.world = world
		team._add_brain(bot, 1)
		exit.set_open(false, true)
		bot.player.teleport_to(exit.to_global(Vector3(0.0, 1.28, -1.4)))
		await physics_frame
		_check(not exit.opened, "the refuge exit should be closed before the bot rejoins")
		team._steer(bot, team.brains[bot.peer_id], host.global_position, 0.5)
		_check(exit.opened and sectors.active_sector == 1, "the practice bot could not reopen the current sector's exit")
		team.free()
	world.get_parent().queue_free()
	await process_frame


func _probe_finale(guest: MayoPlayer, old_street_position: Vector3) -> void:
	# Simulate a party that left earlier street summons and a queued plaza wave.
	var host: MayoPlayer = server_world._player
	host.teleport_to(TomatinaMap.at_cell(TomatinaMap.siren_cell()) + Vector3.UP * 1.28)
	guest.teleport_to(host.global_position + Vector3.RIGHT * 2.0)
	var old_enemy_index: int = server_world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, old_street_position)
	var old_enemy: MayoEnemy = server_world._enemies[old_enemy_index]
	_check(old_enemy.get_meta(&"tomatina_suspended", false), "the old street summon was not suspended")
	for enemy: MayoEnemy in server_world._enemies:
		if enemy.has_meta(&"finale_guard"):
			enemy.health = 0.0
	server_world._start_finale(host)
	server_world._finale_elapsed = server_world.FINALE_DURATION
	server_world._finale_wave = server_world.FINALE_WAVES.size() - 1
	server_world._horde_pending = 1
	server_world._advance_horde_spawn(server_world.FINALE_SPAWN_INTERVAL)
	_check(server_world._horde_pending == 0, "the plaza could not deploy its queued reinforcement")
	var plaza_enemy: MayoEnemy = server_world._enemies.back()
	_check(plaza_enemy.has_meta(&"plaza_reinforcement") and not plaza_enemy.get_meta(&"tomatina_suspended", false),
		"the reinforcement was not activated in the plaza")
	server_world._advance_press_king_spawn(0.0)
	_check(server_world._finale_remaining == 1 and not server_world._boss_entrance.active,
		"the finale did not count only the remaining plaza reinforcement")
	plaza_enemy.health = 0.0
	server_world._advance_press_king_spawn(0.0)
	_check(server_world._finale_remaining == 0 and server_world._boss_entrance.active and old_enemy.is_alive(),
		"the suspended street summon still blocked the boss entrance")
	server_world._advance_press_king_spawn(server_world.PRESS_KING_RISE_WARNING + 0.01)
	_check(is_instance_valid(server_world._press_king), "the Press King did not spawn after the plaza was cleared")
