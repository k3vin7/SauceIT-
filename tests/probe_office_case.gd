extends SceneTree

# 사무실 진열장 · 물질전송기 · 통장(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
#   * 축제에서 칸에 들고 나온 물건이 진열장에 들어가고, 이름표는 감정 전이면 `???`
#   * 진열장 물건을 전송기에 올리면 10초 감정 뒤 값이 드러나고, 올린 사람이 팔지 둘지 고른다
#   * 판 돈은 통장 줄로 찍히고, 이미 감정한 것은 기다리지 않는다. 값은 처음 굴린 그대로다
#   * 통장은 마지막으로 본 뒤 찍힌 줄을 하나씩 인쇄하고, 본 줄을 저장한다(방장만)
#   * 같이하기: 팀원이 올리면 방장이 시간을 재고, 결과 화면은 올린 팀원에게만 뜬다
#   * 도전과제: 이네스의 물건 셋째를 팔면 "이네스 미안해요"를 모두의 화면이 알리고, 기록판 앞의
#     도전과제 판에 조건·진행도·보상이 보인다
#     godot --headless --path . --script tests/probe_office_case.gd

const PORT := 24871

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


## `records`: 진열장에 미리 넣어 둘 기록들. `extra`: 팀 진행에 그대로 덮어쓸 값.
func _make_app(view_name: String, money := 0, records: Array = [], extra := {}) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_case_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
	if money > 0 or not records.is_empty() or not extra.is_empty():
		var store := SauceSaveStore.new(app.save_path_override)
		var state := store.team_state()
		if money > 0:
			OfficeEconomy.add_line(state, "검사 시작 돈", money)
		for record in records:
			OfficeEconomy.put_in_case(state, record)
		state.merge(extra, true)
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
	await _stage_to_case()
	await _solo()
	await _party()
	# Let the dummy audio driver retire the last title playback before shutdown.
	await create_timer(0.15).timeout
	if failures.is_empty():
		print("SAUCE_OFFICE_CASE_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


## 토마토 축제에서 칸에 든 명품백과 이네스의 열쇠목걸이를 들고 나오면 진열장 두 칸이 찬다.
func _stage_to_case() -> void:
	var app := _make_app("StageView")
	await process_frame
	app._start_solo()
	await process_frame
	_pick(app, 2)
	await process_frame
	var office := app.current_space as OfficeLobby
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
	_check(world.case_free_slots == OfficeEconomy.CASE_SIZE, "the stage was told %d free case slots" % world.case_free_slots)
	var slots: Array = world.item_slots(1)
	slots[1] = LuxuryItems.Kind.BAG
	slots[2] = LuxuryItems.Kind.INES_KEYS
	slots[3] = 1
	app._on_stage_cleared()
	_check(await _until(func(): return app.flow == SauceApp.Flow.RESULT), "clearing the festival gave no result")
	var label := app._result_layer.find_child("RewardLabel", true, false) as Label
	_check(label != null and label.text.contains("가져온 물건 2개") and not label.text.contains("넘쳐요"),
		"the result does not count the two things carried out: %s" % (label.text if label != null else "no label"))
	_check(app.session.request_result_continue(), "the result vote failed")
	_check(await _until(func(): return app.flow == SauceApp.Flow.OFFICE), "did not return to the office")
	await process_frame
	office = app.current_space as OfficeLobby
	var case: Array = app.save_store.team.case
	_check(int(case[0].get("kind", 0)) == LuxuryItems.Kind.BAG and int(case[1].get("kind", 0)) == LuxuryItems.Kind.INES_KEYS
		and int(case[0].state) == 0 and not bool(case[1].genuine) and int(case[1].value) == 10,
		"the case holds %s" % [case.slice(0, 2)])
	_check(office._case_view != null and office._case_view.view_at(0) != null and office._case_view.view_at(1) != null
		and office._case_view.view_at(2) == null, "the shelf does not show the two things")
	_check(office._case_view.tag_at(0) == "명품백\n???" and office._case_view.tag_at(2) == OfficeDisplayCase.EMPTY_TAG,
		"the tags read %s / %s" % [office._case_view.tag_at(0), office._case_view.tag_at(2)])
	print("stage: carried bag and Inés's keys -> case slots 1-2 OK")
	await _dispose(app)


func _solo() -> void:
	var app := _make_app("SoloView", 500, [
		{"kind": LuxuryItems.Kind.BAG, "genuine": true, "value": 3000, "state": 0},
		{"kind": LuxuryItems.Kind.INES_KEYS, "genuine": false, "value": 10, "state": 0},
		{"kind": LuxuryItems.Kind.WALLET, "genuine": true, "value": 450, "state": 2},
	], {"ines_sold": 3})
	await process_frame
	app._start_solo()
	await process_frame
	_pick(app, 2)
	await process_frame
	var office := app.current_space as OfficeLobby
	var session := app.session
	_check(office._case_view.tag_at(2) == "지갑\n진품 $450", "an appraised tag reads %s" % office._case_view.tag_at(2))
	# 진열장 화면에서 명품백을 고른다: 전송기에 올라가 10초 감정이 시작된다.
	office.open_case_panel()
	_check(office.panel_kind() == "case", "the case panel did not open")
	var slot0 := office._panel_column.find_child("Slot0", true, false) as Button
	var slot3 := office._panel_column.find_child("Slot3", true, false) as Button
	_check(slot0 != null and not slot0.disabled and slot0.text.contains("명품백") and slot3 != null and slot3.disabled,
		"the case panel buttons are wrong")
	if slot0 != null:
		slot0.pressed.emit()
	_check(session.appraisal_index == 0 and session.appraisal_left == MayoNet.APPRAISAL_SECONDS
		and office.panel_kind() == "", "picking the bag did not start a 10 s appraisal")
	_check(office._transmitter.busy() and not office._transmitter.revealed()
		and office._case_view.tag_at(0) == "전송기 위", "the transmitter does not hold the bag")
	_check(office.doctor_line() == OfficeLobby.APPRAISAL_START_LINE[0], "the doctor did not start: %s" % office.doctor_line())
	_check(not session.request_appraisal(1), "a second thing went on the busy transmitter")
	_check(not session.request_appraisal_choice(true), "the bag sold before it was appraised")
	session._advance_appraisal(MayoNet.APPRAISAL_SECONDS - 0.5)
	_check(int(session.team.case[0].state) == 0, "the value showed before ten seconds")
	session._advance_appraisal(0.6)
	_check(int(session.team.case[0].state) == 2 and int(app.save_store.team.case[0].state) == 2,
		"the appraisal did not reveal and save the bag")
	_check(office._transmitter.revealed() and office._transmitter.result_text() == "진품!\n$3,000",
		"the transmitter shows %s" % office._transmitter.result_text())
	_check(office.doctor_line() == OfficeLobby.appraisal_line(session.team.case[0])[0]
		and office.doctor_line().contains("진품이야"), "the doctor's verdict: %s" % office.doctor_line())
	_check(office.panel_kind() == "appraisal", "the choice did not open for whoever put it up")
	var sell := office._panel_column.find_child("Sell", true, false) as Button
	_check(sell != null and sell.text.contains("$3,000"), "the sell button does not name the price")
	if sell != null:
		sell.pressed.emit()
	_check(session.appraisal_index == -1 and session.team_money == 3500 and (session.team.case[0] as Dictionary).is_empty(),
		"selling the bag left money $%d, slot %s" % [session.team_money, session.team.case[0]])
	var last: Dictionary = (app.save_store.team.ledger as Array).back()
	_check(str(last.text) == "명품백 판매" and int(last.amount) == 3000 and int(last.balance) == 3500,
		"the sale's bankbook line: %s" % [last])
	# 이네스의 열쇠목걸이: 가품, 박사가 투덜대고, 두면 이름표를 달고 진열장으로 돌아간다.
	_check(session.request_appraisal(1), "the keys did not go up")
	session._advance_appraisal(MayoNet.APPRAISAL_SECONDS + 0.1)
	_check(office.doctor_line().contains("열쇠목걸이라"), "the doctor on the keys: %s" % office.doctor_line())
	office._choose_appraisal(false)
	_check(session.appraisal_index == -1 and int(session.team.case[1].state) == 2 and session.team_money == 3500,
		"keeping the keys sold them or lost the tag")
	await process_frame
	_check(office._case_view.tag_at(1) == "이네스의\n열쇠목걸이\n가품 $10", "the kept keys' tag: %s" % office._case_view.tag_at(1))
	# 이미 감정한 지갑: 기다리지 않고 바로 고른다. 값은 그대로다.
	_check(session.request_appraisal(2) and session.appraisal_left == 0.0, "an appraised wallet waited again")
	_check(office.doctor_line() == OfficeLobby.APPRAISAL_KNOWN_LINE[0] and office.panel_kind() == "appraisal",
		"the doctor or the choice for the known wallet: %s" % office.doctor_line())
	_check(session.request_appraisal_choice(true) and session.team_money == 3950, "the wallet did not sell for $450")
	# 고르지 않으면 30초 뒤 진열장에 둔다.
	_check(session.request_appraisal(1), "the keys did not go up again")
	session._advance_appraisal(MayoNet.APPRAISAL_DECIDE_SECONDS + 1.0)
	_check(session.appraisal_index == -1 and not (session.team.case[1] as Dictionary).is_empty(),
		"an unanswered choice did not keep the keys")
	print("solo: appraise -> sell $3,000 / keep keys / known wallet $450 OK")
	# 통장: 마지막으로 본 뒤의 줄이 하나씩 찍히고, 본 줄이 저장된다.
	office.bank_seen = 1
	office.open_bankbook()
	_check(office.panel_kind() == "bank" and office._bank_rows.size() == 2, "the bankbook prints %d new lines" % office._bank_rows.size())
	var balance := office._panel_column.find_child("Balance", true, false) as Label
	_check(balance != null and balance.text.contains("$3,950"), "the bankbook balance: %s" % (balance.text if balance else "none"))
	_check(await _until(func(): return office._bank_printing >= office._bank_rows.size(), 240), "the new lines never printed")
	_check(app.save_store.bank_seen == 3 and office.bank_seen == 3, "the seen line was not saved: %d" % app.save_store.bank_seen)
	office.close_panel()
	office.open_bankbook()
	_check(office._bank_rows.is_empty(), "lines already seen printed again")
	office.close_panel()
	print("solo: bankbook prints the two new lines, saves seen line 3 OK")
	# 도전과제: 지갑과 가방은 이미 팔았다. 열쇠목걸이까지 팔면 "이네스 미안해요".
	office.open_achievements()
	var sorry := office._panel_column.find_child("Achievement_sorry_ines", true, false)
	var tomato := office._panel_column.find_child("Achievement_tomato_vegetable", true, false)
	_check(office.panel_kind() == "achievements" and sorry != null and tomato != null
		and (sorry.find_child("Status", true, false) as Label).text == "2 / 3"
		and tomato.find_children("*", "ProgressBar", true, false).size() == 1,
		"the achievements panel does not show the progress")
	office.close_panel()
	_check(session.request_appraisal(1) and session.request_appraisal_choice(true), "the keys did not sell")
	await process_frame
	_check((session.team.achievements as PackedStringArray).has("sorry_ines")
		and (session.team.owned as PackedStringArray).has("decor_ines_poster"), "selling all three gave no achievement")
	_check(office._announce.visible and office._announce.text.contains("이네스 미안해요")
		and office._announce.text.contains("이네스 수배 전단") and office._announce.text.contains("꾸미기 창고")
		and office.doctor_line() == OfficeLobby.ACHIEVEMENT_LINE[0],
		"the achievement was not announced: %s" % office._announce.text)
	office.open_achievements()
	sorry = office._panel_column.find_child("Achievement_sorry_ines", true, false)
	_check(sorry != null and (sorry.find_child("Status", true, false) as Label).text == "달성",
		"the panel does not mark the achievement")
	office.close_panel()
	print("solo: selling Inés's keys -> 'sorry Inés' announced, panel marks it OK")
	await _dispose(app)


func _party() -> void:
	var host := _make_app("HostView", 200, [{"kind": LuxuryItems.Kind.SHOES, "genuine": true, "value": 900, "state": 0},
		{"kind": LuxuryItems.Kind.INES_WALLET, "genuine": true, "value": 150, "state": 2}], {"ines_sold": 6})
	var guest := _make_app("GuestView")
	await process_frame
	_check(host.session.begin_host_room(PORT, "", true, SauceApp.DEFAULT_STAGE), "host could not open a room")
	await process_frame
	_pick(host, 3)
	_check(guest.session.begin_join_room("127.0.0.1", PORT, ""), "guest could not begin joining")
	_check(await _until(func(): return guest.flow == SauceApp.Flow.OFFICE), "the guest did not reach the office")
	_pick(guest, 1)
	_check(await _until(func(): return guest._character_layer == null \
		and not (guest.session.team.case[0] as Dictionary).is_empty()), "the guest did not see the team's case")
	await process_frame
	var host_office := host.current_space as OfficeLobby
	var guest_office := guest.current_space as OfficeLobby
	_check(guest_office._case_view.tag_at(0) == "신발\n???", "the guest's shelf reads %s" % guest_office._case_view.tag_at(0))
	_check(guest.session.request_appraisal(0), "the guest could not put the shoes up")
	var guest_id := guest.session.local_id()
	_check(await _until(func(): return host.session.appraisal_index == 0 and host.session.appraisal_peer == guest_id),
		"the host did not start the guest's appraisal")
	_check(await _until(func(): return guest.session.appraisal_index == 0 and guest_office._transmitter.busy() \
		and host_office._transmitter.busy()), "both transmitters do not hold the shoes")
	host.session._advance_appraisal(MayoNet.APPRAISAL_SECONDS + 0.1)
	_check(await _until(func(): return guest.session.appraisal_left == 0.0 and int(guest.session.team.case[0].state) == 2),
		"the guest was not told the shoes' value")
	_check(await _until(func(): return guest_office.panel_kind() == "appraisal"), "the choice did not open for the guest")
	_check(host_office.panel_kind() == "" and not host.session.request_appraisal_choice(true),
		"the host was offered, or made, the guest's choice")
	_check(guest_office._transmitter.result_text() == "진품!\n$900" and host_office._transmitter.result_text() == "진품!\n$900",
		"the result above the pad: guest %s, host %s" % [guest_office._transmitter.result_text(),
		host_office._transmitter.result_text()])
	guest_office._choose_appraisal(true)
	_check(await _until(func(): return host.session.team_money == 1100 and guest.session.team_money == 1100 \
		and (guest.session.team.case[0] as Dictionary).is_empty() and guest.session.appraisal_index == -1),
		"the guest's sale did not reach the team's bankbook")
	_check(host.save_store.money == 1100 and str((host.save_store.team.ledger as Array).back().text) == "신발 판매",
		"the guest's sale was not saved on the host")
	guest_office.open_bankbook()
	_check(await _until(func(): return guest_office._bank_printing >= guest_office._bank_rows.size(), 240),
		"the guest's bankbook never printed")
	_check(guest._guest_bank_seen == 2 and guest.save_store.bank_seen == 0,
		"the guest's seen line went to its own save (%d, saved %d)" % [guest._guest_bank_seen, guest.save_store.bank_seen])
	guest_office.close_panel()
	print("party: guest appraises and sells the shoes for $900 OK")
	_check(guest.session.request_appraisal(1), "the guest could not put Inés's wallet up")
	_check(await _until(func(): return guest_office.panel_kind() == "appraisal"), "the known wallet's choice did not open")
	guest_office._choose_appraisal(true)
	_check(await _until(func(): return guest_office._announce.visible and host_office._announce.visible),
		"the achievement was not announced on both screens")
	_check(guest_office._announce.text.contains("이네스 미안해요") and host_office._announce.text.contains("이네스 미안해요"),
		"the announcements read %s / %s" % [guest_office._announce.text, host_office._announce.text])
	print("party: guest sells the last Inés item -> both screens announce OK")
	guest.session.leave()
	host.session.leave()
	await _dispose(guest)
	await _dispose(host)


func _dispose(app: SauceApp) -> void:
	app._show_title()
	app._title_music.stop()
	await process_frame
	DirAccess.remove_absolute(app.save_path_override)
	app.get_parent().queue_free()
	await process_frame
