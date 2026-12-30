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
	# A completed encounter must stay cleared when the roster is replayed.
	var retired: int = server_world.enemy_count() - 1
	server_world.retire_tomatina_enemy(retired)
	# Optional diagnostic for the two full-map worlds sharing one thread.
	# The ordinary probe keeps the game's default ENet throttling.
	if OS.get_cmdline_user_args().has("fixed_loopback"):
		server_world.multiplayer.peer_connected.connect(func(id: int):
			var connection: ENetPacketPeer = server_world._net._peer.get_peer(id)
			connection.throttle_configure(5000, 2, 0)
		, CONNECT_ONE_SHOT)
	var joined: bool = client_world._net.join("127.0.0.1", 24793)
	_check(joined, "Texas Fair client could not join")
	if not joined:
		_finish()
		return
	await _settled(server_world, client_world, 360)
	_check(client_world._net.debug_state_packets > 0, "Texas Fair peers did not exchange state")
	_check(await _until(func(): return client_world.enemy_at(retired).vanished, 120),
		"New guest saw a previously retired fair enemy")
	var base_count := 0
	for route: Array in Encounters.MissionRoutes.STANDING:
		base_count += route.size()
	for route: Array in Encounters.MissionRoutes.BURGERS:
		base_count += route.size()
	for route: Array in Encounters.MissionRoutes.CHILI_DOGS:
		base_count += route.size()
	for route: Array in Encounters.MissionRoutes.POPLOTES:
		base_count += route.size()
	base_count += Encounters.MissionRoutes.STREET_MIX.size() * 3
	_check(base_count == 45, "Unexpected compact fair roster")
	_check(server_world._enemies.size() >= base_count and client_world._enemies.size() >= base_count,
		"Standing enemy roster missing after co-op join")
	for i in mini(base_count, mini(server_world._enemies.size(), client_world._enemies.size())):
		var host: MayoEnemy = server_world._enemies[i]
		var peer: MayoEnemy = client_world._enemies[i]
		_check(host.has_meta(&"fair_standing") and peer.has_meta(&"fair_standing")
			and host.get("role") == peer.get("role") and host.get("home") == peer.get("home")
			and host.get_meta(&"fair_sector") == peer.get_meta(&"fair_sector"),
			"Standing enemy indices differ between peers")
	var encounters = server_world._texas_encounters
	var player: MayoPlayer = server_world._local.player
	player.set_physics_process(false)
	var court: Vector2 = Encounters.ROUTES[0][0][0]
	player.global_position = Vector3(court.x, 1.33, court.y)
	encounters._queued.clear()
	encounters._clock = 3.0
	encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
	var start: int = server_world._enemies.size()
	_check(encounters._queued.size() == 2, "Expected a court donut and burger")
	encounters.advance(2.4, [player])
	var mirrored := await _until(func() -> bool:
		return client_world._enemies.size() >= start + 2, 360)
	_check(mirrored, "Court pair did not reach the client")
	if mirrored:
		var burger := client_world._enemies[start] as Encounters.Enemy
		var host_burger := server_world._enemies[start] as Encounters.Enemy
		_check(burger.role == Encounters.R.BURGER and not burger.authority and
			burger._burger.get_parent().name == host_burger._burger.get_parent().name,
			"Wrong burger variant or authority")
		var host := server_world._enemies[start + 1] as Encounters.Enemy
		var remote := client_world._enemies[start + 1] as Encounters.Enemy
		_check(remote.role == Encounters.R.DONUT and not remote.authority
			and remote.donut_flavour == host.donut_flavour, "Wrong donut variant or authority")
		var vendor: int = host.get_meta(&"fair_spawn_vendor", -1)
		_check(vendor >= 0 and remote.get_meta(&"fair_spawn_vendor", -1) == vendor,
			"Peers selected different food service windows")
	await _check_replicated_attack()
	await _check_indexed_updates(retired - 1)
	await _check_chili_sync()
	await _check_popcorn_sync()
	await _check_district_window()
	_finish()


func _check_district_window() -> void:
	var host := server_world._texas_encounters as Encounters
	var peer := client_world._texas_encounters as Encounters
	var player: MayoPlayer = server_world._local.player
	var anchor: Vector2 = Encounters.ROUTES[1][0][0]
	player.global_position = host.fair.to_global(Vector3(anchor.x, 1.3, anchor.y))
	host._advance_route_packs([player], Encounters.ALIVE_LIMIT)
	if host._queued.size() != 1:
		_check(false, "Expected a single roll at the west service window")
		return
	var index: int = server_world.enemy_count()
	await process_frame
	host.advance(3.0, [player])
	if not await _until(func() -> bool: return client_world.enemy_count() > index, 180):
		_check(false, "West service-window spawn did not replicate")
		return
	var guard := server_world.enemy_at(index) as Encounters.Enemy
	var remote := client_world.enemy_at(index) as Encounters.Enemy
	var id: int = guard.get_meta(&"fair_spawn_vendor", -1)
	_check(id >= 0 and remote.get_meta(&"fair_spawn_vendor", -1) == id
		and guard.get_meta(&"fair_sector") == 1 and remote.get_meta(&"fair_sector") == 1
		and host._vendor_spawns[id].position == peer._vendor_spawns[id].position
		and guard.role == Encounters.R.DONUT and remote.donut_flavour == guard.donut_flavour,
		"Peers disagreed on the west district window or roll")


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
	var index: int = server_world.tutorial_spawn_enemy(Encounters.FIRST_KIND + Encounters.MAPLE_ROLL, ground)
	if index < 0:
		_check(false, "Missing network attack fixture enemy")
		return
	var attacker := server_world._enemies[index] as Encounters.Enemy
	var initial_received := await _wait_for_health(mirrored, victim.max_health)
	_check(initial_received, "Client missed pre-attack health")
	_check(is_equal_approx(victim.health, victim.max_health), "Donut hit before starting its roll")
	var blast: int = server_world.tutorial_spawn_enemy(Encounters.FIRST_KIND + Encounters.COOKIE_ROLL,
		ground + Vector3.BACK * 3.0)
	if blast < 0:
		_check(false, "Missing explosion fixture")
		return
	encounters.burst_donut(server_world._enemies[blast])
	_check(is_equal_approx(victim.health, victim.max_health - Encounters.DONUT_DAMAGE),
		"Host donut damage did not resolve once")
	var damage_received := await _wait_for_health(mirrored, victim.health)
	_check(damage_received, "Client did not receive host attack damage")
	var remote: MayoEnemy = client_world.enemy_at(index)
	if not is_instance_valid(remote):
		var spawned := await _until(func() -> bool: return client_world.enemy_count() > index, 120)
		if not spawned:
			_check(false, "Client missed the defeat fixture enemy")
			return
		remote = client_world.enemy_at(index)
	_check(remote.get("donut_flavour") == 2, "Client lost the maple topping")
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


func _wait_for_snapshot(condition: Callable, force := false) -> bool:
	# _check_replicated_attack stops the host's physics updates. Keep its
	# normal send cadence while waiting, including staggered refreshes on
	# the unreliable channel. A dropped datagram must be recoverable.
	if force:
		server_world._net._send_fair_enemy_snapshots(1, true)
	for tick in 180:
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if condition.call():
			return true
	return false


func _check_indexed_updates(index: int) -> void:
	# The full fair fixture spans multiple datagrams. The last row
	# should move without touching the neighbouring slot or reusing its ID.
	var enemy: MayoEnemy = server_world.enemy_at(index)
	var mirror: MayoEnemy = client_world.enemy_at(index)
	var next: MayoEnemy = client_world.enemy_at(index + 1)
	enemy.health -= 1.
	var received := await _wait_for_snapshot(func(): return mirror.health == enemy.health, true)
	_check(received, "Indexed health did not replicate: host=%s guest=%s" % [enemy.health, mirror.health])
	# Drop the first two changed poses before they reach ENet. The final
	# health must still arrive without forcing another district-wide refresh.
	for i in 2:
		enemy.health -= .5
		server_world._net._collect_fair_enemy_state(false)
	_check(await _wait_for_snapshot(func(): return mirror.health == enemy.health),
		"Final health was lost with the last unreliable movement update")
	_check(next.vanished, "Indexed update revived the adjacent retired enemy")
	var stale := PackedFloat32Array([index])
	stale.append_array(server_world.enemy_state(index, 1))
	var debris: int = client_world._debris.size()
	server_world.retire_tomatina_enemy(index)
	_check(await _until(func(): return mirror.vanished, 120)
		and client_world._debris.size() == debris, "Silent retirement was lost or triggered a burst")
	client_world.apply_enemy_state(stale, true, 0, true)
	_check(mirror.vanished and not mirror.is_alive(), "Delayed movement revived a retired enemy")


func _check_chili_sync() -> void:
	var host := server_world._texas_encounters as Encounters
	var peer := client_world._texas_encounters as Encounters
	host._clear_hazards()
	peer._clear_hazards()
	var index := -1
	for i in server_world._enemies.size():
		var enemy := server_world._enemies[i] as Encounters.Enemy
		if enemy and enemy.role == Encounters.R.CHILI and enemy.get_meta(&"fair_sector", -1) == 0:
			index = i
			break
	if index < 0 or index >= client_world._enemies.size():
		_check(false, "Missing entrance chili dog")
		return
	var dog := server_world._enemies[index] as Encounters.Enemy
	var remote := client_world._enemies[index] as Encounters.Enemy
	var ground := host._surface_at(dog.home + Vector3.BACK * 7.)
	dog.global_position = dog.home + Vector3.UP * dog.stand_height()
	dog.facing_yaw = PI
	dog._apply_pose()
	var victim: MayoPlayer = server_world._local.player
	var mirrored: MayoPlayer = client_world._shooters[victim.peer_id].player
	victim.global_position = ground + Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5)
	victim.damage_grace = 0.
	var previous := victim.health
	if not host.begin_chili(dog, ground):
		_check(false, "Entrance chili shot blocked")
		return
	var warned := await _until(func() -> bool: return remote._chili.current_animation == &"ChiliLob", 120)
	_check(warned, "Client missed chili windup")
	host._clock += Encounters.Enemy.CHILI_RELEASE + .01
	host._advance_hazards()
	var seen := await _until(func() -> bool: return not peer.chili_shots.is_empty(), 120)
	if not seen or host.chili_shots.size() != 1 or peer.chili_shots.size() != 1:
		_check(false, "Chili launch must deliver one live shot to both peers")
		return
	var shot := host.chili_shots[0]
	var copy := peer.chili_shots[0]
	shot.set_physics_process(false)
	copy.set_physics_process(false)
	_check(copy.landing.is_equal_approx(shot.landing) and copy.origin.is_equal_approx(shot.origin),
		"Chili trajectory differs on client")
	copy.advance(copy.flight + .01 - copy.age)
	_check(is_equal_approx(mirrored.health, previous), "Client applied damage before host")
	shot.advance(shot.flight + .01 - shot.age)
	_check(is_equal_approx(victim.health, previous - Encounters.Chili.DAMAGE), "Host missed chili hit")
	var received := await _wait_for_health(mirrored, victim.health)
	_check(received, "Client missed chili damage")
	# Recreate what a peer joining mid-refill receives, without another player.
	peer._clear_hazards()
	# Hold the sampled pose until the client receives it, even on a retry.
	dog._chili.speed_scale = 0.
	dog._chili.seek(4.55, true)
	var caught_up := await _wait_for_snapshot(func(): return remote._chili.current_animation == &"ChiliLob" \
		and absf(remote._chili.current_animation_position - 4.55) < .15)
	dog._chili.speed_scale = 1.
	_check(caught_up, "Lost chili refill progress: host=%s guest=%s" % [
		dog._chili.current_animation_position, remote._chili.current_animation_position])
	server_world._net._send_active_fair_hazards(client_world.multiplayer.get_unique_id())
	var replayed := await _until(func() -> bool: return not peer.chili_shots.is_empty(), 120)
	_check(replayed and peer.chili_shots[0].age >= shot.flight, "Joining peer replayed the full flight")
	host._clear_hazards()
	peer._clear_hazards()


func _check_popcorn_sync() -> void:
	var host := server_world._texas_encounters as Encounters
	var peer := client_world._texas_encounters as Encounters
	var id := -1
	for enemy in server_world._enemies:
		if enemy is Encounters.PopLote and enemy.get_meta(&"fair_sector", -1) == 0:
			id = enemy.roster_index
			break
	if id < 0:
		_check(false, "Missing entrance PopLote")
		return
	var corn := server_world._enemies[id] as Encounters.PopLote
	var remote := client_world._enemies[id] as Encounters.PopLote
	var player: MayoPlayer = server_world._local.player
	player.global_position = corn.global_position + Vector3.BACK * 2.9
	corn.advance(.01, [player])
	player.global_position += Vector3.BACK * 9.
	var seen := await _until(func() -> bool: return peer.popcorn.has(id), 120)
	if not seen or not host.popcorn.has(id):
		_check(false, "Missing replicated PopLote emergence")
		return
	var field := host.popcorn[id]
	var copy := peer.popcorn[id]
	field.set_physics_process(false)
	copy.set_physics_process(false)
	_check(field.landing(5).is_equal_approx(copy.landing(5)), "Popcorn landings differ between peers")
	corn.advance(1.98, [player])
	_check(await _wait_for_snapshot(func(): return remote._animator.current_animation == &"Waddle" and not remote._body.disabled),
		"Remote cob did not switch to its bare walk")
	field.advance(2.1 - field.age)
	copy.advance(2.1 - copy.age)
	_check(field.live(35) and copy.live(35), "Final kernel should have landed on both peers")
	for i in [0, 35]:
		host._emit(host.POP_BURST, field.landing(i), Vector3(id, i, 0), 0.)
	var triggered := await _until(func() -> bool: return copy.consumed == field.consumed, 120)
	_check(triggered, "Mine burst did not reach peer")
	peer.popcorn.erase(id)
	copy.queue_free()
	server_world._net._send_active_fair_hazards(client_world.multiplayer.get_unique_id())
	var restored := await _until(func() -> bool:
		return peer.popcorn.has(id) and peer.popcorn[id].consumed == field.consumed, 120)
	_check(restored and peer.popcorn[id].age >= field.age and peer.popcorn[id].live(2),
		"Replayed field lost its age or consumed mask")


func _wait_for_health(player: MayoPlayer, expected: float) -> bool:
	for frame in 120:
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if is_equal_approx(player.health, expected):
			return true
	return false
