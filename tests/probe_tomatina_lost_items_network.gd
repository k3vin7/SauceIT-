extends "res://tests/probe_network.gd"

## 2구간 분실물(`TomatinaLostItems`)의 협동: 호스트가 정한 부탁, 지갑이 든 시체, 토마토가
## 떨어뜨린 자리가 손님 화면에서도 같고, 손님이 주운 것은 둘 다에서 주운 것이며 손님의
## 칸에 들어가고, 손님이 상태 묶음만 받아도 같은 것을 같은 자리에서 본다.

const LOST_PORT := 24799


func _make_lost_world(view_name: String):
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


func _run() -> void:
	server_world = _make_lost_world("ServerView")
	client_world = _make_lost_world("ClientView")
	await physics_frame
	_check(server_world._net.host(LOST_PORT, true), "lost items host could not open the port")
	_check(client_world._net.join("127.0.0.1", LOST_PORT), "lost items guest could not join")
	_check(await _until(func():
		return server_world.shooter_ids().size() == 2 and client_world.shooter_ids().size() == 2, 240),
		"the lost items guest did not get a player")
	# A guest throws cues away until it is in the stage (`_world_ready`), and
	# sends no requests before it has joined: what it missed comes in the status.
	_check(await _until(func(): return client_world._net._joined and client_world._net._world_ready(), 600),
		"the lost items guest never got into the stage")
	if not failures.is_empty():
		_finish()
		return
	var host_lost: TomatinaLostItems = server_world._lost_items
	var guest_lost: TomatinaLostItems = client_world._lost_items
	var peer: int = client_world._local.peer_id
	var guest_on_host = server_world.shooter_for(peer)
	server_world._stage_input_enabled = true
	var street := TomatinaMap.at_cell(Vector2(24.0, 190.5))
	var room: Rect2i = TomatinaMap.safe_rooms()[1]
	var refuge := TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5)

	# 손님이 시장 피난처에 들어선다: 호스트가 부탁을 정하고 손님에게도 같은 지갑 시체가 간다.
	# 호스트 자신은 출발점에 둔다. 토마토가 쓰러지는 자리에 서 있으면 떨어진 물건을 몸으로
	# 가려 손님의 줍기 안내가 빠진다.
	guest_on_host.player.global_position = _standing(refuge)
	host_lost.advance(1.0 / 60.0)
	_check(host_lost.state_asked and host_lost.wallet_body >= 0,
		"the guest walking into the market refuge did not bring the ask on the host")
	# The first cue queues behind the join's own snapshot (the floor, the bodies'
	# stains), about ten seconds of it on this machine: wait it out generously.
	_check(await _until(func(): return guest_lost.state_asked and guest_lost.wallet_body == host_lost.wallet_body, 1800),
		"the guest's ask has body %d, the host's %d" % [guest_lost.wallet_body, host_lost.wallet_body])
	_check(client_world._victims._held.has(host_lost.wallet_body), "the guest does not hold the wallet's body open")

	# 호스트에서 2구간 토마토가 쓰러져 하나를 떨어뜨린다: 손님에게도 같은 자리에.
	host_lost._dry_kills = TomatinaLostItems.DROP_PITY - 1
	host_lost.queue_kill(street)
	host_lost.advance(1.0 / 60.0)
	var item := 1 if host_lost.is_lying(1) else 2
	_check(host_lost.is_lying(item), "the pity count brought no drop on the host")
	var lying: Vector3 = host_lost.drop_at[item]
	_check(await _until(func():
		return guest_lost.is_lying(item) and guest_lost.drop_at[item].distance_to(lying) < 0.01, 240),
		"the guest sees item %d at %s, the host at %s" % [item, guest_lost.drop_at[item], lying])
	_check(guest_lost._views[item].visible, "the guest does not draw the dropped item")

	# 손님이 줍는다: 호스트가 확인하고 둘 다 주운 것으로 센다.
	var stand := lying + Vector3(1.2, 0.0, 0.4)
	client_world._local.player.global_position = _standing(stand)
	client_world.debug_aim_at(lying + Vector3.UP * 0.2)
	guest_on_host.player.global_position = client_world._local.player.global_position
	guest_on_host.aim_yaw = client_world._local.aim_yaw
	guest_on_host.aim_pitch = client_world._local.aim_pitch
	await _wait(2)
	_check(guest_lost.item_in_reach(client_world._local.player) == item, "the guest is not offered the item")
	client_world._net.request_context_action("lost_item", item)
	_check(await _until(func():
		return host_lost.picked & (1 << item) and guest_lost.picked & (1 << item), 240),
		"the guest's pick-up reached host %s, guest %s" % [host_lost.picked, guest_lost.picked])
	_check(not guest_lost._views[item].visible, "the guest still draws the item it picked up")
	var code := TomatinaLostItems.code_of(item)
	_check(server_world.item_slots(peer).has(code) and not server_world.item_slots(server_world._local.peer_id).has(code),
		"the host did not put item %d into the guest's slots: %s" % [item, server_world.item_slots(peer)])
	var synced := false
	for frame in 240:
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if client_world.item_slots(peer).has(code):
			synced = true
			break
	_check(synced, "the guest's own slots never showed item %d: %s" % [item, client_world.item_slots(peer)])
	_check(guest_lost.carried_by(peer) == 1 << item and host_lost.carried_by(server_world._local.peer_id) == 0,
		"who carries it: guest %d, host %d" % [guest_lost.carried_by(peer), host_lost.carried_by(server_world._local.peer_id)])

	# 손님이 땅에 내려놓으면 두 화면의 임무 카드에서 빠지고, 다시 주우면 둘 다 돌아온다.
	var guest_slot: int = server_world.item_slots(peer).find(code)
	server_world._item_selected[peer] = guest_slot
	server_world.tomato_action(peer, server_world.PUT_DOWN_ITEM_ACTION)
	_check(await _cards_say("0/3"), "put down, the cards say host '%s', guest '%s'"
		% [server_world._stage_objective.text, client_world._stage_objective.text])
	if not server_world._floor_items.items.is_empty():
		server_world._pick_floor_item(guest_on_host, server_world._floor_items.items.keys()[0])
	_check(await _cards_say("1/3"), "picked back up, the cards say host '%s', guest '%s'"
		% [server_world._stage_objective.text, client_world._stage_objective.text])

	# 상태 묶음만 받은 손님: 지운 뒤 호스트의 묶음으로 되살린다.
	host_lost._dry_kills = TomatinaLostItems.DROP_PITY - 1
	host_lost.queue_kill(street)
	host_lost.advance(1.0 / 60.0)
	var other := 3 - item
	_check(host_lost.is_lying(other), "the second drop did not land on the host")
	var other_at: Vector3 = host_lost.drop_at[other]
	_check(await _until(func(): return guest_lost.is_lying(other), 240), "the guest missed the second drop")
	guest_lost.reset()
	_check(not guest_lost.state_asked and not guest_lost.is_lying(other), "the guest's copy did not clear")
	var restored := false
	for frame in 240:
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if guest_lost.state_asked and guest_lost.is_lying(other) and guest_lost.picked == host_lost.picked:
			restored = true
			break
	_check(restored, "the status did not bring the guest back (asked %s, picked %d, lying %s)"
		% [guest_lost.state_asked, guest_lost.picked, guest_lost.is_lying(other)])
	_check(guest_lost.wallet_body == host_lost.wallet_body and client_world._victims._held.has(host_lost.wallet_body),
		"the status did not bring back the wallet's body (%d)" % guest_lost.wallet_body)
	_check(guest_lost.drop_at[other].distance_to(other_at) < 0.1 and guest_lost._views[other].visible,
		"the status put item %d at %s, not %s" % [other, guest_lost.drop_at[other], other_at])
	if failures.is_empty():
		print("TOMATINA_LOST_ITEMS_NETWORK_OK")
	_finish()


## Both mission cards come to count Inés's things as `count`. The host's card is
## refreshed by its physics step, which this probe holds still; the guest's is not touched.
func _cards_say(count: String) -> bool:
	for frame in 240:
		server_world._update_stage_objective()
		server_world._net.end_of_frame(PackedInt32Array())
		await physics_frame
		if [server_world, client_world].all(func(world):
				return world._stage_objective.text.contains("이네스의 물건 " + count)):
			return true
	return false


func _standing(at: Vector3) -> Vector3:
	return Vector3(at.x, TomatinaMap.ground_height(at) + 1.28, at.z)
