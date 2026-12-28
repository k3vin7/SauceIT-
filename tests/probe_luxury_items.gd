extends SceneTree

## 명품(`LuxuryItems`, `FloorItems`, 2026-12-06): 시체에서 나온 명품은 찾은 사람의 2~5번 칸에
## 들어가고 손에 쥐여 주지는 않는다. 칸이 꽉 찼으면 시체 옆 바닥에 놓인다. 바닥의 물건은 E로
## 줍고(칸이 꽉 차면 못 줍는다), 물건 칸을 고르고 좌클릭하면 발밑에 내려놓는다. 쓰러지면
## 2~5번 칸을 그 자리에 쏟는다. 축제를 마칠 때 칸에 든 물건이 진열장 기록이 된다.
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
	var floor_items: FloorItems = world._floor_items
	var victims: TomatinaVictims = world._victims
	_check(is_instance_valid(floor_items), "Tomatina has no floor items")
	_check(not world.is_cinematic_active(), "a cinematic is running in the probe")
	if not is_instance_valid(floor_items) or not is_instance_valid(victims) or victims.positions.is_empty():
		_finish(world)
		return
	var player: MayoPlayer = world._local.player
	var peer: int = player.peer_id
	player.frozen = true
	world._stage_input_enabled = true
	var slots: Array = world.item_slots(peer)
	var street := TomatinaMap.at_cell(Vector2(24.0, 190.5))
	var parts = world._sauce_parts
	var street_floor := floor_items.ground_under(street)
	parts._place_coin(123, street_floor + Vector3.UP * parts._coin_mesh.height * 0.5)
	var coin: MeshInstance3D = parts._coins[123]
	var placement := coin.global_transform
	parts.advance_coins(0.25, false)
	_check(coin.global_basis.y.y > 0.9 and coin.global_transform.is_equal_approx(placement),
		"Tomatina coin did not stay flat on the street")
	parts._remove_coin(123)

	# 시체에서 명품백: 첫 빈칸(2번 칸)에 들어가고, 손은 소스통을 그대로 쥔다.
	var body_at: Vector3 = victims.positions[0]
	_place(player, body_at + Vector3(1.4, 0.0, 0.0))
	world.give_found_item(peer, LuxuryItems.Kind.BAG, body_at)
	var pickup: AudioStreamPlayer = world._item_pickup_audio
	_check(pickup.playing, "an item stowed after searching was silent")
	pickup.stop()
	_check(slots[1] == LuxuryItems.Kind.BAG and world.selected_item_slot(peer) == 0,
		"the bag went to %s, selected %d" % [slots, world.selected_item_slot(peer)])
	_check(world.carried_item_codes() == [LuxuryItems.Kind.BAG], "carried: %s" % [world.carried_item_codes()])
	_check(_noticed(world, "명품백 발견!"), "no notice for the bag: %s" % [world._health_hud.feedback_rows])
	_check(not world.local_holds_item() and not world.local_holds_tomato(), "the find was put in the hand")

	# 칸이 꽉 찼다: 시체 옆 바닥, 찾은 사람 쪽에 놓인다.
	slots.assign([2, LuxuryItems.Kind.BAG, 1, 1, 1])
	world.give_found_item(peer, LuxuryItems.Kind.NECKLACE, body_at)
	_check(floor_items.items.size() == 1, "a full set of slots left %d things on the floor" % floor_items.items.size())
	var necklace: int = floor_items.items.keys()[0] if not floor_items.items.is_empty() else -1
	var lying := floor_items.position_of(necklace)
	var beside := Vector2(lying.x - body_at.x, lying.z - body_at.z)
	_check(floor_items.kind_of(necklace) == LuxuryItems.Kind.NECKLACE and beside.length() > 0.5 and beside.length() < 1.6
		and beside.x > 0.0, "the necklace lies %s from the body, not beside it toward the finder" % [beside])
	_check(absf(lying.y - TomatinaMap.ground_height(lying)) < 0.6, "the necklace is not on the ground: %s" % [lying])
	if floor_items.items.has(necklace):
		var view: Node3D = floor_items.items[necklace].view
		var chain := view.get_child(0).get_active_material(0) as ShaderMaterial
		var gem := view.get_child(2).get_active_material(0) as StandardMaterial3D
		_check(not view.has_node("Glint") and chain != null
			and chain.shader == preload("res://scripts/prop_metal.gd").SHADER
			and chain.get_shader_parameter("pickup") and gem != null and gem.emission_enabled,
			"floor loot should highlight both chain and gem without a floating marker")
	_check(_noticed(world, "칸이 꽉 차 옆에 두었어요"), "no full-slots notice: %s" % [world._health_hud.feedback_rows])
	_check(world.floor_item_state().size() == 5, "the floor state is %d numbers" % world.floor_item_state().size())

	# 꽉 찬 칸으로는 못 줍는다. 안내가 그렇게 말한다.
	_place(player, lying + Vector3(1.3, 0.0, 0.3))
	world.debug_aim_at(lying + Vector3.UP * 0.2)
	var offer := _offer(world, necklace)
	_check(offer.contains("칸이 꽉 찼어요"), "full slots offer: %s" % offer)
	world.perform_context_action(peer, "floor_item", necklace)
	_check(floor_items.items.has(necklace), "picked up into a full set of slots")
	_check(not pickup.playing, "full slots played the pickup sound")
	# 하나를 비우면 줍는다. 빈칸으로 가고, 바닥에서 사라진다.
	slots[2] = 0
	offer = _offer(world, necklace)
	_check(offer == "목걸이 줍기", "the floor offer: %s" % offer)
	world.perform_context_action(peer, "floor_item", necklace)
	_check(not floor_items.items.has(necklace) and slots[2] == LuxuryItems.Kind.NECKLACE,
		"the necklace was not picked up: floor %s, slots %s" % [floor_items.items.keys(), slots])
	_check(pickup.playing, "floor item pickup was silent")
	pickup.stop()
	_place(player, lying + Vector3(7.0, 0.0, 0.0))
	world.perform_context_action(peer, "floor_item", necklace)
	_check(slots[2] == LuxuryItems.Kind.NECKLACE, "a gone floor item was picked up twice")

	# 내려놓기: 물건 칸을 고르고 좌클릭(행동 9). 소스통 칸과 토마토 칸에서는 아무 일도 없다.
	_place(player, street)
	world.tomato_action(peer, world.PUT_DOWN_ITEM_ACTION)
	_check(floor_items.items.is_empty() and slots[1] == LuxuryItems.Kind.BAG, "the bottle slot put something down")
	world.tomato_action(peer, 13)
	world.tomato_action(peer, world.PUT_DOWN_ITEM_ACTION)
	_check(floor_items.items.is_empty() and slots[3] == 1, "the tomato slot put the tomato down")
	world.tomato_action(peer, 11)
	_check(world.local_holds_item() and not world.local_holds_tomato(), "the bag's slot does not hold an item")
	world._update_item_views()
	var held: Node3D = world.held_object(peer)
	_check(is_instance_valid(held) and held.visible and int(held.get_meta("kind", 0)) == LuxuryItems.Kind.BAG,
		"the hand does not show the bag")
	world.tomato_action(peer, world.PUT_DOWN_ITEM_ACTION)
	_check(slots[1] == 0 and floor_items.items.size() == 1, "the bag was not put down: %s" % [slots])
	_check(not pickup.playing, "a missing item or putting the bag down replayed pickup audio")
	if floor_items.items.size() == 1:
		var put: Vector3 = floor_items.position_of(floor_items.items.keys()[0])
		var gap := Vector2(put.x - player.global_position.x, put.z - player.global_position.z).length()
		_check(gap > 0.3 and gap < 1.3 and absf(put.y - TomatinaMap.ground_height(put)) < 0.6,
			"the bag lies %.2f m away at %s, not at the feet" % [gap, put])
	world._update_item_views()
	_check(not world.local_holds_item() and not (is_instance_valid(held) and held.visible),
		"the hand still shows the bag after putting it down")
	floor_items.clear()

	# 쓰러지면 2~5번 칸을 쏟는다: 토마토는 주울 토마토로, 물건은 바닥 물건으로.
	slots.assign([2, 1, LuxuryItems.Kind.SHOES, LuxuryItems.Kind.INES_KEYS, 0])
	world._item_selected[peer] = 2
	var tomatoes_before: int = world._healing_tomatoes.size()
	var fell := player.global_position
	world._damage_player(player, player.max_health * 2.0)
	_check(player.state == MayoPlayer.State.DEAD, "the lethal hit did not put the player down")
	_check(slots == [2, 0, 0, 0, 0], "going down kept %s" % [slots])
	var dropped_tomatoes := 0
	for id in world._healing_tomatoes:
		if int(id) >= world.DROPPED_TOMATO_ID_START and int(id) < world.TOMATO_PROJECTILE_ID_START:
			dropped_tomatoes += 1
			var tomato: MeshInstance3D = world._healing_tomatoes[id].node
			var floor_at := floor_items.ground_under(tomato.global_position)
			_check(absf(tomato.global_position.y - tomato.mesh.height * 0.5 - floor_at.y) < 0.003
				and tomato.material_override.get_shader_parameter("range_hover") == false,
				"Tomatina dropped tomato did not rest on the floor")
	_check(world._healing_tomatoes.size() == tomatoes_before + 1 and dropped_tomatoes == 1,
		"going down dropped %d tomatoes" % dropped_tomatoes)
	var kinds: Array = []
	for id in floor_items.items:
		kinds.push_back(floor_items.kind_of(id))
		var at := floor_items.position_of(id)
		_check(Vector2(at.x - fell.x, at.z - fell.z).length() < 1.4, "a dropped thing landed %s from the fall" % [at - fell])
	kinds.sort()
	_check(kinds == [LuxuryItems.Kind.SHOES, LuxuryItems.Kind.INES_KEYS], "going down dropped %s" % [kinds])
	_check(world.carried_item_codes().is_empty(), "the downed player still carries %s" % [world.carried_item_codes()])
	player.finish_respawn(street + Vector3.UP * 0.1)
	floor_items.clear()

	# 수색으로 나온다: 명품이 나올 차례면 돈 대신 빈칸에 들어간다.
	victims.luxury_chance = 1.0
	var coins_before: int = world._local.coins
	var found: int = victims.loot(1, peer)
	_check(found == TomatinaVictims.ITEM_FOUND and LuxuryItems.LUXURY.has(int(slots[1]))
		and world._local.coins == coins_before, "a luxury search gave %d, slots %s" % [found, slots])
	victims.luxury_chance = 0.0
	victims.wake_chance = 0.0
	found = victims.loot(2, peer)
	_check(found > 0 and world._local.coins == coins_before + found and slots[2] == 0,
		"a cash search gave %d and slots %s" % [found, slots])

	# 정산: 칸에 든 물건이 진열장 기록이 된다(값과 진품은 이때 굴린다).
	slots.assign([2, LuxuryItems.Kind.WALLET, LuxuryItems.Kind.INES_WALLET, 1, 0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var reward := FestivalRewards.settle("stage_2", world.carried_tomato_count(), 0, world.carried_item_codes(), rng)
	var records: Array = reward.records
	_check(records.size() == 2 and int(records[0].kind) == LuxuryItems.Kind.WALLET
		and int(records[1].kind) == LuxuryItems.Kind.INES_WALLET and bool(records[1].genuine)
		and int(records[1].value) == 150, "settled records: %s" % [records])
	_check(reward.tomatoes == 1, "settled %d tomatoes" % reward.tomatoes)

	# 텍사스도 같은 바닥을 쓴다(스테이지 3은 따로 불러 보지 않는다: 여기서는 상수만).
	_check(LuxuryItems.CHANCE_TEXAS_FAIR < LuxuryItems.CHANCE_TOMATINA, "Texas's chance is not the lower one")
	_finish(world)


func _offer(world, id: int) -> String:
	for candidate in world.play_support.context_candidates(world._local):
		if candidate.kind == "floor_item" and int(candidate.id) == id:
			return candidate.text
	return ""


func _noticed(world, text: String) -> bool:
	for row in world._health_hud.feedback_rows:
		if str(row.text).contains(text):
			return true
	return false


func _place(player: MayoPlayer, at: Vector3) -> void:
	player.global_position = Vector3(at.x, TomatinaMap.ground_height(at) + 1.28, at.z)


func _finish(world) -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("LUXURY_ITEMS_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
