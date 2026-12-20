extends Control

## 사무실 벽과 축제 선택창에서 같은 지명, 핀, 노선을 사용한다.
const Festival := preload("res://scripts/festival_ui.gd")
const CHART := preload("res://assets/cartoon/office_festival_map.svg")
const OFFICE := Vector2(.12, .20)
const RED := Color("ec3c29")
const SHADOW := Color("10193666")

var selected := ""
var _hovered := ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		for child in get_children():
			if child is Button:
				_layout_pin(child)
		queue_redraw()


func set_destination(stage_id: String) -> bool:
	if selected == stage_id:
		return false
	selected = stage_id
	queue_redraw()
	return true


func _hover(stage_id: String) -> void:
	_hovered = stage_id
	queue_redraw()


func _unit() -> float:
	# 작은 선택창에서도 글자와 클릭 영역은 충분히 크게 남긴다.
	return maxf(.78, size.y / 600.)


func _label_size(text: String) -> Vector2:
	var unit := _unit()
	var width := get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, roundi(20. * unit)).x
	return Vector2(width + 28. * unit, 36. * unit).ceil()


func add_pin_button(stage_id: String, host: bool) -> Button:
	var pin := Button.new()
	pin.name = stage_id
	pin.toggle_mode = true
	pin.focus_mode = Control.FOCUS_NONE
	pin.disabled = not host
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		pin.add_theme_stylebox_override(state, empty)
	if host:
		pin.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pin.mouse_entered.connect(_hover.bind(stage_id))
		pin.mouse_exited.connect(_hover.bind(""))
	add_child(pin)
	_layout_pin(pin)
	return pin


func _layout_pin(pin: Button) -> void:
	# 선택하거나 마우스를 올려도 같은 영역에서 핀과 지명을 함께 누를 수 있다.
	var stage_id := String(pin.name)
	pin.accessibility_name = tr(StageRegistry.display_name(stage_id))
	var unit := _unit()
	pin.position = (StageRegistry.map_pin(stage_id) * size - Vector2(32, 74) * unit).round()
	pin.size = Vector2(61. * unit + _label_size(tr(StageRegistry.place(stage_id))).x, 82. * unit).ceil()


func _draw() -> void:
	draw_texture_rect(CHART, Rect2(Vector2.ZERO, size), false)
	var unit := _unit()
	var office := OFFICE * size
	if StageRegistry.has_stage(selected):
		_draw_route(office, StageRegistry.map_pin(selected) * size, unit)
	_draw_office(office, unit)
	for stage_id in StageRegistry.available_ids():
		var active := stage_id == selected
		var hover := stage_id == _hovered
		var tip := StageRegistry.map_pin(stage_id) * size
		var radius := (28. if active else 20. if hover else 18.) * unit
		var center := tip + Vector2.UP * radius * 1.65
		var text := tr(StageRegistry.place(stage_id))
		var label_at := center + Vector2.RIGHT * (radius - 5. * unit + _label_size(text).x * .5)
		_draw_tag(text, label_at, unit, active, hover)
		_draw_pin(center, radius, unit, active, hover)


func _draw_route(start: Vector2, end: Vector2, unit: float) -> void:
	# 대서양 횡단은 위쪽으로, 가까운 두 경로는 서쪽으로 휘어 다른 핀을 피한다.
	var bend := Vector2(0, -.22 * size.y) if end.x - start.x > size.x * .35 \
		else Vector2(-.065 * size.x, .06 * size.y)
	var curve := Curve2D.new()
	curve.add_point(start, Vector2.ZERO, (end - start) / 3. + bend)
	curve.add_point(end, (start - end) / 3. + bend)
	var length := curve.get_baked_length()
	var steps := maxi(1, roundi(length / (22. * unit)))
	for index in range(1, steps):
		var point := curve.sample_baked(length * index / steps)
		if point.distance_to(start) > 35. * unit and point.distance_to(end) > 24. * unit:
			draw_circle(point, 5.8 * unit, Festival.INK, true, -1., true)
			draw_circle(point, 3.6 * unit, Festival.CREAM, true, -1., true)


func _draw_tag(text: String, center: Vector2, unit: float, active := false, hover := false) -> void:
	var extent := _label_size(text)
	var rect := Rect2((center - extent * .5).round(), extent)
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(roundi(10. * unit))
	style.bg_color = Festival.GOLD if active else Festival.BLUE if hover else Festival.NAVY
	style.set_border_width_all(roundi(2.5 * unit))
	style.border_color = Festival.CREAM if hover else Festival.INK
	style.shadow_color = SHADOW
	style.shadow_size = 1
	style.shadow_offset.y = 3. * unit
	draw_style_box(style, rect)
	var font := get_theme_default_font()
	var points := roundi(20. * unit)
	var baseline := rect.get_center().y + .5 * (font.get_ascent(points) - font.get_descent(points))
	var pos := Vector2(rect.position.x, roundf(baseline))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, extent.x, points,
		Festival.INK if active else Festival.CREAM)


func _draw_office(at: Vector2, unit: float) -> void:
	_draw_tag(tr("사무실"), at - Vector2(0, 53) * unit, unit)
	draw_set_transform(at, 0., Vector2.ONE * unit)
	var diamond := PackedVector2Array([Vector2(0, -29), Vector2(29, 0), Vector2(0, 29),
		Vector2(-29, 0), Vector2(0, -29)])
	draw_colored_polygon(diamond, Festival.GOLD)
	draw_polyline(diamond, Festival.INK, 4., true)
	draw_colored_polygon(PackedVector2Array([Vector2(-14, 0), Vector2(0, -13), Vector2(14, 0),
		Vector2(10, 0), Vector2(10, 10), Vector2(-10, 10), Vector2(-10, 0)]), Festival.INK)
	draw_rect(Rect2(-3, 2, 6, 9), Festival.GOLD)
	draw_set_transform(Vector2.ZERO)


func _drop(center: Vector2, radius: float, color: Color) -> void:
	var tail := PackedVector2Array([center + Vector2(-.8, .6) * radius,
		center + Vector2(0, 1.65) * radius, center + Vector2(.8, .6) * radius])
	draw_colored_polygon(tail, color)
	draw_polyline(tail, color, 1., true)
	draw_circle(center, radius, color, true, -1., true)


func _draw_pin(center: Vector2, radius: float, unit: float, active: bool, hover: bool) -> void:
	_drop(center + Vector2(0, 4) * unit, radius, SHADOW)
	_drop(center, radius, Festival.INK)
	_drop(center, radius - 3. * unit, Festival.CREAM if not hover else Festival.GOLD)
	_drop(center, radius - 6. * unit, RED if active else Festival.NAVY)
	if active:
		var check := PackedVector2Array([center + Vector2(-11, 0) * unit,
			center + Vector2(-3, 8) * unit, center + Vector2(12, -8) * unit])
		draw_polyline(check, Festival.CREAM, 6. * unit, true)
	else:
		draw_circle(center, 7. * unit, Festival.CREAM, true, -1., true)
