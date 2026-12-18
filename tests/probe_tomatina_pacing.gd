extends SceneTree

## 토마티나 거리 소환의 완급(`TomatinaSpawner`, 2026-12-18). 판단(`_pace_rate`)만 직접 부르므로 그동안
## 세상의 시간은 흐르지 않는다.
## - 거리는 몰아침으로 열리고, 몰아침이 끝나면 소강이 와서 소환하지 않는다.
## - 소강은 소환된 적이 `LULL_QUIET_ALIVE`마리 이하로 줄어 조용한 시간만 세고, 그래도 `LULL_MAX_SECONDS`면 끝난다.
## - 문 닫힌 대피소에서 쉬는 시간은 소강으로 치고, 몰아침은 그동안 줄지 않는다.
## - 더 앞의 구간에 처음 들어서면 새 몰아침이다. 뒤로 갔다 오는 것으로는 아니다.
## - 잔해 뚫기, 튀어나온 브루트, 포위된 승합차가 가까이 있는 동안은 몰아침/소강 시계가 멈추고 절반
##   빠르기로 소환하며, 끝나면 하던 대로 이어진다.
## - 아직 안 한 미션(서 있는 잔해, 포위된 승합차) 앞에서는 소강을 미루고(최대 `MISSION_HOLD_SECONDS`초),
##   가까이에서 미션을 끝내면 보상으로 소강이 온다(미션마다 한 번).
## - 이네스의 물건을 찾는 동안 그 구간에서는 소강 없이 예전 빠르기로 소환한다.
## - 광장(발전기 전)에는 몰아침도 소강도 없다.
## - 몰아침이 완급이 없던 때보다 빨라서, 몰아침과 소강을 한 바퀴 돌아도 소환 수가 예전보다 적지 않다.
## - 앞선 사람이 구간을 얼마나 왔는지(`leg_progress`)는 그 구간 길의 몇 분의 몇인가이다.

const TICK := 0.1
const SURGE := TomatinaSpawner.Pace.SURGE
const LULL := TomatinaSpawner.Pace.LULL

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.05


func _put(player: MayoPlayer, leg: int, fraction: float) -> void:
	var pose := TomatinaMap._route_pose(leg, fraction)
	player.global_position = TomatinaMap.at_cell(pose[0]) + Vector3.UP * 1.28
	player.velocity = Vector3.ZERO


## 판단을 `seconds`만큼 `TICK`씩 부르고, 소환 시계가 간 시간(초)을 돌려준다: 몰아침이면 `seconds`,
## 소강이면 0, 이벤트 중이면 그 절반.
func _step(spawner: TomatinaSpawner, seconds: float, section: int, players: Array) -> float:
	var clock := 0.0
	for tick in roundi(seconds / TICK):
		clock += spawner._pace_rate(TICK, section, players) * TICK
	return clock


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	var spawner: TomatinaSpawner = world._spawner
	var player: MayoPlayer = world._local.player
	var players: Array = [player]
	var gate: TomatinaRubbleGate = world._rubble_gate
	var rescue: TomatinaTruckRescue = world._truck_rescue
	_check(spawner != null and gate != null and gate.prop != null and rescue != null
		and not rescue.vans.is_empty() and not world._street_breakouts.is_empty(),
		"stage 2 is missing its spawner or its events")
	if not failures.is_empty():
		_finish()
		return
	# 이벤트도 미션도 없는 데서 시작한다: 승합차는 모두 풀어 두고(뒤에서 하나씩 다시 포위한다), 잔해는
	# 무너져 이미 센 것으로 둔다(잔해 미션은 뒤에서 따로 본다).
	var van_states: Array[int] = []
	for van: Dictionary in rescue.vans:
		van_states.push_back(int(van["state"]))
		van["state"] = TomatinaTruckRescue.State.CLEARED
	var gate_state := gate.state
	gate.state = TomatinaRubbleGate.State.DONE
	spawner.reset()
	spawner._gate_done = true
	_put(player, 0, 0.3)
	_check(not spawner._event_active(players) and not spawner._mission_ahead(players),
		"an event or a mission is live with all of them put out")

	# 거리는 몰아침으로 열리고, 몰아침이 끝나면 소강이 온다.
	var clock := _step(spawner, TomatinaSpawner.SURGE_SECONDS - 0.5, 0, players)
	_check(_near(clock, TomatinaSpawner.SURGE_SECONDS - 0.5) and spawner._pace == SURGE
		and spawner._pace_section == 0, "the street does not open with a surge (%.1f s summoned)" % clock)
	clock = _step(spawner, 1.0, 0, players)
	_check(spawner._pace == LULL and clock < 0.65, "no lull came after the surge (%.1f s)" % clock)
	clock = _step(spawner, TomatinaSpawner.LULL_SECONDS - 1.0, 0, players)
	_check(clock == 0.0 and spawner._pace == LULL, "the lull summoned (%.1f s) or ended early" % clock)
	clock = _step(spawner, 1.5, 0, players)
	_check(clock > 0.0 and spawner._pace == SURGE,
		"a quiet lull did not end after %.0f s" % TomatinaSpawner.LULL_SECONDS)

	# 소강은 소환된 적이 남아 있는 동안은 세지 않는다(멀리서 오던 것들이 아직 오는 중). 서 있는
	# 토마토를 소환된 것으로 친다.
	var crowd: Array[int] = []
	for van: Dictionary in rescue.vans:
		for index: int in van["ring"]:
			var enemy: MayoEnemy = world._enemies[index]
			if crowd.size() <= TomatinaSpawner.LULL_QUIET_ALIVE and enemy.is_alive():
				crowd.push_back(index)
	_check(crowd.size() == TomatinaSpawner.LULL_QUIET_ALIVE + 1, "too few standing grunts to stand in for summoned ones")
	spawner._spawned.append_array(crowd)
	spawner._begin_lull()
	var held := TomatinaSpawner.LULL_MAX_SECONDS - 5.0
	_check(held > TomatinaSpawner.LULL_SECONDS + 1.0, "the longest lull is too close to a quiet one to tell them apart")
	clock = _step(spawner, held, 0, players)
	_check(clock == 0.0 and spawner._pace == LULL
		and is_equal_approx(spawner._pace_left, TomatinaSpawner.LULL_SECONDS),
		"the lull counted down while %d summoned were still about" % crowd.size())
	clock = _step(spawner, 6.0, 0, players)
	_check(clock > 0.0 and spawner._pace == SURGE, "a lull nobody made quiet did not end at its longest")
	# 셋까지는 조용한 것으로 친다.
	spawner._spawned.erase(crowd[0])
	spawner._begin_lull()
	clock = _step(spawner, TomatinaSpawner.LULL_SECONDS + 0.5, 0, players)
	_check(clock > 0.0 and spawner._pace == SURGE,
		"%d summoned still about kept the lull from counting" % TomatinaSpawner.LULL_QUIET_ALIVE)

	# 문 닫힌 대피소에서 쉬는 시간은 남은 적이 있어도 소강으로 친다. 몰아침은 그동안 줄지 않는다.
	spawner._spawned.push_back(crowd[0])
	spawner._begin_lull()
	clock = _step(spawner, TomatinaSpawner.LULL_SECONDS + 0.5, -1, players)
	_check(clock == 0.0 and spawner._pace == SURGE, "resting in a shut refuge did not count as the lull")
	clock = _step(spawner, 60.0, -1, players)
	_check(clock == 0.0 and is_equal_approx(spawner._pace_left, TomatinaSpawner.SURGE_SECONDS),
		"the surge ran down while everybody rested")
	for index in crowd:
		spawner._spawned.erase(index)

	# 더 앞의 구간에 처음 들어서면 소강 중이어도 새 몰아침이다. 뒤로 갔다 오는 것으로는 아니다.
	spawner._begin_lull()
	_put(player, 1, 0.3)
	clock = _step(spawner, 1.0, 1, players)
	_check(_near(clock, 1.0) and spawner._pace == SURGE and spawner._pace_section == 1,
		"entering the next leg did not start a fresh surge (%.1f s)" % clock)
	spawner._begin_lull()
	clock = _step(spawner, 0.5, 0, players) + _step(spawner, 0.5, 1, players)
	_check(clock == 0.0 and spawner._pace == LULL, "going back a leg and returning started a fresh surge")

	# 잔해 뚫기 동안은 몰아침/소강 시계가 멈추고 절반 빠르기로 소환한다. 잔해가 무너지면 하던 대로.
	var half := TomatinaSpawner.EVENT_PACE
	spawner._begin_surge()
	gate.state = TomatinaRubbleGate.State.ACTIVE
	clock = _step(spawner, 10.0, 1, players)
	_check(_near(clock, 10.0 * half) and spawner._event_on
		and is_equal_approx(spawner._pace_left, TomatinaSpawner.SURGE_SECONDS),
		"breaking the rubble heap did not halve the summoning with the surge held (%.1f s in 10)" % clock)
	gate.state = TomatinaRubbleGate.State.DONE
	clock = _step(spawner, 1.0, 1, players)
	_check(_near(clock, 1.0) and not spawner._event_on and spawner._pace == SURGE,
		"the surge did not go on after the rubble heap broke (%.1f s)" % clock)
	# 소강 중에 벌어진 이벤트도 절반 빠르기이고, 끝나면 남은 소강이 이어진다.
	spawner._begin_lull()
	clock = _step(spawner, 2.0, 1, players)
	var lull_left := spawner._pace_left
	gate.state = TomatinaRubbleGate.State.ACTIVE
	clock = _step(spawner, 5.0, 1, players)
	_check(_near(clock, 5.0 * half) and is_equal_approx(spawner._pace_left, lull_left),
		"an event in a lull did not summon at half pace with the lull held (%.1f s in 5)" % clock)
	gate.state = TomatinaRubbleGate.State.DONE
	clock = _step(spawner, 1.0, 1, players)
	_check(clock == 0.0 and spawner._pace == LULL, "the lull did not go on after an event in it")

	# 셔터나 트럭에서 튀어나온(튀어나오려 덜컹대는) 브루트가 가까이 살아 있는 동안도 그렇다.
	var breakout = world._street_breakouts[0]
	var brute: MayoEnemy = breakout.enemy
	_check(is_instance_valid(brute) and brute.is_alive(), "the first street breakout has no brute")
	if is_instance_valid(brute):
		spawner._begin_surge()
		player.global_position = brute.global_position + Vector3(TomatinaSpawner.EVENT_REACH - 5.0, 0.0, 0.0)
		_check(not spawner._event_active(players), "a brute still waiting behind its shutter is an event")
		breakout.windup = 0.3
		_check(spawner._event_active(players), "a brute rattling its shutter is not an event")
		breakout.windup = 0.0
		breakout.opened = true
		clock = _step(spawner, 5.0, 1, players)
		_check(_near(clock, 5.0 * half) and spawner._event_on,
			"a brute that broke out nearby did not halve the summoning (%.1f s in 5)" % clock)
		brute.set_meta(&"tomatina_suspended", true)
		_check(not spawner._event_active(players), "a brute in a sector nobody is in is an event")
		brute.remove_meta(&"tomatina_suspended")
		player.global_position = brute.global_position + Vector3(TomatinaSpawner.EVENT_REACH + 5.0, 0.0, 0.0)
		clock = _step(spawner, 1.0, 1, players)
		_check(_near(clock, 1.0) and not spawner._event_on and spawner._pace == SURGE,
			"leaving the brute behind did not bring the surge back (%.1f s)" % clock)
		breakout.opened = false

	# 둘레에 토마토가 선 승합차가 가까이 있는 동안도 그렇다. 멀리 있는 포위는 아니다.
	var van: Dictionary = rescue.vans[0]
	var van_at: Vector3 = van["at"]
	spawner._begin_surge()
	van["state"] = TomatinaTruckRescue.State.SIEGED
	player.global_position = van_at + Vector3(0.0, 0.0, TomatinaSpawner.EVENT_REACH - 5.0)
	clock = _step(spawner, 5.0, 2, players)
	_check(_near(clock, 5.0 * half) and spawner._event_on,
		"a besieged van nearby did not halve the summoning (%.1f s in 5)" % clock)
	van["state"] = TomatinaTruckRescue.State.CLEARED
	clock = _step(spawner, 1.0, 2, players)
	_check(_near(clock, 1.0) and not spawner._event_on and spawner._pace == SURGE,
		"the surge did not go on after the van was freed (%.1f s)" % clock)
	van["state"] = TomatinaTruckRescue.State.SIEGED
	player.global_position = van_at + Vector3(0.0, 0.0, TomatinaSpawner.EVENT_REACH + 5.0)
	_check(not spawner._event_active(players), "a besieged van out of reach is an event")

	# 아직 안 한 미션 앞에서는 소강을 미룬다: 포위된 승합차가 `MISSION_LEAD` 안이면(아직 미션 중은
	# 아닌 거리) 몰아침이 끝나도 이어지고, `MISSION_HOLD_SECONDS`초를 더 넘기면 소강이 온다.
	var lead := (TomatinaSpawner.EVENT_REACH + TomatinaSpawner.MISSION_LEAD) * 0.5
	player.global_position = van_at + Vector3(0.0, 0.0, lead)
	_check(spawner._mission_ahead(players) and not spawner._event_active(players),
		"a besieged van %.0f m off is not a mission ahead" % lead)
	spawner._begin_surge()
	spawner._pace_left = 0.5
	clock = _step(spawner, 5.0, 2, players)
	_check(_near(clock, 5.0) and spawner._pace == SURGE, "the surge ended in a lull right before a mission (%.1f s)" % clock)
	clock = _step(spawner, TomatinaSpawner.MISSION_HOLD_SECONDS, 2, players)
	_check(spawner._pace == LULL, "the surge before a mission that nobody starts never ended")
	# 미션이 멀면 소강은 제때 온다.
	player.global_position = van_at + Vector3(0.0, 0.0, TomatinaSpawner.MISSION_LEAD + 10.0)
	spawner._begin_surge()
	spawner._pace_left = 0.5
	clock = _step(spawner, 1.0, 2, players)
	_check(spawner._pace == LULL and clock < 0.65, "the lull was put off with no mission near (%.1f s)" % clock)
	van["state"] = TomatinaTruckRescue.State.CLEARED
	# 서 있는 잔해도 미션이다.
	gate.state = TomatinaRubbleGate.State.WAITING
	player.global_position = gate.prop.global_position + Vector3(lead, 0.0, 0.0)
	_check(spawner._mission_ahead(players), "a standing rubble heap %.0f m off is not a mission ahead" % lead)
	gate.state = TomatinaRubbleGate.State.DONE

	# 미션을 끝내면 보상으로 소강이 온다. 아무도 가까이 없을 때 끝난 것은 아니고, 미션마다 한 번만.
	var other: Dictionary = rescue.vans[1]
	var other_at: Vector3 = other["at"]
	spawner._begin_surge()
	player.global_position = other_at + Vector3(0.0, 0.0, TomatinaSpawner.MISSION_LEAD + 40.0)
	other["state"] = TomatinaTruckRescue.State.RESCUED
	clock = _step(spawner, 1.0, 2, players)
	_check(spawner._pace == SURGE and (spawner._vans_done & 2) != 0,
		"a van freed with nobody near gave a lull, or was not counted")
	player.global_position = van_at + Vector3(0.0, 0.0, 10.0)
	van["state"] = TomatinaTruckRescue.State.RESCUED
	clock = _step(spawner, 1.0, 2, players)
	_check(clock == 0.0 and spawner._pace == LULL, "freeing a van's people gave no lull (%.1f s)" % clock)
	spawner._begin_surge()
	clock = _step(spawner, 1.0, 2, players)
	_check(_near(clock, 1.0) and spawner._pace == SURGE, "a van already freed gave a lull again")
	spawner._gate_done = false
	player.global_position = gate.prop.global_position + Vector3(10.0, 0.0, 0.0)
	spawner._begin_surge()
	clock = _step(spawner, 1.0, 0, players)
	_check(clock == 0.0 and spawner._pace == LULL and spawner._gate_done,
		"breaking the rubble heap gave no lull (%.1f s)" % clock)

	# 이네스의 물건을 찾는 동안 그 구간에서는 소강 없이 예전 빠르기로 소환한다(가방과 목걸이는 토마토가
	# 떨어뜨린다). 다른 구간은 하던 대로.
	var items = world._lost_items
	_check(is_instance_valid(items) and items.is_enabled(), "stage 2 has nobody asking for lost things")
	if is_instance_valid(items) and items.is_enabled():
		var asked: bool = items.state_asked
		_put(player, TomatinaLostItems.LEG, 0.5)
		spawner._begin_lull()
		clock = _step(spawner, 0.5, TomatinaLostItems.LEG, players)
		_check(clock == 0.0, "a lull with nobody hunting summoned (%.1f s)" % clock)
		items.state_asked = true
		clock = _step(spawner, 5.0, TomatinaLostItems.LEG, players)
		_check(_near(clock, 5.0 * TomatinaSpawner.SURGE_PACE) and spawner._pace == LULL,
			"the hunt for Inés's things went quiet in a lull (%.1f s in 5)" % clock)
		clock = _step(spawner, 1.0, TomatinaLostItems.LEG + 1, players)
		_check(clock == 0.0, "the hunt kept another leg from its lull (%.1f s)" % clock)
		items.state_asked = asked

	# 광장(발전기 전)에는 몰아침도 소강도 없다: 늘 `SECTIONS`의 광장 값으로 소환한다.
	clock = _step(spawner, 100.0, TomatinaSpawner.PLAZA_SECTION, players)
	_check(_near(clock, 100.0) and spawner._pace_section == TomatinaSpawner.PLAZA_SECTION,
		"the plaza went quiet in a lull (%.1f s summoned in 100)" % clock)

	# 몰아침이 완급이 없던 때보다 빨라서, 구간 한가운데에서 몰아침 한 번과 가장 짧은 소강 한 번 동안의
	# 소환 수가 같은 시간 동안 예전 빠르기(`SECTIONS`)로 소환했을 수보다 적지 않다.
	var cycle := TomatinaSpawner.SURGE_SECONDS + TomatinaSpawner.LULL_SECONDS
	for leg in TomatinaSpawner.PLAZA_SECTION:
		var steady: float = cycle / float(TomatinaSpawner.SECTIONS[leg]["interval"])
		var paced: float = TomatinaSpawner.SURGE_SECONDS / spawner.interval_for(leg, 0.5)
		_check(paced >= steady, "leg %d summons %.0f in a surge and a lull, fewer than the %.0f its old steady pace did" % [
			leg, paced, steady])

	# 앞선 사람이 구간을 얼마나 왔는가.
	for leg in TomatinaSpawner.PLAZA_SECTION:
		for fraction: float in [0.15, 0.5, 0.85]:
			_put(player, leg, fraction)
			var progress: float = spawner.leg_progress(players, leg)
			_check(absf(progress - fraction) < 0.1, "%d%% along leg %d reads as %.2f" % [
				roundi(fraction * 100.0), leg, progress])
	_check(is_equal_approx(spawner.leg_progress(players, TomatinaSpawner.PLAZA_SECTION), 1.0),
		"the plaza reads as part way along a leg")

	gate.state = gate_state
	for index in rescue.vans.size():
		rescue.vans[index]["state"] = van_states[index]
	_finish()


func _finish() -> void:
	print("TOMATINA_PACING_OK" if failures.is_empty() else "TOMATINA_PACING_FAILED %d" % failures.size())
	quit(0 if failures.is_empty() else 1)
