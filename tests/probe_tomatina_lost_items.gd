extends SceneTree

## 2구간 분실물(`TomatinaLostItems`): 2구간에 들어서면 무전, 세 물건을 주우면 팀 몫,
## 시장 피난처의 이네스에게 돌려주면 하나에 5원과 셋째에 보너스 10원.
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
	_check(survivors.people[lost.owner_index].room_index == 1, "Inés is not in the market refuge")
	var floor := TomatinaMap.floor_cells()
	for index in TomatinaLostItems.ITEMS.size():
		var cell := StreetMap.cell_at(lost.item_at(index))
		_check(int(floor.get(cell, -9)) == 1, "item %d is not on the second leg (%s)" % [index, cell])
		_check(world._nav.is_walkable(cell), "item %d lies on a cell nobody can walk" % index)
		_check(lost._views[index].visible, "item %d is not drawn" % index)

	# 2구간에 들어서면 무전.
	var player: MayoPlayer = world._local.player
	player.frozen = true
	world._stage_input_enabled = true
	_place(player, TomatinaMap.at_cell(Vector2(36.5, 192.5)))
	lost.advance(1.0 / 60.0)
	_check(not lost.state_asked, "the call came before anybody left the water yard")
	_place(player, TomatinaMap.at_cell(Vector2(24.0, 190.5)))
	lost.advance(1.0 / 60.0)
	_check(lost.state_asked, "stepping onto the second leg did not bring the call")
	_check(world._stage_objective.text.contains("이네스의 물건 0/3"), "mission card: %s" % world._stage_objective.text)

	# 하나만 주워서 돌려준다.
	var coins_before: int = world._local.coins
	_pick(world, lost, player, 0)
	_check(lost.picked == 1 and not lost._views[0].visible, "the wallet was not picked up")
	_check(world._stage_objective.text.contains("이네스의 물건 1/3"), "mission card after one: %s" % world._stage_objective.text)
	_check(lost.return_line().begins_with("지갑만요"), "one-item line: %s" % lost.return_line())
	_stand_by_owner(world, lost, player)
	var prompt := _survivor_prompt(world, lost)
	_check(prompt.contains("물건 돌려주기"), "Inés does not offer the hand-over: %s" % prompt)
	world.perform_context_action(player.peer_id, "lost_return", lost.owner_index)
	_check(lost.returned == 1 and world._local.coins == coins_before + 5,
		"one item paid %d, not 5" % (world._local.coins - coins_before))
	_check(not _survivor_prompt(world, lost).contains("물건 돌려주기"), "Inés still asks after the hand-over")
	world.perform_context_action(player.peer_id, "lost_return", lost.owner_index)
	_check(world._local.coins == coins_before + 5, "a second hand-over of nothing paid out")

	# 나머지 둘, 그리고 셋째 보너스.
	_pick(world, lost, player, 1)
	_pick(world, lost, player, 2)
	_check(lost.picked == TomatinaLostItems.ALL, "not all three picked up")
	_check(lost.return_line().begins_with("나머지도"), "the late line: %s" % lost.return_line())
	_stand_by_owner(world, lost, player)
	world.perform_context_action(player.peer_id, "lost_return", lost.owner_index)
	_check(world._local.coins == coins_before + 5 + 10 + 10,
		"all three paid %d, not 25" % (world._local.coins - coins_before))
	_check(lost.returned == TomatinaLostItems.ALL, "not all three handed over")
	_check(not world._stage_objective.text.contains("이네스"), "mission card still counts: %s" % world._stage_objective.text)

	# 멀리서는 줍지 못한다.
	world._reset_tomatina_finale()
	_check(lost.picked == 0 and lost._views[0].visible and not lost.state_asked, "reset did not put the items back")
	_place(player, lost.item_at(0) + Vector3(6.0, 0.0, 0.0))
	world.perform_context_action(player.peer_id, "lost_item", 0)
	_check(lost.picked == 0, "picked up from six metres")

	# 한 번에 셋: 첫 대사와 25원.
	coins_before = world._local.coins
	for index in 3:
		_pick(world, lost, player, index)
	_check(lost.return_line().begins_with("어머, 셋 다"), "the all-at-once line: %s" % lost.return_line())
	_stand_by_owner(world, lost, player)
	world.perform_context_action(player.peer_id, "lost_return", lost.owner_index)
	_check(world._local.coins == coins_before + 25, "all at once paid %d" % (world._local.coins - coins_before))

	# 상태 묶음.
	var status: PackedFloat64Array = world.tomatina_status()
	var found := -1
	for at in range(1, status.size() - 1, 2):
		if status[at] == world.LOST_ITEMS_TAG:
			found = int(status[at + 1])
	_check(found == lost.status_value() and found == 1 | (7 << 1) | (7 << 4), "status carries %d" % found)
	lost.reset()
	lost.restore(found)
	_check(lost.picked == 7 and lost.returned == 7 and not lost._views[2].visible, "restore lost the state")
	_finish(world)


func _place(player: MayoPlayer, at: Vector3) -> void:
	player.global_position = Vector3(at.x, TomatinaMap.ground_height(at) + 1.28, at.z)


func _pick(world, lost: TomatinaLostItems, player: MayoPlayer, index: int) -> void:
	var at := lost.item_at(index)
	_place(player, at + Vector3(1.2, 0.0, 0.4))
	var flat := Vector3(at.x - player.global_position.x, 0.0, at.z - player.global_position.z)
	world._local.aim_yaw = atan2(-flat.x, -flat.z)
	var offered := false
	for candidate in world.play_support.context_candidates(world._local):
		if candidate.kind == "lost_item" and int(candidate.id) == index:
			offered = true
	_check(offered, "no prompt beside item %d" % index)
	world.perform_context_action(player.peer_id, "lost_item", index)
	_check(lost.picked & (1 << index), "item %d was not picked up" % index)


func _stand_by_owner(world, lost: TomatinaLostItems, player: MayoPlayer) -> void:
	var owner = world._refuge_survivors.people[lost.owner_index]
	var room: Rect2i = TomatinaMap.safe_rooms()[1]
	var centre := TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5)
	var seat: Vector3 = owner.global_position
	var toward := Vector3(centre.x - seat.x, 0.0, centre.z - seat.z).normalized()
	_place(player, seat + toward * 1.7)


func _survivor_prompt(world, lost: TomatinaLostItems) -> String:
	return world._refuge_survivors.prompt(lost.owner_index)


func _finish(world) -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_LOST_ITEMS_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
