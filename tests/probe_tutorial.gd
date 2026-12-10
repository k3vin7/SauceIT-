extends SceneTree

## 튜토리얼을 처음부터 끝까지 해 보는 봇.
##
## 사람이 쓰는 입력만 쓴다: 걷기·달리기·점프, 조준과 발사, 흔들기, 그리고 [E]·[R]·[Space] 키
## 이벤트. 몸을 옮기거나 피해를 넣거나 단계를 바꾸지 않으므로, 끝까지 가면 실제로 깰 수 있다는
## 뜻이다. 재미와 난이도는 이 검사가 답하지 못한다.
##
## 다른 튜토리얼 검사와 캡처가 이 파일을 이어받아 쓴다.

const Course := preload("res://scripts/tutorial_course.gd")
const S := MayoTutorial.Stage

var failures: Array[String] = []
var world
var tutorial: MayoTutorial
var seen_stages: Array[int] = []
var seen_lines: Array[int] = []
var stage_times := {}
var verbose := true
## 미끄럼 골목을 뛰어서 건널지(넘어진다) 걸어서 건널지.
var run_in_alley := false

var _tick := 0
var _stage_tick := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.push_back(message)


## 물리 한 틱. 이동과 시점이 잠기지 않는 것은 튜토리얼 내내 지켜야 하는 약속이다.
func step() -> void:
	await physics_frame
	await process_frame
	_tick += 1
	if world == null:
		return
	check(not world._player.frozen, "player controls were frozen")
	check(tutorial.allows_looking(), "the sequence took the controls")
	check(world._healing_tomatoes.is_empty(), "a tomato appeared: they are introduced in Tomatina")
	if seen_stages.is_empty() or seen_stages.back() != tutorial.stage:
		if not seen_stages.is_empty():
			stage_times[seen_stages.back()] = float(_tick - _stage_tick) / 60.0
		check(seen_stages.is_empty() or tutorial.stage > seen_stages.back(), "the sequence went backwards")
		seen_stages.push_back(tutorial.stage)
		_stage_tick = _tick
		if verbose:
			print("%6.1fs  %-14s player=%.1v  sauce=%.2f  health=%d" % [float(_tick) / 60.0,
				stage_name(), world._player.global_position, world._local.sauce, int(world._player.health)])
		await on_stage()
	var line := tutorial.current_line_id()
	if line >= 0 and (seen_lines.is_empty() or seen_lines.back() != line):
		seen_lines.push_back(line)
		if verbose:
			print("%6.1fs      박사: %s" % [float(_tick) / 60.0, tutorial.current_line()])


## 캡처가 덮어쓴다.
func on_stage() -> void:
	pass


func stage_name() -> String:
	return MayoTutorial.Stage.keys()[tutorial.stage]


func until(condition: Callable, frames := 1800) -> bool:
	for frame in frames:
		if condition.call():
			return true
		await step()
	return condition.call()


func wait(frames: int) -> void:
	for frame in frames:
		await step()


func flat(to: Vector3) -> float:
	var at: Vector3 = world._player.global_position
	return Vector2(at.x - to.x, at.z - to.z).length()


func stop() -> void:
	world.debug_set_input(Vector2.ZERO, false, false)


## 한 점까지 곧장 걷는다. `give_up`이 참이 되면 그 자리에서 그만둔다.
func walk(at: Vector3, run := false, near := 0.3, frames := 900, give_up := Callable()) -> bool:
	for frame in frames:
		if flat(at) < near:
			stop()
			return true
		if give_up.is_valid() and give_up.call():
			stop()
			return false
		world.debug_aim_at(Vector3(at.x, world._player.global_position.y + 0.4, at.z))
		world.debug_set_input(Vector2(0, -1), run, false)
		await step()
	stop()
	return false


## 마당 사이의 문을 지나 걷는다.
func travel(at: Vector3, run := false) -> bool:
	var doorways := Course.PASSAGES.map(func(passage: Array) -> float: return passage[0])
	doorways.push_back((Course.BLOCK_FRONT + Course.BLOCK_BACK) * 0.5)
	doorways.sort()
	doorways.reverse()
	for z: float in doorways:
		var from: float = world._player.global_position.z
		if from > z and at.z < z:
			if not await walk(Vector3(0.0, 0.0, z + 2.4), run, 0.5):
				return false
			if not await walk(Vector3(0.0, 0.0, z - 2.2), run and not _slippery_ahead(z), 0.5):
				return false
	return await walk(at, run)


func _slippery_ahead(z: float) -> bool:
	return is_equal_approx(z, 8.0)


func press(action: String) -> void:
	var key := InputMap.action_get_events(action)[0].duplicate() as InputEventKey
	await press_key(key.physical_keycode)


func press_key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event)
		await step()


func take_bottle(station: int) -> void:
	var front: Dictionary = world.refill_stations()[station]
	var at: Vector3 = front.position + front.facing * 1.5
	check(await travel(Vector3(at.x, 0.0, at.z)), "cannot walk to station %d" % station)
	check(world.local_at_station(), "no prompt in front of station %d" % station)
	await press("interact")
	check(world.local_station_sauce() == world.local_sauce_kind(), "[E] did not take the bottle at station %d" % station)


func nearest_enemy(only: Array = []) -> MayoEnemy:
	var best: MayoEnemy = null
	for index in world.enemy_count():
		var enemy: MayoEnemy = world.enemy_at(index)
		if not enemy.is_alive() or enemy.undying or not only.is_empty() and not only.has(index):
			continue
		if best == null or flat(enemy.global_position) < flat(best.global_position):
			best = enemy
	return best


## 한 놈을 겨누고 쏜다. 멀면 다가가고, 너무 가까우면 물러난다.
func fight_tick(enemy: MayoEnemy, keep := 3.2) -> void:
	if enemy == null:
		stop()
		return
	var gap := flat(enemy.global_position) - enemy.radius
	world.debug_aim_at(enemy.global_position + Vector3.UP * 0.1 * gap)
	var move := Vector2.ZERO
	if gap > 4.6:
		move = Vector2(0, -1)
	elif gap < keep - 1.2:
		move = Vector2(0.35, 1)
	world.debug_set_input(move, false, gap < 5.2)


func fresh(show := true) -> void:
	verbose = show
	world = load("res://tutorial_world.tscn").instantiate()
	root.add_child(world)
	tutorial = world.tutorial()
	seen_stages.clear()
	seen_lines.clear()
	stage_times.clear()
	_tick = 0
	_stage_tick = 0
	stop()
	await step()


func close() -> void:
	world.free()
	world = null
	await process_frame


func reached(stage: int) -> bool:
	return tutorial.stage >= stage


## 한 단계를 해낸다. 거짓이면 그 단계에서 막혔다.
func play(stage: int) -> bool:
	match stage:
		S.IDLE:
			pass
		S.WALK:
			await walk(Vector3(1.4, 0.0, 46.0), false, 0.4, 600, func() -> bool: return reached(S.RUN_JUMP))
		S.RUN_JUMP:
			await walk(Vector3(2.2, 0.0, 45.0))
			for frame in 600:
				if world._player.global_position.z < Course.HURDLE_CLEARED_Z - 0.6 or reached(S.GET_SAUCE):
					break
				var z: float = world._player.global_position.z
				var jump := Course.HURDLE_Z.any(func(line: float) -> bool: return z - line < 2.6 and z - line > 1.0)
				world.debug_aim_at(Vector3(2.2, world._player.global_position.y, 30.0))
				world.debug_set_input(Vector2(0, -1), true, false, jump)
				await step()
			stop()
		S.GET_SAUCE, S.GET_MUSTARD, S.GET_KETCHUP:
			await take_bottle(tutorial._local_station())
		S.FIRST_SHOT:
			await walk(Course.TARGET_MAYO + Vector3(-1.0, 0.0, 4.0))
			for frame in 400:
				if reached(S.FIRST_FIGHT):
					break
				world.debug_aim_at(Course.TARGET_MAYO + Vector3.UP * 1.1)
				world.debug_set_input(Vector2.ZERO, false, true)
				await step()
			stop()
		S.FIRST_FIGHT, S.MUSTARD:
			for frame in 3600:
				if reached(stage + 1):
					break
				fight_tick(nearest_enemy())
				await step()
			stop()
		S.MAYO_FLOOR:
			check(await walk(Vector3(0.0, 0.0, 10.4)), "cannot reach the alley")
			check(await until(func() -> bool: return world._tutorial_course.gate_is_open(Course.Gate.ALLEY), 300), "alley gate never opened")
			if run_in_alley:
				# 달리기 키를 놓지 않으면 일어날 때마다 다시 넘어진다.
				await walk(Vector3(0.0, 0.0, -8.0), true, 0.4, 600, func() -> bool: return reached(S.GET_MUSTARD))
				check(tutorial.slip_count > 1, "running on the mayo did not trip the player")
				check(seen_lines.has(MayoTutorial.Say.SLIPPED), "the first fall earned no remark")
				check(seen_lines.has(MayoTutorial.Say.LET_GO), "nobody told the player to let go of the run key")
			await walk(Vector3(0.0, 0.0, -8.0), false, 0.4, 900, func() -> bool: return reached(S.GET_MUSTARD))
		S.KETCHUP:
			await walk(Course.TARGET_KETCHUP + Vector3(0.0, 0.0, 4.4))
			for frame in 1200:
				if reached(S.WIPE):
					break
				world.debug_aim_at(Course.TARGET_KETCHUP + Vector3.UP * 1.1)
				world.debug_set_input(Vector2.ZERO, false, tutorial._ring_left <= 0)
				await step()
			stop()
		S.WIPE:
			await wait(30)
			check(world._player.visor.painted_cell_count() > 0, "nothing on the goggles to wipe")
			await press("wipe_screen")
		S.SHAKE:
			check(await travel(Vector3(-6.9, 0.0, Course.WINDOW_Z)), "cannot reach the window")
			# 그냥 쏘면 막혀서 아무것도 나가지 않는다.
			world.debug_aim_at(Course.TARGET_WINDOW + Vector3.UP * 1.2)
			world.debug_set_input(Vector2.ZERO, false, true)
			await wait(60)
			stop()
			check(tutorial.stage == S.SHAKE and tutorial.progress == 0, "a plain squirt passed the shaking lesson")
			check(seen_lines.has(MayoTutorial.Say.SHAKE_HOW), "a clogged nozzle was not explained")
			for attempt in 6:
				if reached(S.REFILL):
					break
				world.debug_aim_at(Course.TARGET_WINDOW + Vector3.UP * 1.2)
				world.debug_input_shake = 1.0
				await wait(75)
				world.debug_input_shake = 0.0
				world.debug_set_input(Vector2.ZERO, false, true)
				await wait(80)
				stop()
				await wait(20)
		S.REFILL:
			await take_bottle(3)
		S.MONSTER_CUE:
			pass
		S.MONSTER_ARRIVES:
			world.debug_aim_at(Course.CONTAINER_AT)
		S.RUN:
			check(await walk(Vector3(0.0, 0.0, Course.BLOCK_FRONT + 2.0), true, 0.6), "cannot run to the gap")
			check(await walk(Vector3(0.0, 0.0, Course.BLOCK_BACK - 3.6), true, 0.5), "cannot get through the gap")
		S.TRAPPED:
			await walk(Vector3(0.0, 0.0, Course.BLOCK_BACK - 1.4), false, 0.4)
			for frame in 1500:
				if reached(S.FINAL_FIGHT):
					break
				var monster := tutorial._monster()
				world.debug_aim_at(monster.global_position)
				world.debug_set_input(Vector2.ZERO, false, flat(monster.global_position) < 6.2)
				await step()
			stop()
		S.FINAL_FIGHT:
			await final_fight()
		S.OUTRO:
			check(await travel(Vector3(2.6, 0.0, -138.0)), "cannot walk into the farewell yard")
			await walk(Vector3(Course.EXIT_DOOR.x, 0.0, Course.FINISH_Z - 0.6), false, 0.4, 900,
				func() -> bool: return tutorial.certificate_open)
			check(await until(func() -> bool: return tutorial.certificate_open, 60), "no certificate at the exit door")
			await on_certificate()
			await press_key(KEY_SPACE)
	var limit := {S.MONSTER_CUE: 900, S.MONSTER_ARRIVES: 600, S.RUN: 1500}.get(stage, 240) as int
	return await until(func() -> bool: return reached(stage + 1), limit)


func on_certificate() -> void:
	await wait(60)


## 물러나며 쏘고, 소스가 떨어지면 매대로 간다.
func final_fight() -> void:
	for frame in 7200:
		if reached(S.OUTRO):
			break
		if world._player.state == MayoPlayer.State.DEAD:
			stop()
			await step()
			continue
		var monster := tutorial._monster()
		var toast := nearest_enemy(Array(tutorial.fight_enemies)) if not tutorial.fight_enemies.is_empty() else null
		var foe := toast if toast != null and flat(toast.global_position) < 5.0 else monster
		if world._local.sauce < 0.08:
			var front: Dictionary = world.refill_stations()[7]
			var at: Vector3 = front.position + front.facing * 1.4
			if flat(at) > 1.0:
				world.debug_aim_at(Vector3(at.x, 1.6, at.z))
				world.debug_set_input(Vector2(0, -1), true, false)
				await step()
			else:
				stop()
				await press("interact")
			continue
		var gap := flat(foe.global_position) - foe.radius
		world.debug_aim_at(foe.global_position + Vector3.UP * 0.08 * gap)
		var move := Vector2.ZERO
		if gap > 4.8:
			move = Vector2(0, -1)
		elif gap < 3.4:
			# 벽에 몰리지 않게 마당 가운데 쪽으로 돌며 물러난다.
			var away: Vector3 = (world._player.global_position - foe.global_position) * Vector3(1, 0, 1)
			var want: Vector3 = away.normalized() + (Vector3(-1.0, 0.0, -119.0) - world._player.global_position) * Vector3(1, 0, 1) * 0.12
			var facing := Basis(Vector3.UP, world._local.aim_yaw)
			move = Vector2(want.dot(facing.x), want.dot(facing.z)).normalized()
		world.debug_set_input(move, gap < 2.2, gap < 5.4)
		await step()
	stop()


func playthrough() -> bool:
	for stage in S.COMPLETE:
		if tutorial.stage != stage:
			continue
		if not await play(stage):
			check(false, "stuck in %s at %.1v" % [stage_name(), world._player.global_position])
			return false
	return tutorial.is_complete()


func report() -> void:
	var total := 0.0
	var parts := PackedStringArray()
	for stage in stage_times:
		total += stage_times[stage]
		parts.push_back("%s %.0fs" % [MayoTutorial.Stage.keys()[stage], stage_times[stage]])
	print("total %.0fs | %s" % [total, ", ".join(parts)])
	print("slips=%d falls=%d" % [tutorial.slip_count, tutorial.fall_count])


func finish(label: String) -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print(label)
	quit(0 if failures.is_empty() else 1)


func _run() -> void:
	await fresh()
	check(world._local.sauce == 0.0 and not tutorial.has_bottle(1), "started with a bottle")
	if await playthrough():
		check(seen_stages.size() == S.size(), "a lesson was skipped: %s" % str(seen_stages))
		check(tutorial.slip_count == 0, "walking the alley tripped the player")
		check(seen_lines.has(MayoTutorial.Say.NO_SLIP), "walking the alley earned no remark")
	report()
	await close()
	# 골목을 뛰어서 건너면 넘어지지만, 막히지는 않는다.
	run_in_alley = true
	await fresh(false)
	for stage in S.GET_MUSTARD:
		if tutorial.stage == stage and not await play(stage):
			check(false, "stuck in %s after running into the alley" % stage_name())
			break
	await close()
	finish("MAYO_TUTORIAL_OK")
