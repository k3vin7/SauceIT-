extends SceneTree

## Check the live Controls at 125% UI scale, including text assembled by scripts.
const Language := preload("res://scripts/i18n/language.gd")
const Board := preload("res://scripts/texas_mission_board.gd")
const MissionHud := preload("res://scripts/mission_hud.gd")
const DISPLAY := Vector2i(1536, 864)
var failures := {}
var korean := RegEx.new()
var checked := 0
var views := 0
var app: SauceApp


class RefugeShop extends "res://scripts/mayo_prototype.gd":
	# Real shop controls and item state, no simulation or player input.
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED
		map_kind = MapKind.TEXAS_FAIR
		stage_mode = true
		_local = Shooter.new()
		_local.coins = 1100
		_texas_fair = TexasFair.new()
		_hud_layer = CanvasLayer.new()
		add_child(_hud_layer)
		_build_refuge_shop_panel()
		_refuge_shop_room = 1
		_refresh_refuge_shop()
		_refuge_shop.show()


func _initialize() -> void:
	MayoTutorial.disabled = true
	korean.compile("[가-힣ㄱ-ㅎㅏ-ㅣ]")
	call_deferred("_run")


func _check(ok: bool, text: String) -> void:
	if not ok:
		failures[Language.current + " " + text] = true


func _check_text(node: Node, raw: String, context: String) -> void:
	if raw.is_empty():
		return
	checked += 1
	if Language.current == "ko" or node.name == "Language":
		return
	var caption := raw if node.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED else node.tr(raw)
	_check(korean.search(caption) == null, "%s %s untranslated %s" % [context, node.name, caption.left(120)])


func _read(layer: Node, context: String) -> void:
	if not is_instance_valid(layer):
		_check(false, context + " failed to open")
		return
	views += 1
	var bounds := Rect2(Vector2.ZERO, DISPLAY).grow(1.0)
	for node: Control in layer.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree() or node.is_queued_for_deletion():
			continue
		if node is PanelContainer and (node.get_parent() is CenterContainer or node.name in ["ResultPanel", "OverflowPanel"]):
			_check(bounds.encloses(node.get_global_rect()), context + " offscreen panel " + str(node.get_global_rect()))
		if node is Label or node is Button or node is LineEdit:
			_check_text(node, node.text, context)
		if node is OptionButton and node.name != "Language":
			for index in node.item_count:
				_check_text(node, node.get_item_text(index), context)
		if node is LineEdit:
			_check_text(node, node.placeholder_text, context)
		if node is TabContainer and node.tabs_visible:
			for index in node.get_tab_count():
				_check_text(node, node.get_tab_title(index), context)
		if node is ScrollContainer and node.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			for child in node.get_children():
				if child is Control and child.visible:
					_check(child.size.x <= node.size.x + 1, "%s clipped scroll content %.0f/%.0f" % [
						context, child.size.x, node.size.x])
		_check_text(node, node.tooltip_text, context)
		_check_text(node, node.accessibility_name, context)


func _settle() -> void:
	await process_frame
	await process_frame


func _check_results() -> void:
	var stage := StageRegistry.display_name("stage_3")
	var report := {"seconds": 581, "players": [{"seat": 0, "kills": 61}, {"seat": 1, "rescues": 3}]}
	var reward := {"saved": true, "tomatoes": 27, "items": 4, "overflow": 2, "achievements": ["sorry_ines"]}
	for code in Language.NAMES:
		Language.apply(code)
		app._show_loading(Language.t("%s 로딩 중…\n모든 참가자를 기다립니다.") % Language.t(stage))
		await _settle()
		_read(app._loading_layer, "loading")
		app._on_result_ready({"players": 2, "stage": stage, "residents": [3, 4],
			"statistics": report, "reward": reward})
		app._result_reveal_tween.kill()
		var tabs := app._result_layer.find_children("*", "TabContainer", true, false)[0] as TabContainer
		for tab in tabs.get_tab_count():
			app._reveal_stat(tabs, tab)
			await _settle()
			_read(app._result_layer, "result " + str(tab))
		app._finish_stat_reveal()
		await _settle()
		_read(app._result_layer, "result vote")
		var net := app.session
		for i in 14:
			var kind := LuxuryItems.LUXURY[i % 6] if i < 11 else LuxuryItems.INES[i - 11]
			net.overflow_cards.append({"kind": kind, "genuine": i % 2 == 0, "state": i % 3,
				"value": 2200, "new": i >= 10})
		net.overflow_left = 30
		net.overflow_stage = 1
		net.overflow_send = 4
		app._on_overflow_changed()
		await _settle()
		_read(app._result_layer, "truck vote")
		net.overflow_stage = 2
		net.overflow_sent = PackedInt32Array([0, 2, 10, 13])
		app._on_overflow_changed()
		await _settle()
		_read(app._result_layer, "truck result")
		net.overflow_stage = 0
		net.overflow_cards.clear()
		net.overflow_sent.clear()
		app._clear_all_ui()
		await _settle()


func _check_tracker(hud: MissionHud, fair: Board.Fair) -> void:
	const Task := Board.Fair.Objectives
	fair.stream_sectors = true
	var original_height := 0.
	# [reported, awaiting, tracking, in sector, mechanism bits]
	for state in [[0, -1, 0, 0, 0], [2, -1, 0, 0, 0], [0, -1, 2, 0, 0],
			[0, -1, 1, 0, 1], [0, -1, 3, 0, 4], [0, -1, 0, 2, Task.OPEN],
			[0, 0, 0, 0, 0], [0, 1, 0, 2, 0], [0, 2, 0, 0, 0],
			[7, -1, 0, 0, 0], [7, -1, 4, 0, Task.RADIO | Task.BAR],
			[7, -1, 0, 4, 0], [7, -1, 0, 4, Task.RADIO | 3 * Task.BAR]]:
		fair.missions = state[0]
		fair.pending_mission = state[1]
		fair.tracked_sector = state[2]
		fair.active_sector = state[3]
		fair.objectives.bits = state[4]
		hud.show_fair(fair)
		await _settle()
		_read(hud, "mission HUD")
		var expected := fair.objective_text()
		var shown := PackedStringArray()
		var bottom := 0.
		for label: Label in hud.get_children():
			if not label.visible:
				continue
			shown.append(label.text)
			_check(hud.get_global_rect().encloses(label.get_global_rect()) and label.position.y >= bottom,
				"overlapping mission HUD " + label.text)
			_check(label.get_line_count() == label.get_visible_line_count(), "clipped HUD " + label.text)
			bottom = label.get_rect().end.y
		_check(hud.visible and "\n".join(shown) == expected and hud.size.x <= MissionHud.MAX_WIDTH
			and hud.size.y <= DISPLAY.y * .32, "stale or oversized HUD " + expected)
		if fair.pending_mission >= 0 and expected.contains("[E]"):
			_check(hud.rows[1].get_line_count() == 1, "report key wrapped away from the action " + expected)
		if state == [0, -1, 0, 0, 0]:
			original_height = hud.size.y
			_check(hud._destinations == PackedInt32Array([1, 2, 3]), "wrong destination numbers")
		if state == [2, -1, 0, 0, 0]:
			_check(hud.size.y < original_height and hud._destinations == PackedInt32Array([1, 3]),
				"finished mission renumbered remaining destinations or left an empty row")
		if state == [0, -1, 2, 0, 0]:
			_check(hud._destinations.is_empty() and hud.rows[1].get_theme_font_size("font_size")
				> hud.rows[0].get_theme_font_size("font_size"), "action lost emphasis after tracking")
			_check(hud.size.x == maxf(hud.title.get_rect().end.x,
				maxf(hud.rows[0].get_rect().end.x, hud.rows[1].get_rect().end.x)),
				"tracked objective kept blank space from the destination list")
	# Walk each lamp from unfilled to three coats in every language.
	fair.active_sector = 1
	fair.missions = 0
	fair.tracked_sector = 0
	fair.pending_mission = -1
	for step: int in [0, 3 << Task.WHEEL_SHIFT, Task.CARRIED]:
		fair.objectives.bits = step
		hud.show_fair(fair, true)
		await _settle()
		_read(hud, "missing wheel")
		var instructions := Task.briefing(1, step)
		_check(hud._station == Task.SOCKET and hud._level == -1 and hud.text.ends_with(instructions.hint)
			and hud.rows[0].text.contains(Language.t(Task.Waterworks.STATIONS[Task.SOCKET]))
			and hud.rows[0].get_line_count() == 1 and hud.rows[1].get_line_count() == 1
			and hud.rows[0].get_rect().end.y <= hud.rows[1].position.y,
			"incorrect or wrapped valve hint " + instructions.hint)
	for index in Task.VALVE_COUNT:
		var meter_width := 0.
		for level in Task.Waterworks.COATS:
			fair.objectives.bits = Task.INSTALLED | ((1 << index) - 1) | (level * Task.OIL_UNIT << (index * 2))
			hud.show_fair(fair)
			await _settle()
			_read(hud, "water tracker")
			var row := hud.rows[0]
			if level == 0:
				meter_width = row.size.x
			_check(hud._station == index and hud._level == level and row.size.x == meter_width
				and row.text == Task.valve_caption(index, level), "stale or moving valve meter")
			_check(row.get_line_count() == row.get_visible_line_count() and hud.size.x <= MissionHud.MAX_WIDTH
				and hud.size.y <= DISPLAY.y * .32 and row.get_rect().end.y + 8. <= hud.rows[1].position.y,
				"overlapping water tracker " + row.text)
	fair.pending_mission = 0
	hud.show_fair(fair)
	_check(hud._station == -1 and not hud.is_processing(), "valve meter survived report")
	fair.pending_mission = -1
	hud.present(Language.t("목표 · 남은 적 %d명 처치") % 120)
	await _settle()
	_check(hud.title.text == Language.t("임무 목표") and hud.rows[0].text.contains("120")
		and hud.rows[0].get_line_count() == hud.rows[0].get_visible_line_count(), "generic mission HUD")
	fair.stream_sectors = false
	fair.missions = 0
	fair.tracked_sector = 0
	fair.active_sector = 0
	fair.objectives.bits = 0


func _check_board(shop: RefugeShop) -> void:
	var fair := shop._texas_fair
	const Task := Board.Fair.Objectives
	fair.objectives = Task.new()
	fair.add_child(fair.objectives)
	fair.objectives.fair = fair
	var board := Board.new()
	shop._hud_layer.add_child(board)
	board.open(fair)
	var hud := MissionHud.new()
	shop._hud_layer.add_child(hud)
	for code in Language.NAMES:
		Language.apply(code)
		await _check_tracker(hud, fair)
		hud.hide()
		await _settle()
		_check(board.heading.text == Language.t("텍사스 작전판"), "board title did not refresh")
		_check(board.shelter.text == Language.t(Board.Fair.SECTORS.NAMES[0]), "shelter caption did not refresh")
		_check(board.entrance.text == Language.t("입구"), "entrance caption did not refresh")
		var labels: Array[Rect2] = [board.chart._shelter, board.chart._entrance]
		for label_rect in labels:
			_check(Rect2(Vector2.ZERO, board.chart.size).encloses(label_rect), "marker outside Texas map")
		for zone in board.zones:
			var rect := zone.get_rect()
			_check(Rect2(Vector2.ZERO, board.chart.size).encloses(rect), zone.text + " off the map")
			for other in labels:
				_check(not other.intersects(rect), zone.text + " overlaps another map label")
			labels.append(rect)
		for sector in range(1, 5):
			board.select(sector)
			await _settle()
			var context := "mission board %d" % sector
			_read(board, context)
			_check(board.issue.text == Language.t(Board.Fair.Objectives.ISSUES[sector - 1]) and board.sector_name.text
				== board.zones[sector - 1].text, "stale card " + context)
			_check(board.task.text == Language.t(Board.Fair.mission_title(sector)), "stale task " + context)
			var card := Board.Fair.Objectives.briefing(sector, 0)
			_check(board._coats == card.coats, "outdated checklist lamps")
			for i in card.lines.size():
				_check(board.steps[i].visible and board.steps[i].text == card.lines[i], "stale step " + context)
			_check(board.status.visible == board.action.disabled and (not board.action.disabled
				or board.status.text == board.action.accessibility_name), "missing action status " + context)
			for node: Control in board.find_children("*", "Control", true, false):
				_check(board.get_global_rect().grow(1.).encloses(node.get_global_rect()), context + " outside screen")
				if node is Label and node.autowrap_mode != TextServer.AUTOWRAP_OFF:
					_check(node.get_visible_line_count() == node.get_line_count(), context + " clipped " + node.text)
				elif node is Label or node is Button:
					var px := node.get_theme_font_size("font_size")
					var width := node.get_theme_font("font").get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
					_check(width <= node.size.x, context + " too wide " + node.text)
		fair.missions = Board.Fair.ALL_MISSIONS
		board.refresh()
		_check(not board.action.disabled and board.count.text.ends_with("3/3"), "stale mission count")
		_read(board, "opened stadium")
		for level in [1, Task.Props.SIGNAL_BARS]:
			fair.objectives.bits = Task.RADIO | (level * Task.BAR)
			board.refresh()
			var active_text := board.steps[2 if level == Task.Props.SIGNAL_BARS else 1].text
			_check(board.report_hint.text.ends_with(active_text) and not active_text.is_empty(), "stale signal instruction")
			_check(board._text_width(board.report_hint) <= board.report_hint.size.x, "stadium footer too wide")
			_read(board, "signal %d" % level)
		fair.objectives.bits = 0
		fair.missions = 0
		fair.pending_mission = 0
		board.select(1)
		_check(board.status.visible and board.status.text == Language.t("작전판에서 완료 보고 필요")
			and board.status.get_visible_line_count() == board.status.get_line_count(), "missing report notice")
		_check(board.report_hint.text == Language.t("생존 팀원이 모두 돌아오면 작전판에서 보고하세요.")
			and board._text_width(board.report_hint) <= board.report_hint.size.x, "missing report instructions")
		_read(board, "pending report")
		fair.pending_mission = -1
		board.refresh()
	board.hide()


func _check_texas_debug(shop: RefugeShop) -> void:
	if not SauceDebug.available():
		return
	var office := app.current_space
	app.current_space = shop
	shop._texas_fair.missions = 2
	app._open_options()
	var picker := app._options_layer.find_child("Language", true, false) as OptionButton
	var tabs := app._options_layer.find_child("OptionPages", true, false) as TabContainer
	tabs.current_tab = tabs.get_tab_count() - 1
	var scroll := tabs.get_current_tab_control() as ScrollContainer
	var buttons := scroll.find_children("DebugTexasMission*", "CheckButton", true, false)
	_check(buttons.size() == Board.Fair.MISSION_COUNT, "missing Texas debug toggles")
	for i in picker.item_count:
		picker.select(i)
		picker.item_selected.emit(i)
		await _settle()
		_read(app._options_layer, "Texas debug")
		for sector in range(1, Board.Fair.MISSION_COUNT + 1):
			var button := scroll.find_child("DebugTexasMission%d" % sector, true, false) as CheckButton
			if button == null:
				_check(false, "missing debug sector %d" % sector)
				continue
			var caption := Language.t(Board.Fair.SECTORS.NAMES[sector])
			_check(button.tr(button.text) == caption and button.button_pressed == (sector == 2),
				"wrong debug mission or check mark " + caption)
			_check(button.is_visible_in_tree() and scroll.get_global_rect().grow(1).encloses(button.get_global_rect())
				and button.size.x >= button.get_combined_minimum_size().x, "clipped debug toggle " + caption)
	app._close_options()
	app.current_space = office
	await _settle()


func _check_shop(view: SubViewport) -> void:
	var shop := RefugeShop.new()
	view.add_child(shop)
	for code in Language.NAMES:
		Language.apply(code)
		await _settle()
		_read(shop._refuge_shop, "shop")
		var buttons := shop._refuge_shop_buttons
		for i in buttons.size():
			var part: Array = shop.SauceParts.CATALOG[i]
			var button := buttons[i]
			_check(button.visible and button.text.contains(Language.t(part[0]))
				and button.text.contains(Language.t(part[1])), "incomplete equipment " + part[0])
			_check(button.size.y >= button.get_combined_minimum_size().y, "short equipment row " + part[0])
		var scroll := shop._shop_list
		scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
		await _settle()
		_check(scroll.get_global_rect().grow(1).encloses(buttons.back().get_global_rect()), "last equipment inaccessible")
		scroll.scroll_vertical = 0
	shop._refuge_shop.hide()
	await _check_board(shop)
	await _check_texas_debug(shop)
	shop._texas_fair.free()
	shop.queue_free()
	await _settle()


func _check_stage_controls() -> void:
	var flow := app.flow
	var phase := app.session.session_phase
	app.flow = SauceApp.Flow.STAGE
	app.session.session_phase = MayoNet.SessionPhase.STAGE
	app._open_options_from_game()
	var back := app._options_layer.find_child("ReturnToLobby", true, false) as Button
	var picker := app._options_layer.find_child("Language", true, false) as OptionButton
	var bounds := Rect2(Vector2.ZERO, DISPLAY).grow(1.)
	for i in picker.item_count:
		picker.select(i)
		picker.item_selected.emit(i)
		await _settle()
		_read(app._options_layer, "solo menu")
		for caption in ["로비로 돌아가기", "이번 판 포기 · 확인"]:
			if caption != "로비로 돌아가기":
				back.pressed.emit()
				await _settle()
			_check(back.tr(back.text) == Language.t(caption) and back.is_visible_in_tree()
				and bounds.encloses(back.get_global_rect()) and back.size.x >= back.get_combined_minimum_size().x,
				"clipped or absent return action " + back.text)
		app._cancel_return(back)
	app._close_options()
	app.flow = flow
	app.session.session_phase = phase
	await _settle()
	for code in Language.NAMES:
		Language.apply(code)
		for stage in ["stage_1", "stage_3"]:
			var arrival := StageArrival.new()
			app.add_child(arrival)
			arrival.can_skip = true
			arrival._build_overlay(StageRegistry.display_name(stage))
			await _settle()
			_read(arrival, "arrival")
			var title := arrival.find_children("*", "Label", false, false)[0] as Label
			var skip := arrival.get_node("HoldToSkip") as Label
			var font := title.get_theme_font("font")
			var end := title.position.x + font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
			_check(skip.tr(skip.text).contains("2") and bounds.encloses(skip.get_global_rect())
				and skip.size.x >= skip.get_combined_minimum_size().x
				and end + 20. < skip.get_rect().end.x - skip.get_combined_minimum_size().x,
				"skip key hint collides with " + title.text)
			arrival.queue_free()
	await _settle()


func _run() -> void:
	var file := "res://tmp/locale_ui_%d.cfg" % Time.get_ticks_usec()
	var view := SubViewport.new()
	view.size = DISPLAY
	view.own_world_3d = true
	root.add_child(view)
	app = (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.save_path_override = file
	view.add_child(app)
	await _settle()
	app._open_options()
	_check(app._options_layer.find_child("DebugTexasMission*", true, false) == null,
		"Texas debug toggles appeared on the title screen")
	var picker := app._options_layer.find_child("Language", true, false) as OptionButton
	var tabs := app._options_layer.find_child("OptionPages", true, false) as TabContainer
	for i in picker.item_count:
		picker.select(i)
		picker.item_selected.emit(i)
		for page in tabs.get_tab_count():
			tabs.current_tab = page
			await _settle()
			_read(app._options_layer, "settings %d" % page)
		_read(app._title_layer, "title")
	app._close_options()
	await _settle()
	for code in Language.NAMES:
		Language.apply(code)
		app._open_party_panel()
		await _settle()
		_read(app._party_layer, "party")
		app._close_party_panel()
		await _settle()
	app._start_solo()
	await _settle()
	var office := app.current_space as OfficeLobby
	if office == null or not is_instance_valid(app._character_layer):
		push_error("Office or character picker missing")
		quit(1)
		return
	for code in Language.NAMES:
		Language.apply(code)
		await _settle()
		_read(app._character_layer, "characters")
	app._character_layer.call("_select", 2)
	app._character_layer.call("_confirm_pick")
	await _settle()
	app._open_options_from_game()
	picker = app._options_layer.find_child("Language", true, false)
	for i in picker.item_count:
		picker.select(i)
		picker.item_selected.emit(i)
		await _settle()
		_read(app._options_layer, "settings from pause")
	app._close_options()
	await _settle()
	for code in Language.NAMES:
		Language.apply(code)
		await _settle()
		for label: Label3D in office._room.find_children("*", "Label3D", true, false):
			_check_text(label, label.text, "office sign")
		var boards := OfficeLobby.SIGN_AREAS.duplicate()
		for flavor in 4:
			office.vending.selected = flavor
			var offer := office.vending.prompt()
			_check_text(office, offer, "milk machine")
			_check(offer.contains("$1") and offer.contains(Language.t(
				preload("res://scripts/office_drink.gd").NAMES[flavor])), "drink name or price missing")
		boards["RecordBoard/Records"] = OfficeLobby.RECORD_AREA
		for path: String in boards:
			var sign := office._room.get_node_or_null(path) as Label3D
			_check(sign != null, "missing sign " + path)
			if sign != null:
				var size := sign.get_aabb().size
				_check(size.x > 0 and size.x <= boards[path].x + .01 and size.y > 0 and size.y <= boards[path].y + .01,
					"sign outside its board %s %s" % [path, size])
		app._open_pause()
		await _settle()
		_read(app._pause_layer, "pause")
		app._close_pause()
		office.open_map()
		for stage in StageRegistry.available_ids():
			office._map_pins[stage].pressed.emit()
			await _settle()
			_read(office._map_layer, "map " + stage)
		office.close_map()
		office.open_bench()
		await _settle()
		_read(office._bench_layer, "bench")
		office.close_bench()
		for panel in ["locker", "storage", "achievements", "case_panel", "bankbook"]:
			office.call("open_" + panel)
			await _settle()
			_read(office._panel_layer, panel)
			office.close_panel()
		await _settle()
		print("UI ", code, " · ", views, " views · ", failures.size(), " issues")
	await _check_shop(view)
	await _check_stage_controls()
	await _check_results()
	Language.apply("ko")
	view.queue_free()
	await _settle()
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for problem in failures.keys().slice(0, 28):
		push_error(problem)
	print("LOCALIZATION_UI ", views, " views · ", checked, " fields · ", failures.size(), " issues")
	quit(0 if failures.is_empty() else 1)
