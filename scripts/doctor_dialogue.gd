extends Panel
## The shared presentation and local voice for the doctor's dialogue.
##
## 소세지 박사는 어디서나 하게체로 말한다("~하게", "~일세", "~라네", "~군"). 해요체는 쓰지 않는다.

enum VoiceCue { CURIOUS, AFFIRM, URGENT, GRUMBLE, STARTLED, CHUCKLE, SCOLD }

const VOICE_STREAMS := {
	VoiceCue.CURIOUS: preload("res://assets/audio/doctor/curious.wav"),
	VoiceCue.AFFIRM: preload("res://assets/audio/doctor/affirm.wav"),
	VoiceCue.URGENT: preload("res://assets/audio/doctor/urgent.wav"),
	VoiceCue.GRUMBLE: preload("res://assets/audio/doctor/grumble.wav"),
	VoiceCue.STARTLED: preload("res://assets/audio/doctor/startled.wav"),
	VoiceCue.CHUCKLE: preload("res://assets/audio/doctor/chuckle.wav"),
	VoiceCue.SCOLD: preload("res://assets/audio/doctor/scold.wav"),
}

const UI := preload("res://scripts/sauce_ui.gd")
const PORTRAIT := preload("res://assets/cartoon/doctor_hologram_head.png")
const PANEL_CRT := preload("res://assets/cartoon/doctor_dialogue_crt.gdshader")
const PORTRAIT_CRT := preload("res://assets/cartoon/doctor_portrait_crt.gdshader")
const PORTRAIT_SIZE := 72.0
const TEXT_X := 101.0
const PADDING := 14.0

var festival := false
var speaker_name := "소세지 박사 · 무전"
var _message := Label.new()
var _template := ""
var _values: Array = []
var _reveal: Tween
var _voice := AudioStreamPlayer.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	var shell := UI.box(Color("a8ddf3f2"), Color("ddfaff"), 11)
	shell.border_width_bottom = 2
	shell.shadow_color = Color("15364b85")
	shell.shadow_size = 5
	add_theme_stylebox_override("panel", shell)
	var panel_filter := ShaderMaterial.new()
	panel_filter.shader = PANEL_CRT
	if festival:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		resized.connect(queue_redraw)
	material = panel_filter

	var monitor := Panel.new()
	monitor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	monitor.clip_contents = true
	monitor.position = Vector2(PADDING, PADDING)
	monitor.size = Vector2.ONE * PORTRAIT_SIZE
	monitor.add_theme_stylebox_override("panel", UI.box(Color("15394d"), Color("efffff"), 7))
	add_child(monitor)
	var portrait := TextureRect.new()
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = PORTRAIT
	portrait.position = Vector2(3.0, 3.0)
	portrait.size = monitor.size - Vector2(6.0, 6.0)
	var filter := ShaderMaterial.new()
	filter.shader = PORTRAIT_CRT
	portrait.material = filter
	monitor.add_child(portrait)

	var speaker := UI.eyebrow(speaker_name, Color("215773"))
	speaker.position = Vector2(TEXT_X, 11.0)
	add_child(speaker)
	_message.position = Vector2(TEXT_X, 34.0)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_color_override("font_color", Color("132939"))
	_message.add_theme_font_size_override("font_size", 22)
	add_child(_message)
	_voice.name = "DoctorVoice"
	_voice.bus = &"SFX"
	_voice.volume_db = -5.0
	add_child(_voice)
	visibility_changed.connect(_on_visibility_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and not _template.is_empty():
		# Reflow after the child label has received the new locale, too.
		_layout_message.call_deferred(size.x)


func set_dialogue(line: String, width: float, values: Array = []) -> void:
	_template = line
	_values = values
	_layout_message(width)


func _layout_message(width: float) -> void:
	_message.text = _template if _values.is_empty() else tr(_template) % _values
	_message.size.x = maxf(24.0, width - TEXT_X - PADDING)
	_message.size.y = _message.get_line_height() * _message.get_line_count()
	size = Vector2(width, maxf(PORTRAIT_SIZE + PADDING * 2.0,
		_message.position.y + _message.size.y + PADDING * 1.25))


func place_above_player_hud(frame: Rect2) -> void:
	const HUD_GAP := 16.0
	position = Vector2(frame.get_center().x - size.x * 0.5,
		frame.end.y - HealthHud.PLAYER_HUD_TOP_OFFSET - HUD_GAP - size.y)


func reveal_dialogue() -> void:
	if is_instance_valid(_reveal):
		_reveal.kill()
	show()
	modulate.a = 0.3
	_reveal = create_tween()
	_reveal.tween_property(self, "modulate:a", 1.0, 0.13)


func is_reveal_complete() -> bool:
	return is_equal_approx(modulate.a, 1.0)


func play_voice(cue: VoiceCue, pitch := 1.0) -> void:
	if not is_visible_in_tree():
		return
	_voice.stop()
	_voice.stream = VOICE_STREAMS[cue]
	_voice.pitch_scale = pitch
	_voice.play()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_voice.stop()


func _draw() -> void:
	if festival:
		const Art := preload("res://scripts/hud_art.gd")
		Art.signboard(self,Rect2(Vector2(1,4),size),Art.INK,7,3)
		Art.signboard(self,Rect2(Vector2.ZERO,size),Color("b6e7f8"),7,3)
		for i in 3:
			Art.signboard(self,Rect2(size.x-46+9*i,13,8,14),Art.RED,5,0)
		return
	# The faint bars frame the dialogue signal.
	draw_line(Vector2(TEXT_X, 8.0), Vector2(size.x - PADDING, 8.0), Color("e4f9ff80"))
	draw_line(Vector2(TEXT_X, size.y - 8.0), Vector2(size.x - PADDING, size.y - 8.0),
		Color("4584a755"))
