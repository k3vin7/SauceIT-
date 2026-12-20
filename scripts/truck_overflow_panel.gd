class_name TruckOverflowPanel
extends PanelContainer

const L10n := preload("res://scripts/i18n/language.gd")

## 돌아가는 트럭의 진열장 정리 화면(`TruckOverflowVote`, `MayoNet.overflow_*`). 결과 화면 자리에 뜬다.
## 카드를 눌러 박사에게 보낼 물건을 고르고 "결정하기"를 누른다. 카드에는 모두의 표가 바로 보인다.
## 정해지면 보낸 카드에 도장이 찍힌다. 경계에서 표가 같았으면 화살표가 그 카드들 위를 돌다가
## 방장이 뽑은 카드에서 멈춘다(룰렛 판 모양은 쓰지 않는다). 돈의 숫자는 보이지 않는다.

const UI := preload("res://scripts/sauce_ui.gd")
const CARD_SIZE := Vector2(136.0, 96.0)
## 화살표가 뽑기 하나 동안 건너뛰는 횟수와, 멈춘 뒤 도장이 찍힐 때까지 머무는 비율.
const ARROW_HOPS := 15
const ARROW_LAND := 0.78
const STAMP := Color("6e2b25")

var session: MayoNet
var _info: Label
var _clock: Label
var _grid: GridContainer
var _cards: Array[Button] = []
var _arrows: Array[Label] = []
var _confirm: Button
var _footer: Label
var _shown_stage := 0
var _result_clock := 0.0


func _ready() -> void:
	name = "OverflowPanel"
	custom_minimum_size = Vector2(760.0, 0.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	column.add_child(UI.eyebrow("돌아가는 트럭", UI.GOLD))
	var title := Label.new()
	title.text = "진열장 정리"
	title.add_theme_font_size_override("font_size", 34)
	column.add_child(title)
	_info = _label(15, UI.MUTED)
	column.add_child(_info)
	_clock = _label(18, UI.GOLD)
	_clock.name = "Clock"
	column.add_child(_clock)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 8)
	# 화살표가 카드 위에 뜰 자리.
	_grid.add_theme_constant_override("v_separation", 26)
	var grid_pad := MarginContainer.new()
	grid_pad.add_theme_constant_override("margin_top", 20)
	grid_pad.add_child(_grid)
	column.add_child(grid_pad)
	_confirm = Button.new()
	_confirm.name = "Confirm"
	_confirm.focus_mode = Control.FOCUS_NONE
	_confirm.custom_minimum_size.y = 50.0
	UI.primary(_confirm)
	_confirm.pressed.connect(_on_confirm)
	column.add_child(_confirm)
	_footer = _label(14, UI.MUTED)
	column.add_child(_footer)
	refresh()


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


## 방장이 알려 온 투표의 모습을 다시 그린다(`MayoNet.overflow_changed`).
func refresh() -> void:
	if session == null or _grid == null:
		return
	var cards: Array = session.overflow_cards
	if _cards.size() != cards.size():
		_build_cards(cards.size())
	if session.overflow_stage != _shown_stage:
		_shown_stage = session.overflow_stage
		_result_clock = 0.0
	var send: int = session.overflow_send
	_info.text = (L10n.t("가져온 물건이 진열장에 다 들어가지 않아요. 박사에게 보낼 물건 %d개를 골라 주세요. ")
		+ L10n.t("표를 많이 받은 것부터 보내요.\n트럭에서는 진품인지 가품인지만 알 수 있어요. ")
		+ L10n.t("보낸 물건은 진품이어도 가품 값으로 팔려 통장에 들어가요.")) % send
	var done: bool = session.overflow_confirmed.has(session.local_id())
	_confirm.visible = session.overflow_stage == 1
	_confirm.disabled = done
	_confirm.text = L10n.t("결정함 · 다른 사람을 기다려요") if done \
		else L10n.t("결정하기 · %d/%d개 골랐어요") % [session.overflow_mine.size(), send]
	_footer.text = "결정하지 않은 사람의 표도 시간이 다 되면 그때까지 고른 대로 세요." \
		if session.overflow_stage == 1 else ""
	_paint()


func _build_cards(count: int) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	_arrows.clear()
	for index in count:
		var card := Button.new()
		card.name = "Card%d" % index
		card.custom_minimum_size = CARD_SIZE
		card.focus_mode = Control.FOCUS_NONE
		card.add_theme_font_size_override("font_size", 15)
		card.pressed.connect(_on_card.bind(index))
		var arrow := Label.new()
		arrow.name = "Arrow"
		arrow.text = "▼"
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow.add_theme_font_size_override("font_size", 26)
		arrow.add_theme_color_override("font_color", UI.GOLD)
		arrow.add_theme_color_override("font_outline_color", UI.INK)
		arrow.add_theme_constant_override("outline_size", 8)
		arrow.set_anchors_preset(Control.PRESET_CENTER_TOP)
		arrow.position = Vector2(CARD_SIZE.x * 0.5 - 16.0, -32.0)
		arrow.size = Vector2(32.0, 30.0)
		arrow.hide()
		card.add_child(arrow)
		_grid.add_child(card)
		_cards.push_back(card)
		_arrows.push_back(arrow)


func _on_card(index: int) -> void:
	if session != null:
		session.toggle_overflow_pick(index)


func _on_confirm() -> void:
	if session != null:
		session.confirm_overflow_picks()


func _process(delta: float) -> void:
	if session == null:
		return
	if session.overflow_stage == 2:
		_result_clock += delta
	_paint()


## 화살표가 지금 가리키는 카드, 없으면 -1. 뽑기 하나마다 `OVERFLOW_SPIN_SECONDS` 동안, 아직 안 뽑힌
## 동점 카드들 위를 점점 느리게 건너뛰다가 방장이 뽑은 카드에서 멈춘다.
func arrow_card() -> int:
	if session == null or session.overflow_stage != 2 or session.overflow_chosen.is_empty():
		return -1
	var spin: float = session.OVERFLOW_SPIN_SECONDS
	var round_index := int(_result_clock / spin)
	if round_index >= session.overflow_chosen.size():
		return -1
	var pool := PackedInt32Array()
	for index in session.overflow_tied:
		if not session.overflow_chosen.slice(0, round_index).has(index):
			pool.push_back(index)
	var target: int = session.overflow_chosen[round_index]
	var target_at := pool.find(target)
	if pool.is_empty() or target_at < 0:
		return target
	var t := clampf((_result_clock - round_index * spin) / (spin * ARROW_LAND), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)
	var step := mini(int(eased * ARROW_HOPS), ARROW_HOPS)
	return pool[posmod(target_at - ARROW_HOPS + step, pool.size())]


## 보낸 카드인가. 뽑기로 보낸 카드는 화살표가 멈춘 뒤에야 도장이 찍힌다.
func stamped(index: int) -> bool:
	if session == null or session.overflow_stage != 2 or not session.overflow_sent.has(index):
		return false
	var draw: int = session.overflow_chosen.find(index)
	return draw < 0 or _result_clock >= (draw + 1) * session.OVERFLOW_SPIN_SECONDS


func spinning() -> bool:
	return session != null and session.overflow_stage == 2 \
		and _result_clock < session.overflow_chosen.size() * session.OVERFLOW_SPIN_SECONDS


func _paint() -> void:
	var stage: int = session.overflow_stage
	var done: bool = session.overflow_confirmed.has(session.local_id())
	var pointed := arrow_card()
	for index in _cards.size():
		if index >= session.overflow_cards.size():
			break
		var card: Dictionary = session.overflow_cards[index]
		var votes: int = session.overflow_counts[index] if index < session.overflow_counts.size() else 0
		var where := L10n.t("새로 가져옴") if bool(card.get("new", false)) else L10n.t("진열장")
		var sent := stamped(index)
		var button := _cards[index]
		var text := "%s\n%s" % [TruckOverflowVote.card_text(card),
			L10n.t("박사에게 보냄") if sent else L10n.t("%s · 표 %d") % [where, votes]]
		if button.text != text:
			button.text = text
		button.disabled = stage != 1 or done
		var picked: bool = stage == 1 and session.overflow_mine.has(index)
		var fill := STAMP if sent else UI.PANEL_RAISED
		var edge := UI.ACCENT if sent else (UI.GOLD if picked or pointed == index else UI.EDGE)
		var box := UI.box(fill, edge, 8, 6.0)
		box.set_border_width_all(3 if picked or sent or pointed == index else 1)
		for style in ["normal", "hover", "pressed", "disabled"]:
			button.add_theme_stylebox_override(style, box)
		button.add_theme_color_override("font_disabled_color", UI.CREAM if sent or stage == 1 else UI.MUTED)
		_arrows[index].visible = pointed == index
	if stage == 1:
		_clock.text = L10n.t("남은 시간 %d초 · 결정 %d/%d명") % [ceili(session.overflow_left),
			session.overflow_confirmed.size(), session.result_continue_status().y]
	elif spinning():
		_clock.text = L10n.t("표가 같은 물건이 있어요 · 화살표가 고르는 중...")
	elif stage == 2:
		_clock.text = L10n.t("정리 끝 · 보낸 물건 %d개는 가품 값으로 통장에 입금됐어요") % session.overflow_sent.size()
