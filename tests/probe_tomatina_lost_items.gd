extends SceneTree

## 2구간 분실물(`TomatinaLostItems`): 시장 피난처에 들어서면 이네스가 부탁하고, 그 뒤로
## 2구간의 안 뒤진 시체 하나에서 지갑이, 2구간에서 쓰러진 토마토에게서 가방과 열쇠목걸이가
## 나온다. 이네스에게 돌려주면 하나에 $50과 셋째에 보너스 $100. 주운 것은 주운 사람의
## 2~5번 칸에 들어가고(칸이 꽉 차면 못 줍는다), 돌려주면 그 칸에서 빠진다(2026-12-06).
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	await physics_frame
	var lost: TomatinaLostItems = world._lost_items
	_check(is_instance_valid(lost) and lost.is_enabled(), "no lost items quest, or no Inés")
	if not is_instance_valid(lost) or not lost.is_enabled():
		_finish(world)
		return
	var survivors = world._refuge_survivors
	_check(survivors.people[lost.owner_index].person.name == "이네스", "the owner is not Inés")
	_check(lost.owner_room == 1, "Inés is not in the market refuge (%d)" % lost.owner_room)
	var victims: TomatinaVictims = world._victims
	# 명품은 `probe_luxury_items`가 본다. 여기서는 시체에서 명품이 나와 칸을 차지하지 않게 한다.
	victims.luxury_chance = 0.0
	victims.wake_chance = 0.0
	var leg_bodies: Array[int] = []
	for index in victims.positions.size():
		if TomatinaMap.encounter_at(StreetMap.cell_at(victims.positions[index])) == TomatinaLostItems.LEG:
			leg_bodies.push_back(index)
	_check(leg_bodies.size() >= 2, "the second leg has %d bodies" % leg_bodies.size())
	for view in lost._views:
		_check(not view.visible, "%s is drawn before anybody lost it" % view.name)
		_check(not view.has_node("Glint") and view.get_child(0).get_active_material(0).emission_enabled,
			"%s should highlight the mesh without a floating marker" % view.name)
	_check(TomatinaLostItems.with_and("지갑") == "지갑이랑" and TomatinaLostItems.with_and("열쇠목걸이") == "열쇠목걸이랑",
		"joining particle: %s, %s" % [TomatinaLostItems.with_and("지갑"), TomatinaLostItems.with_and("열쇠목걸이")])

	# 부탁 전: 2구간을 걸어도, 토마토가 쓰러져도 아무 일도 없다.
	var player: MayoPlayer = world._local.player
	player.frozen = true
	world._stage_input_enabled = true
	var street := TomatinaMap.at_cell(Vector2(24.0, 190.5))
	_check(TomatinaMap.encounter_at(StreetMap.cell_at(street)) == TomatinaLostItems.LEG, "the street point is not on the second leg")
	_place(player, street)
	lost.advance(1.0 / 60.0)
	_check(not lost.state_asked, "the ask came on the second leg, before the refuge")
	for kill in TomatinaLostItems.DROP_PITY * 2:
		lost.queue_kill(street)
		lost.advance(1.0 / 60.0)
	_check(lost.dropped == 0 and not lost.state_asked, "a tomato dropped something before the ask")
	_check(not world._stage_objective.text.contains("이네스"), "mission card before the ask: %s" % world._stage_objective.text)

	# 시장 피난처에 들어서면 이네스가 부탁한다. 피난처 어디에 있든 그 말은 떠 있다.
	var refuge := _refuge_centre()
	_place(player, refuge)
	lost.advance(1.0 / 60.0)
	_check(lost.state_asked, "coming into the market refuge did not bring Inés's ask")
	_check(leg_bodies.has(lost.wallet_body), "the wallet is on body %d, not one on the second leg" % lost.wallet_body)
	_check(not victims.is_looted(lost.wallet_body), "the wallet went on a body already searched")
	_check(world._stage_objective.text.contains("이네스의 물건 0/3"), "mission card: %s" % world._stage_objective.text)
	world._input_enabled = true
	await process_frame
	await process_frame
	_check(lost._heard_ask, "this screen did not hear Inés ask")
	_check(survivors._speaker.text == "이네스" and survivors._line.text == TomatinaLostItems.ASK_LINE,
		"Inés's ask was not shown: %s" % survivors._line.text)
	# `process_frame` resumes before that frame's `_process`: one more, so the
	# dialogue has looked at where the player is since it was shown.
	await process_frame
	var owner_gap: float = survivors.people[lost.owner_index].global_position.distance_to(player.global_position)
	_check(survivors._panel.visible and owner_gap > 4.5,
		"the ask did not stay up across the refuge (visible %s, %.1f m from her)" % [survivors._panel.visible, owner_gap])
	_place(player, street)
	await process_frame
	_check(not survivors._panel.visible, "the ask stayed up after leaving the refuge")
	world._input_enabled = false

	# 지갑: 다른 시체에는 없고, 그 시체를 뒤지면 나온다.
	var other := leg_bodies[0] if leg_bodies[0] != lost.wallet_body else leg_bodies[1]
	_check(_search(world, player, other), "could not search body %d" % other)
	_check(victims.is_looted(other) and lost.picked == 0, "the wallet came off body %d, not %d" % [other, lost.wallet_body])
	var coins_before: int = world._local.coins
	_check(_search(world, player, lost.wallet_body), "could not search the wallet's body %d" % lost.wallet_body)
	_check(lost.picked == 1, "the wallet did not come off its body")
	var slots: Array = world.item_slots(player.peer_id)
	_check(slots.has(LuxuryItems.Kind.INES_WALLET) and lost.carried_by(player.peer_id) == 1,
		"the wallet did not go into the finder's slots: %s" % [slots])
	_check(not victims._held.has(lost.wallet_body), "the wallet's body is still held once the wallet is off it")
	_check(world._stage_objective.text.contains("이네스의 물건 1/3"), "mission card after the wallet: %s" % world._stage_objective.text)
	_check(_line(lost, player).begins_with("지갑만요"), "one-item line: %s" % _line(lost, player))

	# 땅에 내려놓으면 임무 카드에서 빠지고, 다시 주우면 돌아온다. 쓰러져 쏟아도 같다.
	for spill in 2:
		if spill == 0:
			world._item_selected[player.peer_id] = slots.find(LuxuryItems.Kind.INES_WALLET)
			world.tomato_action(player.peer_id, world.PUT_DOWN_ITEM_ACTION)
		else:
			world._drop_carried_items(world._local)
		_check(world._floor_items.items.size() == 1 and lost.carried_by(player.peer_id) == 0, "the wallet was not put down")
		world._update_stage_objective()
		_check(world._stage_objective.text.contains("이네스의 물건 0/3"), "mission card with the wallet on the ground: %s" % world._stage_objective.text)
		world._pick_floor_item(world._local, world._floor_items.items.keys()[0])
		world._update_stage_objective()
		_check(world._stage_objective.text.contains("이네스의 물건 1/3"), "mission card after picking it back up: %s" % world._stage_objective.text)
	coins_before = world._local.coins

	# 하나만 돌려준다. 든 사람만 돌려줄 수 있다: 빈손인 다른 사람에게는 이네스가 묻지 않는다.
	_stand_by_owner(world, lost, player)
	_check(survivors.prompt(lost.owner_index, player.peer_id).contains("물건 돌려주기"), "Inés does not offer the hand-over")
	_check(not lost.wants_return(lost.owner_index, player.peer_id + 1000), "Inés asks somebody who carries nothing of hers")
	world.perform_context_action(player.peer_id, "lost_return", lost.owner_index)
	_check(lost.returned == 1 and world._local.coins == coins_before + 50,
		"one item paid %d, not $50" % (world._local.coins - coins_before))
	_check(not world.item_slots(player.peer_id).has(LuxuryItems.Kind.INES_WALLET), "the wallet stayed in the slot after the hand-over")

	# 가방과 열쇠목걸이: 2구간 밖에서 쓰러진 토마토는 떨어뜨리지 않는다.
	var third_leg := TomatinaMap.at_cell(Vector2(10.9, 102.6))
	_check(TomatinaMap.encounter_at(StreetMap.cell_at(third_leg)) == 2, "the third-leg point is not on the third leg")
	for kill in TomatinaLostItems.DROP_PITY * 2:
		lost.queue_kill(third_leg)
		lost.advance(1.0 / 60.0)
	_check(lost.dropped == 0, "a tomato off the second leg dropped something")
	# 2구간에서는 `DROP_PITY`마리 안에 하나씩.
	var kills := 0
	while not lost.carried().is_empty() and kills < TomatinaLostItems.DROP_PITY * 2:
		lost.queue_kill(street)
		lost.advance(1.0 / 60.0)
		kills += 1
	_check(lost.dropped == 6, "after %d kills on the second leg the drops are %d" % [kills, lost.dropped])
	for index in [1, 2]:
		var lying: Vector3 = lost.drop_at[index]
		_check(lost._views[index].visible, "item %d dropped but is not drawn" % index)
		_check(Vector2(lying.x - street.x, lying.z - street.z).length() < 0.5
			and absf(lying.y - TomatinaMap.ground_height(lying)) < 1.0,
			"item %d lies at %s, not on the ground where the tomato fell (%s)" % [index, lying, street])
	_check(lost._pops.has(1) and lost._pops.has(2), "the drops do not pop out of the tomatoes")
	lost._process(0.05)
	_check(lost._views[1].global_position.y > lost.drop_at[1].y + 0.05, "the drop did not start up in the tomato")
	lost._process(TomatinaLostItems.DROP_POP_SECONDS)
	_check(lost._pops.is_empty() and lost._views[1].global_position.distance_to(lost.drop_at[1]) < 0.01,
		"the drop did not come to rest where it lies")

	# 상태 묶음: 늦게 들어온 피어도 같은 것을 같은 자리에서 본다.
	var status: PackedFloat64Array = world.tomatina_status()
	var packed := -1
	var lying_pairs: Array[float] = []
	for at in range(1, status.size() - 1, 2):
		if status[at] == world.LOST_ITEMS_TAG:
			packed = int(status[at + 1])
		elif status[at] == world.LOST_DROP_TAG:
			lying_pairs.push_back(status[at + 1])
	_check(packed == lost.status_value() and lying_pairs.size() == 2, "status carries %d and %d drops" % [packed, lying_pairs.size()])
	var saw := {"wallet": lost.wallet_body, "at": lost.drop_at.duplicate()}
	lost.reset()
	lost.restore(packed)
	for pair in lying_pairs:
		lost.restore_drop(pair)
	_check(lost.state_asked and lost.picked == 1 and lost.returned == 1 and lost.wallet_body == saw.wallet,
		"restore lost the state (%d)" % lost.status_value())
	for index in [1, 2]:
		var was: Vector3 = saw.at[index]
		_check(lost.is_lying(index) and lost._views[index].visible, "restore lost item %d" % index)
		_check(lost.drop_at[index].distance_to(was) < 0.2, "item %d came back at %s, not %s" % [index, lost.drop_at[index], was])

	# 칸이 꽉 차 있으면 줍지 못하고, 안내가 그렇게 말한다.
	world.item_slots(player.peer_id).assign([2, 1, 1, 1, 1])
	var full_at := lost.item_at(1)
	_place(player, full_at + Vector3(1.2, 0.0, 0.4))
	_aim_at(world, player, full_at)
	var full_prompt := ""
	for candidate in world.play_support.context_candidates(world._local):
		if candidate.kind == "lost_item" and int(candidate.id) == 1:
			full_prompt = candidate.text
	_check(full_prompt.contains("칸이 꽉 찼어요"), "with every slot full the prompt says: %s" % full_prompt)
	world.perform_context_action(player.peer_id, "lost_item", 1)
	_check(not (lost.picked & 2) and lost.is_lying(1), "picked up into a full set of slots")
	world.item_slots(player.peer_id).assign([2, 0, 0, 0, 0])

	# 주워서 나머지 둘과 보너스.
	_pick(world, lost, player, 1)
	_pick(world, lost, player, 2)
	_check(lost.picked == TomatinaLostItems.ALL and not lost._views[1].visible, "not all three picked up")
	_check(world.item_slots(player.peer_id).has(LuxuryItems.Kind.INES_BAG)
		and world.item_slots(player.peer_id).has(LuxuryItems.Kind.INES_KEYS), "the bag and the keys are not in the slots")
	_check(_line(lost, player).begins_with("나머지도"), "the late line: %s" % _line(lost, player))
	_stand_by_owner(world, lost, player)
	world.perform_context_action(player.peer_id, "lost_return", lost.owner_index)
	_check(world._local.coins == coins_before + 50 + 100 + 100,
		"all three paid %d, not $250" % (world._local.coins - coins_before))
	_check(lost.returned == TomatinaLostItems.ALL, "not all three handed over")
	_check(world.ines_all_returned(), "the honest courier's flag is not up after all three")
	_check(world.carried_item_codes().is_empty(), "something of hers stayed in the slots: %s" % [world.carried_item_codes()])
	_check(not world._stage_objective.text.contains("이네스"), "mission card still counts: %s" % world._stage_objective.text)

	# 다시: 멀리서는 줍지 못하고, 둘을 함께 돌려주면 그 대사.
	world._reset_tomatina_finale()
	_check(lost.picked == 0 and lost.dropped == 0 and not lost.state_asked and lost.wallet_body == -1,
		"reset did not put things back")
	for view in lost._views:
		_check(not view.visible, "%s is still drawn after the reset" % view.name)
	_place(player, refuge)
	lost.advance(1.0 / 60.0)
	lost._dry_kills = TomatinaLostItems.DROP_PITY - 1
	lost.queue_kill(street)
	lost.advance(1.0 / 60.0)
	var first := 1 if lost.is_lying(1) else 2
	_check(lost.is_lying(first), "the pity count did not bring a drop")
	_place(player, lost.drop_at[first] + Vector3(6.0, 0.0, 0.0))
	world.perform_context_action(player.peer_id, "lost_item", first)
	_check(not (lost.picked & (1 << first)), "picked up from six metres")
	_pick(world, lost, player, first)
	_check(_search(world, player, lost.wallet_body), "could not search the wallet's body again")
	_check(_line(lost, player).begins_with("지갑이랑 %s!" % TomatinaLostItems.ITEMS[first]), "two-item line: %s" % _line(lost, player))
	# 돌려주지 않고 가져가면 진열장으로 간다: 축제를 마칠 때 팀이 든 물건으로 센다.
	var kept: Array = world.carried_item_codes()
	_check(kept.size() == 2 and kept.has(LuxuryItems.Kind.INES_WALLET) and not world.ines_all_returned(),
		"kept, her things are not counted as carried out: %s" % [kept])

	# 2구간 시체를 이미 다 뒤졌다면: 뒤진 시체 하나에 지갑이 있고, 그 시체만 다시 뒤질 수 있다.
	world._reset_tomatina_finale()
	world.item_slots(player.peer_id).assign([2, 0, 0, 0, 0])
	for index in leg_bodies:
		victims.loot(index)
	_place(player, refuge)
	lost.advance(1.0 / 60.0)
	_check(leg_bodies.has(lost.wallet_body) and victims._held.has(lost.wallet_body),
		"with every body searched, the wallet is on %d" % lost.wallet_body)
	var searched_other := leg_bodies[0] if leg_bodies[0] != lost.wallet_body else leg_bodies[1]
	_check(not victims.can_loot(searched_other, victims.positions[searched_other]), "a searched body opened up again")
	coins_before = world._local.coins
	_check(_search(world, player, lost.wallet_body), "the searched body with the wallet cannot be searched")
	_check(lost.picked == 1 and world._local.coins == coins_before,
		"the second search found the wallet %s and paid %d" % [lost.picked == 1, world._local.coins - coins_before])
	_check(not victims.can_loot(lost.wallet_body, victims.positions[lost.wallet_body]), "the body stays open after the wallet")

	# 진짜 토마토: 2구간에서 쓰러지면 들고 있던 것을 떨어뜨린다.
	world._reset_tomatina_finale()
	_place(player, refuge)
	lost.advance(1.0 / 60.0)
	lost._dry_kills = TomatinaLostItems.DROP_PITY - 1
	var grunt_index: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, street)
	_check(grunt_index >= 0, "no grunt to put down")
	if grunt_index >= 0:
		var grunt: MayoEnemy = world._enemies[grunt_index]
		grunt.health = 0.0
		lost.advance(1.0 / 60.0)
		_check(lost.dropped != 0, "a grunt put down on the second leg dropped nothing at the pity count")
	_finish(world)


## What Inés says as this player hands over what they carry.
func _line(lost: TomatinaLostItems, player: MayoPlayer) -> String:
	return lost.return_line(lost.carried_by(player.peer_id))


func _place(player: MayoPlayer, at: Vector3) -> void:
	player.global_position = Vector3(at.x, TomatinaMap.ground_height(at) + 1.28, at.z)


func _refuge_centre() -> Vector3:
	var room: Rect2i = TomatinaMap.safe_rooms()[1]
	return TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5)


func _aim_at(world, player: MayoPlayer, at: Vector3) -> void:
	var flat := Vector3(at.x - player.global_position.x, 0.0, at.z - player.global_position.z)
	world._local.aim_yaw = atan2(-flat.x, -flat.z)


func _pick(world, lost: TomatinaLostItems, player: MayoPlayer, index: int) -> void:
	var at := lost.item_at(index)
	_place(player, at + Vector3(1.2, 0.0, 0.4))
	_aim_at(world, player, at)
	var offered := false
	for candidate in world.play_support.context_candidates(world._local):
		if candidate.kind == "lost_item" and int(candidate.id) == index:
			offered = true
	_check(offered, "no prompt beside item %d" % index)
	world.perform_context_action(player.peer_id, "lost_item", index)
	_check(lost.picked & (1 << index), "item %d was not picked up" % index)


## Stands beside the body, holds interact through a whole search, as the
## authority sees it. False where there is nowhere beside it to search from.
func _search(world, player: MayoPlayer, body: int) -> bool:
	var lying: Vector3 = world._victims.positions[body]
	for step in 12:
		var angle := TAU * float(step) / 12.0
		var spot := lying + Vector3(cos(angle), 0.0, sin(angle)) * 1.3
		if not world._nav.is_walkable(StreetMap.cell_at(spot)):
			continue
		_place(player, spot)
		_aim_at(world, player, lying)
		if not world.play_support.can_search_body(world._local, body):
			continue
		world.perform_context_action(player.peer_id, "loot", body)
		world.perform_context_action(player.peer_id, "loot_finish", body)
		world._advance_body_loot(TomatinaVictims.LOOT_TIME + 0.1)
		return true
	return false


func _stand_by_owner(world, lost: TomatinaLostItems, player: MayoPlayer) -> void:
	var owner = world._refuge_survivors.people[lost.owner_index]
	var centre := _refuge_centre()
	var seat: Vector3 = owner.global_position
	var toward := Vector3(centre.x - seat.x, 0.0, centre.z - seat.z).normalized()
	_place(player, seat + toward * 1.7)


func _finish(world) -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_LOST_ITEMS_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
