extends RefCounted

## Shared by the title, settings and office ticket. Keep the in-game HUD theme separate.
const UI := preload("res://scripts/sauce_ui.gd")
const ICONS := preload("res://assets/cartoon/festival_icons.svg")
const FOOD := preload("res://assets/cartoon/festival_food.svg")
const KNOB := preload("res://assets/cartoon/festival_knob.svg")
const INK := Color("141936")
const NAVY := Color("202947")
const BLUE := Color("303f61")
const CREAM := Color("fff5db")
const GOLD := Color("ffcf36")
const AQUA := Color("5ce3d8")
const FADED := Color("bac9e1")
enum Icon { SOLO, PARTY, GUIDE, OPTIONS, QUIT, AUDIO, DISPLAY, VIEW, KEYS, DEBUG }


static func card(fill: Color, radius := 14, depth := 5, padding := 0.0) -> StyleBoxFlat:
	var style := UI.box(fill, INK, radius, padding)
	style.set_border_width_all(3)
	style.shadow_color = INK
	style.shadow_size = 1
	style.shadow_offset = Vector2(0, depth)
	return style


static func theme() -> Theme:
	var result := UI.theme().duplicate() as Theme
	result.default_font_size = 20
	result.set_stylebox("panel", "PanelContainer", card(NAVY, 22, 7))
	result.set_color("font_color", "Label", CREAM)
	for type in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var fill := BLUE if state == "normal" else Color("44577f")
			result.set_stylebox(state, type, card(fill, 11, 2, 16))
		result.set_stylebox("focus", type, UI.box(Color.TRANSPARENT, GOLD, 11))
	for type in ["CheckBox", "CheckButton"]:
		result.set_color("font_color", type, CREAM)
		result.set_color("font_hover_color", type, AQUA)
		result.set_color("font_pressed_color", type, GOLD)
		result.set_color("font_hover_pressed_color", type, GOLD)
	for icon in ["grabber", "grabber_highlight"]:
		result.set_icon(icon, "HSlider", KNOB)
	result.set_stylebox("slider", "HSlider", UI.box(Color("44577f"), Color.TRANSPARENT, 8, 12))
	result.set_stylebox("grabber_area", "HSlider", UI.box(AQUA, Color.TRANSPARENT, 8, 12))
	result.set_stylebox("grabber_area_highlight", "HSlider", UI.box(CREAM, Color.TRANSPARENT, 8, 12))
	return result


static func icon(index: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = ICONS
	texture.region = Rect2(index * 48, 0, 48, 48)
	texture.filter_clip = true
	return texture


static func label(caption: String, points: int, tint := CREAM, bold := false) -> Label:
	var line := Label.new()
	line.text = caption
	line.add_theme_font_size_override("font_size", points)
	line.add_theme_color_override("font_color", tint)
	if bold:
		line.add_theme_constant_override("outline_size", 2)
		line.add_theme_color_override("font_outline_color", tint)
	return line


static func header(title: String, compact := false, extra: Control = null) -> PanelContainer:
	var panel := PanelContainer.new()
	var bar := UI.box(GOLD, Color.TRANSPARENT, 12 if compact else 16, 8 if compact else 16)
	bar.corner_radius_bottom_left = 3
	bar.corner_radius_bottom_right = 3
	panel.add_theme_stylebox_override("panel", bar)
	var row := HBoxContainer.new()
	panel.add_child(row)
	var caption := label(title, 23 if compact else 37, INK, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	if extra != null:
		row.add_child(extra)
	var art := TextureRect.new()
	art.texture = FOOD
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2(96, 38) if compact else Vector2(170, 68)
	row.add_child(art)
	return panel


static func rule() -> Control:
	var cut := Control.new()
	cut.custom_minimum_size.y = 5
	cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cut.draw.connect(func():
		cut.draw_dashed_line(Vector2(0, 2), Vector2(cut.size.x, 2), Color("546783"), 2, 8))
	return cut


static func paint_button(button: Button, fill: Color, points: int, depth := 4) -> void:
	var dark := fill == NAVY or fill == BLUE
	var tint := CREAM if dark else INK
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var down := state.contains("pressed")
		var color := fill
		if down:
			color = fill.darkened(0.1)
		elif state == "hover":
			color = BLUE if dark else Color.WHITE
		var style := card(color, 16, 1 if down else depth, 20)
		if state == "focus":
			style = UI.box(Color.TRANSPARENT, AQUA if dark else Color("ec6228"), 16)
			style.set_border_width_all(3)
		button.add_theme_stylebox_override(state, style)
		var suffix := "_color" if state == "normal" else "_" + state + "_color"
		button.add_theme_color_override("font" + suffix, tint)
		button.add_theme_color_override("icon_" + state + "_color", tint)
	button.add_theme_font_size_override("font_size", points)
	button.add_theme_color_override("font_outline_color", tint)
	button.add_theme_constant_override("outline_size", 2)


class TitleButton extends Button:
	var number: int
	var active := false
	var slide: Tween
	var shift := 0.0:
		set(value):
			shift = value
			queue_redraw()

	func _ready() -> void:
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# Keep the native text for accessibility and input handling.
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
			var suffix := "_color" if state == "normal" else "_" + state + "_color"
			add_theme_color_override("font" + suffix, Color.TRANSPARENT)
		add_theme_constant_override("outline_size", 0)
		mouse_entered.connect(grab_focus)
		focus_entered.connect(_select)
		active = number == 0
		shift = 1.0 if active else 0.0

	func _select() -> void:
		for other in get_parent().get_children():
			if other is TitleButton and other.active != (other == self):
				other._highlight(other == self)

	func _highlight(value: bool) -> void:
		active = value
		if slide:
			slide.kill()
		slide = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		slide.tween_property(self, "shift", 1.0 if active else 0.0, 0.18)
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			queue_redraw()

	func _draw() -> void:
		var h := size.y
		if h <= 0:
			return
		var cream := Color("fff0bd")
		var ink := Color("210d26")
		var mustard := Color("ffda26")
		var scale_factor := h / 90.0
		var center := Vector2(size.x * 0.5, h * 0.5 + (4.0 if is_pressed() else 0.0))
		var pose := Transform2D(-0.055, Vector2.ONE * scale_factor, 0.14, center)
		if active:
			# A streak of mustard and a drop at each end of the selected line.
			for layer in 3:
				var tint: Color = [ink, Color("f23e1d"), mustard][layer]
				if is_pressed() and layer == 2:
					tint = cream
				var offset: Vector2 = [Vector2(-5, 6), Vector2(-4, 6), Vector2.ZERO][layer]
				draw_set_transform_matrix(pose.translated_local(offset))
				var extent := 105.0 + 15 * shift
				var r := 35.0 if layer == 0 else 31.0
				draw_line(Vector2(-extent + 22, 2), Vector2(extent - 22, -2), tint, r * 2, true)
				draw_circle(Vector2(-extent + 22, 2), r, tint, true, -1, true)
				draw_circle(Vector2(extent - 22, -2), r, tint, true, -1, true)
				draw_circle(Vector2(-extent - 18, -18), 7, tint, true, -1, true)
				draw_circle(Vector2(extent + 15, 8), 5, tint, true, -1, true)
			draw_line(Vector2(-105, -15), Vector2(-95, -21), cream, 5, true)
			draw_line(Vector2(-89, -21), Vector2(-83, -21), cream, 4, true)
		var font := get_theme_font("font")
		var points := clampi(roundi(43 / scale_factor), 39, 46)
		var caption := tr(text)
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		if width > 218.:
			points = maxi(18, floori(points * 218. / width))
			width = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		var pos := Vector2(-width * 0.5, (font.get_ascent(points) - font.get_descent(points)) * 0.5)
		draw_set_transform_matrix(pose.scaled_local(Vector2.ONE * (1.0 + 0.04 * shift)))
		if not active:
			draw_string_outline(font, pos + Vector2(-2, 5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 6, ink)
		var color := ink if active else cream
		draw_string_outline(font, pos, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 4, color)
		draw_string(font, pos, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


static func title_button(index: int, caption: String, action: Callable) -> Button:
	var button := TitleButton.new()
	button.text = caption
	button.number = index
	button.pressed.connect(action)
	return button


static func nav_button(button: Button, index: int) -> void:
	button.icon = icon(index)
	button.add_theme_constant_override("icon_max_width", 31)
	button.add_theme_constant_override("h_separation", 16)
	button.custom_minimum_size.y = 64
	button.add_theme_font_size_override("font_size", 22)
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, card(GOLD, 12, 3, 16))
		button.add_theme_color_override("font_" + state + "_color", INK)
		button.add_theme_color_override("icon_" + state + "_color", INK)


static func slider_row(parent: VBoxContainer, title: String, slider: HSlider, format_value: Callable) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var bar := HBoxContainer.new()
	row.add_child(bar)
	var caption := label(title, 21)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(caption)
	var value := label(format_value.call(slider.value), 22, GOLD)
	bar.add_child(value)
	slider.value_changed.connect(func(amount: float): value.text = format_value.call(amount))
	row.add_child(slider)


static func percent(amount: float) -> String:
	return "%d%%" % roundi(amount * 100.0)
