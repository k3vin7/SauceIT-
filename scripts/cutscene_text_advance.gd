extends Label
## One advance per visible page, after its last character has had a frame to draw.

signal advance_requested(page: int)

var _page := -1
var _complete_frame := -1
var _requested := false
var _wait_for_party := false
var _action := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_theme_color_override("font_color", Color("ecfcff"))
	add_theme_color_override("font_outline_color", Color("101c25"))
	add_theme_constant_override("outline_size", 6)
	add_theme_font_size_override("font_size", 17)
	close_page()


func present(page: int, action := "다음", wait_for_party := false) -> void:
	_page = page
	_complete_frame = -1
	_requested = false
	_wait_for_party = wait_for_party
	_action = action
	hide()
	set_process_input(true)


func mark_text_complete() -> void:
	if _page >= 0 and _complete_frame == -1:
		_complete_frame = Engine.get_process_frames()


func can_advance() -> bool:
	return _page >= 0 and _complete_frame >= 0 and Engine.get_process_frames() > _complete_frame


func place_below(panel: Control) -> void:
	visible = can_advance() and (not _requested or _wait_for_party)
	text = "팀원 입력 대기 중" if _requested else tr("Space / E · %s") % tr(_action)
	size = Vector2(panel.size.x, 25.0)
	position = panel.position + Vector2(0.0, panel.size.y + 5.0)


func close_page() -> void:
	_page = -1
	hide()
	set_process_input(false)


func _input(event: InputEvent) -> void:
	var key := pressed_key(event, true)
	if key != KEY_SPACE and key != KEY_E:
		return
	get_viewport().set_input_as_handled()
	if not event.is_echo():
		request_page()


func request_page() -> void:
	if not _requested and can_advance():
		_requested = true
		advance_requested.emit(_page)


static func pressed_key(event: InputEvent, allow_echo := false) -> int:
	if event is not InputEventKey or not event.pressed or (event.echo and not allow_echo):
		return KEY_NONE
	return event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
