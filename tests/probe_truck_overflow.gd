extends SceneTree

# 돌아가는 트럭의 진열장 정리 투표(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
#   * 규칙: 후보와 보낼 수, 카드 묶음(감정 전 값은 싣지 않음), 표 다듬기, 경계 동점 뽑기,
#     진열장 다시 채우기(남은 진열장 물건은 제자리, 새 물건은 빈칸), 가품 값 판매
#   * 혼자하기: 진열장이 꽉 찬 채 물건 둘을 가져오면 결과 다음에 정리 투표가 뜨고, 둘을 골라
#     결정하면 가품 값으로 팔려 통장에 찍힌다
#   * 같이하기: 경계에서 표가 같으면 방장이 뽑고 팀원 화면의 화살표도 같은 카드에서 멈춘다.
#     결정하지 않은 사람이 있으면 20초 뒤 그때까지의 표로 정한다. 투표 중에 팀원이 나가도
#     투표를 건너뛰지 않는다
#     godot --headless --path . --script tests/probe_truck_overflow.gd

const PORT := 24881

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


func _until_seconds(condition: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await process_frame
	return condition.call()


## 진열장 10칸을 채울 기록. 4번 칸만 감정을 마쳤다.
func _full_case() -> Array:
	var records: Array = []
	for index in OfficeEconomy.CASE_SIZE:
		var kind: int = LuxuryItems.LUXURY[index % LuxuryItems.LUXURY.size()]
		var genuine := index % 3 == 0
		records.push_back({"kind": kind, "genuine": genuine,
			"value": 1000 + index * 10 if genuine else LuxuryItems.fake_price(kind), "state": 2 if index == 4 else 0})
	return records


func _make_app(view_name: String, records: Array = [], extra := {}) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_overflow_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
	if not records.is_empty():
		var store := SauceSaveStore.new(app.save_path_override)
		var state := store.team_state()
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
	_rules()
	await _solo()
	await _party()
	# Let the dummy audio driver release the title playback before shutdown.
	await create_timer(0.15).timeout
	if failures.is_empty():
		print("SAUCE_TRUCK_OVERFLOW_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _rules() -> void:
	var state := OfficeEconomy.empty_state()
	var full := _full_case()
	for record in full:
		OfficeEconomy.put_in_case(state, record)
	state.pending = [{"kind": LuxuryItems.Kind.BAG, "genuine": true, "value": 3200, "state": 0},
		{"kind": LuxuryItems.Kind.INES_KEYS, "genuine": false, "value": 10, "state": 0}]
	var cards := TruckOverflowVote.candidates(state)
	_check(cards.size() == 12 and TruckOverflowVote.send_count(cards) == 2 and int(cards[3].slot) == 3
		and int(cards[10].slot) == -1, "the candidates are not the case then the new things")
	var shown := TruckOverflowVote.unpack(TruckOverflowVote.pack(cards))
	_check(shown.size() == 12 and int(shown[10].value) == 0 and int(shown[4].value) == int(full[4].value)
		and bool(shown[10].new) and not bool(shown[0].new), "the packed cards leak a value or lose a field")
	_check(TruckOverflowVote.card_text(shown[10]) == "명품백\n진품 · ???"
		and TruckOverflowVote.card_text(shown[4]) == LuxuryItems.tag_text(full[4]),
		"card text: %s / %s" % [TruckOverflowVote.card_text(shown[10]), TruckOverflowVote.card_text(shown[4])])
	_check(TruckOverflowVote.clean_picks(PackedInt32Array([3, 3, -1, 99, 5, 7]), 12, 2) == PackedInt32Array([3, 5]),
		"picks are not cleaned")
	_check(TruckOverflowVote.tally(4, {1: PackedInt32Array([0, 1]), 2: PackedInt32Array([0, 2])})
		== PackedInt32Array([2, 1, 1, 0]), "the tally is wrong")
	var rng := RandomNumberGenerator.new()
	var plain := TruckOverflowVote.resolve(PackedInt32Array([2, 2, 0, 0]), 2, rng)
	_check(plain.sent == PackedInt32Array([0, 1]) and plain.tied.is_empty() and plain.chosen.is_empty(),
		"a clear vote drew lots: %s" % [plain])
	var seen := {}
	for seed in 40:
		rng.seed = seed
		var drawn := TruckOverflowVote.resolve(PackedInt32Array([2, 1, 1, 0]), 2, rng)
		_check(drawn.sent.has(0) and drawn.sent.size() == 2 and drawn.tied == PackedInt32Array([1, 2])
			and drawn.chosen.size() == 1 and drawn.sent.has(drawn.chosen[0]), "a boundary tie: %s" % [drawn])
		seen[drawn.chosen[0]] = true
	_check(seen.has(1) and seen.has(2), "the draw always picks the same card")
	var counts := PackedInt32Array()
	counts.resize(12)
	counts.fill(0)
	var nobody := TruckOverflowVote.resolve(counts, 2, rng)
	_check(nobody.tied.size() == 12 and nobody.chosen.size() == 2 and nobody.chosen[0] != nobody.chosen[1]
		and nobody.sent.size() == 2, "a vote nobody cast did not draw two: %s" % [nobody])
	var money_before := int(state.money)
	var earned := TruckOverflowVote.apply(state, cards, PackedInt32Array([0, 10]))
	var expect := LuxuryItems.fake_price(int(full[0].kind)) + LuxuryItems.fake_price(LuxuryItems.Kind.BAG)
	_check(earned == expect and int(state.money) == money_before + expect, "selling paid %d, not %d" % [earned, expect])
	_check(int(state.case[0].kind) == LuxuryItems.Kind.INES_KEYS and int(state.case[0].state) == 1
		and int(state.case[3].kind) == int(full[3].kind) and int(state.case[3].state) == 1
		and int(state.case[4].state) == 2 and (state.pending as Array).is_empty(),
		"the case was not refilled in place: %s" % [state.case])
	var last: Dictionary = (state.ledger as Array).back()
	_check(str(last.text) == "명품백 처분(트럭)" and int(last.amount) == 30, "the truck sale's line: %s" % [last])
	# 정리가 끝나기 전에 남은 물건은 자리가 나면 들어간다.
	var leftover := OfficeEconomy.empty_state()
	for index in 9:
		OfficeEconomy.put_in_case(leftover, full[index])
	leftover.pending = [{"kind": LuxuryItems.Kind.SHOES, "genuine": false, "value": 30, "state": 0}]
	var outcome := OfficeEconomy.apply_run(leftover, "stage_2", {"base": 500,
		"records": [{"kind": LuxuryItems.Kind.WALLET, "genuine": false, "value": 20, "state": 0}]})
	_check(int(leftover.case[9].kind) == LuxuryItems.Kind.SHOES and int(outcome.overflow) == 1
		and int(leftover.pending[0].kind) == LuxuryItems.Kind.WALLET, "an old leftover lost its turn: %s" % [outcome])
	print("rules: cards, picks, tie draw, refill in place, fake-price sale OK")


func _solo() -> void:
	# 이네스의 가방과 열쇠목걸이는 이미 팔았다: 트럭에서 지갑을 보내면 도전과제를 이룬다.
	var app := _make_app("SoloView", _full_case(), {"ines_sold": 6})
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
	_check(world.case_free_slots == 0, "a full case was told %d free slots" % world.case_free_slots)
	var slots: Array = world.item_slots(1)
	slots[1] = LuxuryItems.Kind.NECKLACE
	slots[2] = LuxuryItems.Kind.INES_WALLET
	app._on_stage_cleared()
	_check(await _until(func(): return app.flow == SauceApp.Flow.RESULT), "clearing the festival gave no result")
	var label := app._result_layer.find_child("RewardLabel", true, false) as Label
	_check(label != null and label.text.contains("진열장이 2칸 넘쳐요"),
		"the result does not warn about the overflow: %s" % (label.text if label != null else "no label"))
	var session := app.session
	_check((session.team.pending as Array).size() == 2 and session.overflow_stage == 0,
		"the room did not take the settled team, or voted early")
	var money_before: int = session.team_money
	_check(session.request_result_continue(), "the result vote failed")
	_check(await _until(func(): return session.overflow_stage == 1 and app._overflow_panel != null \
		and is_instance_valid(app._overflow_panel)), "the overflow vote did not open")
	_check(app.flow == SauceApp.Flow.RESULT and app._result_layer.find_child("ResultPanel", true, false) == null,
		"the result panel was not replaced by the vote")
	var panel := app._overflow_panel
	await process_frame
	_check(panel._cards.size() == 12 and session.overflow_send == 2, "the vote has %d cards to send %d" % [
		panel._cards.size(), session.overflow_send])
	_check(panel._cards[10].text.contains("목걸이") and panel._cards[10].text.contains("새로 가져옴")
		and panel._cards[10].text.contains("???") and not panel._cards[10].text.contains("$")
		and panel._cards[4].text.contains("$"), "the cards read: %s / %s" % [panel._cards[10].text, panel._cards[4].text])
	panel._cards[0].pressed.emit()
	panel._cards[11].pressed.emit()
	panel._cards[5].pressed.emit()
	_check(session.overflow_mine == PackedInt32Array([0, 11]) and session.overflow_counts[0] == 1
		and session.overflow_counts[5] == 0, "picking is not capped at two: %s" % [session.overflow_mine])
	panel._cards[11].pressed.emit()
	panel._cards[11].pressed.emit()
	_check(session.overflow_mine == PackedInt32Array([0, 11]), "a card could not be put back")
	_check(panel._confirm.text.contains("2/2"), "the confirm button reads %s" % panel._confirm.text)
	panel._confirm.pressed.emit()
	_check(await _until(func(): return session.overflow_stage == 2), "deciding alone did not end the vote")
	_check(session.overflow_sent == PackedInt32Array([0, 11]) and session.overflow_tied.is_empty(),
		"the vote sent %s" % [session.overflow_sent])
	await process_frame
	_check(panel.stamped(0) and panel.stamped(11) and not panel.stamped(1) and panel.arrow_card() == -1
		and panel._cards[0].text.contains("박사에게 보냄"), "the sent cards are not stamped")
	var saved: Dictionary = app.save_store.team
	var expect := LuxuryItems.fake_price(int(_full_case()[0].kind)) + LuxuryItems.fake_price(LuxuryItems.Kind.INES_WALLET)
	_check((saved.pending as Array).is_empty() and int(saved.case[0].kind) == LuxuryItems.Kind.NECKLACE
		and int(saved.case[0].state) == 1 and int(saved.money) == money_before + expect
		and str((saved.ledger as Array).back().text) == "이네스의 지갑 처분(트럭)" and int(saved.ines_sold) == 7,
		"the save after the vote: money %d (want %d), case[0] %s" % [int(saved.money), money_before + expect, saved.case[0]])
	_check(await _until_seconds(func(): return app.flow == SauceApp.Flow.OFFICE, 10.0), "did not reach the office")
	await process_frame
	office = app.current_space as OfficeLobby
	_check(office._case_view.tag_at(0).ends_with("· ???") and office._case_view.tag_at(0).begins_with("목걸이"),
		"the kept necklace's tag: %s" % office._case_view.tag_at(0))
	_check(await _until(func(): return office._announce.visible and office._announce.text.contains("이네스 미안해요")),
		"the achievement from the truck was not announced in the office")
	print("solo: full case + 2 carried -> vote, send 2 at fake price, necklace in slot 1 OK")
	await _dispose(app)


func _to_stage(host: SauceApp, guest: SauceApp) -> void:
	var host_office := host.current_space as OfficeLobby
	_check(await _until(func(): return host.session.can_start_stage(), 1800), "the party cannot set out")
	host_office.pick_stage("stage_1")
	host_office.request_start()
	_check(await _until(func() -> bool:
		return host._arrival != null and is_instance_valid(host._arrival) and host._arrival.active \
			and guest._arrival != null and is_instance_valid(guest._arrival) and guest._arrival.active, 3600),
		"both apps did not reach the arrival shot")
	host.session.request_intro_skip()
	_check(await _until(func(): return host.flow == SauceApp.Flow.STAGE and guest.flow == SauceApp.Flow.STAGE, 3600),
		"play did not begin for both")
	for _frame in 30:
		await physics_frame


func _to_vote(host: SauceApp, guest: SauceApp, cards: int) -> void:
	host._on_stage_cleared()
	_check(await _until(func(): return host.flow == SauceApp.Flow.RESULT and guest.flow == SauceApp.Flow.RESULT),
		"the result did not reach both")
	_check(host.session.request_result_continue() and guest.session.request_result_continue(), "the result votes failed")
	_check(await _until(func(): return guest.session.overflow_stage == 1 and guest.session.overflow_cards.size() == cards \
		and guest._overflow_panel != null and is_instance_valid(guest._overflow_panel) \
		and host._overflow_panel != null and is_instance_valid(host._overflow_panel)),
		"the vote did not open on both screens")


func _party() -> void:
	var host := _make_app("HostView", _full_case())
	var guest := _make_app("GuestView")
	await process_frame
	_check(host.session.begin_host_room(PORT, "", true, SauceApp.DEFAULT_STAGE), "host could not open a room")
	await process_frame
	_pick(host, 3)
	_check(guest.session.begin_join_room("127.0.0.1", PORT, ""), "guest could not begin joining")
	_check(await _until(func(): return guest.flow == SauceApp.Flow.OFFICE), "the guest did not reach the office")
	_pick(guest, 1)
	var guest_id := guest.session.local_id()
	await _to_stage(host, guest)
	var world = host.current_space
	(world.item_slots(1) as Array)[1] = LuxuryItems.Kind.SHOES
	(world.item_slots(guest_id) as Array)[3] = LuxuryItems.Kind.EARRINGS
	var money_before: int = host.save_store.money + OfficeEconomy.BASE_PAY.stage_1
	await _to_vote(host, guest, 12)
	# 방장은 0·1, 팀원은 0·2: 0은 두 표로 확정, 1과 2는 한 표씩 경계에서 같다.
	host._overflow_panel._cards[0].pressed.emit()
	host._overflow_panel._cards[1].pressed.emit()
	guest._overflow_panel._cards[0].pressed.emit()
	guest._overflow_panel._cards[2].pressed.emit()
	_check(await _until(func(): return guest.session.overflow_counts.slice(0, 4) == PackedInt32Array([2, 1, 1, 0]) \
		and host.session.overflow_counts.slice(0, 4) == PackedInt32Array([2, 1, 1, 0])),
		"the votes are not counted on both screens: %s" % [guest.session.overflow_counts])
	host._overflow_panel._confirm.pressed.emit()
	_check(await _until(func(): return guest.session.overflow_confirmed == PackedInt32Array([1])),
		"the guest was not told the host decided")
	await process_frame
	_check(host.session.overflow_stage == 1 and guest._overflow_panel._clock.text.contains("결정 1/2"),
		"the vote ended with a player still choosing: %s" % guest._overflow_panel._clock.text)
	# 팀원은 결정하지 않는다: 시간이 다 되면 그때까지의 표로 정한다.
	host.session._advance_overflow(MayoNet.OVERFLOW_SECONDS + 0.1)
	_check(host.session.overflow_stage == 2 and host.session.overflow_tied == PackedInt32Array([1, 2])
		and host.session.overflow_chosen.size() == 1 and host.session.overflow_sent.has(0),
		"the timed-out vote: sent %s, tied %s" % [host.session.overflow_sent, host.session.overflow_tied])
	var chosen: int = host.session.overflow_chosen[0]
	_check(await _until(func(): return guest.session.overflow_stage == 2 \
		and guest.session.overflow_chosen == PackedInt32Array([chosen])), "the guest was not told the draw")
	await process_frame
	var guest_panel := guest._overflow_panel
	_check(guest_panel.spinning() and guest_panel.arrow_card() in [1, 2] and not guest_panel.stamped(chosen)
		and guest_panel.stamped(0), "the guest's arrow is not spinning over the tie (%d)" % guest_panel.arrow_card())
	_check(await _until_seconds(func(): return not guest_panel.spinning(), 6.0) and guest_panel.stamped(chosen)
		and not guest_panel.stamped(3 - chosen), "the arrow did not stop on the drawn card %d" % chosen)
	var sent_value := LuxuryItems.fake_price(int(_full_case()[0].kind)) \
		+ LuxuryItems.fake_price(int(_full_case()[chosen].kind))
	_check(await _until_seconds(func(): return host.flow == SauceApp.Flow.OFFICE and guest.flow == SauceApp.Flow.OFFICE, 10.0),
		"the party did not reach the office")
	_check(await _until(func(): return guest.session.team_money == host.session.team_money \
		and not (guest.session.team.case[chosen] as Dictionary).is_empty()), "the guest was not sent the new case")
	var saved: Dictionary = host.save_store.team
	_check(int(saved.money) == money_before + sent_value and (saved.pending as Array).is_empty()
		and int(saved.case[0].kind) == LuxuryItems.Kind.SHOES and int(saved.case[chosen].kind) == LuxuryItems.Kind.EARRINGS,
		"the host's save after the draw: money %d (want %d), case %s" % [int(saved.money), money_before + sent_value,
		[saved.case[0], saved.case[chosen]]])
	_check(int(guest.session.team.case[0].kind) == LuxuryItems.Kind.SHOES and guest.save_store.money == 0,
		"the guest's case or own save is wrong")
	print("party: tie 1/2 drawn -> %d, arrow stopped there, timeout after 20 s OK" % chosen)
	# --- 두 번째 판: 투표 중에 팀원이 나가도 투표를 건너뛰지 않는다 ---------------
	await _to_stage(host, guest)
	world = host.current_space
	(world.item_slots(guest_id) as Array)[1] = LuxuryItems.Kind.CLOTHES
	await _to_vote(host, guest, 11)
	host._overflow_panel._cards[3].pressed.emit()
	host._overflow_panel._confirm.pressed.emit()
	guest.session.leave()
	_check(await _until(func(): return not host.session.seat_assignments().has(guest_id)),
		"the host never saw the guest leave")
	_check(host.flow == SauceApp.Flow.RESULT, "the guest leaving skipped the vote")
	_check(await _until(func(): return host.session.overflow_stage == 2), "the vote did not end when only deciders were left")
	_check(host.session.overflow_sent == PackedInt32Array([3]), "the vote sent %s" % [host.session.overflow_sent])
	_check(await _until_seconds(func(): return host.flow == SauceApp.Flow.OFFICE, 10.0), "the host did not reach the office")
	_check(int(host.save_store.team.case[3].kind) == LuxuryItems.Kind.CLOTHES
		and (host.save_store.team.pending as Array).is_empty(), "the clothes did not take slot 4")
	print("party: guest left mid-vote, host's decision still sent card 4 OK")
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
