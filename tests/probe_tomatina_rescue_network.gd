extends "res://tests/probe_network.gd"

## Host and one client on stage 2: both build the same stranded vans and rings,
## a van's three steps reach the client, the person gets out on the client too,
## and a summoned grunt is the same body in the same place on both.


func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.name = world_name
	viewport.add_child(world)
	world.set_process_unhandled_input(false)
	return world


## Keeps a player standing somewhere until something is true: a teleport on its
## own can be walked back by the next input step.
func _hold_until(player: MayoPlayer, at: Vector3, condition: Callable, frames := 900) -> void:
	for _f in frames:
		player.global_position = at
		player.velocity = Vector3.ZERO
		if condition.call():
			return
		await physics_frame


func _run() -> void:
	server_world = _make_world("ServerView", "World")
	client_world = _make_world("ClientView", "World")
	await physics_frame
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ServerView/World")
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ClientView/World")
	_check(server_world._net.host(24791, true), "rescue host failed")
	_check(client_world._net.join("127.0.0.1", 24791), "rescue client failed")
	await _settled(server_world, client_world)
	_check(client_world._net.debug_state_packets > 0, "rescue peers did not connect")
	if not failures.is_empty():
		_finish()
		return
	var host_rescue: TomatinaTruckRescue = server_world._truck_rescue
	var guest_rescue: TomatinaTruckRescue = client_world._truck_rescue
	_check(host_rescue != null and guest_rescue != null, "a peer built no stranded vans")
	if host_rescue == null or guest_rescue == null:
		_finish()
		return
	_check(host_rescue.vans.size() == guest_rescue.vans.size() and host_rescue.vans.size() > 0,
		"the peers disagree on how many vans are stranded")
	_check(server_world.enemy_count() == client_world.enemy_count(),
		"the peers built different rosters (%d and %d)" % [server_world.enemy_count(), client_world.enemy_count()])
	for number in host_rescue.vans.size():
		_check(host_rescue.vans[number]["ring"] == guest_rescue.vans[number]["ring"],
			"van %d's ring is different bodies on the two peers" % number)

	var van: Dictionary = host_rescue.vans[0]
	var mirror: Dictionary = guest_rescue.vans[0]
	var door: Vector3 = van["door"]
	for shooter in server_world._shooters.values():
		shooter.player.damage_grace = 99999.0
	var host_player: MayoPlayer = server_world._local.player

	# Seen from nearby.
	print("input %s cinematic %s" % [server_world._stage_input_enabled, server_world.is_cinematic_active()])
	await _hold_until(host_player, door + Vector3(0.0, 1.28, 0.0), func(): return bool(mirror["noticed"]))
	_check(bool(van["noticed"]) and bool(mirror["noticed"]), "the van was not pointed out on both peers")

	# Ring gone, nobody near: cleared on both, nobody out on either.
	var away := door + Vector3(70.0, 1.28, 0.0)
	await _hold_until(host_player, away, func(): return false, 10)
	for index: int in van["ring"]:
		server_world.retire_tomatina_enemy(index)
	await _hold_until(host_player, away,
		func(): return int(mirror["state"]) == TomatinaTruckRescue.State.CLEARED)
	_check(int(van["state"]) == TomatinaTruckRescue.State.CLEARED
		and int(mirror["state"]) == TomatinaTruckRescue.State.CLEARED, "the ring's end did not reach both peers")
	# The cue is reliable and the bodies ride the state packet, which a peer
	# standing far off is sent less often: the bodies may follow the cue.
	var ring_dead := func() -> bool:
		for index: int in mirror["ring"]:
			if client_world._enemies[index].is_alive():
				return false
		return true
	await _hold_until(host_player, away, ring_dead)
	_check(ring_dead.call(), "the client still has ring grunts alive")

	# The client opens the door: asked of the host, out on both.
	var guest_id: int = client_world._local.peer_id
	var guest_on_host: MayoPlayer = server_world.shooter_for(guest_id).player
	var guest_player: MayoPlayer = client_world._local.player
	var at_door := door + Vector3(0.0, 1.28, 0.0)
	var asked := [false]
	await _hold_until(host_player, away, func():
		guest_on_host.global_position = at_door
		guest_player.global_position = at_door
		if not asked[0] and host_rescue.van_in_reach(guest_on_host) == 0:
			asked[0] = true
			client_world._net.request_context_action("van_rescue", 0)
		return int(mirror["state"]) == TomatinaTruckRescue.State.RESCUED)
	_check(asked[0], "the host never saw the client at the door")
	_check(int(van["state"]) == TomatinaTruckRescue.State.RESCUED
		and int(mirror["state"]) == TomatinaTruckRescue.State.RESCUED, "the rescue did not reach both peers")
	_check(is_instance_valid(van["person"]) and is_instance_valid(mirror["person"]),
		"the person did not get out on both peers")
	_check(host_rescue.rescued_count() == 1 and guest_rescue.rescued_count() == 1,
		"the peers count the rescued differently")
	_check(mirror["path"] == van["path"], "the person runs a different way on the client")

	# A summoned grunt: the same body, in the same place, on both.
	var spawner: TomatinaSpawner = server_world._spawner
	var before: int = server_world.enemy_count()
	var origin: Vector3 = spawner.points[0]["origin"]
	var index: int = server_world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, origin)
	_check(index == before, "a summoned grunt was not appended")
	await _until(func(): return client_world.enemy_count() == before + 1, 240)
	_check(client_world.enemy_count() == before + 1, "the summoned grunt never reached the client")
	if client_world.enemy_count() == before + 1:
		await _wait(30)
		var theirs: MayoEnemy = client_world._enemies[index]
		var ours: MayoEnemy = server_world._enemies[index]
		_check(theirs.kind == ours.kind, "the summoned body is a different kind on the client")
		_check(theirs.global_position.distance_to(ours.global_position) < 2.5,
			"the summoned grunt is %.1f m apart on the two peers" % theirs.global_position.distance_to(ours.global_position))
		# Taken away, not killed: gone on the client, nothing left behind.
		var debris: int = client_world._debris.size()
		server_world.retire_tomatina_enemy(index)
		await _until(func(): return not theirs.is_alive(), 240)
		_check(not theirs.is_alive() and theirs.vanished, "a grunt taken away is still standing on the client")
		_check(client_world._debris.size() == debris, "a grunt taken away left debris on the client")
	if failures.is_empty():
		print("TOMATINA_RESCUE_NETWORK_OK")
	_finish()
