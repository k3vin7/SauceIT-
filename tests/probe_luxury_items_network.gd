extends "res://tests/probe_network.gd"

## 명품의 협동(2026-12-06): 호스트가 정한 것이 손님 화면에서도 같다. 손님이 시체에서 찾은
## 명품은 손님의 칸에 들어가고 손님에게 알림이 가며, 손님이 내려놓은 물건과 다시 주운 물건,
## 쓰러지며 쏟은 물건이 두 화면에서 같은 자리에 있다.

const LUXURY_PORT := 24811


func _make_stage_world(view_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	set_multiplayer(SceneMultiplayer.new(), NodePath("/root/%s/World" % view_name))
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.name = "World"
	world.muted = true
	viewport.add_child(world)
	world.set_physics_process(false)
	world.set_process_unhandled_input(false)
	return world


## Runs the host's sends until `condition` holds on the guest.
func _synced(condition: Callable, frames := 360) -> bool:
	for _frame in frames:
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if condition.call():
			return true
	return false


func _run() -> void:
	server_world = _make_stage_world("ServerView")
	client_world = _make_stage_world("ClientView")
	await physics_frame
	_check(server_world._net.host(LUXURY_PORT, true), "luxury host could not open the port")
	_check(client_world._net.join("127.0.0.1", LUXURY_PORT), "luxury guest could not join")
	_check(await _until(func():
		return server_world.shooter_ids().size() == 2 and client_world.shooter_ids().size() == 2, 240),
		"the luxury guest did not get a player")
	_check(await _until(func(): return client_world._net._joined and client_world._net._world_ready(), 600),
		"the luxury guest never got into the stage")
	if not failures.is_empty():
		_finish()
		return
	var peer: int = client_world._local.peer_id
	var guest_on_host = server_world.shooter_for(peer)
	var host_floor: FloorItems = server_world._floor_items
	var guest_floor: FloorItems = client_world._floor_items
	server_world._stage_input_enabled = true
	client_world._stage_input_enabled = true
	var street := TomatinaMap.at_cell(Vector2(24.0, 190.5))
	var stand := _standing(street)
	guest_on_host.player.global_position = stand
	client_world._local.player.global_position = stand
	var body_at: Vector3 = server_world._victims.positions[0]

	# The first reliable inventory can queue behind the join's grid snapshot.
	# Establish the empty baseline before awarding the first item.
	server_world.set_muted(false)
	client_world.set_muted(false)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	server_world._net.end_of_frame(PackedInt32Array())
	_check(await _until(func(): return client_world._item_selected.has(peer), 1800),
		"the guest did not receive the initial inventory")
	_check(not client_world._item_pickup_audio.playing, "joining played pickup audio")

	# 손님이 찾은 명품: 호스트가 손님의 칸에 넣고, 손님 화면의 칸과 알림에 나온다.
	server_world.give_found_item(peer, LuxuryItems.Kind.EARRINGS, body_at)
	_check(server_world.item_slots(peer)[1] == LuxuryItems.Kind.EARRINGS
		and not server_world.item_slots(server_world._local.peer_id).has(LuxuryItems.Kind.EARRINGS),
		"the host put the guest's find in %s" % [server_world.item_slots(peer)])
	_check(await _synced(func(): return client_world.item_slots(peer)[1] == LuxuryItems.Kind.EARRINGS),
		"the guest's slots never showed the earrings: %s" % [client_world.item_slots(peer)])
	_check(client_world._item_pickup_audio.playing and not server_world._item_pickup_audio.playing,
		"only the searcher should hear the newly stowed item")
	client_world._item_pickup_audio.stop()
	_check(await _synced(func(): return _noticed(client_world, "귀걸이 발견!"), 120),
		"the guest was not told about the earrings: %s" % [client_world._health_hud.feedback_rows])
	_check(not _noticed(server_world, "귀걸이 발견!"), "the host was told about the guest's find")

	# 손님이 내려놓는다: 2번 칸을 고르고 좌클릭. 호스트에 놓이고 손님도 같은 자리에서 본다.
	client_world._request_tomato_action(11)
	client_world._request_tomato_action(client_world.PUT_DOWN_ITEM_ACTION)
	_check(await _until(func(): return host_floor.items.size() == 1, 240),
		"the guest's put-down did not reach the host (slots %s)" % [server_world.item_slots(peer)])
	var id: int = host_floor.items.keys()[0] if host_floor.items.size() == 1 else -1
	var put := host_floor.position_of(id)
	_check(await _synced(func():
		return guest_floor.kind_of(id) == LuxuryItems.Kind.EARRINGS and guest_floor.position_of(id).distance_to(put) < 0.01),
		"the guest sees %s, the host the earrings at %s" % [guest_floor.items.keys(), put])
	_check(await _synced(func(): return client_world.item_slots(peer)[1] == 0, 120),
		"the guest's slot still holds what was put down")

	# 손님이 다시 줍는다: 호스트가 손이 닿는지 보고 칸에 넣는다. 두 화면의 바닥에서 사라진다.
	var beside := put + Vector3(1.2, 0.0, 0.4)
	client_world._local.player.global_position = _standing(beside)
	client_world.debug_aim_at(put + Vector3.UP * 0.2)
	guest_on_host.player.global_position = client_world._local.player.global_position
	guest_on_host.aim_yaw = client_world._local.aim_yaw
	guest_on_host.aim_pitch = client_world._local.aim_pitch
	await _wait(2)
	_check(not client_world._item_pickup_audio.playing, "putting down the earrings played pickup audio")
	client_world._net.request_context_action("floor_item", id)
	_check(await _until(func(): return host_floor.items.is_empty(), 240), "the guest's pick-up did not reach the host")
	_check(server_world.item_slots(peer).has(LuxuryItems.Kind.EARRINGS), "the host did not put it back in the guest's slots")
	# Floor state is sent separately and can arrive after the short clip ends.
	_check(await _synced(func(): return client_world.item_slots(peer).has(LuxuryItems.Kind.EARRINGS)),
		"the guest did not get the earrings back")
	_check(client_world._item_pickup_audio.playing and not server_world._item_pickup_audio.playing,
		"only the guest who picked up the earrings should hear them")
	client_world._item_pickup_audio.stop()
	client_world.apply_inventory_state(server_world.inventory_state())
	_check(await _synced(func(): return guest_floor.items.is_empty()), "the guest still sees the earrings on the floor")
	_check(not client_world._item_pickup_audio.playing, "inventory refresh replayed pickup audio")
	server_world.set_muted(true)
	client_world.set_muted(true)

	# 손님이 쓰러진다: 호스트가 칸을 쏟고, 손님 화면에도 같은 바닥 물건이 생긴다.
	server_world._damage_player(guest_on_host.player, guest_on_host.player.max_health * 2.0)
	_check(host_floor.items.size() == 1 and server_world.item_slots(peer) == [2, 0, 0, 0, 0],
		"going down on the host left floor %d, slots %s" % [host_floor.items.size(), server_world.item_slots(peer)])
	_check(await _synced(func(): return guest_floor.items.size() == 1 and client_world.item_slots(peer) == [2, 0, 0, 0, 0]),
		"the guest does not see what it dropped going down")
	if failures.is_empty():
		print("LUXURY_ITEMS_NETWORK_OK")
	_finish()


func _noticed(world, text: String) -> bool:
	for row in world._health_hud.feedback_rows:
		if str(row.text).contains(text):
			return true
	return false


func _standing(at: Vector3) -> Vector3:
	return Vector3(at.x, TomatinaMap.ground_height(at) + 1.28, at.z)
