class_name MayoTutorialHud
extends Control

const L10n := preload("res://scripts/i18n/language.gd")

## 튜토리얼이 화면에 띄우는 것 전부: 왼쪽 위의 수업 카드, 가야 할 곳의 표시, 등 뒤의 위협을
## 가리키는 화살표, 박사의 대화창, 수업을 마쳤을 때의 도장, 마지막 수료증.
##
## 3D 간판이 아니라 화면에 그린다. 월드에 놓은 글은 소스가 묻고 매대에 가려진다. 창이 아니라
## 시야(`frame`)에 맞추므로 위아래 검은 띠 밑으로 들어가지 않는다.

const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")
const TextAdvance := preload("res://scripts/cutscene_text_advance.gd")
const UI := preload("res://scripts/sauce_ui.gd")

# --- 수업 카드 ---------------------------------------------------------------
## 자리와 너비는 다른 스테이지의 임무 카드와 같다.
const CARD_OFFSET := Vector2(20.0, 18.0)
const CARD_WIDTH := 318.0
const OBJECTIVE_SIZE := 19

# --- 박사 대화창 -------------------------------------------------------------
const DIALOGUE_WIDTH := 720.0
const DIALOGUE_SHARE := 0.72
## 매대와 노즐 앞에서는 같은 자리에 [E] 안내가 뜬다. 그 위로 비켜 선다.
const STATION_LIFT := 56.0
const REVEAL_SECONDS := 0.13

# --- 등 뒤의 위협 ------------------------------------------------------------
const ARROW_RADIUS := 152.0
## 크게 그린다. 마요네즈로 덮인 바닥 위에서도 보여야 하는 표시다.
const ARROW_SIZE := 44.0
const ARROW_COLOR := Color("ff4530")
const ARROW_EDGE := Color(0.0, 0.0, 0.0, 0.85)
const ARROW_OUTLINE := 4.0
const ARROW_LABEL := "뒤!"
const ARROW_LABEL_SIZE := 20
const ARROW_PULSE_HZ := 2.2
## 이만큼 옆으로 벗어났을 때만 그린다. 정면에 보이는 것에는 화살표가 필요 없다.
const ARROW_MIN_ANGLE := deg_to_rad(28.0)

# --- 가야 할 곳 --------------------------------------------------------------
const MARKER_SIZE := 15.0
const MARKER_EDGE := Color(0.0, 0.0, 0.0, 0.65)
const MARKER_LABEL_SIZE := 16
const MARKER_LIFT := 26.0
const MARKER_BOB := 5.0
const MARKER_BOB_HZ := 1.1
const MARKER_RANGE := 160.0

# --- 통과 도장 ---------------------------------------------------------------
const STAMP_SECONDS := 2.1
const STAMP_TOP := 168.0
const STAMP_INK := Color("c8362b")
const STAMP_PAPER := Color("fff6df")

var world: Node3D
var tutorial: MayoTutorial
var frame := Rect2()

var _clock := 0.0
var _doctor_dialogue: DoctorDialogue
var _shown_line := -1
var _line_age := 0.0
var _lift := 0.0

var _card: PanelContainer
var _lesson_label: Label
var _objective: HFlowContainer
var _progress: ProgressRow
var _shown_objective := ""
var _shown_lesson := 0

var _stamp_left := 0.0
var _stamp_title := ""
var _stamp_word := ""

var _certificate: ColorRect
var _paper: PanelContainer
var _advance: TextAdvance


func _ready() -> void:
	name = "TutorialHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_card()
	_doctor_dialogue = DoctorDialogue.new()
	_doctor_dialogue.speaker_name = "소세지 박사"
	add_child(_doctor_dialogue)
	_doctor_dialogue.hide()


func set_frame(new_frame: Rect2) -> void:
	frame = new_frame
	if _card != null:
		_card.position = frame.position + CARD_OFFSET
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	_stamp_left = maxf(_stamp_left - delta, 0.0)
	_update_card()
	_update_doctor_dialogue(delta)
	_update_certificate()
	# 화살표는 카메라를, 표시는 플레이어를 따라가므로 매 프레임 다시 그린다.
	queue_redraw()


func _draw() -> void:
	if world == null or tutorial == null or frame.size.x <= 0.0 or not tutorial.is_running():
		return
	if not tutorial.certificate_open:
		_draw_marker()
		_draw_arrow()
	_draw_stamp()


# ---------------------------------------------------------------------------
# 수업 카드
# ---------------------------------------------------------------------------

func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "LessonCard"
	_card.theme = UI.theme()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.position = frame.position + CARD_OFFSET
	_card.add_theme_stylebox_override("panel", UI.box(Color(0.08, 0.13, 0.16, 0.93), UI.EDGE, 10, 14.0))
	add_child(_card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = CARD_WIDTH
	column.add_theme_constant_override("separation", 7)
	_card.add_child(column)
	_lesson_label = UI.eyebrow("")
	column.add_child(_lesson_label)
	_objective = HFlowContainer.new()
	_objective.name = "Objective"
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective.add_theme_constant_override("h_separation", 6)
	_objective.add_theme_constant_override("v_separation", 5)
	column.add_child(_objective)
	_progress = ProgressRow.new()
	column.add_child(_progress)
	_card.hide()


static func lesson_title(number: int) -> String:
	if number <= 0 or number >= MayoTutorial.LESSON_NAMES.size():
		return ""
	var title := L10n.t(MayoTutorial.LESSON_NAMES[number])
	return title if number > 7 else L10n.t("%d교시 · %s") % [number, title]


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_shown_lesson = 0
		_shown_objective = ""


func _update_card() -> void:
	var text := tutorial.objective() if tutorial != null and tutorial.is_running() else ""
	_card.visible = not text.is_empty() and not tutorial.certificate_open
	if tutorial == null:
		return
	var number := tutorial.lesson()
	if number != _shown_lesson:
		if number == _shown_lesson + 1 and _shown_lesson > 0:
			_stamp(_shown_lesson)
		_shown_lesson = number
		_lesson_label.text = lesson_title(number)
		_lesson_label.add_theme_color_override("font_color", UI.ACCENT if number == 8 else UI.MINT)
	_progress.show_count(tutorial.progress, tutorial.goal)
	# 키를 바꾸면 카드의 키도 바뀐다.
	var spelled := MayoTutorial.spell_keys(text)
	if spelled == _shown_objective:
		return
	_shown_objective = spelled
	_fill_objective(L10n.t(text))
	_card.reset_size.call_deferred()


## 낱말마다 라벨 하나, 키마다 키캡 하나. 좁아지면 낱말 사이에서 줄이 바뀐다.
func _fill_objective(text: String) -> void:
	for old in _objective.get_children():
		_objective.remove_child(old)
		old.queue_free()
	for part in text.replace("{", " {").replace("}", "} ").split(" ", false):
		if part.begins_with("{"):
			_add_key(part.trim_prefix("{").trim_suffix("}"))
			continue
		var word := Label.new()
		word.text = part
		word.add_theme_font_size_override("font_size", OBJECTIVE_SIZE)
		word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_objective.add_child(word)


func _add_key(token: String) -> void:
	if token == "move":
		for key in MayoTutorial.key_name("move").split(" "):
			_objective.add_child(_key_cap(key))
		return
	_objective.add_child(_key_cap(MayoTutorial.key_name(token),
		{"mouse": 0, "lmb": 1, "rmb": 2}.get(token, -1)))


func _key_cap(text: String, mouse_button := -1) -> Control:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var shell := UI.box(Color("f4ead6"), Color("a99c82"), 5, 8.0)
	shell.content_margin_top = 1.0
	shell.content_margin_bottom = 1.0
	shell.border_width_bottom = 3
	cap.add_theme_stylebox_override("panel", shell)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	cap.add_child(row)
	if mouse_button >= 0:
		row.add_child(MouseIcon.new(mouse_button))
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = 12.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", UI.INK)
	label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)
	return cap


## 마우스 그림. 0은 움직이기, 1은 왼쪽 단추, 2는 오른쪽 단추.
class MouseIcon extends Control:
	const BODY := Color("2b3b44")
	const LIT := Color("e8604c")
	var button := 0

	func _init(which := 0) -> void:
		button = which
		custom_minimum_size = Vector2(26.0 if which == 0 else 16.0, 21.0)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var body := Rect2((size.x - 14.0) * 0.5, 0.5, 14.0, 20.0)
		if button > 0:
			var lit := StyleBoxFlat.new()
			lit.bg_color = LIT
			if button == 1:
				lit.corner_radius_top_left = 7
			else:
				lit.corner_radius_top_right = 7
			draw_style_box(lit, Rect2(body.position + Vector2(0.0 if button == 1 else 7.0, 0.0), Vector2(7.0, 9.0)))
		var shell := StyleBoxFlat.new()
		shell.draw_center = false
		shell.border_color = BODY
		shell.set_border_width_all(2)
		shell.set_corner_radius_all(7)
		draw_style_box(shell, body)
		var middle := body.get_center().x
		draw_line(Vector2(middle, body.position.y + 1.0), Vector2(middle, body.position.y + 9.0), BODY, 1.5)
		draw_line(Vector2(body.position.x + 1.0, body.position.y + 9.0), Vector2(body.end.x - 1.0, body.position.y + 9.0), BODY, 1.5)
		if button > 0:
			return
		for side in [-1.0, 1.0]:
			var tip := Vector2(body.get_center().x + side * 13.0, body.get_center().y)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 5.0, -4.0), tip + Vector2(-side * 5.0, 4.0)]), LIT)


## 지금 단계의 진척. 몇 개짜리 일은 점으로, 백 분율은 막대로 그린다.
class ProgressRow extends Control:
	var _value := 0
	var _goal := 0

	func _init() -> void:
		custom_minimum_size.y = 13.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide()

	func show_count(value: int, goal: int) -> void:
		visible = goal > 0
		if value == _value and goal == _goal:
			return
		_value = value
		_goal = goal
		queue_redraw()

	func _draw() -> void:
		if _goal >= 20:
			var track := Rect2(0.0, 2.0, size.x, 9.0)
			draw_style_box(UI.box(UI.INK, UI.EDGE, 4), track)
			var filled := track.size.x * clampf(float(_value) / float(_goal), 0.0, 1.0)
			if filled > 5.0:
				draw_style_box(UI.box(UI.MINT, Color.TRANSPARENT, 4), Rect2(track.position, Vector2(filled, track.size.y)))
			return
		for index in _goal:
			var at := Vector2(7.0 + 19.0 * float(index), 6.5)
			draw_circle(at, 6.0, UI.MINT if index < _value else UI.INK, true, -1.0, true)
			draw_arc(at, 6.0, 0.0, TAU, 20, UI.MINT if index < _value else UI.EDGE, 1.5, true)


# ---------------------------------------------------------------------------
# 박사 대화창
# ---------------------------------------------------------------------------

func _update_doctor_dialogue(delta: float) -> void:
	var line := tutorial.current_line() if tutorial != null and tutorial.is_running() else ""
	if line.is_empty() or frame.size.x <= 0.0:
		_doctor_dialogue.hide()
		_shown_line = -1
		return
	var line_id := tutorial.current_line_id()
	var fresh := line_id != _shown_line
	_shown_line = line_id
	_line_age = 0.0 if fresh else _line_age + delta
	_doctor_dialogue.show()
	var width := minf(DIALOGUE_WIDTH, frame.size.x * DIALOGUE_SHARE)
	_doctor_dialogue.set_dialogue(_break_between_words(line, width), width)
	_doctor_dialogue.place_above_player_hud(frame)
	var busy: bool = world.local_at_station() or not world.local_sauce_part_hint().is_empty()
	_lift = move_toward(_lift, STATION_LIFT if busy else 0.0, delta * 320.0)
	_doctor_dialogue.position.y -= _lift
	_doctor_dialogue.modulate.a = minf(tutorial.current_line_alpha(),
		0.3 + 0.7 * clampf(_line_age / REVEAL_SECONDS, 0.0, 1.0))
	if fresh and _doctor_dialogue.is_visible_in_tree():
		_doctor_dialogue.play_voice(tutorial.current_voice())


## 라벨의 자동 줄바꿈은 한글 낱말을 가운데서 끊는다. 낱말 사이에서만 바뀌게 미리 나눈다.
func _break_between_words(text: String, width: float) -> String:
	var label: Label = _doctor_dialogue._message
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var room := width - DoctorDialogue.TEXT_X - DoctorDialogue.PADDING - 2.0
	var lines := PackedStringArray([""])
	for word in text.split(" "):
		var last := lines[lines.size() - 1]
		var longer := word if last.is_empty() else last + " " + word
		if not last.is_empty() and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > room:
			lines.push_back(word)
		else:
			lines[lines.size() - 1] = longer
	return "\n".join(lines)


# ---------------------------------------------------------------------------
# 통과 도장
# ---------------------------------------------------------------------------

func _stamp(number: int) -> void:
	_stamp_left = STAMP_SECONDS
	_stamp_title = lesson_title(number)
	_stamp_word = L10n.t("합격") if number == 8 else L10n.t("통과")
	if tutorial != null:
		tutorial.play_chime()


func _draw_stamp() -> void:
	if _stamp_left <= 0.0:
		return
	var age := STAMP_SECONDS - _stamp_left
	# 위에서 쿵 찍힌다: 크게 시작해서 제 크기로 떨어진다.
	var fall := 1.0 - clampf(age / 0.15, 0.0, 1.0)
	var alpha := clampf(age / 0.07, 0.0, 1.0) * clampf(_stamp_left / 0.35, 0.0, 1.0)
	var font := ThemeDB.fallback_font
	var title_wide := font.get_string_size(_stamp_title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19).x
	var word_wide := font.get_string_size(_stamp_word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 50).x
	var size_of := Vector2(maxf(title_wide, word_wide) + 56.0, 112.0)
	var centre := Vector2(frame.get_center().x, frame.position.y + STAMP_TOP)
	draw_set_transform(centre, deg_to_rad(-6.0), Vector2.ONE * (1.0 + 1.1 * fall * fall))
	var paper := UI.box(Color(STAMP_PAPER, 0.94 * alpha), Color(STAMP_INK, alpha), 12)
	paper.set_border_width_all(5)
	paper.shadow_color = Color(0.0, 0.0, 0.0, 0.3 * alpha)
	paper.shadow_size = 8
	draw_style_box(paper, Rect2(-size_of * 0.5, size_of))
	var inner := UI.box(Color.TRANSPARENT, Color(STAMP_INK, alpha * 0.75), 7)
	inner.draw_center = false
	inner.set_border_width_all(2)
	draw_style_box(inner, Rect2(-size_of * 0.5 + Vector2.ONE * 9.0, size_of - Vector2.ONE * 18.0))
	draw_string(font, Vector2(-title_wide * 0.5, -22.0), _stamp_title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, Color(UI.INK, alpha))
	draw_string(font, Vector2(-word_wide * 0.5, 33.0), _stamp_word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 50, Color(STAMP_INK, alpha))
	draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------------------
# 수료증
# ---------------------------------------------------------------------------

func _update_certificate() -> void:
	if tutorial == null or not tutorial.certificate_open:
		if _certificate != null:
			_certificate.queue_free()
			_certificate = null
		return
	if _certificate == null:
		_build_certificate()
	_certificate.modulate.a = move_toward(_certificate.modulate.a, 1.0, get_process_delta_time() * 4.0)
	if _certificate.modulate.a >= 1.0:
		_advance.mark_text_complete()
	_advance.place_below(_paper)


func _build_certificate() -> void:
	_certificate = ColorRect.new()
	_certificate.name = "Certificate"
	_certificate.color = UI.SHADE
	_certificate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_certificate.modulate.a = 0.0
	add_child(_certificate)
	_certificate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 대화창은 수료증 위에 남는다. 박사의 마지막 인사가 함께 보인다.
	move_child(_certificate, _doctor_dialogue.get_index())
	_paper = PanelContainer.new()
	_paper.theme = UI.theme()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sheet := UI.box(STAMP_PAPER, Color("d7a94a"), 8, 44.0)
	sheet.set_border_width_all(6)
	sheet.shadow_color = Color(0.0, 0.0, 0.0, 0.4)
	sheet.shadow_size = 14
	_paper.add_theme_stylebox_override("panel", sheet)
	_certificate.add_child(_paper)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 560.0
	column.add_theme_constant_override("separation", 12)
	_paper.add_child(column)
	_write(column, "소세지 박사의 신입 요원 속성 학원", 17, Color("8a6d3b"))
	_write(column, "수 료 증", 52, UI.INK)
	_write(column, "위 사람은 문 닫은 야시장에서 열린 속성 과정을\n끝까지 마쳤기에 이 증서를 드립니다.", 20, Color("3c3527"))
	var rule := ColorRect.new()
	rule.color = Color("d7a94a")
	rule.custom_minimum_size.y = 2.0
	column.add_child(rule)
	var seconds := int(tutorial.play_seconds)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)
	for entry in [["걸린 시간", L10n.t("%d분 %02d초") % [floori(seconds / 60.0), seconds % 60]],
			["미끄러진 횟수", L10n.t("%d번") % tutorial.slip_count], ["쓰러진 횟수", L10n.t("%d번") % tutorial.fall_count]]:
		var cell := VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cell)
		_write(cell, entry[0], 15, Color("8a6d3b"))
		_write(cell, entry[1], 27, UI.INK)
	_write(column, L10n.t("박사의 한마디 · ") + remark(tutorial.slip_count, tutorial.fall_count), 19, STAMP_INK)
	_write(column, "소세지 박사  (홀로그램이라 도장은 못 찍음)", 16, Color("6d604a"))
	_advance = TextAdvance.new()
	_certificate.add_child(_advance)
	_advance.advance_requested.connect(func(_page: int) -> void: tutorial.finish())
	_advance.present(0, "퇴근하기")
	_paper.resized.connect(_place_paper)
	_place_paper()


## 아래쪽 대화창과 겹치지 않게 화면 가운데보다 조금 위에 놓는다.
func _place_paper() -> void:
	if not is_instance_valid(_paper):
		return
	var area := frame if frame.size.x > 0.0 else get_viewport_rect()
	_paper.position = Vector2(area.get_center().x - _paper.size.x * 0.5,
		area.position.y + maxf(24.0, (area.size.y - 320.0 - _paper.size.y) * 0.5))


static func remark(slips: int, falls: int) -> String:
	if falls > 0:
		return L10n.t("쓰러져도 다시 일어나는 게 재능이라네.")
	if slips > 1:
		return L10n.t("미끄러지는 데 소질이 있군.")
	if slips == 1:
		return L10n.t("한 번 미끄러진 건 내 탓으로 해 두지.")
	return L10n.t("흠잡을 데가 없군. 재미없게.")


func _write(parent: Control, text: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent.get_parent() == _paper:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


# ---------------------------------------------------------------------------
# 등 뒤의 위협
# ---------------------------------------------------------------------------

## 화면 가운데를 도는 화살표가 돌아볼 쪽을 가리킨다. "뒤를 보라"는 말의 전부이고, 카메라는
## 플레이어에게서 빼앗지 않는다.
func _draw_arrow() -> void:
	var at: Vector3 = tutorial.threat_position()
	if at == Vector3.INF:
		return
	var camera := world.get("_camera") as Camera3D
	if camera == null or not is_instance_valid(camera):
		return
	# 카메라 좌표에서 +z는 등 뒤다. x/z 각도가 곧 돌아야 하는 각도다.
	var local: Vector3 = camera.global_transform.affine_inverse() * at
	var angle := atan2(local.x, -local.z)
	if absf(angle) < ARROW_MIN_ANGLE:
		return
	var direction := Vector2(sin(angle), -cos(angle))
	var tip := frame.get_center() + direction * ARROW_RADIUS
	var side := Vector2(-direction.y, direction.x)
	var tint := Color(ARROW_COLOR, 0.78 + 0.22 * sin(_clock * TAU * ARROW_PULSE_HZ))
	var points := PackedVector2Array([
		tip + direction * ARROW_SIZE * 0.6,
		tip - direction * ARROW_SIZE * 0.4 + side * ARROW_SIZE * 0.5,
		tip - direction * ARROW_SIZE * 0.4 - side * ARROW_SIZE * 0.5,
	])
	var outline := PackedVector2Array([points[0], points[1], points[2], points[0]])
	draw_polyline(outline, ARROW_EDGE, ARROW_OUTLINE)
	draw_colored_polygon(points, tint)
	draw_polyline(outline, ARROW_EDGE, 1.5)
	# 화살표만 있으면 "저리 가라"로도 읽힌다.
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(L10n.t(ARROW_LABEL), HORIZONTAL_ALIGNMENT_LEFT, -1.0, ARROW_LABEL_SIZE).x
	var label_at := tip + direction * (ARROW_SIZE * 0.6 + float(ARROW_LABEL_SIZE)) - Vector2(width * 0.5, 0.0)
	draw_string(font, label_at + Vector2(2.0, 2.0), L10n.t(ARROW_LABEL), HORIZONTAL_ALIGNMENT_LEFT, -1.0, ARROW_LABEL_SIZE, ARROW_EDGE)
	draw_string(font, label_at, L10n.t(ARROW_LABEL), HORIZONTAL_ALIGNMENT_LEFT, -1.0, ARROW_LABEL_SIZE, tint)


# ---------------------------------------------------------------------------
# 가야 할 곳
# ---------------------------------------------------------------------------

func _draw_marker() -> void:
	var at: Vector3 = tutorial.marker_position()
	if at == Vector3.INF:
		return
	var camera := world.get("_camera") as Camera3D
	if camera == null or not is_instance_valid(camera) or camera.global_position.distance_to(at) > MARKER_RANGE:
		return
	var local: Vector3 = camera.global_transform.affine_inverse() * at
	var behind := local.z >= -0.001
	var screen := frame.get_center() if behind else camera.unproject_position(at)
	var margin := minf(95.0, minf(frame.size.x, frame.size.y) * 0.2)
	var outside := behind or not frame.grow(-margin).has_point(screen)
	if outside:
		# 다른 곳을 보고 있어도 어느 쪽으로 돌아야 하는지 알 수 있게 가장자리에 붙인다.
		var direction := Vector2(local.x, -local.y)
		if behind:
			direction = Vector2(1.0 if local.x >= 0 else -1.0, 0.0)
		if direction.length_squared() < 0.01:
			direction = Vector2.RIGHT
		var half := (frame.size * 0.5 - Vector2(110.0, 115.0)).max(frame.size * 0.2)
		screen = frame.get_center() + direction * minf(half.x / maxf(absf(direction.x), 0.001),
			half.y / maxf(absf(direction.y), 0.001))
	var tint: Color = tutorial.marker_color()
	var centre := screen - Vector2(0.0, MARKER_LIFT + sin(_clock * TAU * MARKER_BOB_HZ) * MARKER_BOB)
	var diamond := PackedVector2Array([
		centre + Vector2(0.0, -MARKER_SIZE),
		centre + Vector2(MARKER_SIZE * 0.72, 0.0),
		centre + Vector2(0.0, MARKER_SIZE),
		centre + Vector2(-MARKER_SIZE * 0.72, 0.0),
	])
	draw_colored_polygon(diamond, tint)
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), MARKER_EDGE, 2.0)
	var label := L10n.t(tutorial.marker_label())
	if label.is_empty():
		return
	if outside:
		label = label + " →" if screen.x > frame.get_center().x else "← " + label
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, MARKER_LABEL_SIZE).x
	var label_at := centre + Vector2(-width * 0.5, -MARKER_SIZE - 8.0)
	# 매대 간판이나 차양 위에서도 읽히게 판을 깐다.
	draw_style_box(UI.box(Color(0.05, 0.08, 0.10, 0.82), Color(tint, 0.55), 6),
		Rect2(label_at - Vector2(9.0, float(MARKER_LABEL_SIZE) + 1.0), Vector2(width + 18.0, float(MARKER_LABEL_SIZE) + 10.0)))
	draw_string(font, label_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, MARKER_LABEL_SIZE, tint)
