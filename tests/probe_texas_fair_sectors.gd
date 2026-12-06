extends "res://tests/probe_network.gd"

const Sectors := preload("res://scripts/texas_fair_sectors.gd")
const Fair := preload("res://scripts/texas_fair.gd")
const SECTOR_PORT := 24805


func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	var world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.name = world_name
	world.muted = true
	viewport.add_child(world)
	return world


func _run() -> void:
	if OS.get_cmdline_user_args().has("network"):
		await _exercise_network()
	else:
		await _exercise_quests()
	_finish()


func _exercise_quests() -> void:
	var world = _make_world("FairView", "World")
	await physics_frame
	await physics_frame
	var fair: Fair = world._texas_fair
	_check(fair != null and fair.active_sector == 0 and fair._portal_labels.size() == 4,
		"Expected four exits inside the shelter")
	_check(not ResourceLoader.has_cached(Fair.ART_PATH), "The full fair asset was loaded in sector mode")
	var old_art: WeakRef = weakref(fair._sector_art)
	var guest_slot := -1
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	player.global_position = Sectors.door(0, 4) + Vector3.UP
	world.perform_context_action(1, "fair_sector", 4)
	_check(world._fair_pending_sector < 0 and fair.active_sector == 0, "Cotton Bowl was unlocked too early")
	for sector in range(1, 4):
		if not await _travel(world, sector):
			return
		var mission := sector - 1
		_check(fair.target_available(mission), "Mission unavailable in sector %d" % sector)
		_check(fair.art.find_children("FairGuest_*", "MeshInstance3D").size() < fair.guest_slots,
			"The active scene contains the whole fair")
		if sector == 1:
			_check(old_art.get_ref() == null, "The previous region scene was not freed")
			for i in world._victims.bodies.size():
				var body: TomatinaVictimCorpse = world._victims.bodies[i]
				if is_instance_valid(body):
					body.paint_mayo_cell(0, Vector2i.ZERO)
					if body.painted_cell_count() > 0:
						guest_slot = i
						world._victims.set_looted([i])
						break
			_check(guest_slot >= 0, "No paintable guest was available in sector 1")
		await _interact(world, mission)
		_check(fair.pending_mission == mission, "Mission completion did not survive the normal interaction")
		if not await _travel(world, 0):
			return
		_check(fair.pending_mission == mission, "Mission completion was lost on return")
		await _interact(world, Fair.HUB_SUPPLY)
		_check(fair.pending_mission < 0 and fair.missions == (1 << sector) - 1, "Report did not advance quest bits")
		if sector == 1 and guest_slot >= 0:
			if not await _travel(world, 1):
				return
			var guest: TomatinaVictimCorpse = world._victims.bodies[guest_slot]
			_check(is_instance_valid(guest) and guest.painted_cell_count() > 0
				and world._victims.is_looted(guest_slot), "Guest paint or loot was lost on revisit")
			if not await _travel(world, 0):
				return
	var lock: Node3D = fair._sector_entries.get_node("SectorDoor4/FinalSectorLock")
	_check(not lock.visible, "Cotton Bowl door remained locked after all three reports")
	if await _travel(world, 4):
		_check(fair.target_available(Fair.EXTRACTION) and fair._gate.position.y > 9,
			"Cotton Bowl extraction or stadium gate did not inherit the reports")
		await _travel(world, 0)
	_check(fair.missions == Fair.ALL_MISSIONS, "Final unlock did not survive the return trip")


func _interact(world, target: int) -> void:
	var player: MayoPlayer = world._local.player
	var fair: Fair = world._texas_fair
	for edge in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
		player.global_position = fair.points[target] + edge * 2.6
		player.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		var before := fair.progress_state()
		world.perform_context_action(1, "texas_fair", target)
		if fair.progress_state() != before:
			return


func _travel(world, sector: int) -> bool:
	var fair: Fair = world._texas_fair
	var player: MayoPlayer = world._local.player
	player.global_position = Sectors.door(fair.active_sector, sector) + Vector3.UP
	world.perform_context_action(1, "fair_sector", sector)
	var arrived := await _until(func(): return fair.active_sector == sector and world._fair_pending_sector < 0, 240)
	_check(arrived, "Did not arrive in sector %d" % sector)
	return arrived


func _exercise_network() -> void:
	server_world = _make_world("ServerView", "World")
	client_world = _make_world("ClientView", "World")
	await physics_frame
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ServerView/World")
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ClientView/World")
	_check(server_world._net.host(SECTOR_PORT, true), "Could not start fair host")
	_check(client_world._net.join("127.0.0.1", SECTOR_PORT), "Could not start fair guest")
	if not await _until(func(): return server_world._shooters.size() == 2 and client_world._shooters.size() == 2 \
			and client_world._net.debug_state_packets > 0, 720):
		_check(false, "Peers did not join")
		return
	var door: Vector3 = Sectors.door(0, 2)
	for id in server_world._shooters:
		var player: MayoPlayer = server_world._shooters[id].player
		player.global_position = door + Vector3(float(id != 1) * 1.6, 1.29, 0)
	await physics_frame
	server_world.perform_context_action(1, "fair_sector", 2)
	var arrived := await _until(func(): return server_world._texas_fair.active_sector == 2 \
		and client_world._texas_fair.active_sector == 2 and server_world._fair_pending_sector < 0 \
		and client_world._fair_pending_sector < 0, 480)
	_check(arrived, "Peers failed to commit to the same field scene: host %s/%s, guest %s/%s" % [
		server_world._texas_fair.active_sector, server_world._fair_pending_sector,
		client_world._texas_fair.active_sector, client_world._fair_pending_sector])
	if not arrived:
		return
	var return_door := Sectors.door(2, 0)
	for id in server_world._shooters:
		var player: MayoPlayer = server_world._shooters[id].player
		player.global_position = return_door + Vector3(float(id != 1) * 1.6, 1.29, 0)
	await physics_frame
	client_world._net.request_context_action("fair_sector", 0)
	_check(await _until(func(): return server_world._texas_fair.active_sector == 0 \
		and client_world._texas_fair.active_sector == 0 and server_world._fair_pending_sector < 0 \
		and client_world._fair_pending_sector < 0, 480), "Client-requested return did not synchronize")
