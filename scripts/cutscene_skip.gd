extends Label
## One physical key, held continuously in one film. An OS repeat or a key
## already down when the camera cuts cannot start the following film's timer.
signal requested

const UI := preload("res://scripts/sauce_ui.gd")
const TextAdvance := preload("res://scripts/cutscene_text_advance.gd")
const HOLD_SECONDS := 2.0
const KEYS := [KEY_SPACE, KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]
var _can_skip := false
var _key := KEY_NONE
var _seconds := 0.
var _page_control: TextAdvance
var _pressed_page := -1


func setup(allowed: bool, pages: TextAdvance = null) -> void:
	_can_skip = allowed
	_page_control = pages
	name = "HoldToSkip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	text = "Space / E / Enter / Esc · 2초 눌러 건너뛰기" if allowed else "방장이 건너뛸 수 있습니다"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_color_override("font_color", UI.CREAM)
	add_theme_color_override("font_outline_color", Color.BLACK)
	add_theme_constant_override("outline_size", 6)
	add_theme_font_size_override("font_size", 19)
	set_anchors_preset(Control.PRESET_TOP_RIGHT if pages != null else Control.PRESET_BOTTOM_RIGHT)
	offset_left = -668.
	offset_right = -36.
	offset_top = 21. if pages != null else -60.
	offset_bottom = offset_top + 34.
	_cancel()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_cancel()


func _cancel() -> void:
	_key = KEY_NONE
	_seconds = 0.
	_pressed_page = -1
	set_process(false)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not is_visible_in_tree():
		return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key not in KEYS:
		return
	if not _can_skip and _page_control != null and key in [KEY_E, KEY_SPACE]:
		return # Guests can still vote to advance a single page.
	get_viewport().set_input_as_handled()
	if not _can_skip or event.echo:
		return
	if event.pressed:
		if _key == KEY_NONE:
			_key = key
			set_process(true)
			if is_instance_valid(_page_control) and _page_control.can_advance() and key in [KEY_SPACE, KEY_E]:
				_pressed_page = _page_control._page
	elif key == _key:
		# A deliberate tap is still "next page". A cancelled hold changes nothing.
		var tap := _seconds < .45 and _pressed_page >= 0 and is_instance_valid(_page_control) \
			and _pressed_page == _page_control._page
		_cancel()
		if tap:
			_page_control.request_page()


func _process(delta: float) -> void:
	if _key == KEY_NONE:
		return
	_seconds += delta
	queue_redraw()
	if _seconds + .000001 >= HOLD_SECONDS:
		_cancel()
		requested.emit()


func _draw() -> void:
	if _key == KEY_NONE:
		return
	var track := Rect2(size.x - 300., size.y + 4., 300., 6.)
	draw_rect(track.grow(2.), Color("102031df"))
	draw_rect(track, Color("586273"))
	track.size.x *= minf(1., _seconds / HOLD_SECONDS)
	draw_rect(track, UI.GOLD)
