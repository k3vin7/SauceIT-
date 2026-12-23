extends SceneTree

## 텍사스 축제의 바닥 물건(`FloorItems`, 2026-12-07). 텍사스에는 `TomatinaPlaySupport`가 없어서
## 월드가 직접 E 대상을 고른다(`_fair_floor_item_target`). 확인하는 것:
## - 2~5번 칸에 빈칸이 있으면 구역 문 바로 옆에 떨어진 물건도 문보다 먼저 줍는다. 문 안내는 감춘다.
## - 물건이 없으면 E는 다시 구역 문으로 간다.
## - 칸이 꽉 찼으면 E는 문으로 가고, 물건은 바닥에 남는다.
## - 방장은 손이 닿지 않는 줍기 요청을 거절한다.
## 실제 게임과 같이 구역을 나눠 불러오는 텍사스 씬(`stage_3_texas_fair.tscn`)으로 본다.
## 문 자리에는 바리케이드가 서 있다(2026-12-07 병합): 물건은 그 앞, 사람이 설 수 있는 쪽에 놓는다.
const Sectors := preload("res://scripts/texas_fair_sectors.gd")
## 문에서 안쪽으로 이만큼 떨어진 바닥에 물건을 놓는다.
const BESIDE_DOOR := 1.0

var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func _until(condition: Callable, frames := 600) -> bool:
	for _frame in frames:
		if condition.call():
			return true
		await physics_frame
	return false


func _make_world():
	var viewport := SubViewport.new()
	viewport.name = "FairView"
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	var world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.name = "World"
	world.muted = true
	viewport.add_child(world)
	return world


func _press_interact(world) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	world._unhandled_input(event)
	await physics_frame


## 문 안쪽 `inside` 방향으로 `back`만큼 물러선 자리에 서서 `at`을 내려다본다.
func _stand_facing(world, at: Vector3, inside: Vector3, back: float) -> void:
	var player: MayoPlayer = world._local.player
	var flat := Vector3(inside.x, 0.0, inside.z).normalized()
	var spot := at + flat * back
	player.global_position = Vector3(spot.x, at.y + MayoPlayer.CAPSULE_HEIGHT * 0.5, spot.z)
	player.velocity = Vector3.ZERO
	var to := at - spot
	world._local.aim_yaw = atan2(-to.x, -to.z)
	world._local.aim_pitch = -0.6
	await physics_frame
	await physics_frame


func _run() -> void:
	var world = _make_world()
	await physics_frame
	await physics_frame
	var fair = world._texas_fair
	var floor_items: FloorItems = world._floor_items
	_check(fair != null and fair.stream_sectors and fair.active_sector == 0, "The fair did not start in the shelter in sector mode")
	_check(is_instance_valid(floor_items), "The Texas fair has no floor items")
	_check(not is_instance_valid(world.play_support), "The Texas fair now has TomatinaPlaySupport: this probe no longer tests its own path")
	_check(await _until(func(): return world._input_enabled and world._stage_input_enabled), "Input never opened")
	if fair == null or not is_instance_valid(floor_items):
		_finish(world)
		return
	var peer: int = world._local.peer_id
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	var slots: Array = world.item_slots(peer)

	# One thin obstacle is enough to disallow the prompt and the pickup,
	# even if the dropped object is resting very close to the other side.
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2., 3., .08)
	shape.shape = box
	blocker.add_child(shape)
	world.add_child(blocker)
	blocker.position = Vector3(0, 1.5, 120.32)
	var wallet := floor_items.drop(LuxuryItems.Kind.WALLET, Vector3(0, .5, 120), [player.get_rid()])
	var position := floor_items.position_of(wallet)
	await _stand_facing(world, position, Vector3.BACK, 1.15)
	_check(world.texas_fair_context().is_empty(), "A wall did not hide the pickup")
	world.perform_context_action(peer, "floor_item", wallet)
	_check(floor_items.items.has(wallet), "Host allowed a pickup through a wall")
	blocker.free()
	floor_items.take(wallet)

	# 1. 빈칸이 있으면 문 바로 옆(1구역 문)에 떨어진 물건을 문보다 먼저 줍는다.
	var door: Vector3 = Sectors.door(0, 1)
	var inside: Vector3 = Sectors.inside(0, 1)
	var necklace := floor_items.drop(LuxuryItems.Kind.NECKLACE, door + inside * BESIDE_DOOR + Vector3.UP * 0.5, [player.get_rid()])
	var lying := floor_items.position_of(necklace)
	await _stand_facing(world, lying, inside, 1.2)
	_check(fair.sector_door_near(player.global_position) == 1, "The probe is not standing at the sector 1 door")
	_check(world._fair_floor_item_target(true) == necklace, "The necklace beside the door is not the E target")
	var target: Dictionary = world.texas_fair_context()
	var hint: String = world.texas_fair_hint(target)
	_check(hint.contains("줍기"), "No pickup hint: '%s'" % hint)
	_check(target.get("kind") == "floor_item", "The door prompt shows while E would pick up the necklace")
	await _press_interact(world)
	_check(not floor_items.items.has(necklace) and slots[1] == LuxuryItems.Kind.NECKLACE,
		"E at the door did not pick up the necklace: floor %s, slots %s" % [floor_items.items.keys(), slots])
	_check(world._fair_pending_sector < 0 and fair.active_sector == 0, "E at the door left for sector 1 instead of picking up")
	await physics_frame
	target = world.texas_fair_context()
	hint = world.texas_fair_hint(target)
	_check(target.get("kind") == "fair_sector" and hint.contains(Sectors.NAMES[1]),
		"The door prompt did not come back after the pickup: '%s'" % hint)

	# 2. 물건이 없으면 E는 다시 구역 문으로 간다.
	await _press_interact(world)
	_check(await _until(func(): return fair.active_sector == 1 and world._fair_pending_sector < 0, 600),
		"E at the door with nothing on the floor did not go to sector 1")

	# 3. 칸이 꽉 찼으면 E는 문으로 가고, 물건은 바닥에 남는다.
	for kind in [LuxuryItems.Kind.BAG, LuxuryItems.Kind.SHOES, LuxuryItems.Kind.WALLET]:
		world.put_in_free_slot(peer, kind)
	_check(slots.find(0, 1) < 0, "The slots are not full: %s" % [slots])
	var back_door: Vector3 = Sectors.door(1, 0)
	var earrings := floor_items.drop(LuxuryItems.Kind.EARRINGS,
		back_door + Sectors.inside(1, 0) * BESIDE_DOOR + Vector3.UP * 0.5, [player.get_rid()])
	await _stand_facing(world, floor_items.position_of(earrings), Sectors.inside(1, 0), 1.2)
	_check(fair.sector_door_near(player.global_position) == 0, "The probe is not standing at the sector 1 exit")
	_check(world._fair_floor_item_target(true) < 0 and world._fair_floor_item_target(false) == earrings,
		"Full slots still target the earrings for pickup")
	target = world.texas_fair_context()
	_check(target.get("kind") == "fair_sector" and target.get("id") == 0,
		"The exit prompt is hidden although the earrings cannot be picked up")
	await _press_interact(world)
	_check(floor_items.items.has(earrings), "The earrings left the floor with full slots")
	_check(await _until(func(): return fair.active_sector == 0 and world._fair_pending_sector < 0, 600),
		"E at the exit with full slots did not go back to the shelter")

	# 4. 방장은 손이 닿지 않는 요청을 거절하고, 닿으면 받아 준다(팀원 요청이 지나는 길).
	slots[4] = 0
	var clothes := floor_items.drop(LuxuryItems.Kind.CLOTHES,
		Sectors.door(0, 2) + Sectors.inside(0, 2) * BESIDE_DOOR + Vector3.UP * 0.5, [player.get_rid()])
	var clothes_at := floor_items.position_of(clothes)
	player.global_position = clothes_at + Vector3(0, MayoPlayer.CAPSULE_HEIGHT * 0.5, 0) \
		+ Sectors.inside(0, 2) * (FloorItems.REACH + 1.5)
	await physics_frame
	world.perform_context_action(peer, "floor_item", clothes)
	_check(floor_items.items.has(clothes) and slots[4] == 0, "The host gave out clothes that were out of reach")
	await _stand_facing(world, clothes_at, Sectors.inside(0, 2), 1.0)
	world.perform_context_action(peer, "floor_item", clothes)
	_check(not floor_items.items.has(clothes) and slots[4] == LuxuryItems.Kind.CLOTHES,
		"The host refused clothes in reach: floor %s, slots %s" % [floor_items.items.keys(), slots])
	# 쓰러진 플레이어가 떨어뜨린 토마토도 다른 물건과 같은 거리에서만 줍는다.
	slots[4] = 0
	var tomato: int = world._next_dropped_tomato
	world._drop_floor_tomato(Vector3(0, .6, 120), player)
	var fruit: Vector3 = world._healing_tomatoes[tomato].node.global_position
	fruit.y = 0
	await _stand_facing(world, fruit, Vector3.BACK, 1.9)
	_check(world.texas_fair_context().is_empty(), "Distant tomato prompt")
	world.perform_context_action(peer, "pickup", tomato)
	_check(world._healing_tomatoes.has(tomato), "Host allowed a distant tomato")
	await _stand_facing(world, fruit, Vector3.BACK, 1.1)
	_check(world.texas_fair_context().get("kind") == "pickup", "No close tomato prompt")
	await _press_interact(world)
	_check(not world._healing_tomatoes.has(tomato) and slots[4] == 1, "E did not pick up the tomato")
	_finish(world)


func _finish(world) -> void:
	if is_instance_valid(world):
		world.get_parent().queue_free()
	await process_frame
	if failures.is_empty():
		print("TEXAS_FLOOR_ITEMS_OK")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)
