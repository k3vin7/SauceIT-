extends ColorRect
## Local briefing. Once a mission is complete, interact with the desk to report.
signal close_requested

const Fair := preload("res://scripts/texas_fair.gd")
const Lettering := preload("res://scripts/fair_lettering.gd")
const Signs := preload("res://scripts/texas_sign_art.gd")
const Chart := preload("res://scripts/texas_mission_map.gd")
const L10n := preload("res://scripts/i18n/language.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const Art := preload("res://scripts/hud_art.gd")
const SIZE := Vector2(1920, 1080)
const PAGE := Rect2(1296, 162, 555, 814)
const PHOTO := Rect2(1329, 327, 489, 173)
const INK := Color("203834")
const RUST := Color("c73f25")
const GOLD := Color("ffcf63")
const GREEN := Color("236356")
var fair: Fair
var selected := 1
var sheet := Control.new()
var chart := Chart.new()
var zones: Array[Button] = chart.zones
var shelter: Label
var entrance: Label
var heading: Label
var count: Label
var close_button: Button
var sector_name: Label
var task: Label
var issue: Label
var steps: Array[Label] = []
var action: Button
var status: Label
var instructions: Label
var report_hint: Label
var _finished: Array[bool] = []
var _coats := PackedInt32Array()


func _ready() -> void:
	name = "TexasMissionBoard"
	hide()
	color = Color(.07, .04, .03, .72)
	theme = UI.theme()
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	sheet.size = SIZE
	sheet.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sheet)
	sheet.draw.connect(_draw_sheet)
	resized.connect(_fit)
	_fit()
	heading = _label(Rect2(185, 46, 534, 80), Art.PAPER, HORIZONTAL_ALIGNMENT_LEFT, 3)
	heading.add_theme_color_override("font_shadow_color", Color("102521"))
	heading.add_theme_constant_override("shadow_offset_y", 5)
	count = _label(Rect2(1270, 55, 316, 62), GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 1)
	close_button = _button(Rect2(1622, 58, 228, 58), Color("183b37"), Color("92b1a1"))
	close_button.pressed.connect(close_requested.emit)
	chart.position = Vector2(78, 177)
	sheet.add_child(chart)
	chart.sector_pressed.connect(select)
	shelter = _label(Rect2(0, 0, 236, 51), Art.PAPER, HORIZONTAL_ALIGNMENT_CENTER, 1)
	entrance = _label(Rect2(0, 0, 186, 42), Art.PAPER, HORIZONTAL_ALIGNMENT_CENTER, 1)

	sector_name = _label(Rect2(1344, 192, 443, 43), Color("fff7da"), HORIZONTAL_ALIGNMENT_LEFT, 1)
	sector_name.rotation = -.026
	task = _label(Rect2(1326, 242, 492, 67), INK, HORIZONTAL_ALIGNMENT_LEFT, 2)
	issue = _label(Rect2(1351, 516, 468, 101), Color("73432b"), HORIZONTAL_ALIGNMENT_LEFT, 1)
	issue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	issue.add_theme_constant_override("line_spacing", 3)
	action = _button(Rect2(1329, 859, 489, 80), RUST, Color("942b17"))
	action.draw.connect(_draw_action)
	action.pressed.connect(_track)
	status = _label(Rect2(action.position + Vector2(57, 4), action.size - Vector2(75, 8)),
		Color("514734"), HORIZONTAL_ALIGNMENT_CENTER, 1)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions = _label(Rect2(124, 986, 606, 57), Art.PAPER, HORIZONTAL_ALIGNMENT_LEFT, 1)
	report_hint = _label(Rect2(740, 986, 1110, 57), Color("a4e2c9"), HORIZONTAL_ALIGNMENT_RIGHT)
	for item in [heading, count, shelter, entrance, sector_name, task, action, close_button] + zones:
		Lettering.heading(item)


func _fit() -> void:
	var factor := minf(size.x / SIZE.x, size.y / SIZE.y)
	sheet.scale = Vector2.ONE * factor
	sheet.position = ((size - SIZE * factor) * .5).round()


func _label(rect: Rect2, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT, weight := 0) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", tint)
	label.add_theme_constant_override("outline_size", weight)
	sheet.add_child(label)
	return label


func _button(rect: Rect2, tint: Color, edge: Color) -> Button:
	var button := Button.new()
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = FOCUS_NONE
	button.clip_text = true
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var color_by_state := {"normal": tint, "hover": tint.lightened(.12),
		"pressed": tint.darkened(.12), "disabled": Color("ebdfbd")}
	for state in color_by_state:
		var line := GOLD if state == "hover" else edge
		var box := UI.box(color_by_state[state], Color("bca981") if state == "disabled" else line, 8)
		box.set_border_width_all(2)
		if state == "normal" or state == "hover":
			box.shadow_color = edge.darkened(.25)
			box.shadow_size = 1
			box.shadow_offset = Vector2(0, 4)
		button.add_theme_stylebox_override(state, box)
	button.add_theme_constant_override("outline_size", 1)
	button.add_theme_color_override("font_outline_color", Color("fff6e2"))
	sheet.add_child(button)
	return button


## The printed area stays fixed across languages. Try a smaller type size
## only when the actual translation needs it, including wrapped sentences.
func _write(node: Control, caption: String, px: int, pad := 0.) -> void:
	node.set("text", caption)
	var label := node as Label
	if label and label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		# Include the actual script's ascent, line spacing and word breaks.
		label.add_theme_font_size_override("font_size", px)
		while px > 14 and label.get_visible_line_count() < label.get_line_count():
			px -= 1
			label.add_theme_font_size_override("font_size", px)
		return
	var font := node.get_theme_font("font")
	var width := node.size.x - pad
	while px > 14:
		var extent := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1., px)
		if extent.x <= width and extent.y <= node.size.y - 4.:
			break
		px -= 1
	node.add_theme_font_size_override("font_size", px)


func open(stage: Fair, sector := 0) -> void:
	fair = stage
	selected = fair.tracked_sector
	if sector >= 1 and sector <= zones.size():
		selected = sector
	elif fair.pending_mission >= 0:
		selected = fair.pending_mission + 1
	elif selected == 0:
		for id in range(1, zones.size() + 1):
			if fair.can_track_sector(id):
				selected = id
				break
	chart.hover(0)
	show()
	refresh()


func select(sector: int) -> void:
	if sector >= 1 and sector <= 4:
		selected = sector
		refresh()


func handle_key(event: InputEvent) -> void:
	# Discrete presses only. Motion events can arrive every frame while a
	# stick is deflected and would keep changing the selected briefing.
	if not event.is_pressed() or event.is_echo() or event is InputEventJoypadMotion:
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_up"):
		select(wrapi(selected - 1, 1, 5))
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_down"):
		select(wrapi(selected + 1, 1, 5))
	elif event.is_action_pressed("ui_accept"):
		_track()
	elif event is InputEventKey:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key >= KEY_1 and key <= KEY_4:
			select(key - KEY_1 + 1)


func _track() -> void:
	if not visible or not fair.can_track_sector(selected):
		return
	fair.track_sector(0 if fair.tracked_sector == selected else selected)
	close_requested.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		refresh()


func refresh() -> void:
	if not visible or not is_instance_valid(fair):
		return
	var i := selected - 1
	var total := 0
	for m in Fair.MISSION_COUNT:
		if fair.missions & (1 << m):
			total += 1
	_write(heading, L10n.t("텍사스 작전판"), 54)
	_write(count, L10n.t("완료 보고  %d/%d") % [total, Fair.MISSION_COUNT], 29)
	var key := preload("res://scripts/game_options.gd").key_label("interact", "E")
	_write(close_button, L10n.t("닫기  [%s / Esc]") % key, 23, 16)
	_write(instructions, L10n.t("구역 선택  ·  클릭 또는 1~4"), 24)
	var hint := fair.extraction_hint() if fair.missions == Fair.ALL_MISSIONS else L10n.t("생존 팀원이 모두 돌아오면 작전판에서 보고하세요.")
	_write(report_hint, hint.replace("\n", "  ·  "), 24)
	for n in zones.size():
		# Measure against the maximum plaque before sizing it to the translation.
		zones[n].size = Chart.PLAQUE_SIZE
		_write(zones[n], L10n.t(Fair.SECTORS.NAMES[n + 1]), 25, Chart.PLAQUE_PADDING)
	var bits := fair.objectives.bits if is_instance_valid(fair.objectives) else 0
	chart.update_state(selected, fair.missions, fair.pending_mission, fair.tracked_sector, bits)
	shelter.size.x = 236
	_write(shelter, L10n.t(Fair.SECTORS.NAMES[0]), 22, 10)
	shelter.size.x = _text_width(shelter) + 10
	shelter.position = chart.position + chart.place_shelter(shelter.size)
	entrance.size.x = 186
	_write(entrance, L10n.t("입구"), 22, 6)
	entrance.size.x = _text_width(entrance) + 6
	entrance.position = chart.position + chart.place_entrance(entrance.size)
	_write(sector_name, zones[i].text, 24)
	_write(task, L10n.t(Fair.mission_title(selected)), 42)
	_write(issue, L10n.t(Fair.Objectives.ISSUES[i]), 26)
	var done := i < Fair.MISSION_COUNT and (fair.missions & (1 << i)) != 0
	var stock: int = fair.objectives.stock if is_instance_valid(fair.objectives) else 0
	_show_steps(Fair.Objectives.briefing(selected, bits, done or fair.pending_mission == i, -1, stock))
	var caption := "추적 해제" if selected == fair.tracked_sector else "목표 추적"
	if done:
		caption = "보고 완료"
	elif selected == 4 and fair.missions != Fair.ALL_MISSIONS:
		caption = "잠김 · 1~3구역 완료 보고 필요"
	elif fair.pending_mission >= 0:
		caption = "작전판에서 완료 보고 필요"
	action.disabled = not fair.can_track_sector(selected)
	action.mouse_default_cursor_shape = CURSOR_ARROW if action.disabled else CURSOR_POINTING_HAND
	action.accessibility_name = L10n.t(caption)
	status.visible = action.disabled
	if action.disabled:
		# Long lock and report notices can use two lines beside the icon.
		action.text = ""
		_write(status, action.accessibility_name, 26)
	else:
		status.text = ""
		_write(action, action.accessibility_name, 30, 142)
	action.queue_redraw()
	sheet.queue_redraw()


func _show_steps(card: Fair.Objectives.Briefing) -> void:
	_finished = card.finished
	_coats = card.coats
	while steps.size() < card.lines.size():
		var step := _label(Rect2(), INK)
		Lettering.heading(step)
		step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		steps.append(step)
	var spacing := 201. / maxf(3., card.lines.size())
	for n in steps.size():
		var step := steps[n]
		step.visible = n < card.lines.size()
		if step.visible:
			step.position = Vector2(1381, 643 + spacing * n)
			step.size = Vector2(333 if selected == 1 else 438, spacing - 4.)
			_write(step, card.lines[n], 25)


func _text_width(node: Control) -> float:
	var font := node.get_theme_font("font")
	var px := node.get_theme_font_size("font_size")
	return font.get_string_size(node.get("text"), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _draw_sheet() -> void:
	_frame()
	# A second sheet turned under the briefing, with a pushpin through both.
	sheet.draw_rect(Rect2(PAGE.position + Vector2(3, 10), PAGE.size + Vector2(2, 4)), Color("12241fb8"))
	sheet.draw_set_transform(PAGE.get_center(), .022)
	sheet.draw_rect(Rect2(-PAGE.size * .5 + Vector2(-3, 5), PAGE.size), Color("e0c184"))
	sheet.draw_set_transform(Vector2.ZERO)
	sheet.draw_rect(PAGE, Color("fff7e3"))
	sheet.draw_rect(PAGE.grow(-10), Color("e9cf9e"), false, 1.)
	var pin := PAGE.position + Vector2(PAGE.size.x * .5, 8)
	sheet.draw_circle(pin + Vector2(1, 5), 19, Color("58230b45"), true, -1, true)
	sheet.draw_circle(pin, 17, Color("932b18"), true, -1, true)
	sheet.draw_circle(pin + Vector2(0, -4), 15, Color("ed5129"), true, -1, true)
	sheet.draw_circle(pin + Vector2(-6, -10), 5, Color("ffcd86"), true, -1, true)
	sheet.draw_set_transform(sector_name.position, sector_name.rotation)
	var stamp := Rect2(-15, -2, _text_width(sector_name) + 32, 47)
	sheet.draw_style_box(UI.box(RUST, Color.TRANSPARENT, 4), stamp)
	sheet.draw_rect(stamp.grow(-4), Color("fcba7977"), false, 1.)
	sheet.draw_set_transform(Vector2.ZERO)
	sheet.draw_rect(PHOTO.grow(5), Color("dec79b"))
	sheet.draw_rect(PHOTO.grow(4), Color("fffef4"))
	sheet.draw_texture_rect(chart.atlas.photos[selected - 1], PHOTO, false)
	sheet.draw_rect(PHOTO, Color("613f2277"), false, 2.)
	sheet.draw_line(Vector2(1331, 528), Vector2(1331, 606), Color("e09046"), 6)
	sheet.draw_dashed_line(Vector2(1328, 630), Vector2(1818, 630), Color("c3a671"), 2., 8.)
	for n in _finished.size():
		var at := Vector2(1348, roundf(steps[n].get_rect().get_center().y))
		if selected == 1:
			sheet.draw_texture_rect(Signs.icon(n), Rect2(at - Vector2(19, 19), Vector2(38, 38)), false)
			if not _finished[n]:
				if _coats[n] < 0:
					sheet.draw_arc(Vector2(1771, at.y), 11, 0, TAU, 16, Color("bd4426"), 4., true)
					sheet.draw_line(Vector2(1759, at.y + 12), Vector2(1783, at.y - 12), Color("bd4426"), 4., true)
					continue
				Signs.meter(sheet, Rect2(1726, at.y - 6, 90, 12), _coats[n], Fair.Objectives.Waterworks.COATS, true)
				continue
			at.x = 1771
		sheet.draw_circle(at, 15. if selected == 1 else 19., GREEN if _finished[n] else Color("f2deb1"), true, -1, true)
		if _finished[n]:
			Chart.check(sheet, at, Art.PAPER)
		else:
			Art.lettering(sheet, str(n + 1), at + Vector2(-17, 8), 22, INK, 34, HORIZONTAL_ALIGNMENT_CENTER, 0)


func _frame() -> void:
	var frame := Rect2(Vector2(22, 22), SIZE - Vector2(44, 44))
	sheet.draw_style_box(UI.box(Color("4c2c21"), Art.INK, 14), frame.grow(5))
	sheet.draw_style_box(UI.box(Color("925933"), Color("bc8051"), 9), frame)
	sheet.draw_style_box(UI.box(Color("234b44"), Color("eabd77"), 3), frame.grow(-13))
	sheet.draw_rect(frame.grow(-23), Color("69907688"), false, 1.)
	for corner in [frame.position, Vector2(frame.end.x, frame.position.y), frame.end,
			Vector2(frame.position.x, frame.end.y)]:
		var dir: Vector2 = (frame.get_center() - corner).sign()
		var point: Vector2 = corner + dir * 4
		sheet.draw_polyline(PackedVector2Array([point + Vector2(dir.x * 35, 0),
			point, point + Vector2(0, dir.y * 35)]), Color("efb65c"), 7, true)
	# Big Tex, photographed from the monument at the fair entrance.
	var badge := Vector2(116, 88)
	sheet.draw_circle(badge, 45., Color("152c2b"), true, -1., true)
	sheet.draw_circle(badge, 41., GOLD, true, -1., true)
	sheet.draw_circle(badge, 37., Color("e06a34"), true, -1., true)
	# The hat pokes out above the badge. Clip the shoulders to its lower arc.
	var outline := PackedVector2Array([Vector2(-55, 0), Vector2(-55, -62), Vector2(55, -62), Vector2(55, 0)])
	for i in 25:
		outline.append(Vector2.RIGHT.rotated(PI * i / 24.) * 37.)
	var uv := PackedVector2Array()
	for p in outline:
		uv.append((p + Vector2(55, 62)) / 110.)
	sheet.draw_set_transform(badge)
	sheet.draw_polygon(outline, PackedColorArray([Color.WHITE]), uv, chart.atlas.mascot)
	sheet.draw_set_transform(Vector2.ZERO)
	var start := heading.position + Vector2(0, 81)
	var span := _text_width(heading)
	sheet.draw_colored_polygon(PackedVector2Array([start, start + Vector2(span * .72, -4),
		start + Vector2(span + 14, 0), start + Vector2(span * .94, 3), start + Vector2(21, 6)]), GOLD)
	var stars_x := count.position.x + count.size.x - _text_width(count) - 128
	var left := maxf(632., start.x + span + 50.)
	var right := stars_x - 49.
	var flags := maxi(1, roundi((right - left) / 40.))
	var previous := Vector2(left, 36)
	for i in flags:
		var t := (i + 1.) / flags
		var end := Vector2(lerpf(left, right, t), 36 + 41 * sin(t * PI))
		var center := (previous + end) * .5
		var low := center + previous.direction_to(end).rotated(PI * .5) * (34 if i % 2 else 30)
		sheet.draw_colored_polygon(PackedVector2Array([previous, end, low]),
			[Color("e95c36"), GOLD, Color("83c0a2"), Color("ffebad")][i % 4])
		sheet.draw_line(previous, end, Color("f4d399"), 2., true)
		previous = end
	for i in Fair.MISSION_COUNT:
		var at := Vector2(stars_x + i * 45, 87)
		var reported := fair.missions & (1 << i)
		Chart.star(sheet, at, 19, GOLD if reported else Color("81a392"))
		Chart.star(sheet, at, 13, Color("ffd766") if reported else Color("1a3932"))
	var book := Vector2(84, 1015)
	sheet.draw_polyline(PackedVector2Array([book + Vector2(-18, 14), book + Vector2(-18, -10),
		book + Vector2(-6, -15), book + Vector2(6, -10), book + Vector2(18, -15),
		book + Vector2(18, 10), book + Vector2(6, 15), book + Vector2(-6, 10),
		book + Vector2(-18, 14)]), GOLD, 3., true)
	for side in [-1., 1.]:
		var fold := book + Vector2(6 * side, 2.5 * side)
		sheet.draw_line(fold - Vector2(0, 12), fold + Vector2(0, 12), GOLD, 3., true)


func _draw_action() -> void:
	var p := Vector2((action.size.x - _text_width(action)) * .5 - 29, action.size.y * .5)
	if action.disabled:
		p.x = maxf(29., (action.size.x - _text_width(status)) * .5 - 11.)
		if selected == 4 and fair.missions != Fair.ALL_MISSIONS:
			Chart.lock(action, p, INK)
		elif fair.missions & (1 << (selected - 1)):
			Chart.check(action, p, GREEN)
		else:
			action.draw_circle(p, 12., INK, false, 3., true)
			action.draw_polyline(PackedVector2Array([p + Vector2(0, -8), p, p + Vector2(7, 3)]), INK, 3., true)
		return
	action.draw_line(p + Vector2(-10, -14), p + Vector2(-10, 15), Art.PAPER, 4., true)
	action.draw_colored_polygon(PackedVector2Array([p + Vector2(-9, -13), p + Vector2(13, -8),
		p + Vector2(13, 6), p + Vector2(-9, 0)]), Art.PAPER)
	var key := Vector2(action.size.x - 41, action.size.y * .5)
	action.draw_style_box(UI.box(Color.TRANSPARENT, Color("fff5dcbd"), 5), Rect2(key - Vector2(22, 17), Vector2(44, 34)))
	action.draw_polyline(PackedVector2Array([key + Vector2(10, -8), key + Vector2(10, 3),
		key + Vector2(-10, 3)]), Art.PAPER, 2.5, true)
	action.draw_polyline(PackedVector2Array([key + Vector2(-4, -3), key + Vector2(-10, 3),
		key + Vector2(-4, 9)]), Art.PAPER, 2.5, true)
