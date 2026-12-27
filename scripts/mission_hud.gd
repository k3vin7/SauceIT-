extends Control
## The route in the corner uses the board's star, check and destination numbers.
## Each line is drawn over the world and stays aligned with its waypoint.

const Chart := preload("res://scripts/texas_mission_map.gd")
const Fair := preload("res://scripts/texas_fair.gd")
const L10n := preload("res://scripts/i18n/language.gd")
const MAX_WIDTH := 414.
const TEXT_X := 42.
const PATH_X := 17.
const INK := Color("0c2225")
const MINT := Color("85f3d2")
const GOLD := Color("ffda63")
const WHITE := Color("fffcf3")

var text := ""
var title: Label
var rows: Array[Label] = []
var _destinations := PackedInt32Array()
var _reporting := false


func _init() -> void:
	name = "StageObjective"
	mouse_filter = MOUSE_FILTER_IGNORE
	title = _label()
	title.name = "Location"
	hide()


func _label() -> Label:
	var line := Label.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_constant_override("line_spacing", 0)
	# Tint the inner stroke like the other HUD stickers. A dark outer keyline
	# keeps the silhouettes intact over the fair's sky and awnings.
	line.add_theme_constant_override("outline_size", 1)
	line.add_theme_color_override("font_shadow_color", INK)
	line.add_theme_constant_override("shadow_outline_size", 8)
	line.add_theme_constant_override("shadow_offset_x", 0)
	line.add_theme_constant_override("shadow_offset_y", 1)
	add_child(line)
	return line


func show_fair(fair: Fair) -> void:
	var destinations := PackedInt32Array()
	if fair.pending_mission < 0 and not fair.can_track_sector(fair.tracked_sector) \
			and (fair.active_sector == 0 or not fair.stream_sectors):
		for sector in range(1, Fair.MISSION_COUNT + 1):
			if fair.can_track_sector(sector):
				destinations.append(sector)
	present(fair.objective_text(), destinations, fair.pending_mission >= 0)


func present(caption: String, destinations := PackedInt32Array(), reporting := false) -> void:
	if text == caption and _destinations == destinations and _reporting == reporting:
		return
	text = caption
	_destinations = destinations
	_reporting = reporting
	var parts := text.split("\n", false)
	var heading := L10n.t("임무 목표")
	if parts.size() > 1:
		heading = parts[0]
		parts.remove_at(0)
	var widest := _write(title, heading, 22, MINT)
	var y := title.get_rect().end.y
	while rows.size() < parts.size():
		rows.append(_label())
	for i in rows.size():
		var row := rows[i]
		row.visible = i < parts.size()
		if not row.visible:
			continue
		var action := _destinations.is_empty() and i == parts.size() - 1
		var px := 25 if action else (20 if _destinations.is_empty() else 21)
		var w := _write(row, parts[i], px, GOLD if action else WHITE)
		row.position.y = y + (3. if action else 2.)
		y = row.get_rect().end.y
		widest = maxf(widest, w)
	size = Vector2(TEXT_X + widest, y + 3.)
	show()
	queue_redraw()


func _write(label: Label, caption: String, px: int, tint: Color) -> float:
	var font := label.get_theme_font("font")
	var minimum := maxi(17, px - 4)
	var available := MAX_WIDTH - TEXT_X
	var width := ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 5.
	while px > minimum and width > available:
		px -= 1
		width = ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 5.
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
		if not _destinations.is_empty():
			_number(at, _destinations[i])
		elif i == count - 1:
			_arrow(at)
		else:
			draw_circle(at, 7., INK, true, -1, true)
			draw_circle(at, 4., WHITE, true, -1, true)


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
	var font := get_theme_font("font", "Label")
	var start := at + Vector2(-11, roundf((font.get_ascent(17) - font.get_descent(17)) * .5))
	draw_string_outline(font, start, str(index), HORIZONTAL_ALIGNMENT_CENTER, 22, 17, 1, INK)
	draw_string(font, start, str(index), HORIZONTAL_ALIGNMENT_CENTER, 22, 17, INK)


func _arrow(at: Vector2) -> void:
	var path := PackedVector2Array([at + Vector2(-9, -10), at + Vector2(2, -10),
		at + Vector2(12, 0), at + Vector2(2, 10), at + Vector2(-9, 10), at, at + Vector2(-9, -10)])
	draw_polyline(path, INK, 6., true)
	draw_colored_polygon(path.slice(0, 6), GOLD)
