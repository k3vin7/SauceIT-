extends SceneTree

## 살아 있던 시체(2026-12-07): 토마티나의 시체 수색에서 명품과 같은 확률로 아직 살아 있는 사람이
## 나온다. 그 사람은 "지금 뭐 하시는 거예요?! 고소하겠어요!" 하고 일어나 가장 가까운 피난처로
## 뛰어간다. 아무것도 나오지 않고, 시체는 그 자리에서 사라진다. 다른 화면에는 수색 목록
## (`coin_state`)으로 알려 각자 같은 길로 뛰게 한다. 맵 3(텍사스)에는 아직 없다.
## 길은 트럭과 벽을 돌아가고, 1구간의 돌무더기처럼 길이 막혀 있으면 깨어나지 않는다(2026-12-10).
const TomatinaRefuge := preload("res://scripts/tomatina_refuge.gd")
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
	var victims: TomatinaVictims = world._victims
	if not is_instance_valid(victims) or victims.positions.is_empty():
		failures.append("Tomatina has no bodies")
		_finish(world)
		return
	_check(victims.wake_chance > 0.0 and is_equal_approx(victims.wake_chance, victims.luxury_chance),
		"the wake chance %f is not the luxury chance %f" % [victims.wake_chance, victims.luxury_chance])

	# 1구간을 막은 돌무더기가 서 있는 동안 그 앞의 사람은 깨어나지 않는다: 수색하면 돈이 나온다.
	var peer: int = world._local.player.peer_id
	victims.luxury_chance = 0.0
	victims.wake_chance = 1.0
	var shut_in := -1
	for body in victims.positions.size():
		if victims.flee_route(victims.positions[body]).is_empty():
			_check(TomatinaMap.sector_at(victims.positions[body]) == 0, "body %d has no way to a refuge" % body)
			shut_in = body
	_check(shut_in >= 0, "nobody is shut in by the heap on the first leg")
	if shut_in >= 0:
		_check(victims.loot(shut_in, peer) > 0 and not victims.is_awake(shut_in), "somebody ran off through the heap")
	victims.reset()
	for prop in world._charge_props:
		if prop == world._rubble_gate.prop:
			world.apply_tomatina_prop_break(prop.index, Vector3.FORWARD, PackedVector3Array(), 0, false)
	for _frame in 3:
		await physics_frame
	# 이제 모든 시체에서 피난처 안까지 길이 나고, 서 있는 것을 뚫지 않는다(닫힌 피난처 문만 빼고).
	for body in victims.positions.size():
		var route := victims.flee_route(victims.positions[body])
		if route.is_empty():
			failures.append("body %d has no way to a refuge once the heap is down" % body)
			continue
		var path: PackedVector3Array = route.path
		_check(TomatinaMap.safe_room_at(StreetMap.cell_at(path[path.size() - 1])) == route.door.room_index,
			"body %d does not end up in the refuge" % body)
		var struck := _first_solid(world, path)
		_check(struck == "", "body %d runs through %s" % [body, struck])

	# 깨어날 차례: 아무것도 주지 않고, 시체는 사라지고, 사람이 일어나 외친다.
	var coins_before: int = world._local.coins
	var index := 3 % victims.positions.size()
	var found := victims.loot(index, peer)
	_check(found == TomatinaVictims.WOKE_UP, "the search gave %d, not a woken guest" % found)
	_check(world._local.coins == coins_before, "a woken guest paid out")
	_check(victims.is_awake(index) and victims.is_looted(index) and victims.search_was_empty(index),
		"the woken body is not marked searched and empty")
	var corpse: TomatinaVictimCorpse = victims.bodies[index]
	_check(corpse.collision_layer == 0 and (corpse._view == null or not corpse._view.visible),
		"the body still lies there after getting up")
	_check(victims.in_reach(victims.positions[index]) != index, "the woken body can be searched again")
	_check(victims._runners.size() == 1, "%d runners after one woke up" % victims._runners.size())
	var person: Node3D = victims._runners[0].person if not victims._runners.is_empty() else null
	var shout := ""
	if person != null:
		for child in person.get_children():
			if child is Label3D:
				shout = child.text
				_check(child.visibility_range_end > 0.0, "the line shows through the whole town")
	_check(shout.contains("지금 뭐 하시는 거예요") and shout.contains("고소하겠어요"), "they said %s" % shout)
	world.receive_body_search_result(TomatinaVictims.WOKE_UP_RESULT)
	_check(_noticed(world, "살아 있는 사람이었어요"), "the searcher was not told: %s" % [world._health_hud.feedback_rows])

	# 다른 화면: 수색 목록으로 받아 같은 사람이 일어나 뛴다.
	var state: PackedFloat32Array = world._sauce_parts.coin_state()
	victims.reset()
	_check(not victims.is_awake(index) and corpse.collision_layer != 0, "reset left the body gone")
	world._sauce_parts.apply_coin_state(state)
	_check(victims.is_awake(index) and victims._runners.size() == 1 and corpse.collision_layer == 0,
		"a guest told by the searched list did not see them get up")

	# 잠깐 외치고 나서 뛰기 시작한다. 피난처 문이 닫혀 있으면 문 앞에서 사라지고(문을 뚫고 방 안에
	# 나타나지 않는다), 열려 있으면 방 안까지 들어간다.
	person = victims._runners[0].person
	var start := person.global_position
	for _step in 60:
		victims._process(1.0 / 60.0)
	_check(person.global_position.distance_to(start) < 0.01, "they ran before saying anything")
	var door: TomatinaRefuge.Door = victims._runners[0].door
	var last := _run_out(victims)
	_check(last.is_finite() and door.to_local(last).z > -0.3 and last.distance_to(door.global_position) < 1.0,
		"with the door shut the runner ended at %s, not at the door" % door.to_local(last))
	door.set_open(true, true)
	for _frame in 3:
		await physics_frame
	victims.reset()
	victims.loot(index, peer)
	last = _run_out(victims)
	_check(last.is_finite() and door.to_local(last).z < -2.0, "with the door open the runner ended at %s" % door.to_local(last))
	_finish(world)


## 뛰는 사람이 사라질 때까지 돌리고, 마지막으로 서 있던 곳을 준다. 끝나지 않으면 INF.
func _run_out(victims: TomatinaVictims) -> Vector3:
	var last := Vector3.INF
	for _step in 60 * 120:
		last = (victims._runners[0].person as Node3D).global_position
		victims._process(1.0 / 30.0)
		if victims._runners.is_empty():
			return last
	return Vector3.INF


## 이 길을 뛰는 몸이 처음 뚫고 지나는 것의 이름. 움직이는 몸(적, 플레이어)과 피난처 문은 뺀다.
func _first_solid(world, path: PackedVector3Array) -> String:
	var ball := SphereShape3D.new()
	ball.radius = 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	for point in range(1, path.size()):
		var steps := ceili(path[point - 1].distance_to(path[point]) / 0.25)
		for step in steps:
			var at := path[point - 1].lerp(path[point], float(step) / steps)
			query.transform.origin = Vector3(at.x, TomatinaMap.ground_height(at) + 1.1, at.z)
			for found: Dictionary in world.get_world_3d().direct_space_state.intersect_shape(query, 8):
				if found.collider is StaticBody3D and not found.collider.get_parent() is TomatinaRefuge.Door:
					return "%s at %s" % [found.collider.name, at]
	return ""


func _noticed(world, text: String) -> bool:
	for row in world._health_hud.feedback_rows:
		if str(row.text).contains(text):
			return true
	return false


func _finish(world) -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_WOKEN_GUEST_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
