class_name SauceApp
extends Node

const L10n := preload("res://scripts/i18n/language.gd")

enum Flow { TITLE, TUTORIAL, OFFICE, LOADING, STAGE, RESULT }
enum OptionsPage { AUDIO, DISPLAY, VIEW, KEYS }

const TutorialScene := preload("res://tutorial_world.tscn")
const OfficeScene := preload("res://office_lobby.tscn")
# Compile the map root script on the main thread. Loading this script for the
# first time in the stage loader left a RefCounted behind on Godot 4.7.2.
# The map scene and its art still stream in when the team departs.
const TomatinaMapRoot := preload("res://scripts/tomatina_map_editor.gd")
const OPTIONS_CATEGORIES := ["음량", "화면", "시점·조작", "키 매핑"]
const FPS_REFRESH_SECONDS := 0.25
## What a new room is headed for until the host picks on the office map.
const DEFAULT_STAGE := "stage_2"
const CharacterSelectScript := preload("res://scripts/character_select.gd")
const Skip := preload("res://scripts/cutscene_skip.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const Festival := preload("res://scripts/festival_ui.gd")

@export var save_path_override := ""

@onready var session: MayoNet = $Session
@onready var space_root: Node = $SpaceRoot
@onready var _title_music: AudioStreamPlayer = $TitleMusic
@onready var _fps_badge: PanelContainer = $FPSOverlay/Badge
@onready var _fps_value: Label = $FPSOverlay/Badge/Value

var flow: int = Flow.TITLE
var save_store: SauceSaveStore
var current_space: Node
var _title_layer: CanvasLayer
var _options_layer: CanvasLayer
var _pause_layer: CanvasLayer
## 같이하기: the make-or-join panel, over the title.
var _party_layer: CanvasLayer
var _practice_bot_count := 0
## The character select: up on the way into the office and from its locker.
var _character_layer: CanvasLayer
## The character this player asked for and has not been given yet.
var _pending_pick := -1
## The arrival shot between loading a stage and playing it.
var _arrival: StageArrival
var _loading_layer: CanvasLayer
var _result_layer: CanvasLayer
## 진열장이 넘쳤을 때 결과 판 자리에 뜨는 정리 투표(`TruckOverflowPanel`).
var _overflow_panel: TruckOverflowPanel
## 사무실 밖(트럭 정리)에서 이룬 도전과제. 사무실에 들어가면 알린다.
var _achievement_queue := PackedStringArray()
var _result_continue_button: Button
var _result_vote_label: Label
var _result_reveal_tween: Tween
var _status_label: Label
var _host_button: Button
var _join_button: Button
var _cancel_join_button: Button
var _address_field: LineEdit
var _port_field: LineEdit
var _code_field: LineEdit
var _open_room: CheckBox
var _volume_slider: HSlider
var _bgm_slider: HSlider
var _sfx_slider: HSlider
var _sensitivity_slider: HSlider
## ESC opens options directly during play. A hidden pause layer keeps solo play
## paused and multiplayer input locked until those options are closed.
var _options_owns_pause := false
var _active_transition := 0
## The skip hint over a stage's own cold open, while it runs.
var _intro_hint_layer: CanvasLayer
var _hint_film: StringName
var _notice := ""
var _fps_refresh_left := 0.0
var bot_team: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.max_fps = int(ProjectSettings.get_setting("application/run/max_fps"))
	save_store = SauceSaveStore.new(save_path_override)
	save_store.load_data()
	_fps_badge.add_theme_stylebox_override("panel", UI.box(UI.SHADE, Color.TRANSPARENT, 5))
	_fps_value.add_theme_color_override("font_color", UI.CREAM)
	_apply_options()
	# A guest is ready when its office is up, not the moment the host lets it
	# in. Picking a character is a separate gate: `MayoNet.can_start_stage`.
	session.defer_lobby_ready = true
	_connect_session()
	_show_title()


func _process(delta: float) -> void:
	if flow == Flow.STAGE:
		var film := _active_film()
		if _hint_film != film:
			_show_intro_hint(film)
	if _fps_badge.visible:
		_fps_refresh_left -= delta
		if _fps_refresh_left <= 0.0:
			_fps_refresh_left = FPS_REFRESH_SECONDS
			var text := "%d FPS" % Engine.get_frames_per_second()
			if _fps_value.text != text:
				_fps_value.text = text


func _input(event: InputEvent) -> void:
	if _options_layer != null and save_store.game_options.capture_key(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _options_layer != null and is_instance_valid(_options_layer):
		_close_options()
	elif _party_layer != null and is_instance_valid(_party_layer):
		_close_party_panel()
	elif _pause_layer != null and is_instance_valid(_pause_layer):
		_close_pause()
	elif _character_layer != null and is_instance_valid(_character_layer):
		# A pause menu on top of the select would unlock the office behind it
		# on the way back. Esc closes a select that may be closed (the locker's);
		# the first one has its own way out (`나가기`).
		if session.has_character(session.local_id()):
			_close_character_select()
	elif flow not in [Flow.TITLE, Flow.LOADING, Flow.RESULT]:
		_open_options_from_game()
	get_viewport().set_input_as_handled()


func _connect_session() -> void:
	session.late_join_waiting.connect(_on_late_join_waiting)
	session.lobby_joined.connect(_on_lobby_joined)
	session.status_changed.connect(_on_session_status)
	session.transition_requested.connect(_on_transition_requested)
	session.play_authorized.connect(_on_play_authorized)
	session.transition_failed.connect(_on_transition_failed)
	session.result_ready.connect(_on_result_ready)
	session.result_votes_changed.connect(_on_result_votes_changed)
	session.overflow_changed.connect(_on_overflow_changed)
	session.achievements_earned.connect(_on_achievements_earned)
	session.truck_returned.connect(_show_office)
	session.session_ended.connect(_on_session_ended)
	session.intro_skipped.connect(_on_intro_skipped)
	session.roster_changed.connect(_settle_character_pick)
	# 사무실에서 팀 진행(통장·진열장·해금 등)이 바뀌면 방장의 저장 파일에 적는다.
	session.team_progress_changed.connect(func(): save_store.set_team_state(session.team))


func _on_late_join_waiting() -> void:
	flow = Flow.LOADING
	_clear_space()
	_show_loading("진행 중인 토마티나에 참가했어요.\n팀이 안전지점에 도착하면 합류합니다.")
	var cancel := Button.new()
	cancel.text = "합류 취소 · 타이틀로"
	cancel.position = Vector2(40, 40)
	cancel.pressed.connect(_leave_session)
	_loading_layer.add_child(cancel)


func _show_title(message := "") -> void:
	flow = Flow.TITLE
	_practice_bot_count = 0
	_clear_space()
	_clear_all_ui()
	# Solo rooms as well as hosted ones: `leave` puts either away.
	session.leave()
	if not _title_music.playing:
		_title_music.play()
	if not message.is_empty():
		_notice = message
	_set_mouse_visible(true)
	_title_layer = CanvasLayer.new()
	_title_layer.name = "TitleUI"
	add_child(_title_layer)
	var backdrop := preload("res://scripts/festival_title.gd").new()
	backdrop.name = "FestivalTitle"
	backdrop.motion = float(save_store.game_options.settings.motion)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_layer.add_child(backdrop)
	# Keep the controls in the negative space below the title lettering.
	var frame := Control.new()
	frame.anchor_left = 0.016
	frame.anchor_top = 0.48
	frame.anchor_right = 0.189
	frame.anchor_bottom = 0.968
	frame.theme = Festival.theme()
	_title_layer.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	frame.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_child(Festival.title_button(Festival.Icon.SOLO, "혼자하기", _start_solo))
	column.add_child(Festival.title_button(Festival.Icon.PARTY, "같이하기", _open_party_panel))
	column.add_child(Festival.title_button(Festival.Icon.GUIDE, "튜토리얼", _show_tutorial))
	column.add_child(Festival.title_button(Festival.Icon.OPTIONS, "환경 설정", _open_options))
	column.add_child(Festival.title_button(Festival.Icon.QUIT, "종료", func(): get_tree().quit()))
	column.get_child(0).grab_focus()
	if not _notice.is_empty():
		var notice := Label.new()
		notice.name = "TitleNotice"
		notice.text = _status_text(_notice)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.add_theme_stylebox_override("normal", Festival.card(Festival.NAVY, 10, 2, 16))
		notice.add_theme_color_override("font_color", Festival.CREAM)
		notice.anchor_left = 0.47
		notice.anchor_right = 0.98
		notice.anchor_top = 0.98
		notice.anchor_bottom = 0.98
		notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_title_layer.add_child(notice)
		_notice = ""


func _start_solo() -> void:
	if flow != Flow.TITLE or _party_layer != null:
		return
	session.leave()
	session.begin_solo_room(DEFAULT_STAGE)


func _show_tutorial() -> void:
	flow = Flow.TUTORIAL
	_clear_space()
	_clear_all_ui()
	var world = TutorialScene.instantiate()
	world.name = "TutorialWorld"
	world.mouse_sensitivity = save_store.mouse_sensitivity
	world.tutorial_completed.connect(_on_tutorial_completed)
	world.menu_requested.connect(_open_pause)
	space_root.add_child(world)
	save_store.game_options.apply_world(world)
	current_space = world


func _on_tutorial_completed() -> void:
	if flow != Flow.TUTORIAL:
		return
	var error := save_store.save_progress_complete()
	_show_title(L10n.t("튜토리얼 완료 저장 실패 (오류 %d)") % error if error != OK else "")


func _open_party_panel() -> void:
	if flow != Flow.TITLE or _party_layer != null:
		return
	_party_layer = CanvasLayer.new()
	_party_layer.name = "PartyUI"
	_party_layer.layer = 5
	add_child(_party_layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.SHADE
	_party_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.theme = Festival.theme()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_party_layer.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(940.0, 0.0)
	centre.add_child(panel)
	var margin := _margin(22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	margin.add_child(column)
	column.add_child(Festival.header("같이하기"))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	column.add_child(columns)
	var host := VBoxContainer.new()
	host.add_theme_constant_override("separation", 9)
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(host)
	var join := VBoxContainer.new()
	join.add_theme_constant_override("separation", 9)
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(join)
	host.add_child(UI.eyebrow("01  방 만들기"))
	join.add_child(UI.eyebrow("02  기존 방에 참여"))
	host.add_child(UI.eyebrow("목적지는 사무실 지도에서 고릅니다.", UI.MUTED))
	_code_field = LineEdit.new()
	_code_field.placeholder_text = "비우면 5자리 코드 자동 생성"
	_open_room = CheckBox.new()
	_open_room.text = "코드 없이 열기"
	host.add_child(_open_room)
	_address_field = LineEdit.new()
	_address_field.text = "127.0.0.1"
	join.add_child(_labeled("호스트 IP", _address_field))
	join.add_child(UI.eyebrow("방장이 알려 준 주소를 입력하세요.", UI.MUTED))
	column.add_child(HSeparator.new())
	var connection := HBoxContainer.new()
	connection.add_theme_constant_override("separation", 22)
	column.add_child(connection)
	var code := _labeled("공통 · 입장 코드", _code_field)
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	connection.add_child(code)
	_port_field = LineEdit.new()
	_port_field.text = str(MayoNet.DEFAULT_PORT)
	connection.add_child(_labeled("공통 · 포트", _port_field))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 22)
	column.add_child(actions)
	_host_button = _button("방 만들기", _host_room, true)
	_host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_host_button)
	_join_button = _button("참여하기", _join_room, true)
	_join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_join_button)
	Festival.paint_button(_host_button, Festival.GOLD, 22)
	Festival.paint_button(_join_button, Festival.AQUA, 22)
	_cancel_join_button = _button("접속 취소", session.cancel_join)
	_cancel_join_button.visible = false
	column.add_child(_cancel_join_button)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", UI.MUTED)
	_status_label.text = "참여하려면 방장이 알려 준 IP, 포트, 입장 코드가 필요합니다.\n팀이 사무실에 있는 동안에만 들어갈 수 있습니다."
	column.add_child(_status_label)
	column.add_child(_button("닫기  (Esc)", _close_party_panel))


func _host_room() -> void:
	if not session.begin_host_room(_port(), _code_field.text.strip_edges(),
			_open_room.button_pressed, DEFAULT_STAGE):
		_status_label.text = _status_text(session.status())


func _join_room() -> void:
	session.leave()
	if session.begin_join_room(_address_field.text.strip_edges(), _port(),
			_code_field.text.strip_edges()):
		_host_button.disabled = true
		_join_button.disabled = true
		_cancel_join_button.visible = true
		_status_label.text = "접속 및 입장 코드 인증 중…"
	else:
		_status_label.text = _status_text(session.status())


func _close_party_panel() -> void:
	if _party_layer == null:
		return
	session.cancel_join()
	_clear_ui(_party_layer)
	_party_layer = null
	_status_label = null


## Let into a room -- one made here, one joined, or a solo one: the office.
func _on_lobby_joined() -> void:
	if flow == Flow.TITLE:
		_show_office()


## The office: where the party gathers, picks who to be, and sets out from. It
## is also where every stage comes back to (`truck_returned`), and while the
## party is standing in it the room is open to join again.
var _guest_bank_seen := 0


func _on_bank_seen(line: int) -> void:
	if session.is_server():
		save_store.set_bank_seen(line)
	else:
		_guest_bank_seen = line


func _show_office() -> void:
	flow = Flow.OFFICE
	# Options disconnect their stage signals on tree exit. Retire those
	# pages first while the stage is still available for that callback.
	_clear_all_ui()
	_clear_space()
	var office := OfficeScene.instantiate() as OfficeLobby
	office.session = session
	office.mouse_sensitivity = save_store.mouse_sensitivity
	office.view_fov = float(save_store.game_options.settings.fov)
	office.practice_bot_count = _practice_bot_count
	office.start_requested.connect(session.request_stage_start)
	office.character_requested.connect(_show_character_select)
	# 통장에서 마지막으로 본 줄. 방장과 혼자하기는 저장하고, 팀원은 이 실행 동안만 기억한다
	# (방장의 통장 줄 번호라 자기 저장 파일과 맞지 않는다).
	office.bank_seen = save_store.bank_seen if session.is_server() else _guest_bank_seen
	office.bank_seen_changed.connect(_on_bank_seen)
	# 방의 팀 진행(통장·진열장 등)은 방장의 저장 파일에서 온다. 축제를 마치고 돌아올 때마다 다시 올린다.
	if session.is_server():
		var state := save_store.team_state()
		# 정리 투표가 끝나기 전에 방이 닫혀 남은 물건은 진열장에 자리가 있으면 들어간다.
		if OfficeEconomy.fill_from_pending(state) > 0:
			save_store.set_team_state(state)
		session.set_team_progress(state)
	# 캐릭터를 아직 안 골랐으면 곧바로 선택 화면이 뜬다. 사무실이 그 직전에 마우스를 잡으면
	# 커서가 화면 가운데로 끌려갔다가 풀리므로, 처음부터 잠근 채로 들인다.
	office.input_locked = not session.has_character(session.local_id())
	space_root.add_child(office)
	current_space = office
	# 사무실 안의 사격 연습장도 시야각·흔들림 같은 옵션을 따른다.
	save_store.game_options.apply_world(office)
	call_deferred("_report_office_ready")
	call_deferred("_flush_achievements")
	# Nobody stands around undressed: a player who has not picked yet picks
	# before they can walk. Coming back from a stage they are still wearing it.
	if not session.has_character(session.local_id()):
		_show_character_select()


func _report_office_ready() -> void:
	if flow == Flow.OFFICE:
		session.report_lobby_initialized()


## Pick who to be. Up on the way into the office, and again from the locker.
## No two players wear the same one, and the host decides who got there first,
## so the select stays up until the session says the pick is this player's.
func _show_character_select() -> void:
	if flow != Flow.OFFICE or (_character_layer != null and is_instance_valid(_character_layer)):
		return
	if current_space is OfficeLobby:
		(current_space as OfficeLobby).close_map()
		(current_space as OfficeLobby).set_input_locked(true)
	var select := CharacterSelectScript.new()
	select.session = session
	select.can_cancel = session.has_character(session.local_id())
	select.character_chosen.connect(_on_character_chosen)
	select.leave_requested.connect(_leave_session)
	select.cancel_requested.connect(_close_character_select)
	add_child(select)
	_character_layer = select
	_pending_pick = -1
	_set_mouse_visible(true)


func _on_character_chosen(index: int) -> void:
	if flow != Flow.OFFICE or not session.lobby_flow:
		return
	if not session.choose_character(index):
		return
	_pending_pick = index
	_settle_character_pick()


## Closes the select once the session agrees the pick is ours. A pick that
## somebody else got to first leaves it up, with that card now marked taken.
func _settle_character_pick() -> void:
	if _pending_pick < 0 or _character_layer == null or not is_instance_valid(_character_layer):
		return
	var mine := session.local_id()
	if session.has_character(mine) and session.character_of(mine) == _pending_pick:
		_close_character_select()
	elif session.character_taken(_pending_pick, mine):
		_pending_pick = -1


func _close_character_select() -> void:
	_pending_pick = -1
	_clear_ui(_character_layer)
	_character_layer = null
	if current_space is OfficeLobby:
		(current_space as OfficeLobby).set_input_locked(false)
	else:
		_restore_mouse_for_flow()


func _on_transition_requested(stage_id: String, transition: int) -> void:
	if not StageRegistry.has_stage(stage_id):
		session.report_world_load_failed(transition)
		return
	if current_space is OfficeLobby:
		_practice_bot_count = (current_space as OfficeLobby).practice_bot_count
	flow = Flow.LOADING
	_active_transition = transition
	_show_loading(L10n.t("%s 로딩 중…\n모든 참가자를 기다립니다.") % L10n.t(StageRegistry.display_name(stage_id)))
	_clear_space()
	# 스테이지를 읽는 동안 화면이 멈춘다. 로딩 화면이 먼저 그려지도록 두 프레임을 넘긴 뒤에
	# 읽는다 -- 그러지 않으면 멈춘 화면이 사무실의 마지막 장면("출발까지 1")이다.
	await get_tree().process_frame
	await get_tree().process_frame
	if flow != Flow.LOADING or _active_transition != transition:
		return
	var scene_path := StageRegistry.scene_path(stage_id)
	var packed: PackedScene
	if ResourceLoader.has_cached(scene_path):
		packed = ResourceLoader.load(scene_path) as PackedScene
	else:
		var request := ResourceLoader.load_threaded_request(scene_path)
		if request == OK or request == ERR_BUSY:
			var status := ResourceLoader.load_threaded_get_status(scene_path)
			while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
				if flow != Flow.LOADING or _active_transition != transition:
					return
				status = ResourceLoader.load_threaded_get_status(scene_path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				packed = ResourceLoader.load_threaded_get(scene_path) as PackedScene
			elif ResourceLoader.has_cached(scene_path):
				packed = ResourceLoader.load(scene_path) as PackedScene
	if packed == null:
		session.report_world_load_failed(transition)
		return
	var world = packed.instantiate()
	if world == null:
		session.report_world_load_failed(transition)
		return
	if stage_id == "stage_2":
		world.tomatina_shortcut_open = false
	if stage_id == "stage_2" or stage_id == "stage_3":
		world.staged_loading = true
	world.external_net = session
	world.mouse_sensitivity = save_store.mouse_sensitivity
	world.stage_cleared.connect(_on_stage_cleared)
	# 사무실 작업대에서 해금한 파츠만 피난처 상점에 나온다.
	if "unlocked_parts" in world:
		world.unlocked_parts = session.team_parts
	# 가져갈 물건이 진열장에 들어갈지 HUD가 보여 준다.
	if "case_free_slots" in world:
		world.case_free_slots = OfficeEconomy.case_free(session.team)
	# 캐릭터마다 고른 꾸미기(모자·장갑·신발·소스통 색, `Cosmetics`).
	if "outfits" in world:
		world.outfits = (session.team.get("outfits", {}) as Dictionary).duplicate(true)
	world.menu_requested.connect(_open_pause)
	current_space = world
	space_root.add_child(world)
	while is_instance_valid(world) and current_space == world and not world.load_complete:
		await get_tree().process_frame
		if flow != Flow.LOADING or _active_transition != transition:
			return
	if not is_instance_valid(world) or current_space != world:
		return
	save_store.game_options.apply_world(world)
	session.attach_play_world(world)
	if stage_id == "stage_2" and not session.is_online() and _practice_bot_count > 0:
		bot_team = preload("res://scripts/player_bot_team.gd").new()
		world.add_child(bot_team)
		bot_team.configure(world, false, _practice_bot_count)
		world.fixed_party_size += _practice_bot_count
		world.rescale_enemies()
	if stage_id == "stage_2":
		await world.prepare_stage_intro()
		if not is_instance_valid(world) or current_space != world or _active_transition != transition:
			return
	if stage_id in ["stage_2", "stage_3"]:
		await world.warm_stage_materials()
		if not is_instance_valid(world) or current_space != world or _active_transition != transition:
			return
	session.report_world_loaded(transition)


## Everybody has the stage loaded. The arrival shot plays first -- every time,
## a retry included -- and play begins when it ends or the host skips it.
func _on_play_authorized(transition: int) -> void:
	if flow != Flow.LOADING or transition != _active_transition or current_space == null:
		return
	_clear_ui(_loading_layer)
	_loading_layer = null
	# A stage with a cold open of its own (Tomatina's truck ride in) plays that;
	# it hands input over itself when it ends. Any other stage gets the short
	# camera descent.
	if current_space.has_method("has_stage_intro") and current_space.has_stage_intro():
		flow = Flow.STAGE
		current_space.play_stage_intro()
		_show_intro_hint()
		return
	_arrival = StageArrival.new()
	add_child(_arrival)
	_arrival.finished.connect(_on_arrival_finished.bind(transition))
	_arrival.skip_requested.connect(func(): session.request_intro_skip())
	_arrival.begin(current_space, StageRegistry.display_name(session.selected_stage),
		session.is_server())


func _on_arrival_finished(transition: int) -> void:
	if _arrival == null:
		return
	_arrival = null
	if flow != Flow.LOADING or transition != _active_transition or current_space == null:
		return
	flow = Flow.STAGE
	current_space.set_gameplay_input_enabled(true)


## Whether a stage's own cold open is on screen.
func _stage_intro_active() -> bool:
	return flow == Flow.STAGE and current_space != null and is_instance_valid(current_space) \
		and current_space.has_method("tomatina_intro_active") \
		and current_space.tomatina_intro_active()


## The host's to skip in a room (everybody lands together); anybody's when
## there is no room at all (bot practice).
func _may_skip_stage_intro() -> bool:
	return not session.lobby_flow or session.is_server()


func _skip_stage_intro() -> void:
	if not _stage_intro_active() or not _may_skip_stage_intro():
		return
	if session.lobby_flow:
		session.request_intro_skip()
	else:
		current_space.skip_stage_intro()


func _active_film() -> StringName:
	if flow == Flow.STAGE and is_instance_valid(current_space) and current_space.has_method("cinematic_kind"):
		return current_space.cinematic_kind()
	return &""


func _show_intro_hint(film: StringName = &"intro") -> void:
	_hint_film = film
	_clear_ui(_intro_hint_layer)
	_intro_hint_layer = null
	if film == &"":
		return
	_intro_hint_layer = CanvasLayer.new()
	_intro_hint_layer.name = "IntroHintUI"
	_intro_hint_layer.layer = 20
	add_child(_intro_hint_layer)
	var hint := Skip.new()
	_intro_hint_layer.add_child(hint)
	hint.setup(_may_skip_stage_intro(), current_space.cinematic_pages())
	hint.requested.connect(_request_skip.bind(film))


func _request_skip(film: StringName) -> void:
	if not _may_skip_stage_intro() or film != _active_film():
		return
	if film == &"intro":
		_skip_stage_intro()
	elif session.lobby_flow:
		session.request_intro_skip(film)
	else:
		current_space.skip_cinematic(film)


func _on_intro_skipped(transition: int, film: StringName) -> void:
	if transition != _active_transition:
		return
	if film == &"intro" and is_instance_valid(_arrival):
		_arrival.finish()
	elif film != &"" and film == _active_film():
		current_space.skip_cinematic(film)


## Puts the arrival shot away without starting play: the screen goes back to
## the game camera, and whoever asked decides what happens next.
func _drop_arrival() -> void:
	var arrival := _arrival
	_arrival = null
	if arrival != null and is_instance_valid(arrival):
		arrival.finish()


func _on_transition_failed(reason: String) -> void:
	_show_office()
	(current_space as OfficeLobby).show_notice(_status_text(reason), 5.0)


var _settled_world := -1

func _on_stage_cleared() -> void:
	if flow != Flow.STAGE or not session.is_server():
		return
	if not is_instance_valid(current_space) or _settled_world == current_space.get_instance_id():
		return
	_settled_world = current_space.get_instance_id()
	var summary := {"title": "STAGE CLEAR",
		"stage": StageRegistry.display_name(session.selected_stage),
		"players": session.seat_assignments().size()}
	if current_space != null and current_space.has_method("party_size"):
		summary.players = current_space.party_size()
	if current_space != null and current_space.has_method("resident_rescue_counts"):
		var rescue: Array = current_space.call("resident_rescue_counts")
		if not rescue.is_empty():
			summary["residents"] = rescue
	if current_space != null and current_space.has_method("damage_report"):
		summary["damage"] = current_space.call("damage_report")
	if current_space != null and current_space.has_method("mission_report"):
		summary["statistics"] = current_space.call("mission_report")
	if not is_instance_valid(bot_team):
		summary["reward"] = _settle_reward(int(summary.players))
		# 진열장이 넘쳤으면 결과 화면 다음에 정리 투표를 한다(`MayoNet._after_result_votes`).
		session.adopt_team_progress(save_store.team_state())
	session.finish_stage(summary)


## 축제를 마친 방장이 번 것을 셈해 자기 저장 파일에 더한다(`FestivalRewards`, `OfficeEconomy`).
## 결과 화면에 보여 줄 것을 돌려준다: 돈의 숫자는 없다 -- 돈은 사무실 금고의 통장에서만 본다.
func _settle_reward(_players: int) -> Dictionary:
	var tomatoes := 0
	if current_space != null and current_space.has_method("carried_tomato_count"):
		tomatoes = int(current_space.call("carried_tomato_count"))
	var coins := 0
	if current_space != null and current_space.has_method("leftover_coin_count"):
		coins = int(current_space.call("leftover_coin_count"))
	var items: Array = []
	if current_space != null and current_space.has_method("carried_item_codes"):
		items = current_space.call("carried_item_codes")
	var reward := FestivalRewards.settle(session.selected_stage, tomatoes, coins, items)
	if current_space != null and current_space.has_method("ines_all_returned"):
		reward["ines_returned"] = bool(current_space.call("ines_all_returned"))
	var outcome := save_store.add_reward(session.selected_stage, reward)
	if int(outcome.get("error", OK)) != OK:
		push_warning(L10n.t("보상 저장 실패 (오류 %d)") % int(outcome.error))
	return {
		"saved": int(outcome.get("error", OK)) == OK,
		"tomatoes": int(reward.tomatoes),
		"tomatoes_total": int(save_store.team.tomatoes),
		"items": (reward.records as Array).size(),
		"stored": int(outcome.get("stored", 0)),
		"overflow": int(outcome.get("overflow", 0)),
		"achievements": outcome.get("achievements", PackedStringArray()),
	}


static func reward_text(reward: Dictionary) -> String:
	var lines: Array[String] = [L10n.t("통장에 입금됐어요") if reward.get("saved", true) else L10n.t("저장 실패 · 현재 세션에만 보상이 반영됐어요")]
	lines.push_back(L10n.t("가져온 토마토 %d개") % int(reward.get("tomatoes", 0)))
	var items := int(reward.get("items", 0))
	if items > 0:
		lines.push_back(L10n.t("가져온 물건 %d개 · 사무실 진열장으로") % items)
	if int(reward.get("overflow", 0)) > 0:
		lines.push_back(L10n.t("진열장이 %d칸 넘쳐요 · 돌아가는 트럭에서 정리해요") % int(reward.overflow))
	for id in reward.get("achievements", PackedStringArray()):
		lines.push_back(TeamAchievements.earned_line(str(id)))
	return "\n".join(lines)


func _on_result_ready(summary: Dictionary) -> void:
	# A result that lands during the arrival shot takes the screen from it.
	_drop_arrival()
	_show_intro_hint(&"")
	flow = Flow.RESULT
	if current_space != null and current_space.has_method("set_gameplay_input_enabled"):
		current_space.call("set_gameplay_input_enabled", false)
	_clear_ui(_loading_layer)
	_loading_layer = null
	_result_layer = CanvasLayer.new()
	_result_layer.name = "ResultUI"
	_result_layer.layer = 8
	add_child(_result_layer)
	var dim := ColorRect.new()
	dim.name = "ResultBackdropTint"
	# Keep the travelling fire-engine shot legible instead of replacing it with
	# a nearly opaque result backdrop.
	dim.color = Color(0.025, 0.04, 0.05, 0.24)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe_margin := MarginContainer.new()
	safe_margin.name = "ResultSafeMargin"
	safe_margin.theme = UI.theme()
	safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_margin.add_theme_constant_override("margin_left", 36)
	safe_margin.add_theme_constant_override("margin_top", 36)
	safe_margin.add_theme_constant_override("margin_right", 36)
	safe_margin.add_theme_constant_override("margin_bottom", 36)
	_result_layer.add_child(safe_margin)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	safe_margin.add_child(row)
	var panel := PanelContainer.new()
	panel.name = "ResultPanel"
	panel.custom_minimum_size = Vector2(590.0, 0.0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(panel)
	var margin := _margin(28)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(UI.eyebrow("임무 결과", UI.GOLD))
	var title := Label.new()
	var result_title := str(summary.get("title", "STAGE CLEAR"))
	title.text = "스테이지 클리어" if result_title == "STAGE CLEAR" else result_title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	column.add_child(title)
	var detail := Label.new()
	detail.text = L10n.t("%s\n참가자 %d명") % [L10n.t(summary.get("stage", "")), summary.get("players", 1)]
	if summary.get("residents") is Array and summary.residents.size() == 2:
		detail.text += "  ·  " + L10n.t("주민 구조 %d/%d") % summary.residents
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(detail)
	if summary.get("reward") is Dictionary:
		var reward_label := Label.new()
		reward_label.name = "RewardLabel"
		reward_label.text = reward_text(summary.reward)
		reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reward_label.add_theme_color_override("font_color", UI.GOLD)
		column.add_child(reward_label)
		if not session.is_server() and not summary.reward.get("saved", true):
			var update_saved := func():
				summary.reward.saved = true
				reward_label.text = reward_text(summary.reward)
			session.reward_saved.connect(update_saved)
			reward_label.tree_exiting.connect(func(): session.reward_saved.disconnect(update_saved))
		if session.is_server() and not summary.reward.get("saved", true):
			var retry := _button("보상 저장 다시 시도", Callable())
			retry.pressed.connect(func():
				# Persist the existing result. Never settle or roll the items a second time.
				if save_store.retry_save() == OK:
					summary.reward.saved = true
					reward_label.text = reward_text(summary.reward)
					retry.hide()
					session.notify_reward_saved()
				else:
					retry.text = "저장 실패 · 다시 시도"
			)
			column.add_child(retry)
	var tabs := preload("res://scripts/mission_statistics.gd").build(column, summary.get("statistics", {}))
	if tabs == null:
		_add_damage_lineup(column, summary.get("damage", []))
	_result_vote_label = Label.new()
	_result_vote_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_vote_label.text = "스탯 공개 중…"
	column.add_child(_result_vote_label)
	_result_continue_button = _button("스탯 공개 중…", _vote_result_continue, true)
	_result_continue_button.disabled = true
	column.add_child(_result_continue_button)
	column.add_child(_button("세션 나가기", _leave_session))
	if tabs != null:
		_begin_stat_reveal(tabs)
	else:
		call_deferred("_finish_stat_reveal")
	_set_mouse_visible(true)


func _begin_stat_reveal(tabs: TabContainer) -> void:
	if tabs == null or tabs.get_tab_count() == 0:
		call_deferred("_finish_stat_reveal")
		return
	for index in range(1, tabs.get_tab_count()):
		tabs.set_tab_hidden(index, true)
	_reveal_stat(tabs, 0)
	_result_reveal_tween = create_tween()
	for index in range(1, tabs.get_tab_count()):
		_result_reveal_tween.tween_interval(0.62)
		_result_reveal_tween.tween_callback(_reveal_stat.bind(tabs, index))
	_result_reveal_tween.tween_interval(0.35)
	_result_reveal_tween.tween_callback(_finish_stat_reveal)


func _reveal_stat(tabs: TabContainer, index: int) -> void:
	if not is_instance_valid(tabs) or index >= tabs.get_tab_count():
		return
	tabs.set_tab_hidden(index, false)
	tabs.current_tab = index
	if is_instance_valid(_result_vote_label):
		_result_vote_label.text = L10n.t("스탯 %d/%d") % [index + 1, tabs.get_tab_count()]


func _finish_stat_reveal() -> void:
	if not is_instance_valid(_result_continue_button):
		return
	_result_continue_button.disabled = false
	_result_continue_button.text = "다음으로 넘어가기 동의"
	var status := session.result_continue_status()
	_result_vote_label.text = L10n.t("다음 이동 동의 %d/%d") % [status.x, status.y]


func _vote_result_continue() -> void:
	if not is_instance_valid(_result_continue_button) or _result_continue_button.disabled:
		return
	_result_continue_button.disabled = true
	_result_continue_button.text = "동의 완료"
	if not session.request_result_continue():
		_result_continue_button.disabled = false
		_result_continue_button.text = "다음으로 넘어가기 동의"


## 물건을 팔아 도전과제를 이뤘다(`MayoNet.achievements_earned`). 사무실에 있으면 바로, 아니면
## 사무실에 들어갈 때 알린다.
func _on_achievements_earned(ids: PackedStringArray) -> void:
	for id in ids:
		if not _achievement_queue.has(id):
			_achievement_queue.push_back(id)
	_flush_achievements()


func _flush_achievements() -> void:
	var office := current_space as OfficeLobby
	if flow != Flow.OFFICE or office == null or not office.is_inside_tree() or _achievement_queue.is_empty():
		return
	office.announce_achievements(_achievement_queue)
	_achievement_queue = PackedStringArray()


## 모두 결과 화면을 넘겼는데 진열장이 넘쳤다: 결과 판을 치우고 그 자리에 정리 투표를 띄운다.
func _on_overflow_changed() -> void:
	if flow != Flow.RESULT or session.overflow_stage == 0 or _result_layer == null \
			or not is_instance_valid(_result_layer):
		return
	if _overflow_panel == null or not is_instance_valid(_overflow_panel):
		var old := _result_layer.find_child("ResultPanel", true, false) as Control
		if old == null:
			return
		if _result_reveal_tween != null and _result_reveal_tween.is_valid():
			_result_reveal_tween.kill()
		_overflow_panel = TruckOverflowPanel.new()
		_overflow_panel.session = session
		old.get_parent().add_child(_overflow_panel)
		old.get_parent().remove_child(old)
		old.queue_free()
		_set_mouse_visible(true)
	_overflow_panel.refresh()


func _on_result_votes_changed(ready: int, total: int) -> void:
	if flow == Flow.RESULT and is_instance_valid(_result_vote_label) \
			and is_instance_valid(_result_continue_button) \
			and not _result_continue_button.text.begins_with("스탯 공개"):
		_result_vote_label.text = L10n.t("다음 이동 동의 %d/%d") % [ready, total]


## The party stood in a row, each over what they dealt: their own character,
## the number, and a bar against the best of them, most damage first. The rows
## come from the host -- see `MayoPrototype.damage_report` -- and anything that
## is not the numbers it should be is passed over rather than trusted.
func _retry_current_stage() -> void:
	session.replay_stage()


func _add_damage_lineup(column: VBoxContainer, rows) -> void:
	if not rows is Array:
		return
	var best := 1.0
	var total := 0.0
	var clean: Array = []
	for row in rows:
		if not row is Array or (row as Array).size() < 3:
			continue
		var amount := maxf(float(row[2]), 0.0)
		var character := int(row[3]) if (row as Array).size() > 3 else int(row[1])
		clean.push_back([int(row[0]), int(row[1]), amount,
			posmod(character, TruckLobby.CHARACTER_SCENES.size())])
		best = maxf(best, amount)
		total += amount
	if clean.is_empty():
		return
	column.add_child(UI.eyebrow("STATISTICS  ·  딜량", UI.MINT))
	var lineup := HBoxContainer.new()
	lineup.alignment = BoxContainer.ALIGNMENT_CENTER
	lineup.add_theme_constant_override("separation", 14)
	column.add_child(lineup)
	for row in clean:
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 4)
		card.custom_minimum_size = Vector2(150.0, 0.0)
		lineup.add_child(card)
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.custom_minimum_size = Vector2(150.0, 190.0)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(holder)
		var view := SubViewport.new()
		view.own_world_3d = true
		view.transparent_bg = true
		view.msaa_3d = Viewport.MSAA_4X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		holder.add_child(view)
		_stand_character(view, int(row[3]))
		var who := Label.new()
		who.text = L10n.t("플레이어 %d%s") % [int(row[1]) + 1, L10n.t(" (나)") if int(row[0]) == session.local_id() else ""]
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.add_child(who)
		var amount_label := Label.new()
		amount_label.text = str(roundi(float(row[2])))
		amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		amount_label.add_theme_font_size_override("font_size", 26)
		amount_label.add_theme_color_override("font_color", UI.GOLD if float(row[2]) >= best else UI.CREAM)
		card.add_child(amount_label)
		var bar := ProgressBar.new()
		bar.max_value = best
		bar.value = float(row[2])
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 10.0)
		card.add_child(bar)
		var share := Label.new()
		share.text = "%d%%" % roundi(float(row[2]) / maxf(total, 1.0) * 100.0)
		share.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		share.add_theme_color_override("font_color", UI.MUTED)
		card.add_child(share)


## One character, stood facing the camera in a little world of its own -- the
## same light and the same first frame of its walk the character select uses.
func _stand_character(view: SubViewport, index: int) -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.0, 0.0, 0.0, 0.0)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("d8dccb")
	settings.ambient_light_energy = 0.75
	environment.environment = settings
	view.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38.0, 28.0, 0.0)
	key.light_energy = 1.25
	view.add_child(key)
	var camera := Camera3D.new()
	camera.fov = 34.0
	camera.near = 0.05
	camera.position = Vector3(0.0, 1.45, 5.3)
	view.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0.0, 1.22, 0.0), Vector3.UP)
	camera.current = true
	var model := TruckLobby.CHARACTER_SCENES[index].instantiate() as Node3D
	if model == null:
		return
	model.scale = Vector3.ONE * (CharacterSelectScript.PREVIEW_HEIGHT
		/ float(TruckLobby.CHARACTER_HEIGHTS[index]) * float(CharacterSelectScript.PREVIEW_SCALE[index]))
	model.rotation.y = deg_to_rad(-18.0)
	view.add_child(model)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var animator := players[0] as AnimationPlayer
	animator.play("Idle")


func _leave_session() -> void:
	_show_title("방에서 나왔습니다.")


func _on_session_ended(reason: String) -> void:
	if _party_layer == null:
		_show_title(reason)


func _status_text(message: String) -> String:
	return session.display_status(message) if session != null else L10n.t(MayoNet.STATUS_TEXT.get(message, message))


func _on_session_status(message: String) -> void:
	if _status_label != null and is_instance_valid(_status_label):
		_status_label.text = _status_text(message)
		if not session.is_online():
			_host_button.disabled = false
			_join_button.disabled = false
			_cancel_join_button.visible = false


func _open_options() -> void:
	if _options_layer != null:
		return
	_options_layer = CanvasLayer.new()
	_options_layer.layer = 9
	add_child(_options_layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.SHADE
	_options_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.theme = Festival.theme()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options_layer.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 1100.0
	centre.add_child(panel)
	var margin := _margin(16)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(Festival.header("환경 설정", false, save_store.game_options.language_picker()))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	column.add_child(body)
	var navigation := VBoxContainer.new()
	navigation.custom_minimum_size.x = 238.0
	navigation.add_theme_constant_override("separation", 13)
	body.add_child(navigation)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", UI.box(Festival.INK, Color.TRANSPARENT, 14, 22))
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(sheet)
	var tabs := TabContainer.new()
	tabs.name = "OptionPages"
	tabs.tabs_visible = false
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	sheet.add_child(tabs)
	var pages: Array[VBoxContainer] = []
	var buttons: Array[Button] = []
	var category_group := ButtonGroup.new()
	for category in OPTIONS_CATEGORIES:
		var index := pages.size()
		var button := _button(category, func(): tabs.current_tab = index)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = category_group
		Festival.nav_button(button, Festival.Icon.AUDIO + index)
		navigation.add_child(button)
		buttons.append(button)
		pages.append(_add_options_page(tabs, category))
	# DEBUG: 개발용 실행에서만 "디버그" 분류가 하나 더 붙는다 -- `scripts/debug_tools.gd`.
	if SauceDebug.available():
		var debug_index := pages.size()
		var debug_button := _button("디버그", func(): tabs.current_tab = debug_index)
		debug_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		debug_button.toggle_mode = true
		debug_button.button_group = category_group
		Festival.nav_button(debug_button, Festival.Icon.DEBUG)
		navigation.add_child(debug_button)
		buttons.append(debug_button)
		SauceDebug.build_page(_add_options_page(tabs, "디버그"), self)
	# /DEBUG
	buttons[OptionsPage.AUDIO].set_pressed_no_signal(true)
	tabs.tab_changed.connect(func(index: int):
		save_store.game_options.cancel_key_capture()
		for i in buttons.size():
			buttons[i].set_pressed_no_signal(i == index))
	var audio := pages[OptionsPage.AUDIO]
	_volume_slider = _audio_slider(audio, "전체 음량", save_store.master_volume)
	_bgm_slider = _audio_slider(audio, "배경 음악", save_store.bgm_volume)
	_sfx_slider = _audio_slider(audio, "효과음", save_store.sfx_volume)
	var view := pages[OptionsPage.VIEW]
	_sensitivity_slider = HSlider.new()
	_sensitivity_slider.min_value = 0.02
	_sensitivity_slider.max_value = 0.3
	_sensitivity_slider.step = 0.005
	_sensitivity_slider.value = save_store.mouse_sensitivity
	Festival.slider_row(view, "마우스 감도", _sensitivity_slider,
		func(value: float): return "%.3f" % value)
	save_store.game_options.build(pages[OptionsPage.DISPLAY], view, pages[OptionsPage.KEYS])
	column.add_child(Festival.rule())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	if _options_owns_pause:
		if _can_return_solo():
			footer.add_child(_return_button())
		footer.add_child(_button("나가기 / 게임 종료 메뉴", _show_pause_from_options))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var close := _button("닫기", _close_options)
	var apply := _button("적용 및 저장", _save_options)
	Festival.paint_button(close, Festival.BLUE, 21)
	Festival.paint_button(apply, Festival.GOLD, 21)
	close.custom_minimum_size.x = 128
	apply.custom_minimum_size.x = 216
	footer.add_child(close)
	footer.add_child(apply)
	_set_mouse_visible(true)


func _add_options_page(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 476.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 7 if title == "화면" else 24)
	scroll.add_child(page)
	page.add_child(Festival.label(title, 26, Festival.AQUA, true))
	if title == "음량":
		var help := Festival.label("음량을 바꾸면 바로 반영되고 창을 닫을 때 저장됩니다.", 17, Festival.FADED)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page.add_child(help)
	return page


func _open_options_from_game() -> void:
	_open_pause()
	if _pause_layer == null:
		return
	_pause_layer.visible = false
	_options_owns_pause = true
	_open_options()


func _save_options() -> void:
	save_store.game_options.commit()
	save_store.save_options(_volume_slider.value, _sensitivity_slider.value, _bgm_slider.value, _sfx_slider.value)
	_apply_options()
	save_store.game_options.apply_world(current_space)
	if current_space is TruckLobby:
		var lobby := current_space as TruckLobby
		lobby.mouse_sensitivity = save_store.mouse_sensitivity
		lobby.view_fov = float(save_store.game_options.settings.fov)
		if lobby is OfficeLobby:
			(lobby as OfficeLobby).refresh_control_labels()
	elif current_space != null and current_space.has_method("apply_look"):
		current_space.set("mouse_sensitivity", save_store.mouse_sensitivity)
	_close_options()


func _close_options(resume_game := false) -> void:
	_save_audio_options()
	save_store.game_options.end_preview()
	_clear_ui(_options_layer)
	_options_layer = null
	if _options_owns_pause or (resume_game and _pause_layer != null):
		_options_owns_pause = false
		_close_pause()
	else:
		_restore_mouse_for_flow()


func _show_pause_from_options() -> void:
	_save_audio_options()
	save_store.game_options.end_preview()
	_options_owns_pause = false
	_clear_ui(_options_layer)
	_options_layer = null
	if _pause_layer != null and is_instance_valid(_pause_layer):
		_pause_layer.visible = true
	_restore_mouse_for_flow()


func _audio_slider(column: VBoxContainer, caption: String, value: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	Festival.slider_row(column, caption, slider, Festival.percent)
	slider.value_changed.connect(func(_amount: float): _preview_audio_options())
	return slider


func _preview_audio_options() -> void:
	if not _audio_sliders_ready():
		return
	_apply_audio_values(_volume_slider.value, _bgm_slider.value, _sfx_slider.value)


func _save_audio_options() -> void:
	if not _audio_sliders_ready():
		return
	save_store.save_options(_volume_slider.value, save_store.mouse_sensitivity,
		_bgm_slider.value, _sfx_slider.value)
	_apply_audio_values(save_store.master_volume, save_store.bgm_volume, save_store.sfx_volume)


func _audio_sliders_ready() -> bool:
	return _volume_slider != null and is_instance_valid(_volume_slider) \
		and _bgm_slider != null and is_instance_valid(_bgm_slider) \
		and _sfx_slider != null and is_instance_valid(_sfx_slider)


func _apply_options() -> void:
	L10n.apply(save_store.game_options.settings.language)
	save_store.game_options.apply_window(get_window())
	if is_instance_valid(_title_layer):
		_title_layer.get_node("FestivalTitle").motion = float(save_store.game_options.settings.motion)
	_fps_badge.visible = bool(save_store.game_options.settings.show_fps)
	_fps_refresh_left = 0.0
	_apply_audio_values(save_store.master_volume, save_store.bgm_volume, save_store.sfx_volume)


func _apply_audio_values(master: float, music: float, effects: float) -> void:
	for entry in [["Master", master], ["Music", music], ["SFX", effects]]:
		var bus := AudioServer.get_bus_index(entry[0])
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(entry[1], 0.0001)))
			AudioServer.set_bus_mute(bus, entry[1] <= 0.001)


func _can_return_solo() -> bool:
	return flow == Flow.STAGE and session.lobby_flow and not session.is_online() \
		and session.session_phase == MayoNet.SessionPhase.STAGE


func _return_button() -> Button:
	var button := _button("로비로 돌아가기", Callable())
	button.name = "ReturnToLobby"
	button.pressed.connect(_confirm_return.bind(button))
	button.focus_exited.connect(_cancel_return.bind(button))
	return button


func _cancel_return(button: Button) -> void:
	if button.has_meta(&"confirm_exit"):
		button.remove_meta(&"confirm_exit")
		button.text = "로비로 돌아가기"
		button.remove_theme_color_override("font_color")


func _confirm_return(button: Button) -> void:
	if not _can_return_solo():
		return
	if not button.has_meta(&"confirm_exit"):
		button.set_meta(&"confirm_exit", true)
		button.text = "이번 판 포기 · 확인"
		button.add_theme_color_override("font_color", UI.GOLD)
		return
	if _options_layer != null:
		_save_audio_options()
	session.leave_solo_stage()


func _open_pause() -> void:
	if _pause_layer != null or flow in [Flow.TITLE, Flow.LOADING, Flow.RESULT]:
		return
	if current_space != null:
		if current_space.has_method("tomatina_intro_active") and current_space.tomatina_intro_active():
			return
		if session.seat_assignments().size() <= 1:
			current_space.process_mode = Node.PROCESS_MODE_PAUSABLE
			get_tree().paused = true
		if current_space.has_method("set_menu_input_enabled"):
			current_space.call("set_menu_input_enabled", false)
		elif current_space.has_method("set_gameplay_input_enabled"):
			current_space.call("set_gameplay_input_enabled", false)
		elif current_space.has_method("set_input_locked"):
			current_space.call("set_input_locked", true)
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 8
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.SHADE
	_pause_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.theme = UI.theme()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	centre.add_child(panel)
	var margin := _margin(22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var heading := Label.new()
	heading.text = "메뉴"
	heading.add_theme_font_size_override("font_size", 30)
	column.add_child(heading)
	if session.seat_assignments().size() > 1:
		var warning := Label.new()
		warning.text = "멀티플레이는 메뉴 중에도 계속됩니다."
		column.add_child(warning)
	column.add_child(_button("계속", _close_pause, true))
	column.add_child(_button("환경 설정", _open_options))
	if _can_return_solo():
		column.add_child(_return_button())
	if session.is_online():
		column.add_child(_button("방 나가기", _leave_session))
	column.add_child(_button("타이틀로", func(): _show_title()))
	column.add_child(_button("게임 종료", func(): get_tree().quit()))
	_set_mouse_visible(true)


func _close_pause() -> void:
	get_tree().paused = false
	_clear_ui(_pause_layer)
	_pause_layer = null
	if current_space != null:
		if current_space.has_method("set_menu_input_enabled"):
			current_space.call("set_menu_input_enabled", true)
		elif current_space.has_method("set_gameplay_input_enabled"):
			current_space.call("set_gameplay_input_enabled", true)
		elif current_space.has_method("set_input_locked"):
			current_space.call("set_input_locked", false)
	_restore_mouse_for_flow()


func _show_loading(message: String) -> void:
	_clear_all_ui()
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 10
	add_child(_loading_layer)
	var dim := ColorRect.new()
	dim.color = UI.INK
	_loading_layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = message
	label.add_theme_color_override("font_color", UI.CREAM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(label)
	_set_mouse_visible(true)


func _port() -> int:
	var value := _port_field.text.strip_edges().to_int()
	return value if value > 0 and value <= 65535 else MayoNet.DEFAULT_PORT


func _clear_space() -> void:
	bot_team = null
	get_tree().paused = false
	session.bind(null)
	if current_space != null and is_instance_valid(current_space):
		if current_space is OfficeLobby:
			(current_space as OfficeLobby).stop_music()
		# A space can request its own replacement from inside `_physics_process`
		# (the tutorial completion signal does exactly that). Removing it from the
		# tree in that callback leaves the rest of its current physics tick running
		# against nodes that no longer have a World3D. Disable future callbacks, but
		# keep the tree/world valid until queue_free removes it at frame end.
		current_space.process_mode = Node.PROCESS_MODE_DISABLED
		current_space.queue_free()
	current_space = null


func _clear_all_ui() -> void:
	if flow != Flow.TITLE:
		_title_music.stop()
	if _result_reveal_tween != null and _result_reveal_tween.is_valid():
		_result_reveal_tween.kill()
	_result_reveal_tween = null
	_drop_arrival()
	if _options_layer != null:
		save_store.game_options.end_preview()
	for layer in [_title_layer, _options_layer, _pause_layer, _party_layer,
			_character_layer, _loading_layer, _result_layer, _intro_hint_layer]:
		_clear_ui(layer)
	_intro_hint_layer = null
	_hint_film = &""
	_character_layer = null
	_pending_pick = -1
	_title_layer = null
	_options_layer = null
	_options_owns_pause = false
	_pause_layer = null
	_party_layer = null
	_loading_layer = null
	_result_layer = null
	_result_continue_button = null
	_result_vote_label = null
	_status_label = null


func _clear_ui(layer: CanvasLayer) -> void:
	if layer != null and is_instance_valid(layer):
		layer.queue_free()


func _button(text_value: String, callback: Callable, important := false) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size.y = 42.0
	if important:
		UI.primary(button)
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


func _margin(amount: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, amount)
	return margin


func _labeled(text_value: String, control: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	var label := Label.new()
	label.text = text_value
	box.add_child(label)
	box.add_child(control)
	return box


func _set_mouse_visible(visible: bool) -> void:
	UI.set_mouse_captured(not visible)


func _restore_mouse_for_flow() -> void:
	_set_mouse_visible(_mouse_should_be_visible())


func _mouse_should_be_visible() -> bool:
	# Options can be opened on top of the pause menu. Closing only that top
	# layer must not capture the cursor while the pause menu is still active.
	for layer in [_options_layer, _pause_layer, _party_layer, _character_layer]:
		if layer != null and is_instance_valid(layer):
			return true
	# The office is walked through rather than watched, so it holds its own
	# cursor -- captured to look around, released while its map is open -- and
	# `set_input_locked` hands it back when a panel opens.
	return flow in [Flow.TITLE, Flow.RESULT]
