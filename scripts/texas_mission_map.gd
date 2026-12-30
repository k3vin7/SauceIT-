extends Control
## Top-down print of the real fair. Pins, roads and the physical desk share
## the orthographic projection saved by tools/bake_texas_mission_board.gd.
signal sector_pressed(sector: int)

const Atlas := preload("res://scripts/texas_mission_atlas.gd")
const Fair := preload("res://scripts/texas_fair.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const SIZE := Vector2(1176, 784)
const PLAQUE_SIZE := Vector2(354, 54)
const EMBLEM_SPACE := 40.
const PLAQUE_PADDING := 34. + EMBLEM_SPACE
const INK := Color("203934")
const PAPER := Color("fff5d9")
const GOLD := Color("ffcc50")
const RED := Color("d94024")
const TEAL := Color("146c5d")
const SHADOW := Color("31191555")
# Label positions leave the service roads, wheel and Big Tex visible.
const LABEL_OFFSETS := [Vector2(-20, 148), Vector2(-60, -147), Vector2(28, 160), Vector2(70, -133)]

var atlas: Atlas = load(Atlas.PATH)
var zones: Array[Button] = []
var _selected := 1
var _reported := 0
var _pending := -1
var _tracked := 0
var _valves := 0
var _missing := -1
var _hover := 0
var _roads: Array[Curve2D] = []
var _returns: Array[Curve2D] = []
var _shelter: Rect2
var _entrance: Rect2


func _ready() -> void:
	name = "TexasMissionMap"
	size = SIZE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_exited.connect(hover.bind(0))
	for i in atlas.pins.size():
		_roads.append(_trail(atlas.routes[i]))
		_returns.append(_trail(atlas.shortcuts[i]))
		var zone := Button.new()
		zone.name = "Sector%d" % (i + 1)
		zone.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		zone.focus_mode = FOCUS_NONE
		zone.clip_text = true
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = EMBLEM_SPACE
		for state in ["normal", "hover", "pressed", "focus"]:
			zone.add_theme_stylebox_override(state, empty)
		zone.add_theme_constant_override("outline_size", 1)
		zone.pressed.connect(sector_pressed.emit.bind(i + 1))
		zone.mouse_entered.connect(hover.bind(i + 1))
		zone.mouse_exited.connect(hover.bind(0))
		add_child(zone)
		zones.append(zone)


func _trail(uv: PackedVector2Array) -> Curve2D:
	var path := Curve2D.new()
	for p in uv:
		path.add_point(p * SIZE)
	return path


func pin(i: int) -> Vector2:
	return atlas.pins[i] * SIZE


func place_shelter(label_size: Vector2) -> Vector2:
	_shelter.size = label_size + Vector2(57, 0)
	_shelter.position = (atlas.hub * SIZE - Vector2(_shelter.size.x * .5, 40.)).round()
	return _shelter.position + Vector2(46, 0)


func place_entrance(label_size: Vector2) -> Vector2:
	_entrance.size = label_size + Vector2(28, 0)
	_entrance.position = (atlas.entrance * SIZE + Vector2(51, -label_size.y * .5)).round()
	return _entrance.position + Vector2(14, 0)


func _sector_at(at: Vector2) -> int:
	for i in zones.size():
		if (pin(i) - Vector2(0, 35)).distance_squared_to(at) <= 48. ** 2:
			return i + 1
	return 0 if _shelter.has_point(at) else atlas.sector_at(at / SIZE)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover(_sector_at(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var sector := _sector_at(event.position)
		if sector > 0:
			sector_pressed.emit(sector)
			accept_event()


func hover(id: int) -> void:
	if id != _hover:
		_hover = id
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if id > 0 else CURSOR_ARROW
		queue_redraw()


func update_state(selected: int, reported: int, pending: int, tracked: int, progress := 0) -> void:
	_selected = selected
	_reported = reported
	_pending = pending
	_tracked = tracked
	_valves = Fair.Objectives.VALVES if _done(0) or pending == 0 else progress & Fair.Objectives.VALVES
	_missing = -1 if Fair.Objectives.fitted(progress | _valves) else Fair.Objectives.SOCKET
	for i in zones.size():
		var zone := zones[i]
		var font := zone.get_theme_font("font")
		var px := zone.get_theme_font_size("font_size")
		var width := font.get_string_size(zone.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		zone.size = Vector2(clampf(width + PLAQUE_PADDING, 182, PLAQUE_SIZE.x), PLAQUE_SIZE.y)
		zone.position = (pin(i) + LABEL_OFFSETS[i] - zone.size * .5).round()
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_outline_color"]:
			zone.add_theme_color_override(state, INK if selected == i + 1 else PAPER)
	queue_redraw()


func _draw() -> void:
	var page := Rect2(Vector2.ZERO, SIZE)
	draw_rect(Rect2(Vector2(0, 10), SIZE).grow(15), Color("0a282780"))
	draw_rect(page.grow(14), Color("dcb879"))
	draw_rect(page.grow(12), Color("fff0bf"))
	draw_rect(page.grow(4), Color("b4975d"), false, 1.5)
	draw_texture_rect(atlas.map, page, false)
	# Creases in the map only. Keep text and pins as sharp as the other HUD.
	for x in [392., 784.]:
		draw_rect(Rect2(x - 5, 0, 5, SIZE.y), Color("59360d14"))
		draw_rect(Rect2(x, 0, 5, SIZE.y), Color("fff5c52a"))
		draw_rect(Rect2(x, 0, 1, SIZE.y), Color("fff6d16e"))
	_compass(Vector2(85, 93))
	for i in zones.size():
		if i != _selected - 1:
			_road(i)
	_road(_selected - 1)
	if _selected == 1:
		atlas.draw_water_main(self, SIZE, _valves, _missing)
	_draw_shelter()
	_draw_entrance()
	for i in zones.size():
		_marker(i)
	_tape(Vector2(13, 14), -.6)
	_tape(Vector2(SIZE.x - 13, 14), .6)
	_tape(Vector2(13, SIZE.y - 14), .6)
	_tape(SIZE - Vector2(13, 14), -.6)


func _draw_shelter() -> void:
	var plaque := UI.box(Color("164d49"), PAPER, 8)
	plaque.set_border_width_all(3)
	plaque.shadow_color = Color("38201375")
	plaque.shadow_size = 3
	plaque.shadow_offset = Vector2(0, 4)
	draw_style_box(plaque, _shelter)
	_emblem(_shelter, 0)


func _emblem(plate: Rect2, sector: int) -> void:
	var at := Vector2(plate.position.x + 27., plate.get_center().y)
	var icon := Fair.SignArt.icon(Fair.SignArt.DISTRICT + sector)
	draw_texture_rect(icon, Rect2(at - Vector2(17, 17), Vector2(34, 34)), false)


func _draw_entrance() -> void:
	var gate := atlas.entrance * SIZE
	var end := Vector2(_entrance.position.x, gate.y)
	draw_line(gate, end, INK, 7., true)
	draw_line(gate, end, PAPER, 3., true)
	draw_circle(gate, 18., PAPER, true, -1, true)
	draw_circle(gate, 15., TEAL, true, -1, true)
	draw_polyline(PackedVector2Array([gate + Vector2(-8, 4), gate + Vector2(0, -5),
		gate + Vector2(8, 4)]), GOLD, 4., true)
	var plate := UI.box(INK, PAPER, 7)
	plate.set_border_width_all(2)
	draw_style_box(plate, _entrance)


func _done(i: int) -> bool:
	return (_reported & (1 << i)) != 0


func _locked(i: int) -> bool:
	return i == Fair.MISSION_COUNT and _reported != Fair.ALL_MISSIONS


func route(i: int) -> Curve2D:
	return _returns[i] if _done(i) or i == _pending else _roads[i]


func _road(i: int) -> void:
	var curve := route(i)
	var path := curve.get_baked_points()
	var active := _selected == i + 1
	var width := 17. if active else 10.
	var tint := TEAL if _done(i) or i == _pending else RED
	if _locked(i):
		tint = Color("634d40")
	draw_polyline(path, SHADOW, width + 3., true)
	draw_polyline(path, PAPER if active else Color("fff4dcbf"), width, true)
	# Equal spacing through bends and across the short segments of the paving.
	var length := curve.get_baked_length()
	var count := maxi(1, roundi(length / (24. if active else 17.)))
	for n in count:
		var a := curve.sample_baked(length * (n + .13) / count)
		if active:
			var b := curve.sample_baked(length * (n + .68) / count)
			draw_line(a, b, tint, 8., true)
			draw_circle(a, 4., tint, true, -1, true)
			draw_circle(b, 4., tint, true, -1, true)
		else:
			var dot := tint if _done(i) or i == _pending else Color("634e40d9")
			draw_circle(a, 3., dot, true, -1, true)


func _marker(i: int) -> void:
	var at := pin(i)
	var active := _selected == i + 1
	var hot := _hover == i + 1
	var fill := INK
	if _locked(i):
		fill = Color("514039")
	elif _done(i):
		fill = TEAL
	elif i == _pending:
		fill = Color("a4501b")
	var plate := zones[i].get_rect()
	var box := UI.box(GOLD if active else fill, GOLD if hot and not active else PAPER, 9)
	box.set_border_width_all(4 if hot or active else 3)
	box.shadow_color = Color("37200868")
	box.shadow_offset = Vector2(1, 5)
	box.shadow_size = 2
	draw_style_box(box, plate)
	if active:
		draw_style_box(UI.box(Color.TRANSPARENT, Color("904916"), 6), plate.grow(-5))
	_emblem(plate, i + 1)
	draw_circle(at, 12. if active else 8., SHADOW, true, -1., true)
	var factor := (1.15 if active else .95) + (.08 if hot else 0.)
	draw_set_transform(at, 0., Vector2.ONE * factor)
	var accent := RED if active and not _locked(i) and not _done(i) else fill
	_drop(Vector2(1, 3), 33, Color("2b170c88"))
	_drop(Vector2.ZERO, 33, PAPER)
	_drop(Vector2(0, -5), 29, accent)
	draw_circle(Vector2(0, -40), 21, GOLD if active else PAPER, true, -1., true)
	if _locked(i):
		lock(self, Vector2(0, -41), fill)
	elif _done(i):
		check(self, Vector2(0, -40), TEAL)
	else:
		var glyph := "!" if i == _pending else str(i + 1)
		var font := Fair.Lettering.screen()
		var start := Vector2(-22, -40 + (font.get_ascent(27) - font.get_descent(27)) * .5)
		draw_string(font, start, glyph, HORIZONTAL_ALIGNMENT_CENTER, 44, 27, INK)
	if _tracked == i + 1:
		draw_circle(Vector2(25, -60), 17, INK, true, -1., true)
		star(self, Vector2(25, -60), 13, GOLD)
	draw_set_transform(Vector2.ZERO)


func _drop(tip: Vector2, radius: float, color: Color) -> void:
	var center := tip - Vector2(0, radius * 1.21)
	var points := PackedVector2Array([tip])
	for n in 33:
		points.append(center + Vector2.RIGHT.rotated(PI * (.20 - 1.4 * n / 32.)) * radius)
	draw_colored_polygon(points, color)
	points.append(tip)
	draw_polyline(points, color, 1., true)


static func star(canvas: CanvasItem, at: Vector2, radius: float, tint: Color) -> void:
	var corners := PackedVector2Array()
	for j in 10:
		corners.append(at + Vector2.UP.rotated(PI * j / 5.) * radius * (1. if j % 2 == 0 else .47))
	canvas.draw_colored_polygon(corners, tint)


static func lock(canvas: CanvasItem, at: Vector2, tint: Color) -> void:
	canvas.draw_arc(at + Vector2(0, -3), 7, PI, TAU, 18, tint, 4., true)
	canvas.draw_style_box(UI.box(tint, Color.TRANSPARENT, 3), Rect2(at - Vector2(11, 4), Vector2(22, 16)))
	canvas.draw_circle(at + Vector2(0, 3), 2.8, PAPER, true, -1, true)


static func check(canvas: CanvasItem, at: Vector2, tint: Color) -> void:
	canvas.draw_polyline(PackedVector2Array([at + Vector2(-11, -1), at + Vector2(-3, 7),
		at + Vector2(12, -9)]), tint, 5., true)


func _compass(at: Vector2) -> void:
	draw_circle(at, 46., Color("fff2cce4"), true, -1, true)
	draw_circle(at, 45., Color("805b39"), false, 3., true)
	for i in 32:
		var dir := Vector2.UP.rotated(TAU * i / 32.)
		draw_line(at + dir * 41., at + dir * (34. if i % 4 == 0 else 38.), INK, 2., true)
	for i in 4:
		var dir := Vector2.UP.rotated(i * PI * .5)
		var tip := at + dir * (52 if i == 0 else 41)
		var side := dir.orthogonal() * 10
		draw_colored_polygon(PackedVector2Array([at, at + side, tip]), RED if i == 0 else INK)
		draw_colored_polygon(PackedVector2Array([at, at - side, tip]), Color("ef8558") if i == 0 else TEAL)
	draw_circle(at, 7., GOLD, true, -1, true)


func _tape(at: Vector2, angle: float) -> void:
	draw_set_transform(at, angle)
	draw_rect(Rect2(-55, -16, 110, 32), Color("f7dc97c9"))
	draw_rect(Rect2(-54, -12, 108, 2), Color("fff3cd8b"))
	draw_set_transform(Vector2.ZERO)
