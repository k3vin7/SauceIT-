extends Control
## The route in the corner uses the board's star, check and destination numbers.
## Each line is drawn over the world and stays aligned with its waypoint.

const Chart := preload("res://scripts/texas_mission_map.gd")
const Fair := preload("res://scripts/texas_fair.gd")
const L10n := preload("res://scripts/i18n/language.gd")
const Art := preload("res://scripts/hud_art.gd")
const Lettering := preload("res://scripts/fair_lettering.gd")
const Signs := preload("res://scripts/texas_sign_art.gd")
const MAX_WIDTH := 414.
const TEXT_X := 49.
const PATH_X := 20.
const INK := Color("0c2225")
const MINT := Color("85f3d2")
const GOLD := Color("ffda63")
const WHITE := Color("fffcf3")

var text := ""
var title: Label
var rows: Array[Label] = []
var _destinations := PackedInt32Array()
var _reporting := false
var _watching: Fair
var _nearby := -1
var _station := -1
var _level := 0
var _completion_time := 0.
var _needs_mayo := false


func _init() -> void:
	name = "StageObjective"
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	title = _label()
	title.name = "Location"
	set_process(false)
	hide()


func _label() -> Label:
	var line := Label.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_constant_override("line_spacing", 0)
	Lettering.heading(line)
	line.add_theme_color_override("font_shadow_color", INK)
	line.add_theme_constant_override("shadow_outline_size", 3)
	line.add_theme_constant_override("shadow_offset_x", 0)
	line.add_theme_constant_override("shadow_offset_y", 1)
	add_child(line)
	return line


func show_fair(fair: Fair, needs_mayo := false) -> void:
	var destinations := PackedInt32Array()
	if fair.pending_mission < 0 and not fair.can_track_sector(fair.tracked_sector) \
			and (fair.active_sector == 0 or not fair.stream_sectors):
		for sector in range(1, Fair.MISSION_COUNT + 1):
			if fair.can_track_sector(sector):
				destinations.append(sector)
	# Watch only the active water sector. Movement changes the suggested
	# station between hits, even when the replicated mission bits stand still.
	var station := -1
	var level := 0
	var caption := ""
	_watching = null
	_needs_mayo = needs_mayo
	if fair.active_sector == 1 and fair.stream_sectors and is_instance_valid(fair.objectives) \
			and fair.pending_mission < 0 and not (fair.missions & 1):
		_watching = fair
		var progress := fair.objectives.bits
		# Briefly light the last lamp before recommending the next repair.
		# A report or sector transition always takes priority.
		if _nearby >= 0 and _station == _nearby and _level < Fair.Objectives.Waterworks.COATS \
				and progress & (1 << _station):
			_completion_time = .9
		_nearby = _viewed_valve()
		var card := Fair.Objectives.briefing(1, progress, false, _nearby)
		station = card.station
		if station >= 0:
			level = card.coats[station]
			caption = fair.objectives.sector_hint(1, card.hint)
	if station < 0 or level != Fair.Objectives.Waterworks.COATS:
		_completion_time = 0.
	set_process(station >= 0)
	if caption.is_empty():
		caption = fair.objective_text()
	if needs_mayo and level >= 0 and fair.active_sector == 1 and fair.target_available(0):
		caption += "\n" + L10n.t("소스 바에서 마요네즈 보충")
	present(caption, destinations, fair.pending_mission >= 0, station, level)


func _process(delta: float) -> void:
	_completion_time = maxf(0., _completion_time - delta)
	if not is_instance_valid(_watching):
		set_process(false)
		return
	if is_visible_in_tree() and _viewed_valve() != _nearby:
		show_fair(_watching, _needs_mayo)


func _viewed_valve() -> int:
	if not _watching.is_inside_tree():
		return -1
	var camera := _watching.get_viewport().get_camera_3d()
	var tasks := _watching.objectives
	if not is_instance_valid(camera) or not is_instance_valid(tasks):
		return -1
	var at := camera.global_position
	var forward := -camera.global_basis.z
	var closest := -1
	var distance := 8.5 * 8.5
	for i in mini(tasks.targets.size(), Fair.Objectives.VALVE_COUNT):
		if tasks.bits & (1 << i) and not (i == _station and _completion_time > 0.):
			continue
		var target := tasks.targets[i]
		var gap := target.global_position - at
		if gap.length_squared() >= distance or gap.dot(target.global_basis.z) > .1:
			continue
		if i != _nearby and gap.length_squared() >= 8.0 * 8.0:
			continue
		if forward.dot(gap.normalized()) > .45 and camera.is_position_in_frustum(target.global_position):
			closest = i
			distance = gap.length_squared()
	return closest


func present(caption: String, destinations := PackedInt32Array(), reporting := false,
		station := -1, level := 0) -> void:
	if text == caption and _destinations == destinations and _reporting == reporting \
			and _station == station and _level == level:
		return
	_station = station
	_level = level
	text = caption
	_destinations = destinations
	_reporting = reporting
	var parts := text.split("\n", false)
	var heading := L10n.t("임무 목표")
	if parts.size() > 1:
		heading = parts[0]
		parts.remove_at(0)
	var widest := _write(title, heading, 23, MINT)
	var y := title.get_rect().end.y
	while rows.size() < parts.size():
		rows.append(_label())
	for i in rows.size():
		var row := rows[i]
		row.visible = i < parts.size()
		if not row.visible:
			continue
		var action := _destinations.is_empty() and i == parts.size() - 1
		var valve := i == 0 and _station >= 0
		var px := 26 if action else (25 if valve else 21)
		if not _destinations.is_empty():
			px = 21
		var w := _write(row, parts[i], px, GOLD if action else WHITE)
		row.position.y = y + (8. if valve else 5.)
		y = row.get_rect().end.y + (13. if valve and _level >= 0 else 0.)
		widest = maxf(widest, w)
	size = Vector2(TEXT_X + widest, y + 3.)
	show()
	queue_redraw()


func _write(label: Label, caption: String, px: int, tint: Color) -> float:
	var font := label.get_theme_font("font")
	var minimum := 19 if _station >= 0 else maxi(17, px - 4)
	var available := MAX_WIDTH - TEXT_X
	# Keep the same four lamp widths through the 0 → 25 → 50 → 75% changes.
	var sample := caption
	if _station >= 0 and _level >= 0 and not rows.is_empty() and label == rows[0]:
		sample = Fair.Objectives.valve_caption(_station, Fair.Objectives.Waterworks.COATS)
	var width := ceilf(font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 5.
	while px > minimum and width > available:
		px -= 1
		width = ceilf(font.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 5.
	width = minf(width, available)
	label.text = caption
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", tint)
	label.position = Vector2(TEXT_X, 1)
	# Recalculate the height after a language change or a shorter objective.
	label.size = Vector2(width, 0)
	label.size.y = maxf(32. if label == title else 28., label.get_minimum_size().y)
	return width


func _point(label: Label) -> Vector2:
	return Vector2(PATH_X, roundf(label.get_rect().get_center().y))


func _draw() -> void:
	# The sector tab and the matching dark cut-out keep the waypoint
	# column legible across sky, tree cover and the shelter interior.
	Art.signboard(self, Rect2(8, 0, size.x + 8, size.y + 2), Color("122b31dc"), 12., 3.)
	var tab := Rect2(8., -1., title.get_rect().end.x + 9., title.get_rect().end.y + 2.)
	Art.signboard(self, tab, Color("164747"), 9., 2.)
	draw_line(Vector2(39, tab.end.y), tab.end - Vector2(10, 0), Color("59afa4"), 2., true)
	var origin := _point(title)
	var count := rows.size()
	while count > 0 and not rows[count - 1].visible:
		count -= 1
	if count > 0:
		var last := _point(rows[count - 1])
		draw_line(origin, last, INK, 6., true)
		draw_line(origin, last, MINT, 2.5, true)
	_marker(origin)
	for i in count:
		var at := _point(rows[i])
		if i == 0 and _station >= 0:
			_valve(at)
		elif not _destinations.is_empty():
			_number(at, _destinations[i])
		elif i == count - 1:
			_arrow(at)
		else:
			draw_circle(at, 7., INK, true, -1, true)
			draw_circle(at, 4., WHITE, true, -1, true)


func _valve(at: Vector2) -> void:
	var center := at + Vector2(0, 2)
	draw_circle(center, 24, INK, true, -1., true)
	draw_texture_rect(Signs.icon(_station), Rect2(center - Vector2(22, 22), Vector2(44, 44)), false)
	if _level < 0:
		return # The empty stem cannot take a coat.
	var strip := Rect2(TEXT_X, rows[0].get_rect().end.y + 2., minf(rows[0].size.x, 202.), 6.)
	Signs.meter(self, strip, _level, Fair.Objectives.Waterworks.COATS)


func _marker(at: Vector2) -> void:
	var tip := at + Vector2(0, 18)
	var center := at - Vector2(0, 2)
	for layer in [INK, MINT]:
		var r := 16. if layer == INK else 13.
		var side := Vector2(r * .80, r * .60)
		draw_colored_polygon(PackedVector2Array([center + side, tip, center + Vector2(-side.x, side.y)]), layer)
		draw_circle(center, r, layer, true, -1., true)
		tip.y -= 4.
	if _reporting:
		draw_set_transform(center, 0., Vector2.ONE * .72)
		Chart.check(self, Vector2.ZERO, INK)
		draw_set_transform(Vector2.ZERO)
	else:
		Chart.star(self, center, 10., INK)


func _number(at: Vector2, index: int) -> void:
	draw_circle(at, 14., INK, true, -1., true)
	draw_circle(at, 11., GOLD, true, -1., true)
	var font := Lettering.screen()
	var start := at + Vector2(-11, roundf((font.get_ascent(17) - font.get_descent(17)) * .5))
	draw_string_outline(font, start, str(index), HORIZONTAL_ALIGNMENT_CENTER, 22, 17, 1, INK)
	draw_string(font, start, str(index), HORIZONTAL_ALIGNMENT_CENTER, 22, 17, INK)


func _arrow(at: Vector2) -> void:
	var path := PackedVector2Array([at + Vector2(-9, -10), at + Vector2(2, -10),
		at + Vector2(12, 0), at + Vector2(2, 10), at + Vector2(-9, 10), at, at + Vector2(-9, -10)])
	draw_polyline(path, INK, 6., true)
	draw_colored_polygon(path.slice(0, 6), GOLD)
