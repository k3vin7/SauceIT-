extends SceneTree

## 실제 ENet 연결로 튜토리얼을 함께 할 때, 손님의 화면이 방장과 같은 수업을 보여 주는지 본다:
## 단계와 문, 틈에 놓인 널빤지, 몸의 번호, 각자 고르는 소스통, 박사의 장난, 거의 빈 통, 고글, 부서진
## 상자, 각자 듣는 노즐 설명, 나중에 들어온 사람, 수업 도중에 나간 사람. 수업을 해내는 일은
## `probe_tutorial.gd`가 보므로 여기서는 방장이 단계를 바로 넘긴다.

const Course := preload("res://scripts/tutorial_course.gd")
const S := MayoTutorial.Stage
const PORT := 24797

var failures: Array[String] = []
var worlds: Array = []
var host
var guest
var ht: MayoTutorial
var gt: MayoTutorial
var guest_id := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.push_back(message)


func until(condition: Callable, frames := 1500) -> bool:
	for frame in frames:
		if condition.call():
			return true
		await process_frame
		await physics_frame
	return condition.call()


func wait(frames: int) -> void:
	for frame in frames:
		await process_frame
		await physics_frame


func make_world(index: int):
	var viewport := SubViewport.new()
	viewport.name = "Peer%d" % index
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.physics_object_picking = false
	root.add_child(viewport)
	var world = load("res://tutorial_world.tscn").instantiate()
	world.name = "World"
	world.muted = true
	viewport.add_child(world)
	world.set_process_unhandled_input(false)
	worlds.push_back(world)
	return world


## 방장이 움직이는 몸을 옮긴다. 손님의 화면은 뒤따라온다. `floor_high`는 딛고 설 바닥의 높이다.
func put(peer_id: int, at: Vector3, floor_high := 0.0) -> void:
	var player: MayoPlayer = host.shooter_for(peer_id).player
	player.global_position = Vector3(at.x, floor_high + 1.28, at.z)
	player.velocity = Vector3.ZERO


func put_at_station(peer_id: int, station: int, aside := 0.0) -> void:
	var front: Dictionary = host.refill_stations()[station]
	put(peer_id, front.position + front.facing * 1.5 + Vector3(0.0, 0.0, aside))


func roster(world) -> String:
	var parts := PackedStringArray()
	for index in world.enemy_count():
		var enemy: MayoEnemy = world.enemy_at(index)
		parts.push_back("%d:%d:%s" % [index, enemy.kind, "o" if enemy.is_alive() else "x"])
	return " ".join(parts)


func same_stage(tutorial: MayoTutorial) -> bool:
	return tutorial.stage == ht.stage


func _run() -> void:
	host = make_world(0)
	guest = make_world(1)
	await physics_frame
	for world in worlds:
		set_multiplayer(SceneMultiplayer.new(), world.get_path())
		world.debug_set_input(Vector2.ZERO, false, false)
	host._net.host(PORT, true)
	guest._net.join("127.0.0.1", PORT)
	if not await until(func() -> bool: return host.party_size() == 2 and guest.party_size() == 2 \
			and guest._net.debug_state_packets > 0, 2400):
		check(false, "session did not connect")
		finish()
		return
	ht = host.tutorial()
	gt = guest.tutorial()
	guest_id = guest._net.local_id()
	await the_gap()
	await first_lessons()
	await the_prank()
	await other_sauces()
	await the_burger()
	await the_end()
	finish()


## 한 사람만 건너가도 수업은 이어지고, 뒤에 남은 사람은 건너오는 일부터 안내받는다. 여러 번 떨어지면
## 놓아 주는 널빤지는 두 화면에 함께 놓인다.
func the_gap() -> void:
	check(await until(func() -> bool: return ht.stage == S.WALK and gt.stage == S.WALK), "the guest does not see the first lesson")
	check(not gt.has_bottle(guest_id) and not gt.allows_firing(guest_id), "the guest started with a bottle")
	put(1, Vector3(1.0, 0.0, Course.DECK_FRONT - 1.0), Course.DECK_HIGH)
	check(await until(func() -> bool: return ht.stage == S.RUN_JUMP and same_stage(gt)), "the host's jump did not start the running lesson")
	check("상자를 딛고" in gt.objective_text() and gt.marker_label() == "발판 위로", "the guest on the floor is told to run: %s" % gt.objective_text())
	check("달리다가" in ht.objective_text(), "the host on the deck is told something else: %s" % ht.objective_text())
	put(1, Vector3(1.0, 0.0, Course.GAP_FAR - 1.0), Course.DECK_HIGH)
	check(await until(func() -> bool: return same_stage(gt) and ht.stage == S.GET_SAUCE and guest._tutorial_course.gate_is_open(Course.Gate.MAYO)), "the gate did not open for the guest")
	check("소스통" in ht.objective_text() and "상자를 딛고" in gt.objective_text(), "the guest behind the gap is sent to the stall: %s" % gt.objective_text())
	for fall in MayoTutorial.PLANK_FALLS:
		check(not ht.plank_down and not guest._tutorial_course.plank_is_down(), "the plank came after %d falls" % fall)
		put(guest_id, Vector3(-3.0, 0.0, Course.DECK_FRONT - 1.0), Course.DECK_HIGH)
		check(await until(func() -> bool: return "달리다가" in gt.objective_text()), "the guest on the deck is not told to run")
		put(guest_id, Vector3(-3.0, 0.0, Course.GAP_NEAR - 2.0))
		check(await until(func() -> bool: return "다시 올라가기" in gt.objective_text() and gt.marker_position().x < 0.0), "the guest in the gap does not see the way up")
		check(await until(func() -> bool: return gt.current_line_id() in [MayoTutorial.Say.FELL_SHORT, MayoTutorial.Say.PLANK]), "the guest's fall earned no remark")
	check(await until(func() -> bool: return gt.plank_down and guest._tutorial_course.plank_is_down()), "the guest does not see the plank")
	check(host._tutorial_course.plank_is_down(), "the host does not see the plank")
	put(guest_id, Vector3(0.0, 0.0, Course.DECK_FRONT - 1.0), Course.DECK_HIGH)
	check(await until(func() -> bool: return "널빤지" in gt.objective_text()), "the guest is not told about the plank")
	put(guest_id, Vector3(0.0, 0.0, Course.GAP_FAR - 1.0), Course.DECK_HIGH)
	check(await until(func() -> bool: return "소스통 들기" in gt.objective_text()), "the guest across the gap is not sent to the stall")


func first_lessons() -> void:
	# 소스통은 각자 하나씩 든다.
	put_at_station(1, 0, 0.9)
	await wait(4)
	check(host.refill_for(1, 0), "the host cannot take a bottle")
	await wait(40)
	check(ht.stage == S.GET_SAUCE, "the lesson went on without the guest's bottle")
	check("동료" in ht.objective_text() and ht.marker_position() == Vector3.INF, "the host is still told to take a bottle")
	check("소스통 들기" in gt.objective_text() and gt.marker_position() != Vector3.INF, "the guest is not told to take a bottle")
	put_at_station(guest_id, 0, -0.9)
	check(await until(func() -> bool: return guest.local_at_station(), 900), "the guest never reached the stall")
	guest._request_refill(0)
	check(await until(func() -> bool: return ht.stage == S.FIRST_SHOT and same_stage(gt)), "the guest's bottle did not start the shooting lesson")
	check(gt.has_bottle(guest_id) and guest._local.sauce > 0.9, "the guest's bottle was not replicated")
	check(gt._target_enemy() != null and gt._target_index() == ht._target_index(), "the guest aims at another scarecrow")
	check(gt._target_enemy() != null and gt._target_enemy().undying, "the guest's scarecrow can die")
	put(1, Vector3(-3.0, 0.0, 27.0))
	put(guest_id, Vector3(3.0, 0.0, 27.0))
	ht._enter(S.FIRST_FIGHT)
	check(await until(func() -> bool: return ht.fight_enemies.size() == 3 and gt.fight_enemies == ht.fight_enemies, 900), "two players did not get three toasts")
	check(roster(host) == roster(guest), "enemy numbers differ: %s / %s" % [roster(host), roster(guest)])
	for index in ht.fight_enemies.duplicate():
		host.enemy_at(index).take_sauce_hit(Vector3.INF, 99999.0)
	check(await until(func() -> bool: return ht.stage == S.MAYO_DARE and same_stage(gt)), "the fight did not end for both")
	check(await until(func() -> bool: return roster(host) == roster(guest)), "the guest's toasts are still alive")
	await wait(3)
	for index in guest.enemy_count():
		check(guest.enemy_at(index).is_alive() or guest.enemy_at(index).collision_layer == guest.CORPSE_LAYER, "a corpse blocks the guest's way")


## 손님이 뛰라는 말에 속아 넘어져도 두 화면에서 함께 웃는다.
func the_prank() -> void:
	check(await until(func() -> bool: return guest._tutorial_course.gate_is_open(Course.Gate.ALLEY)), "the alley is shut for the guest")
	put(1, Vector3(3.0, 0.0, 14.0))
	put(guest_id, Vector3(0.0, 0.0, 10.6))
	await wait(20)
	guest.debug_aim_at(Vector3(0.0, 1.6, -30.0))
	guest.debug_set_input(Vector2(0, -1), true, false)
	check(await until(func() -> bool: return ht.stage == S.MAYO_FLOOR and same_stage(gt), 900), "the guest ran through the alley without a slip")
	guest.debug_set_input(Vector2.ZERO, false, false)
	check(ht.slipped == [guest_id], "somebody else is blamed for the fall: %s" % str(ht.slipped))
	check(await until(func() -> bool: return gt.current_line_id() == MayoTutorial.Say.SLIPPED), "the guest does not hear the doctor laugh")
	check("걸어서" in gt.objective_text(), "the guest's card still asks for a run")


func other_sauces() -> void:
	ht._enter(S.GET_MUSTARD)
	put_at_station(1, 1, 0.9)
	put_at_station(guest_id, 1, -0.9)
	check(await until(func() -> bool: return guest.local_at_station(), 900), "the guest never reached the mustard")
	guest._request_refill(1)
	check(await until(func() -> bool: return guest.local_sauce_kind() == 1 \
		and host.shooter_for(guest_id).sauce_kind == ContaminationGrid.KIND_MUSTARD), "the guest's mustard was not replicated")
	check(ht.stage == S.GET_MUSTARD, "the lesson went on without the host's mustard")
	check(host.refill_for(1, 1) and await until(func() -> bool: return ht.stage == S.MUSTARD), "the host's mustard did not start the lesson")
	# 고글은 각자 닦는다. 한 사람만 닦아서는 넘어가지 않는다.
	ht._enter(S.WIPE)
	check(await until(func() -> bool: return same_stage(gt) and guest._player.visor.painted_cell_count() > 0), "the guest's goggles stayed clean")
	host._request_wipe()
	check(await until(func() -> bool: return host._player.visor.painted_cell_count() == 0), "the host cannot wipe")
	await wait(40)
	check(ht.stage == S.WIPE, "the lesson went on over the guest's dirty goggles")
	guest._request_wipe()
	check(await until(func() -> bool: return ht.stage == S.SHAKE and same_stage(gt)), "the guest's wipe did not finish the lesson")
	# 거의 빈 통과 막힌 노즐은 두 화면에서 같다.
	await wait(20)
	for world in [host, guest]:
		for shooter in world._shooters.values():
			check(shooter.sauce <= MayoTutorial.LOW_BOTTLE + 0.01, "a bottle is %.2f full in the shaking lesson" % shooter.sauce)
	check(gt.clogs() and gt._target_index() == ht._target_index(), "the guest's shaking lesson is another one")
	ht._enter(S.REFILL)
	put(1, Vector3(-1.5, 0.0, -78.0))
	put_at_station(guest_id, 4)
	check(await until(func() -> bool: return guest.local_at_station(), 900), "the guest never reached the supply stall")
	guest._request_refill(1)
	check(await until(func() -> bool: return gt.supplied.has(guest_id)), "the guest's refill was not counted")
	check("동료" in gt.objective_text() and gt.progress == 1 and gt.goal == 2, "the guest does not see who is still missing")
	check(ht.stage == S.REFILL, "the lesson went on before the host refilled")
	put_at_station(1, 3)
	await wait(4)
	check(host.refill_for(1, 0) and await until(func() -> bool: return ht.stage == S.MONSTER_CUE), "two full bottles did not end the lesson")


func the_burger() -> void:
	put(1, Vector3(-2.0, 0.0, -84.0))
	put(guest_id, Vector3(-1.0, 0.0, -97.0))
	check(await until(func() -> bool: return ht.stage == S.RUN and same_stage(gt)), "the burger never came")
	check(gt.stomps_heard == ht.stomps_heard and gt.stomps_heard == 3, "the guest heard %d of %d thumps" % [gt.stomps_heard, ht.stomps_heard])
	check(gt.monster_index == ht.monster_index and roster(host) == roster(guest), "the burger has another number on the guest's screen")
	check(guest._tutorial_course._container_open, "the guest's container is shut")
	# 한 사람만 빠져나가도 햄버거는 틈으로 와서 낀다.
	put(guest_id, Vector3(0.0, 0.0, -106.0))
	check(await until(func() -> bool: return gt.gap_crossed), "the guest's escape was not noticed")
	check(await until(func() -> bool: return ht.stage == S.TRAPPED and same_stage(gt)), "the burger never wedged")
	check(await until(func() -> bool: return gt.monster_trapped and guest.enemy_at(gt.monster_index).tutorial_trapped), "the guest's burger is loose")
	check(gt.impacts_heard == 1, "the guest missed the crash")
	await late_joiner()
	ht._monster().take_sauce_hit(Vector3.INF, ht._monster().max_health * 0.45)
	check(await until(func() -> bool: return ht.stage == S.FINAL_FIGHT and same_stage(gt)), "the burger never broke out")
	check(ht.barricade_broken and await until(func() -> bool: return gt.barricade_broken and guest._tutorial_course.barricade_is_broken()), "the guest's crates are whole")


## 혼자 하다가 늦게 들어온 사람: 자기 화면에 있던 몸과 말은 사라지고 지금 단계의 무대를 본다.
func late_joiner() -> void:
	var late = make_world(2)
	await wait(2)
	set_multiplayer(SceneMultiplayer.new(), late.get_path())
	late.debug_set_input(Vector2.ZERO, false, false)
	late.tutorial_spawn_enemy(MayoTutorial.KIND_RUSHER, Vector3(0.0, 0.0, 40.0))
	var lt: MayoTutorial = late.tutorial()
	lt._enter(S.RUN_JUMP)
	late._net.join("127.0.0.1", PORT)
	check(await until(func() -> bool: return host.party_size() == 3 and late.party_size() == 3 and lt.stage == ht.stage, 2400), "the late player never saw the lesson")
	# 몸은 곧바로, 쓰러졌는지는 다음 적 꾸러미에 실려 온다.
	var started := Engine.get_physics_frames()
	check(await until(func() -> bool: return roster(host) == roster(late), 900), "the late player kept offline enemies: %s / %s" % [roster(host), roster(late)])
	print("late roster settled after %d ticks" % (Engine.get_physics_frames() - started))
	await wait(40)
	check(late.enemy_at(lt.monster_index).tutorial_trapped, "the late player's burger is loose")
	check(late._floor.cells_md5() == host._floor.cells_md5(), "the late player's floor differs")
	for gate in [Course.Gate.MAYO, Course.Gate.SUPPLY]:
		check(late._tutorial_course.gate_is_open(gate), "gate %d is shut for the late player" % gate)
	check(late._tutorial_course.plank_is_down(), "the late player does not see the plank")
	check(lt.has_bottle(late._net.local_id()), "the late player has no bottle")
	var said := gt.lines_shown
	var line := lt.lines_shown
	ht._push_state()
	await wait(60)
	check(gt.lines_shown == said and lt.lines_shown == line, "a state packet replayed a line")
	# 잘리거나 엉뚱한 꾸러미는 아무것도 바꾸지 않는다.
	var whole := gt.state()
	for broken: PackedInt32Array in [whole.slice(0, whole.size() - 1), whole.slice(0, 5), PackedInt32Array([99]) + whole.slice(1)]:
		gt.apply_state(broken)
	check(gt.state() == whole, "a broken packet changed the lesson")
	late._net.leave()
	check(await until(func() -> bool: return host.party_size() == 2 and not ht.acquired.has(-1), 900), "the late player never left")


func the_end() -> void:
	for world in [host, guest]:
		for shooter in world._shooters.values():
			shooter.sauce = 0.1
	await wait(20)
	check(guest._local.sauce < 0.2, "the bottles were not emptied for this check")
	ht._monster().take_sauce_hit(Vector3.INF, 99999.0)
	check(await until(func() -> bool: return ht.stage == S.OUTRO and same_stage(gt)), "the burger's end was not replicated")
	await wait(20)
	for world in [host, guest]:
		for shooter in world._shooters.values():
			check(shooter.sauce > 0.97, "a bottle was not filled for the nozzles")
	await the_nozzles()
	put(guest_id, Vector3(Course.EXIT_DOOR.x, 0.0, Course.FINISH_Z - 0.5))
	check(await until(func() -> bool: return ht.certificate_open and gt.certificate_open), "the certificate is not on both screens")
	check(not gt.allows_firing(guest_id), "the guest fires behind the certificate")
	ht.finish()
	check(await until(func() -> bool: return ht.is_complete() and gt.is_complete()), "the ending was not replicated")


## 노즐 설명은 끼운 사람의 화면에만 나오고, 그 사람의 통은 두 화면에서 다시 찬다.
func the_nozzles() -> void:
	var part: int = host.SauceParts.Part.CANNON
	var line: int = MayoTutorial.Say.NOZZLE_STANDARD + part
	for world in [host, guest]:
		for shooter in world._shooters.values():
			shooter.sauce = 0.2
	put(guest_id, host._sauce_part_racks[0].get_child(part).global_position + Vector3.BACK * 1.4)
	await wait(30)
	guest._net.request_sauce_part(part)
	check(await until(func() -> bool: return gt.current_line_id() == line, 300), "the guest's nozzle was not explained")
	check(ht.current_line_id() != line, "the host hears about the guest's nozzle")
	check(host.shooter_for(guest_id).sauce > 0.97 and guest._local.sauce > 0.97, "the guest's bottle was not filled on both screens: %.2f / %.2f" % [host.shooter_for(guest_id).sauce, guest._local.sauce])
	check(host._local.sauce < 0.5, "the host's bottle was filled for the guest's nozzle")


func finish() -> void:
	for world in worlds:
		world._net.leave()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("MAYO_TUTORIAL_NET_OK")
	quit(0 if failures.is_empty() else 1)
