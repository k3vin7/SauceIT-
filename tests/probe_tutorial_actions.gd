extends "res://tests/probe_tutorial.gd"

## 시킨 대로 하지 않는 사람도 막히지 않는지 본다: 틈에 거듭 떨어지기, 박사에게 속지 않기, 가만히
## 서 있기, 쓰러지기, 통 비우기, 다른 소스 들기, 허수아비 대신 둘레부터 잡기, 흔들지 않기, 도망치지
## 않고 싸우기. 노즐 일곱 개를 모두 끼워 보는 것도 여기서 한다.
## 앞 수업은 건너뛰고(`skip_to`) 그 수업만 실제 입력으로 한다.


## 앞 수업을 마친 것으로 치고 그 단계의 마당 어귀에 세운다.
func skip_to(stage: int) -> void:
	await fresh(false)
	await wait(5)
	if stage > S.GET_SAUCE:
		tutorial.acquired.assign([1])
		world._local.sauce = 1.0
	if stage == S.FIRST_SHOT:
		tutorial._add_target(Course.TARGET_MAYO)
	if stage == S.RUN:
		tutorial.monster_index = world.tutorial_spawn_enemy(MayoTutorial.KIND_STALE_BURGER, Vector3(2.0, 0.0, -88.0))
	seen_stages.clear()
	seen_lines.clear()
	world._player.global_position = Course.checkpoint(MayoTutorial.PLAN[stage][2], 1)
	if stage == S.RUN_JUMP:
		world._player.global_position = Vector3(0.0, Course.DECK_HIGH + 1.28, Course.DECK_FRONT - 1.0)
	if stage == S.RUN:
		world._player.global_position = Vector3(0.0, 1.28, -98.0)
	world._player.velocity = Vector3.ZERO
	tutorial._enter(stage)
	await step()


func leave(label: String) -> void:
	print("  ok: " if failures.is_empty() else "  --: ", label)
	await close()


func said(line: int) -> bool:
	return seen_lines.has(line)


func _run() -> void:
	await fall_into_the_gap()
	await see_through_the_prank()
	await be_told_twice()
	await fire_without_a_bottle()
	await empty_the_bottle()
	await die_to_the_toasts()
	await keep_the_mayo()
	await burn_the_ring_first()
	await refuse_to_shake()
	await stand_still_at_the_burger()
	await fight_the_burger_early()
	await drop_the_burger_in_the_gap()
	await leave_the_burger_stuck()
	await die_in_the_exam()
	await try_the_parts()
	finish("MAYO_TUTORIAL_ACTIONS_OK")


## 달리지 않고 뛰면 어디서 뛰어도 건너편에 닿지 않는다. 떨어진 사람은 벽 쪽 상자를 딛고 되돌아
## 올라오고, 세 번 떨어지면 널빤지를 얻어 걸어서 건넌다.
func fall_into_the_gap() -> void:
	await skip_to(S.RUN_JUMP)
	var pit := func() -> bool: return Course.in_gap(world._player.global_position) and world._player.is_on_floor()
	var falls := 0
	for line in [Course.GAP_NEAR + 0.5, Course.GAP_NEAR + 0.05, Course.GAP_NEAR - 0.25]:
		check("달리다가" in tutorial.objective_text() and tutorial.marker_label() == "건너편", "the card does not ask for a running jump")
		await walk(Vector3(0.0, 0.0, Course.GAP_NEAR + 2.6))
		await leap(0.0, [line], Course.GAP_NEAR - 2.0)
		# 발판에 걸리지 않고 더 나아갈 수 있게 걷는 키를 그대로 누르고 있는다.
		for frame in 60:
			world.debug_set_input(Vector2(0, -1), false, false)
			await step()
		stop()
		falls += 1
		check(pit.call(), "a walking jump from z=%.2f crossed the gap: %.2v" % [line, world._player.global_position])
		check(tutorial._gap_falls == falls, "fall %d was counted as %d" % [falls, tutorial._gap_falls])
		check(tutorial.stage == S.RUN_JUMP, "falling into the gap finished the lesson")
		check(said(MayoTutorial.Say.FELL_SHORT), "falling into the gap earned no remark")
		check(tutorial.plank_down == (falls >= MayoTutorial.PLANK_FALLS), "the plank is %s after %d falls" % ["down" if tutorial.plank_down else "missing", falls])
		# 널빤지는 사람 키보다 낮게 걸린다. 바로 아래에 사람이 있으면 비켜날 때까지 놓지 않는다.
		check(not world._tutorial_course.plank_is_down(), "the plank was laid through the player's head")
		var crate := tutorial.marker_position()
		check("다시 올라가기" in tutorial.objective_text() and absf(absf(crate.x) - Course.PIT_STEP.x) < 0.01, "the way back up is not marked")
		await climb_out(signf(crate.x))
		check(Course.on_deck(world._player.global_position), "cannot climb back from the gap: %.2v" % world._player.global_position)
	check(world._tutorial_course.plank_is_down() and said(MayoTutorial.Say.PLANK), "the plank came without a word")
	check("널빤지" in tutorial.objective_text(), "the card does not mention the plank")
	await walk(Vector3(0.0, 0.0, Course.GAP_NEAR + 1.2))
	await walk(Vector3(0.0, 0.0, Course.GAP_FAR - 0.6))
	check(reached(S.GET_SAUCE) and Course.on_deck(world._player.global_position), "cannot walk over the plank: %.2v" % world._player.global_position)
	check(tutorial._gap_falls == falls, "walking over the plank counted as a fall")
	check(await play(S.GET_SAUCE), "cannot go on after the plank")
	await leave("fall into the gap")


## 벽 쪽 상자를 딛고 앞 발판으로 올라온다. `side`는 어느 벽인가(-1, 1).
func climb_out(side: float) -> void:
	var x := side * Course.PIT_STEP.x
	await walk(Vector3(x, 0.0, Course.GAP_FAR + 1.3))
	for frame in 400:
		var at: Vector3 = world._player.global_position
		if at.z > Course.GAP_NEAR + 1.0 and world._player.is_on_floor():
			break
		world.debug_aim_at(Vector3(x, at.y, at.z + 10.0))
		world.debug_set_input(Vector2(0, -1), false, false, world._player.is_on_floor())
		await step()
	stop()


## 뛰라는 말에 속지 않고 걸어서 건너면 한 번 더 부추기고, 그래도 걸으면 알아봐 준다.
func see_through_the_prank() -> void:
	await skip_to(S.MAYO_DARE)
	wary = true
	check("달려" in tutorial.objective_text(), "the card gives the prank away")
	check(await play(S.MAYO_DARE), "cannot walk through the alley")
	check(tutorial.stage == S.GET_MUSTARD and tutorial.slip_count == 0, "walking through the alley tripped the player")
	check(not seen_stages.has(S.MAYO_FLOOR), "the fall was explained to somebody who never fell")
	check(said(MayoTutorial.Say.DARE_AGAIN), "walking in spite of the dare earned no remark")
	await wait(60)
	check(said(MayoTutorial.Say.NO_SLIP) and not said(MayoTutorial.Say.SLIPPED), "seeing through the prank earned no remark")
	wary = false
	await leave("see through the prank")


## 넘어진 뒤에도 달리기 키를 놓지 않으면 일어날 때마다 다시 넘어진다. 곧 키를 놓으라고 하고, 놓으면
## 건널 수 있다.
func be_told_twice() -> void:
	await skip_to(S.MAYO_DARE)
	check(await play(S.MAYO_DARE), "the dare never tripped the player")
	check(tutorial.stage == S.MAYO_FLOOR and tutorial.slipped == [1], "the first fall did not end the prank")
	check("걸어서" in tutorial.objective_text(), "the card still asks for a run")
	await walk(Vector3(0.0, 0.0, -8.0), true, 0.4, 240)
	check(tutorial.slip_count > 1, "running on the mayo did not trip the player again")
	check(said(MayoTutorial.Say.SLIPPED) and said(MayoTutorial.Say.LET_GO), "nobody told the player to let go of the run key")
	check(await play(S.MAYO_FLOOR), "cannot walk out of the alley after falling")
	await wait(60)
	check(not said(MayoTutorial.Say.NO_SLIP), "the doctor praised somebody who fell")
	await leave("be told twice")


func fire_without_a_bottle() -> void:
	await skip_to(S.GET_SAUCE)
	world.debug_set_input(Vector2.ZERO, false, true)
	for frame in 60:
		await step()
		check(world._local.points.is_empty(), "sauce came out before a bottle was taken")
	stop()
	check(tutorial.stage == S.GET_SAUCE, "the lesson moved on without a bottle")
	await play(S.GET_SAUCE)
	check(reached(S.FIRST_SHOT), "cannot take the bottle after firing empty-handed")
	await leave("fire without a bottle")


## 싸우다 통을 비우면 매대를 짚어 주고, 거기서 다시 채울 수 있다.
func empty_the_bottle() -> void:
	await skip_to(S.FIRST_SHOT)
	check(tutorial.marker_label() == "허수아비", "the scarecrow is not marked")
	world.debug_aim_at(Vector3(9.0, 1.0, 30.0))
	world.debug_set_input(Vector2.ZERO, false, true)
	check(await until(func() -> bool: return said(MayoTutorial.Say.EMPTY), 1500), "nobody mentioned the empty bottle")
	stop()
	check(tutorial._local_station() == 0 and tutorial.marker_label() == "소스 채우기", "the stall is not marked for an empty bottle")
	await take_bottle(0)
	check(world._local.sauce > 0.97 and tutorial.marker_label() == "허수아비", "the bottle was not filled up")
	check(await play(S.FIRST_SHOT), "cannot go on after emptying the bottle")
	await leave("empty the bottle")


func die_to_the_toasts() -> void:
	await skip_to(S.FIRST_FIGHT)
	world._player.health = 12.0
	await walk(Vector3(3.0, 0.0, 17.0))
	check(await until(func() -> bool: return world._player.state == MayoPlayer.State.DEAD, 1800), "toasts never hurt a player who stands still")
	check(await until(func() -> bool: return world._player.state == MayoPlayer.State.NORMAL, 1200), "the player never got up again")
	await wait(20)
	check(tutorial.fall_count == 1, "the fall was counted %d times" % tutorial.fall_count)
	check(said(MayoTutorial.Say.FELL), "getting up earned no remark")
	check(Course.yard_at(world._player.global_position) == Course.Yard.MAYO, "respawned outside the yard: %.1v" % world._player.global_position)
	check(world._local.sauce > 0.97 and tutorial.has_bottle(1), "respawned without a full bottle")
	check(tutorial.stage == S.FIRST_FIGHT, "dying moved the lesson on")
	check(await play(S.FIRST_FIGHT), "cannot finish the fight after a respawn")
	await leave("die to the toasts")


## 머스타드를 들었다가 마요네즈로 되돌아가 싸우면, 머스타드를 쓸 때까지 한 놈씩 더 나온다.
func keep_the_mayo() -> void:
	await skip_to(S.GET_MUSTARD)
	check(await play(S.GET_MUSTARD), "cannot take the mustard")
	world._local.sauce_kind = ContaminationGrid.KIND_MAYO
	await step()
	check(tutorial._local_station() == 1 and "머스타드 매대" in tutorial.objective_text(), "the card does not send the player back for the mustard")
	for frame in 5400:
		if said(MayoTutorial.Say.MUSTARD_AGAIN) and tutorial._wave >= 3:
			break
		world._local.sauce = maxf(world._local.sauce, 0.4)
		world._player.heal_to_full()
		fight_tick(nearest_enemy())
		await step()
	stop()
	check(tutorial.stage == S.MUSTARD, "the mustard lesson passed without any mustard")
	check(said(MayoTutorial.Say.MUSTARD_AGAIN), "nobody asked for the mustard")
	await take_bottle(1)
	check(await play(S.MUSTARD), "cannot finish the lesson with the mustard in hand")
	await leave("keep the mayo")


func burn_the_ring_first() -> void:
	await skip_to(S.GET_KETCHUP)
	check(await play(S.GET_KETCHUP), "cannot take the ketchup")
	await until(func() -> bool: return tutorial._ring_left <= 0, 300)
	await wait(60)
	check(tutorial.fight_enemies.size() == Course.RING_DEGREES.size(), "the ring has %d toasts" % tutorial.fight_enemies.size())
	# 탄 토스트만 골라 잡는다. 케찹이 쌓여 터지지 않게 한 놈을 짧게 쏜다.
	for index in tutorial.fight_enemies.duplicate():
		var toast: MayoEnemy = world.enemy_at(index)
		for attempt in 20:
			if not toast.is_alive() or said(MayoTutorial.Say.KETCHUP_AGAIN):
				break
			var inward := (toast.global_position - Course.TARGET_KETCHUP) * Vector3(1, 0, 1)
			await walk(Course.TARGET_KETCHUP + inward.normalized() * 5.2, false, 0.6, 400)
			world.debug_aim_at(toast.global_position)
			world.debug_set_input(Vector2.ZERO, false, true)
			await wait(14)
			stop()
			await wait(20)
	if tutorial.stage == S.KETCHUP and tutorial._burst_clock < 0.0:
		check(await until(func() -> bool: return said(MayoTutorial.Say.KETCHUP_AGAIN), 300), "clearing the ring one by one was ignored")
		check(await until(func() -> bool: return tutorial._alive_in_fight() == Course.RING_DEGREES.size(), 300), "the ring was not set up again")
	else:
		check(false, "the ring could not be cleared without setting off the scarecrow")
	check(await play(S.KETCHUP), "cannot finish the ketchup lesson on the second ring")
	await leave("burn the ring first")


func refuse_to_shake() -> void:
	await skip_to(S.SHAKE)
	check(await travel(Vector3(-6.9, 0.0, Course.WINDOW_Z)), "cannot reach the window")
	check(world._local.sauce <= MayoTutorial.LOW_BOTTLE, "the bottle was not emptied for the lesson")
	world.debug_aim_at(Course.TARGET_WINDOW + Vector3.UP * 1.2)
	world.debug_set_input(Vector2.ZERO, false, true)
	await wait(240)
	stop()
	check(tutorial.progress == 0, "sauce came out of the clogged nozzle")
	check(said(MayoTutorial.Say.SHAKE_HOW), "the clog was not explained")
	# 살짝만 흔들면 뚫리지 않고, 더 세게 흔들라고 한다.
	await wait(330)
	world.debug_input_shake = 1.0
	await wait(9)
	world.debug_input_shake = 0.0
	world.debug_set_input(Vector2.ZERO, false, true)
	await wait(60)
	stop()
	check(tutorial.progress == 0 and tutorial.stage == S.SHAKE, "a half-hearted shake passed")
	check(said(MayoTutorial.Say.SHAKE_HARDER), "a half-hearted shake earned no remark")
	# 매대로 돌아가 채워 와도 이 수업을 건너뛰지 못한다.
	world._local.sauce = 1.0
	await wait(3)
	check(world._local.sauce <= MayoTutorial.LOW_BOTTLE, "a refill bypasses the lesson")
	# 다 써 버리면 다시 조금 채워 준다.
	world._local.sauce = 0.04
	check(await until(func() -> bool: return world._local.sauce >= MayoTutorial.LOW_BOTTLE - 0.01, 120), "an empty bottle was left empty")
	world.debug_aim_at(Course.TARGET_WINDOW + Vector3.UP * 1.2)
	world.debug_input_shake = 1.0
	await wait(70)
	world.debug_input_shake = 0.0
	world.debug_set_input(Vector2.ZERO, false, true)
	await wait(70)
	stop()
	check(reached(S.REFILL), "a proper shake did not finish the lesson")
	await leave("refuse to shake")


## 설명을 읽느라 서 있어도 햄버거가 나오고, 맞아 쓰러지면 앞쪽에서 다시 서서 달아날 수 있다.
func stand_still_at_the_burger() -> void:
	await skip_to(S.MONSTER_ARRIVES)
	check(await until(func() -> bool: return reached(S.RUN), 300), "looking away kept the burger waiting")
	var out := func() -> bool: return tutorial._monster().global_position.x < Course.CONTAINER_AT.x - 3.6
	check(await until(out, 600), "the burger is stuck in the container at %.1v" % tutorial._monster().global_position)
	world._player.health = 20.0
	check(await until(func() -> bool: return world._player.state == MayoPlayer.State.DEAD, 1800), "the burger never reached a player who stands still")
	check(await until(func() -> bool: return world._player.state == MayoPlayer.State.NORMAL, 1200), "no respawn during the chase")
	await step()
	check(flat(tutorial._monster().global_position) > 6.0, "respawned into the burger's arms")
	check(await play(S.RUN), "cannot escape after a respawn")
	check(tutorial.monster_trapped and tutorial.impacts_heard == 1, "the burger did not wedge in the gap")
	var health: float = world._player.health
	await walk(Vector3(0.0, 0.0, Course.BLOCK_BACK - 1.0), false, 0.4)
	await wait(90)
	check(world._player.health == health, "the wedged burger hurts")
	await leave("stand still at the burger")


func fight_the_burger_early() -> void:
	await skip_to(S.MONSTER_ARRIVES)
	await until(func() -> bool: return reached(S.RUN), 300)
	for frame in 3600:
		if reached(S.OUTRO):
			break
		world._player.heal_to_full()
		world._local.sauce = maxf(world._local.sauce, 0.5)
		var monster := tutorial._monster()
		var gap := flat(monster.global_position) - monster.radius
		world.debug_aim_at(monster.global_position + Vector3.UP * 0.08 * gap)
		world.debug_set_input(Vector2(0, 1) if gap < 3.0 and world._player.global_position.z > -97.0 else Vector2.ZERO, false, gap < 5.4)
		await step()
	stop()
	check(reached(S.OUTRO), "the burger cannot be beaten before the gap")
	check(not tutorial.barricade_broken, "the crates broke without the burger")
	check(said(MayoTutorial.Say.FOUGHT_EARLY), "beating it early earned no remark")
	check(await play(S.OUTRO), "cannot walk out through the gap")
	await leave("fight the burger early")


## 틈 바로 앞에서 쓰러진 햄버거가 나가는 길을 막으면 안 된다.
func drop_the_burger_in_the_gap() -> void:
	await skip_to(S.RUN)
	var monster := tutorial._monster()
	monster.global_position = Vector3(0.0, monster.global_position.y, Course.BLOCK_FRONT + monster.radius)
	world._player.global_position = Vector3(0.0, 1.28, -90.0)
	monster.take_sauce_hit(Vector3.INF, 99999.0)
	check(await until(func() -> bool: return reached(S.OUTRO), 60), "a dead burger did not end the chase")
	await wait(150)
	check(await play(S.OUTRO), "the corpse blocks the gap")
	await leave("drop the burger in the gap")


## 쏘지 않고 보기만 해도 시간이 되면 부수고 나온다.
func leave_the_burger_stuck() -> void:
	await skip_to(S.RUN)
	check(await play(S.RUN), "cannot get through the gap")
	await walk(Vector3(-2.0, 0.0, -118.0), true)
	check(await until(func() -> bool: return reached(S.FINAL_FIGHT), 1500), "the burger stayed wedged for good")
	check(tutorial.barricade_broken and world._tutorial_course.barricade_is_broken(), "the crates are still standing")
	check(tutorial.marker_position() == Vector3.INF, "the exam points at the burger before anybody could lose it")
	check(await until(func() -> bool: return tutorial._monster().global_position.z < Course.BLOCK_BACK - 2.0, 400),
		"the burger is stuck in the broken crates at %.1v" % tutorial._monster().global_position)
	check(await until(func() -> bool: return not tutorial.fight_enemies.is_empty(), 900), "no toasts joined the exam")
	# 부서진 자리로 되돌아가도 따라온다.
	world._player.global_position = Vector3(-6.0, 1.28, -96.0)
	world._player.heal_to_full()
	check(await until(func() -> bool: return tutorial._monster().global_position.z > Course.BLOCK_FRONT + 1.0, 1200),
		"the burger cannot come back through the breach: %.1v" % tutorial._monster().global_position)
	check(await until(func() -> bool: return tutorial.marker_position().distance_to(tutorial._monster().global_position) < 3.0, 1200),
		"a long exam never points at the burger")
	await leave("leave the burger stuck")


func die_in_the_exam() -> void:
	await skip_to(S.RUN)
	await play(S.RUN)
	await play(S.TRAPPED)
	world._player.health = 15.0
	check(await until(func() -> bool: return world._player.state == MayoPlayer.State.DEAD, 1800), "the freed burger never reached the player")
	check(await until(func() -> bool: return world._player.state == MayoPlayer.State.NORMAL, 1200), "no respawn in the exam")
	await step()
	check(Course.yard_at(world._player.global_position) == Course.Yard.EXAM, "respawned outside the exam yard: %.1v" % world._player.global_position)
	check(await play(S.FINAL_FIGHT), "cannot finish the exam after a respawn")
	await leave("die in the exam")


## 박사가 말하는 노즐의 수치는 실제 노즐의 값이어야 한다.
func check_nozzle_lines() -> void:
	var parts = world.SauceParts
	check(MayoTutorial.LINES.size() == MayoTutorial.Say.size(), "%d lines for %d numbers" % [MayoTutorial.LINES.size(), MayoTutorial.Say.size()])
	check(MayoTutorial.LINES.size() - MayoTutorial.Say.NOZZLE_STANDARD == parts.Part.size(), "a nozzle has no line of its own")
	for promise: Array in [
		[parts.Part.FAN, "두 배", is_equal_approx(parts.THREE_WAY_FLOW, 2.0)],
		[parts.Part.BURST, "세 발", parts.BURST_SHOTS == 3],
		[parts.Part.ARC, "터지네", float(parts.PROJECTILES[parts.Part.ARC].blast) > 0.0],
		[parts.Part.CANNON, "4분의 1", is_equal_approx(parts.PROJECTILES[parts.Part.CANNON].cost, 0.25)],
		[parts.Part.SNIPER, "세 놈", parts.SNIPER_PIERCE == 3],
	]:
		var line: String = MayoTutorial.LINES[MayoTutorial.Say.NOZZLE_STANDARD + promise[0]][0]
		check(promise[1] in line and promise[2], "the doctor is wrong about part %d: %s" % [promise[0], line])


## 졸업 마당의 부품은 [E]로 끼우고, 끼울 때마다 박사가 그 노즐을 설명하며, 통이 다시 차서 허수아비를
## 쏴 볼 수 있다.
func try_the_parts() -> void:
	await skip_to(S.OUTRO)
	check_nozzle_lines()
	var rack: Node3D = world._sauce_part_racks[0]
	for part in [world.SauceParts.Part.FAN, world.SauceParts.Part.FOCUS, world.SauceParts.Part.BURST, world.SauceParts.Part.ARC,
			world.SauceParts.Part.CANNON, world.SauceParts.Part.SNIPER, world.SauceParts.Part.STANDARD, world.SauceParts.Part.FAN]:
		var at: Vector3 = rack.get_child(part).global_position
		check(await walk(Vector3(at.x, 0.0, at.z + 1.5), false, 0.25), "cannot reach part %d" % part)
		world.debug_aim_at(at)
		await wait(3)
		world._local.sauce = 0.3
		await press("interact")
		check(world._local.sauce_part == part, "[E] did not fit part %d" % part)
		check(await until(func() -> bool: return tutorial.current_line_id() == MayoTutorial.Say.NOZZLE_STANDARD + part, 4), "the doctor did not explain part %d" % part)
		check(world._local.sauce > 0.97, "the bottle was not filled for part %d" % part)
		var target := tutorial._target_enemy()
		world.debug_aim_at(target.global_position + Vector3.UP * 0.6)
		world.debug_set_input(Vector2.ZERO, false, true)
		await until(func() -> bool: return target.health < target.max_health, 180)
		stop()
		check(target.health < target.max_health, "part %d cannot reach the scarecrow behind the table" % part)
		await wait(100)
	check(seen_lines.count(MayoTutorial.Say.NOZZLE_FAN) == 2, "fitting a nozzle again earned no remark")
	check(seen_lines.count(MayoTutorial.Say.GIFT) <= 1, "the doctor kept asking while the nozzles were being tried")
	# 수료증은 가만히 두어도 닫힌다.
	await walk(Vector3(Course.EXIT_DOOR.x, 0.0, Course.FINISH_Z - 0.6), false, 0.4, 900,
		func() -> bool: return tutorial.certificate_open)
	check(await until(func() -> bool: return tutorial.certificate_open, 60), "no certificate at the exit door")
	check(not tutorial.allows_firing(1), "the bottle still fires behind the certificate")
	await wait(2)
	check(world._tutorial_hud._certificate.size == root.get_visible_rect().size, "the certificate does not dim the screen behind it")
	check(await until(func() -> bool: return tutorial.is_complete(), 1500), "the certificate never closes by itself")
	await leave("try the parts")
