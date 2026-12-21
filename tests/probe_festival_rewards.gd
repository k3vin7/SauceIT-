extends SceneTree

# 축제 보상과 사무실 경제(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`)를 확인한다.
#   * 셈: 축제별 기본 수당 + 남긴 현금이 통장으로. 토마토는 돈이 아니라 도전과제 누적으로
#   * 진열장: 가져온 물건이 진열장 10칸에 들어가고, 넘치면 트럭 정리를 기다린다
#   * 저장: 팀 진행(통장 줄·진열장·도전과제)이 저장 파일에 남고 다시 읽힌다. 예전 저장은 달러로 환산
#   * 혼자하기: 토마토 축제를 마치면 결과 화면에는 "통장에 입금됐어요"만 나오고 돈 숫자는 없다
#   * 같이하기: 방장의 팀 진행이 참가자에게 가고, 작업대 해금은 통장에서 나가며 통장에 찍힌다
#     godot --headless --path . --script tests/probe_festival_rewards.gd

const PORT := 24861

var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _until(condition: Callable, frames := 1200) -> bool:
	for _index in frames:
		if condition.call():
			return true
		await process_frame
	return false


func _make_app(view_name: String, money := 0) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_reward_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
	if money > 0:
		var store := SauceSaveStore.new(app.save_path_override)
		var state := store.team_state()
		OfficeEconomy.add_line(state, "검사 시작 돈", money)
		store.set_team_state(state)
	set_multiplayer(SceneMultiplayer.new(), NodePath("/root/%s/App" % view_name))
	viewport.add_child(app)
	return app


func _pick(app: SauceApp, index: int) -> void:
	var select: CanvasLayer = app._character_layer
	if select == null or not is_instance_valid(select):
		failures.push_back("no character select to pick %d on" % index)
		return
	select._select(index)
	select._confirm_pick()


func _run() -> void:
	_rules()
	_save_rules()
	await _solo()
	await _party()
	if failures.is_empty():
		print("SAUCE_FESTIVAL_REWARDS_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var tomatina := FestivalRewards.settle("stage_2", 3, 120, [LuxuryItems.Kind.BAG, 1, 2, LuxuryItems.Kind.WALLET], rng)
	_check(tomatina.base == 500 and tomatina.coins == 120 and tomatina.money == 620 and tomatina.tomatoes == 3,
		"a Tomatina clear is not $500 plus the leftover cash: %s" % tomatina)
	_check((tomatina.records as Array).size() == 2 and int(tomatina.records[0].kind) == LuxuryItems.Kind.BAG,
		"tomatoes and the bottle were taken for items, or the bag went missing")
	_check(FestivalRewards.settle("stage_3", 0, 0).money == 1500 and FestivalRewards.settle("stage_1", 9, 0).money == 500,
		"the base pay per festival is off")
	_check(FestivalRewards.settle("stage_2", -4, -9).money == 500, "negative tomatoes or cash changed the pay")
	_check(LuxuryItems.kind_for(0.0) == LuxuryItems.Kind.BAG and LuxuryItems.kind_for(0.999) == LuxuryItems.Kind.WALLET,
		"the luxury weights are read wrong")
	_check(LuxuryItems.money_text(1234567) == "$1,234,567" and LuxuryItems.money_text(-50) == "-$50" \
		and LuxuryItems.money_text(0) == "$0", "money is not written as dollars")
	# 이네스의 물건: 지갑만 진품($150), 가방 $20, 열쇠목걸이 $10. 굴려도 바뀌지 않는다.
	var ines_total := 0
	for kind in LuxuryItems.INES:
		var record := LuxuryItems.roll_record(kind, rng)
		_check(bool(record.genuine) == (kind == LuxuryItems.Kind.INES_WALLET), "Ines' %d is the wrong kind of real" % kind)
		ines_total += int(record.value)
	_check(ines_total == 180, "Ines' things do not sell for $180 together: %d" % ines_total)
	# 진품 값은 표의 범위 안, 가품은 가품 값.
	var genuine := 0
	for _index in 4000:
		var record := LuxuryItems.roll_record(LuxuryItems.Kind.BAG, rng)
		if record.genuine:
			genuine += 1
			_check(int(record.value) >= 2000 and int(record.value) <= 4000 and int(record.value) % 10 == 0,
				"a real bag is worth %d" % int(record.value))
		else:
			_check(int(record.value) == 30, "a fake bag is worth %d" % int(record.value))
	_check(absf(genuine / 4000.0 - 0.30) < 0.03, "bags are real %.1f%% of the time" % (genuine / 40.0))
	# 진열장: 10칸, 넘치면 기다린다. 통장 줄에는 잔액이 같이 찍힌다.
	var state := OfficeEconomy.empty_state()
	var reward := {"base": 500, "coins": 230, "tomatoes": 4, "records": []}
	for index in 12:
		reward.records.push_back({"kind": LuxuryItems.Kind.SHOES, "genuine": false, "value": 30, "state": 0})
	var outcome := OfficeEconomy.apply_run(state, "stage_2", reward)
	_check(outcome.stored == 10 and outcome.overflow == 2 and OfficeEconomy.case_free(state) == 0,
		"twelve things did not fill the case and leave two waiting: %s" % outcome)
	_check(state.money == 730 and (state.ledger as Array).size() == 2 and int(state.ledger[1].balance) == 730 \
		and str(state.ledger[0].text).contains("수당"), "the pay and the cash are not two lines in the bankbook")
	_check(int(state.clears.stage_2) == 1 and state.tomatoes == 4, "the clear or the tomatoes were not counted")
	_check((outcome.achievements as PackedStringArray).has("tomatina_participant") \
		and (state.owned as PackedStringArray).has("decor_tomato_crate"), "the first Tomatina clear gave no tomato crate")
	_check(not OfficeEconomy.spend(state, "너무 비싼 것", 731) and state.money == 730, "spending more than the balance worked")
	_check(OfficeEconomy.spend(state, "파츠", 730) and state.money == 0, "spending the whole balance failed")
	# 도전과제: 토마토 총합 10/20/50, 이네스 셋 돌려주기, 셋 다 팔기.
	state.tomatoes = 19
	var fresh := TeamAchievements.check(state, true)
	_check(fresh.has("tomato_vegetable") and fresh.has("honest_courier") and not fresh.has("tomato_addict"),
		"19 tomatoes and an honest run unlocked the wrong things: %s" % fresh)
	_check(TeamAchievements.progress(state, "walking_tomato") == Vector2i(19, 50), "the 50-tomato progress is off")
	for kind in LuxuryItems.INES:
		OfficeEconomy.sell_record(state, LuxuryItems.roll_record(kind, rng))
	_check((state.achievements as PackedStringArray).has("sorry_ines") and (state.owned as PackedStringArray).has("decor_ines_poster"),
		"selling all three of Ines' things did not unlock the poster")
	_check(state.money == 180, "Ines' things did not pay $180 into the bankbook: %d" % state.money)
	print("rules: $500/$500/$1,500 + cash, case 10 + waiting, achievements OK")


func _save_rules() -> void:
	var path := "res://tmp/sauce_it_reward_store_%d.cfg" % Time.get_ticks_usec()
	var store := SauceSaveStore.new(path)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	store.add_reward("stage_2", FestivalRewards.settle("stage_2", 2, 40, [LuxuryItems.Kind.NECKLACE], rng))
	store.add_reward("stage_2", FestivalRewards.settle("stage_2", 9, 0, [], rng))
	var again := SauceSaveStore.new(path)
	again.load_data()
	_check(again.money == 1040 and int(again.clears.get("stage_2", 0)) == 2 and int(again.team.tomatoes) == 11,
		"the reward did not survive a save and load: %d" % again.money)
	_check(int(again.team.case[0].kind) == LuxuryItems.Kind.NECKLACE and (again.team.ledger as Array).size() == 3 \
		and (again.team.achievements as PackedStringArray).has("tomato_vegetable"),
		"the case, the bankbook or the achievements were not saved")
	DirAccess.remove_absolute(path)
	# 2026-12-06 전의 저장: 돈 90코인, 전리품, 잭팟, 파츠 3 -> $1,800, 전리품·잭팟은 버림, 파츠 그대로.
	var old := ConfigFile.new()
	old.set_value("progress", "tutorial_completed", true)
	old.set_value("progress", "money", 90)
	old.set_value("progress", "jackpot", 131)
	old.set_value("progress", "trophies", PackedStringArray(["tomato_ketchup"]))
	old.set_value("progress", "clears", {"stage_2": 4})
	old.set_value("progress", "parts", 3)
	old.save(path)
	var moved := SauceSaveStore.new(path)
	moved.load_data()
	_check(moved.money == 1800 and moved.parts == 3 and int(moved.clears.get("stage_2", 0)) == 4 \
		and (moved.team.ledger as Array).size() == 1 and moved.tutorial_completed,
		"an old save was not moved over to dollars: $%d, parts %d" % [moved.money, moved.parts])
	moved.save_progress_complete()
	var reread := ConfigFile.new()
	reread.load(path)
	_check(not reread.has_section_key("progress", "jackpot") and not reread.has_section_key("progress", "trophies") \
		and not reread.has_section_key("progress", "money"), "the old keys were written back")
	DirAccess.remove_absolute(path)
	print("save: team progress saved, old 90 coins -> $1,800 OK")


func _solo() -> void:
	var app := _make_app("SoloView")
	await process_frame
	app._start_solo()
	await process_frame
	_pick(app, 2)
	await process_frame
	var office := app.current_space as OfficeLobby
	_check(app.session.team_money == 0, "a new save starts with money")
	_check(not office._info_label.text.contains("돈") and not office._info_label.text.contains("$"),
		"the office panel still shows the team's money")
	office.pick_stage("stage_2")
	office.request_start()
	_check(await _until(func(): return app.flow == SauceApp.Flow.STAGE or app.flow == SauceApp.Flow.LOADING \
		and app._arrival != null and is_instance_valid(app._arrival) and app._arrival.active, 3600),
		"the tomato festival did not load")
	app.session.request_intro_skip()
	_check(await _until(func(): return app.flow == SauceApp.Flow.STAGE, 3600), "the tomato festival did not begin")
	if app._stage_intro_active():
		app._skip_stage_intro()
	for _frame in 20:
		await physics_frame
	var world = app.current_space
	_check(world.carried_tomato_count() == 0, "a fresh player already carries tomatoes")
	var slots: Array = world.item_slots(1)
	slots[1] = 1
	slots[2] = 1
	slots[3] = 1
	_check(world.carried_tomato_count() == 3, "three tomatoes in the slots are not counted as three")
	# Force a write failure without touching an existing user file.
	app.save_store.path = app.save_path_override + ".missing/team.cfg"
	app._on_stage_cleared()
	app._on_stage_cleared()
	_check(await _until(func(): return app.flow == SauceApp.Flow.RESULT), "clearing the festival gave no result")
	var label := app._result_layer.find_child("RewardLabel", true, false) as Label
	_check(label != null and label.text.contains("저장 실패") and not label.text.contains("입금됐어요"), "false deposit")
	app.save_store.path = app.save_path_override
	var retried := false
	for button in app._result_layer.find_children("*", "Button", true, false):
		if button.text == "보상 저장 다시 시도":
			button.pressed.emit()
			retried = not button.visible
			break
	var persisted := SauceSaveStore.new(app.save_path_override)
	persisted.load_data()
	_check(retried and persisted.money == 500 and int(persisted.team.tomatoes) == 3, "duplicate or lost reward after retry")
	_check(label != null and label.text.contains("통장에 입금됐어요") and not label.text.contains("$") \
		and label.text.contains("토마토 3개") and label.text.contains("토마티나 참가자"),
		"the result does not say it went to the bankbook, or shows money: %s" % (label.text if label != null else "no label"))
	_check(app.save_store.money == 500 and int(app.save_store.team.tomatoes) == 3,
		"the reward was not saved for the host: $%d" % app.save_store.money)
	_check(app.session.request_result_continue(), "the result vote failed")
	_check(await _until(func(): return app.flow == SauceApp.Flow.OFFICE), "did not return to the office")
	await process_frame
	office = app.current_space as OfficeLobby
	var records := office._room.get_node("RecordBoard/Records") as Label3D
	_check(app.session.team_money == 500 and records.text.contains("달성  토마티나 참가자") \
		and records.text.contains("3/10  토마토는 야채") and not records.text.contains("$"),
		"the achievement board does not show the first clear and the tomato count:\n%s" % records.text)
	print("solo: 3 tomatoes -> bankbook +$500, achievement board OK\n", records.text)
	app._show_title()
	await process_frame
	DirAccess.remove_absolute(app.save_path_override)
	app.get_parent().queue_free()
	await process_frame


func _party() -> void:
	var host := _make_app("HostView", 3000)
	var guest := _make_app("GuestView")
	await process_frame
	_check(host.session.begin_host_room(PORT, "", true, SauceApp.DEFAULT_STAGE), "host could not open a room")
	await process_frame
	_pick(host, 3)
	_check(guest.session.begin_join_room("127.0.0.1", PORT, ""), "guest could not begin joining")
	_check(await _until(func(): return guest.flow == SauceApp.Flow.OFFICE), "the guest did not reach the office")
	_pick(guest, 1)
	_check(await _until(func(): return guest._character_layer == null), "the guest's character pick was not confirmed")
	_check(await _until(func(): return guest.session.team_money == 3000 \
		and (guest.session.team.ledger as Array).size() == 1), "the guest was not told the team's bankbook")
	await process_frame
	var guest_office := guest.current_space as OfficeLobby
	_check(not guest_office._info_label.text.contains("3000") and not guest_office._info_label.text.contains("3,000"),
		"the guest's office panel shows the money")
	_check(guest.save_store.money == 0, "the team's money leaked into the guest's own save")
	print("party: guest has the host's bankbook OK")
	# --- 디버그 모드: 방장이 켠 방에서만, 그 방의 누구나 통장에 넣는다 ------------------
	_check(not guest.session.debug_active() and not guest.session.request_debug_money(100),
		"debug money worked with debug mode off")
	_check(not guest.session.set_debug_mode(true) and not host.session.debug_active(),
		"a guest switched the room's debug mode on")
	_check(host.session.set_debug_mode(true), "the host could not switch debug mode on")
	_check(await _until(func(): return guest.session.debug_active()), "the guest was not told debug mode is on")
	_check(guest.session.request_debug_money(100), "the guest could not ask for debug money")
	_check(await _until(func(): return guest.session.team_money == 3100), "debug money did not add 100")
	_check(host.save_store.money == 3100 and str(host.save_store.team.ledger[-1].text) == "디버그 입금",
		"the debug money was not saved as a bankbook line")
	host.session.set_debug_mode(false)
	_check(await _until(func(): return not guest.session.debug_active()), "the guest was not told debug mode is off")
	# --- 작업대: 누구나 통장 돈으로 해금하고, 방장이 셈해 저장한다 ---
	var host_office := host.current_space as OfficeLobby
	var parts_script := preload("res://scripts/sauce_parts.gd")
	_check(host.session.team_parts == 1 and not guest.session.request_part_unlock(0) \
		and not guest.session.request_part_unlock(99), "the basic nozzle or a part that does not exist can be unlocked")
	guest_office.open_bench()
	_check(guest_office.is_bench_open() and guest_office._bench_buttons.size() == parts_script.CATALOG.size() - 1,
		"the workbench does not list every part but the basic one")
	_check(not guest_office._bench_money.text.contains("3100") and not guest_office._bench_money.text.contains("3,100"),
		"the workbench shows the balance")
	_check(guest_office.unlock_part(parts_script.Part.FAN), "the guest could not ask for an unlock")
	_check(await _until(func(): return guest.session.team_parts == 3 and host.session.team_parts == 3 \
		and guest.session.team_money == 1600), "unlocking the 3-way nozzle did not cost $1,500 for everyone")
	_check(host.save_store.parts == 3 and host.save_store.money == 1600 \
		and int(host.save_store.team.ledger[-1].amount) == -1500 \
		and str(host.save_store.team.ledger[-1].text).contains("3갈래"), "the unlock was not saved as a bankbook line")
	await process_frame
	_check(guest_office._bench_buttons[0].disabled and guest_office._bench_buttons[0].text.contains("해금됨"),
		"the workbench does not show the part as unlocked")
	var sniper_text := guest_office._bench_buttons[parts_script.Part.SNIPER - 1].text
	_check(sniper_text.contains("$4,000") and sniper_text.contains("잔액 부족") and not sniper_text.contains("1,600"),
		"a part the team cannot afford does not just say the balance is short: %s" % sniper_text)
	_check(not host.session.request_part_unlock(parts_script.Part.FAN), "a part was unlocked twice")
	_check(not host.session.request_part_unlock(parts_script.Part.SNIPER) and host.session.team_money == 1600,
		"a $4,000 part was sold for $1,600")
	_check(host.session.request_part_unlock(parts_script.Part.FOCUS) and host.session.team_money == 100,
		"the $1,500 focus nozzle could not be bought")
	var reread := SauceSaveStore.new(host.save_store.path)
	reread.load_data()
	_check(reread.parts == host.session.team_parts and reread.money == 100 and (reread.team.ledger as Array).size() == 4,
		"the unlocked parts or the bankbook did not survive a save and load")
	guest_office.close_bench()
	# --- shower booth: the curtain and the water are everybody's ---
	_check(guest_office._curtain != null and guest_office._shower_water != null, "the booth has no curtain or shower head to use")
	guest_office.toggle_prop(OfficeLobby.PROP_CURTAIN)
	host_office.toggle_prop(OfficeLobby.PROP_SHOWER)
	_check(await _until(func(): return host.session.office_props == 3 and guest.session.office_props == 3),
		"the curtain and the shower were not shared")
	_check(await _until(func(): return host_office._curtain.transform.is_equal_approx(host_office._curtain_closed)) \
		and host_office._shower_water.emitting and guest_office._shower_water.emitting,
		"the curtain did not close or the water did not run")
	var curtain := host_office._curtain
	var cloth := curtain.global_transform * curtain.get_aabb()
	var wall := host_office._room.get_node("ShowerBooth/FrontWall") as MeshInstance3D
	var jamb := wall.global_transform * wall.get_aabb()
	_check(absf(cloth.end.z - jamb.position.z) < .005
		and host_office._target_position(OfficeLobby.Target.CURTAIN).is_equal_approx(cloth.get_center()),
		"the curtain or its interaction point did not follow the wider doorway")
	guest_office.toggle_prop(OfficeLobby.PROP_SHOWER)
	_check(await _until(func(): return not host_office._shower_water.emitting), "the shower could not be turned off")
	print("party: workbench charges the bankbook, shared shower OK")
	host._show_title()
	await process_frame
	for app in [host, guest]:
		DirAccess.remove_absolute(app.save_path_override)
		app.get_parent().queue_free()
	await process_frame
