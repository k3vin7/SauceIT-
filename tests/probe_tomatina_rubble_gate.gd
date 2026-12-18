extends SceneTree

## 1구간 끝 잔해 퀘스트(`TomatinaRubbleGate`): 다가가면 뒤에서 브루트 둘, 돌진 한 번에
## 한 번만 세고, 세 번째에 무너지며 길이 열리고, 브루트가 다 죽으면 하나가 더 온다.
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
	var gate: TomatinaRubbleGate = world._rubble_gate
	_check(is_instance_valid(gate) and gate.prop != null, "no rubble gate on the stage")
	if not is_instance_valid(gate) or gate.prop == null:
		_finish(world)
		return
	var prop = gate.prop
	_check(prop.hits_left == 3, "the heap does not take three charges (%d)" % prop.hits_left)

	# 길이 정말 막혔는가: 잔해 칸은 길찾기에서 막혀 있고 다른 소품과 겹치지 않는다.
	for cell in prop.nav_cells:
		_check(world._nav.grid.is_point_solid(cell), "rubble cell %s is walkable" % cell)
	_check(prop.nav_cells.size() == 4, "the heap does not span the road (%d cells)" % prop.nav_cells.size())
	var heap := _aabb(prop.box)
	for box in TomatinaMap.debris_boxes() + TomatinaMap.parked_trucks():
		if TomatinaMap.is_rubble_gate(box) or box.get("jumpable", false):
			continue
		_check(not heap.intersects(_aabb(box)), "the heap overlaps %s" % box["name"])
	var west := TomatinaMap.at_cell(Vector2(30.5, 199.0))
	var east := TomatinaMap.at_cell(Vector2(36.0, 196.5))
	_check(world._nav.route(west, east).is_empty(), "there is still a way round the heap")

	# 다가간다: 플레이어를 잔해 서쪽 앞에 둔다.
	for enemy in world._enemies:
		enemy.collision_layer = 0
	var player: MayoPlayer = world._local.player
	player.frozen = true
	var front := TomatinaMap.at_cell(Vector2(31.6, 199.2))
	player.global_position = front + Vector3.UP * 1.28
	world._stage_input_enabled = true
	var before: int = world._enemies.size()
	for step in 240:
		gate.advance(1.0 / 60.0)
	_check(gate.state == TomatinaRubbleGate.State.ACTIVE, "walking up to the heap did not set it off")
	var brutes: Array = gate._brutes.duplicate()
	_check(brutes.size() == TomatinaRubbleGate.BRUTES and brutes.size() == 2, "%d brutes came, not two" % brutes.size())
	_check(world._enemies.size() == before + 2, "the brutes were not appended once each")
	for index in brutes:
		var brute: MayoEnemy = world._enemies[index]
		_check(brute.kind == MayoEnemy.EnemyKind.TOMATO_BRUTE, "a summons was not a brute")
		var along: float = world._spawner.along_street(brute.global_position)
		_check(along < world._spawner.along_street(player.global_position), "a brute came in front of the party")
		_check(brute.global_position.distance_to(player.global_position) > 7.9, "a brute came on top of somebody")
	_check(world._stage_objective.text.contains("잔해 뚫기 0/3"), "mission card: %s" % world._stage_objective.text)
	_check(world._spawner._gate_along < INF, "the spawner does not know where the heap is")
	_check(gate.blocks_along(world._spawner._gate_along + 5.0, world._spawner._gate_along),
		"summons past the heap are still allowed")

	# 돌진 셋. 플레이어는 비켜서 있고 브루트가 잔해에 박는다.
	player.global_position = TomatinaMap.at_cell(Vector2(31.0, 197.4)) + Vector3.UP * 1.28
	var brute: MayoEnemy = world._enemies[brutes[0]]
	for enemy_index in brutes:
		world._enemies[enemy_index].collision_layer = 0
	brute.collision_layer = 1
	# Test the player's actual capsule across the lure lane, before breaking
	# anything. Allow a brief reaction time and accelerate from rest.
	var lane := TomatinaMap.at_cell(Vector2(31.0, 199.3)) + Vector3.UP * 1.28
	var seconds := MayoEnemy.SPECIAL_WINDUP - 0.15
	var ramp := minf(seconds, player.run_speed / player.acceleration)
	var reach := 0.5 * player.acceleration * ramp * ramp + (seconds - ramp) * player.run_speed
	var escape := false
	for side in [Vector3.FORWARD, Vector3.BACK]:
		var stride: Vector3 = side * minf(2.5, reach)
		if not player.test_move(Transform3D(Basis.IDENTITY, lane), stride) and world._nav.is_walkable(StreetMap.cell_at(lane + stride)):
			escape = true
			break
	_check(escape, "neither side of the lure lane permits a sidestep")
	for charge in 3:
		var start := TomatinaMap.at_cell(Vector2(29.6, 199.3))
		brute.global_position = start + Vector3.UP * brute.stand_height()
		brute.velocity = Vector3.ZERO
		brute._charge_left = 0.0
		brute._charge_cooldown = 0.0
		brute._attack_lock_left = 0.0
		brute._windup = 0.0
		# 고정 프레임에서는 90틱이 실제 900ms보다 짧을 수 있다.
		# 새 돌진 사이에서만 이전 돌진의 중복 충돌 방지를 해제한다.
		if charge > 0:
			prop._hit_block_until = 0
		brute.begin_breach_charge(Vector3.RIGHT, 60.0)
		for step in 90:
			await physics_frame
			var previous_hits: int = prop.hits_left
			brute.advance(1.0 / 60.0, [player])
			if not prop.broken and prop.hits_left < previous_hits:
				prop.smash(Vector3.RIGHT)
				_check(not prop.broken and prop.hits_left == previous_hits - 1,
					"a second contact in charge %d counted twice" % [charge + 1])
		gate.advance(1.0 / 60.0)
		var expected := 2 - charge
		if charge == 1:
			_check(not prop._slumped.is_empty(), "second hit did not lower any rubble art")
		if charge < 2:
			_check(prop.hits_left == expected and not prop.broken,
				"after charge %d the heap has %d left (want %d)" % [charge + 1, prop.hits_left, expected])
			_check(prop._cracks != null and prop._cracks.get_child_count() == 6 * (charge + 1),
				"no fallen stone after charge %d" % [charge + 1])
	_check(prop.broken and prop.wall.collision_layer == 0, "three charges did not bring the heap down")
	_check(gate.state == TomatinaRubbleGate.State.DONE, "the quest did not finish with the heap")
	for cell in prop.nav_cells:
		_check(not world._nav.grid.is_point_solid(cell), "rubble cell %s still blocked" % cell)
	_check(not world._nav.route(west, east).is_empty(), "the road did not open")

	# 다시: 이번엔 브루트를 전부 죽이면 하나가 더 온다.
	world._reset_tomatina_charge_props()
	gate.reset()
	_check(not prop.broken and prop.hits_left == 3 and prop._cracks == null and prop._slumped.is_empty(), "reset did not restore the heap")
	player.global_position = front + Vector3.UP * 1.28
	for step in 240:
		gate.advance(1.0 / 60.0)
	brutes = gate._brutes.duplicate()
	for index in brutes:
		world.retire_tomatina_enemy(index)
	var spawned_before: int = gate._brutes.size()
	for step in 300:
		gate.advance(1.0 / 60.0)
	_check(gate._brutes.size() == spawned_before + 1, "no brute came after the others were gone")
	var replacement: MayoEnemy = world._enemies[gate._brutes.back()]
	_check(replacement.is_alive(), "the replacement is not alive")

	# 늦게 들어온 피어: 상태 묶음에 잔해가 실리고 다시 풀린다.
	prop.show_crack(2, Vector3.RIGHT, false)
	var status: PackedFloat64Array = world.tomatina_status()
	var found := false
	for at in range(1, status.size() - 1, 2):
		if status[at] == world.RUBBLE_GATE_TAG:
			found = int(status[at + 1]) == 11
	_check(found, "status does not carry the heap")

	# 불려 온 브루트는 1구간 파티를 쫓는다. 구간 표시가 없으면 광장(3구간) 몫으로 세어져 서 있기만 한다.
	_check(int(replacement.get_meta("encounter", -1)) == 0, "a summoned brute is not on the first leg")
	var gap_before := replacement.global_position.distance_to(player.global_position)
	for step in 45:
		await physics_frame
		world._advance_enemies(1.0 / 60.0)
	var gap_after := replacement.global_position.distance_to(player.global_position)
	_check(gap_after < gap_before - 0.5,
		"a summoned brute stood still (%.2f -> %.2f m)" % [gap_before, gap_after])
	_finish(world)


func _aabb(box: Dictionary) -> AABB:
	var size: Vector3 = box["size"]
	return AABB(Vector3(box["position"]) - size * 0.5 + Vector3(0.05, 0.05, 0.05), size - Vector3(0.1, 0.1, 0.1))


func _finish(world) -> void:
	for failure in failures:
		if failure != "":
			push_error(failure)
	failures = failures.filter(func(f): return f != "")
	if failures.is_empty():
		print("TOMATINA_RUBBLE_GATE_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
