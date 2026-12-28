class_name SauceDebug
extends RefCounted

const L10n := preload("res://scripts/i18n/language.gd")

## 디버그 모드: 개발하면서 쓰는 지름길을 한곳에 모은 것. 옵션 창의 "디버그" 분류로 나온다.
##
##   * 개발용 실행에서만 보인다(`available`). 출시용으로 내보낸 빌드에는 분류 자체가 없다.
##   * 게임을 켤 때마다 꺼진 상태로 시작한다(저장하지 않는다).
##   * 같이하기에서는 방장이 켠 방에서만, 그 방의 전원이 쓸 수 있다.
##   * 팀 돈 +100: 사무실에서. 내 플레이어 옵션과 파츠 바꾸기: 스테이지에서.
##   * 텍사스 구역별 완료 보고와 초기화는 팀 전체에 적용된다.
##
## 나중에 통째로 걷어낼 때 지울 것:
##   1. 이 파일 `scripts/debug_tools.gd`
##   2. `scripts/app_root.gd`의 `_open_options`에서 "DEBUG" 표시가 붙은 블록
##   3. `scripts/net_game.gd`에서 "# -- DEBUG" 와 "# -- /DEBUG" 사이
##   4. `scripts/mayo_prototype.gd`와 `scripts/player_controller.gd`의 플레이어 디버그 처리
##   5. 디버그 옵션과 파츠를 확인하는 회귀 검사
## 지운 뒤에는 `MayoNet.PROTOCOL_VERSION`을 올린다(통신 함수가 줄어든다).

const MONEY_STEP := 100
enum PlayerOption { INVINCIBLE, DOUBLE_SPEED, INFINITE_SAUCE }
const PLAYER_OPTIONS := ["플레이어 무적", "플레이어 이동 속도 2배", "소스 무한"]
# 앱 본체(`SauceApp`)나 세션(`MayoNet`)을 이름으로 가리키지 않는다: 세션이 이 파일을 쓰고 앱이
# 스테이지를 미리 읽어 두기 때문에, 이름으로 가리키면 서로를 물고 도는 로딩이 된다.
const UI := preload("res://scripts/sauce_ui.gd")


## 이 실행에서 디버그 분류를 보여 줄 것인가.
static func available() -> bool:
	return OS.is_debug_build()


static func _add_texas_missions(page: VBoxContainer, space: Node) -> Array[CheckButton]:
	var buttons: Array[CheckButton] = []
	if not is_instance_valid(space) or not space.has_method("debug_texas_mission_names"):
		return buttons
	var names: Array = space.debug_texas_mission_names()
	if names.is_empty():
		return buttons
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 6)
	page.add_child(group)
	var heading := UI.eyebrow("텍사스 · 미션 완료 보고")
	heading.add_theme_font_size_override("font_size", 18)
	group.add_child(heading)
	var hint := Label.new()
	hint.text = "모두 켜면 팀 전원이 코튼 볼로 이동합니다.\n끄면 해당 미션이 초기화되고, 경기장에 있던 팀은 대피소로 복귀합니다."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", UI.MUTED)
	group.add_child(hint)
	for mission in names.size():
		var choice := CheckButton.new()
		choice.name = "DebugTexasMission%d" % (mission + 1)
		choice.text = names[mission]
		group.add_child(choice)
		buttons.append(choice)
	return buttons


## 옵션 창의 "디버그" 쪽을 채운다.
static func build_page(page: VBoxContainer, app: Node) -> void:
	var session: Node = app.get("session")
	var note := Label.new()
	note.text = "개발용 지름길입니다. 출시 빌드에는 나오지 않고, 게임을 켤 때마다 꺼져 있습니다.\n같이하기에서는 방장이 켠 방에서만 모두 쓸 수 있습니다."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", UI.MUTED)
	page.add_child(note)
	var toggle := CheckButton.new()
	toggle.name = "DebugToggle"
	toggle.text = "디버그 모드"
	page.add_child(toggle)
	var status := Label.new()
	status.name = "DebugStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", UI.GOLD)
	page.add_child(status)
	page.add_child(HSeparator.new())
	var space: Node = app.get("current_space")
	var missions := _add_texas_missions(page, space)
	if not missions.is_empty():
		# Keep the master switch and all three reports together at 720p.
		page.add_theme_constant_override("separation", 6)
		note.add_theme_font_size_override("font_size", 17)
	var money := Button.new()
	money.name = "DebugMoney"
	money.custom_minimum_size.y = 40.0
	page.add_child(money)
	page.add_child(UI.eyebrow("내 플레이어  (스테이지에서)"))
	var player_options: Array[CheckButton] = []
	for option in PLAYER_OPTIONS.size():
		var choice := CheckButton.new()
		choice.name = "DebugPlayerOption%d" % option
		choice.text = PLAYER_OPTIONS[option]
		page.add_child(choice)
		player_options.append(choice)
	var refuge_buttons: Array[Button] = []
	if is_instance_valid(space) and space.has_method("debug_refuge_names"):
		var refuge_names: Array = space.debug_refuge_names()
		if not refuge_names.is_empty():
			page.add_child(UI.eyebrow("토마티나 대피소로 이동"))
			var refuges := HBoxContainer.new()
			refuges.add_theme_constant_override("separation", 8)
			page.add_child(refuges)
			for room in refuge_names.size():
				var button := Button.new()
				button.name = "DebugRefuge%d" % room
				button.text = str(refuge_names[room])
				if is_instance_valid(space.get("_tomatina_sectors")):
					button.tooltip_text = "다른 구역을 불러올 때는 팀 전체가 이동합니다."
				button.custom_minimum_size.y = 40.0
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				button.pressed.connect(func() -> void:
					if session.request_debug_refuge(room):
						app.call("_close_options"))
				refuges.add_child(button)
				refuge_buttons.append(button)
	page.add_child(UI.eyebrow("파츠 바로 끼기  (스테이지에서)"))
	var parts := GridContainer.new()
	parts.name = "DebugParts"
	parts.columns = 3
	parts.add_theme_constant_override("h_separation", 8)
	parts.add_theme_constant_override("v_separation", 8)
	page.add_child(parts)
	var catalog: Array = preload("res://scripts/sauce_parts.gd").CATALOG
	var part_buttons: Array[Button] = []
	for part in catalog.size():
		var choice := Button.new()
		choice.text = str(catalog[part][0])
		choice.custom_minimum_size = Vector2(170.0, 40.0)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parts.add_child(choice)
		part_buttons.push_back(choice)

	var refresh := func() -> void:
		money.text = L10n.t("팀 돈 +%d  (사무실에서)") % MONEY_STEP
		var guest: bool = session.is_online() and not session.is_server()
		var active: bool = session.debug_active()
		var current_space: Node = app.get("current_space")
		var in_office := current_space is OfficeLobby
		var in_stage: bool = is_instance_valid(current_space) and current_space.has_method("debug_equip_part")
		toggle.set_pressed_no_signal(active)
		toggle.disabled = guest
		money.disabled = not (active and in_office)
		if not missions.is_empty() and is_instance_valid(space):
			var reports: int = space.texas_fair_state().x
			var enabled: bool = active and current_space == space and space.can_debug_texas_missions()
			for mission in missions.size():
				missions[mission].disabled = not enabled
				missions[mission].set_pressed_no_signal((reports & (1 << mission)) != 0)
		var options: int = session.local_debug_player_options()
		for option in player_options.size():
			player_options[option].disabled = not (active and in_stage)
			player_options[option].set_pressed_no_signal((options & (1 << option)) != 0)
		for choice in part_buttons:
			choice.disabled = not (active and in_stage)
		for button in refuge_buttons:
			button.disabled = not (active and in_stage)
		if guest:
			status.text = "방장이 디버그 모드를 켰습니다." if active else "방장이 켜야 쓸 수 있습니다."
		elif not active:
			status.text = "꺼져 있습니다."
		elif in_office:
			status.text = L10n.t("켜짐 · 팀 돈 %d") % session.team_money
		elif in_stage:
			status.text = "켜짐 · 스테이지"
		else:
			status.text = "켜짐 · 플레이어 옵션과 파츠는 스테이지에서 쓸 수 있습니다."
	toggle.toggled.connect(func(on: bool) -> void:
		session.set_debug_mode(on)
		refresh.call())
	money.pressed.connect(func() -> void:
		session.request_debug_money(MONEY_STEP)
		refresh.call())
	for mission in missions.size():
		missions[mission].toggled.connect(func(on: bool) -> void:
			session.request_debug_texas_mission(mission, on)
			# Guests display the host's confirmed report, including refused clicks.
			refresh.call())
	var update_missions := func() -> void:
		if space._fair_pending_sector >= 0 and page.is_visible_in_tree():
			app.call("_close_options", true)
		else:
			refresh.call()
	if not missions.is_empty():
		space.fair_missions_changed.connect(update_missions)
	for option in player_options.size():
		player_options[option].toggled.connect(func(on: bool) -> void:
			if not session.request_debug_player_option(option, on):
				refresh.call())
	for part in part_buttons.size():
		part_buttons[part].pressed.connect(func() -> void:
			session.request_debug_part(part)
			refresh.call())
	# 방장이 켜고 끄는 것, 돈이 바뀌는 것을 따라간다. 창이 닫히면 끊는다.
	session.debug_mode_changed.connect(refresh)
	session.roster_changed.connect(refresh)
	var preview: Signal = app.get("save_store").game_options.language_previewed
	preview.connect(refresh)
	page.tree_exiting.connect(func() -> void:
		if not missions.is_empty() and is_instance_valid(space) and space.fair_missions_changed.is_connected(update_missions):
			space.fair_missions_changed.disconnect(update_missions)
		if preview.is_connected(refresh):
			preview.disconnect(refresh)
		if session.debug_mode_changed.is_connected(refresh):
			session.debug_mode_changed.disconnect(refresh)
		if session.roster_changed.is_connected(refresh):
			session.roster_changed.disconnect(refresh))
	refresh.call()
