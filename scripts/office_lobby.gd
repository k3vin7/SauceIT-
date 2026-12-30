class_name OfficeLobby
extends TruckLobby

## 사무실: 출발 전에 팀이 모이는 곳. 혼자하기도 여기를 거친다.
##
## 몸을 걷게 하고 서로에게 보여 주는 일은 전부 `TruckLobby`의 것이다(호스트가 모든 몸을
## 움직이고 자세를 보내 준다). 여기서 바뀌는 것은 방, 화면, 그리고 할 수 있는 일이다.
##   * 큰 스크린의 지도 -- 갈 축제와 토마티나 연습 봇을 고른다.
##   * 사물함 -- 캐릭터를 다시 고른다.
##   * 슬롯머신은 2026-12-06에 뺐다(게임물 사행성 등급). 팀 돈은 금고의 통장에서만 본다
##     (`reports/luxury_economy_plan_2026_12_06.md`).
##   * 진열장 10칸(옛 트로피 선반, `OfficeDisplayCase`) -- 축제에서 가져온 명품과 이네스 물건.
##   * 물질전송기(홀로그램 옆, `OfficeTransmitter`) -- 진열장 물건을 올려 10초 동안 감정하고,
##     올린 사람이 팔지(통장 입금) 진열장에 둘지 고른다. 방장이 시간을 잰다(`MayoNet.appraisal_*`).
##   * 금고 -- 종이 통장. 마지막으로 본 뒤 찍힌 줄이 열 때 하나씩 인쇄된다.
##   * 꾸미기 창고(앞벽 찬장의 단말, `OfficeDecor`) -- 꾸미기를 꺼내 놓고, 놓인 것과 기본 가구를
##     옮기고(0.5 m 칸, 90도씩), 꾸미기를 사고, 기본 배치로 되돌린다. 배치는 팀 진행에 남는다.
##   * 출발 구역 -- 트럭 짐칸 안이다. 전원이 타면 잠깐 센 뒤 떠난다. 지도에는 출발 버튼이 없다.
##     사무실 앞벽의 문을 지나 중앙 홀을 곧장 가로지르면 나오는 트럭 탑승장에 있다.
##     홀의 왼쪽은 사격 연습장, 오른쪽은 목욕탕이다.
##   * 사격 연습장 -- 사무실은 스테이지 2의 사격 코드를 그대로 돌리는 월드를 품고 있고
##     (`PracticeRange`, `MayoPrototype.embedded`), 캐릭터를 고르고 나면 처음부터 그 월드의
##     몸으로 걷는다: 병을 들고 사무실 어디서나 뛰고 쏘며, 지도·사물함·슬롯머신·트럭도 그
##     몸으로 쓴다(2026-11-28). 그 월드는 화면마다 따로 돌지만 팀원끼리 서로 보인다: 저마다
##     자기 상태를 보내고, 받은 쪽은 자기 월드에 그 팀원의 몸을 세워 그대로 움직이게 한다
##     (`accept_range_state`). 몸과 안경에 묻은 자국은 그 일을 일으킨 쪽(쏜 사람, 던진 사람)의
##     결과를 공유한다: 소스 줄기, 파츠, 던진 토마토와 그 폭발까지(2026-12-14).
## 출발 조건은 "전원이 캐릭터를 골랐고(`MayoNet.can_start_stage`) 전원이 구역 위에 있다"이다.
## 누가 구역에 있는지는 각자 자기 화면의 몸 위치로 세고(방장이 보내 준 자세), 실제 출발은
## 방장만 일으킨다.
## 방 자체는 `maps/command.tscn`에 노드로 놓여 있다(에디터에서 직접 고친다). 이 스크립트는
## 그 씬을 불러와 스크린·사물함·시작 자리의 위치만 읽어 간다.

signal character_requested

const CharacterSelectScript := preload("res://scripts/character_select.gd")
const ROOM_SCENE := preload("res://maps/command_runtime.scn")
const FittedLabel := preload("res://scripts/i18n/fitted_label_3d.gd")
## Printable areas inside the physical screens and plates in maps/command.tscn.
const SIGN_AREAS := {
	"Decor/Sideboard/StorageTerminal/Label": Vector2(.73, .19),
	"Decor/Sideboard/StorageTerminal/Hint": Vector2(.73, .12),
	"HallDoor/Label": Vector2(4.55, .51),
	"Annex/Hub/BaySign": Vector2(2.70, .57),
	"Annex/Hub/RangeSign": Vector2(2.70, .57),
	"Annex/Hub/ShowerSign": Vector2(2.10, .57),
	"Annex/Hub/Vending/Label": Vector2(1.13, .27),
	"ShowerBooth/Label": Vector2(1.58, .432),
	"Annex/ShowerRoom/Bathhouse/Hot/Label": Vector2(1.06, .426),
	"Annex/ShowerRoom/Bathhouse/Cold/Label": Vector2(1.06, .426),
	"Annex/ShowerRoom/Bathhouse/Hot/Degrees": Vector2(.581, .4),
	"Annex/ShowerRoom/Bathhouse/Cold/Degrees": Vector2(.581, .4),
	"Annex/ShootingRange/RackSign": Vector2(2.50, .47),
	"Annex/ShootingRange/PartsSign": Vector2(2.50, .47),
	"Annex/ShootingRange/FiringLineLabel": Vector2(2.90, .47),
}
const RECORD_AREA := Vector2(1.72, .62)
const OfficeMirror := preload("res://scripts/office_mirror.gd")
const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")
const DoctorVoice := DoctorDialogue.VoiceCue
const PROJECTION_CRT := preload("res://assets/cartoon/doctor_projection.gdshader")
const WaterSpray := preload("res://scripts/water_spray.gd")
const BathWater := preload("res://scripts/office_bath_water.gd")
const SHOWER_WATER := preload("res://assets/cartoon/shower_water.tres")

## 아래 세 값은 방 씬에 해당 노드가 없을 때만 쓰는 기본값이다.
const SCREEN_POSITION := Vector3(0.0, 2.65, -8.65)
const LOCKER_POSITION := Vector3(-8.45, 1.5, 2.5)
const OFFICE_WALK_SPEED := 5.2
## 달리기 키를 누른 동안의 속도. 스테이지의 달리기와 같다(`MayoPlayer.run_speed`): 병을 들기
## 전에도 사무실을 뛰어다닐 수 있다(2026-11-28).
const OFFICE_RUN_SPEED := 10.4
## 전원이 트럭에 탄 뒤 떠나기까지. 한 명이라도 내리면 처음부터 다시 센다.
const DEPART_COUNTDOWN := 3.0
## 네 자리. 문 쪽에 나란히 서서 스크린을 본다.
const SPAWNS := [
	{"position": Vector3(-0.9, 0.0, 5.5), "yaw": 0.0},
	{"position": Vector3(0.9, 0.0, 5.5), "yaw": 0.0},
	{"position": Vector3(-2.7, 0.0, 6.4), "yaw": 0.0},
	{"position": Vector3(2.7, 0.0, 6.4), "yaw": 0.0},
]
const MapCanvas := preload("res://scripts/office_festival_map.gd")
const MAP_SIZE := Vector2(768, 320)

enum Target { NONE, MAP, LOCKER, DOCTOR, WORKBENCH, CURTAIN, SHOWER, CASE, TRANSMITTER, SAFE, RECORDS,
	STORAGE, PIECE, VENDING }

var vending := preload("res://scripts/office_vending.gd").new()

const Parts := preload("res://scripts/sauce_parts.gd")
const Controls := preload("res://scripts/game_options.gd")
## 사무실 소품의 상태 비트(`MayoNet.office_props`): 샤워 커튼이 닫혔다, 샤워기가 나온다.
const PROP_CURTAIN := 1
const PROP_SHOWER := 2
## 커튼을 여닫는 데 걸리는 시간.
const CURTAIN_TIME := 0.45
## 사무실의 물건은 이만큼 다가가야 쓸 수 있다. 사물함 앞에는 벤치가 있어 2 m보다 가까이
## 서기 어렵다 -- 거기에 여유를 둔 값이다. 샤워기는 그 아래 이 반경 안에 서야 한다(스테이지의
## 피난처 샤워와 같은 0.9 m).
const OFFICE_REACH := 2.8
const DOCTOR_REACH := 3.4
const SHOWER_REACH := 0.9
## 금고 자리에서 문 앞면까지(금고의 공간). 방 씬의 Safe/Door 위치다.
const SAFE_DOOR_OFFSET := Vector3(0.0, 0.72, 0.82)
## 눈에서 대상까지 선이 이보다 먼 곳에서 무언가에 막히면 벽 너머로 보고 쓰지 않는다
## (`TomatinaPlaySupport._candidate`와 같은 값).
const SIGHT_SLACK := 0.65
## 그 대상이 서 있는 방 씬의 노드. 선이 이 안의 것에 닿으면 대상 자체에 닿은 것이다.
const TARGET_NODES := {
	Target.MAP: "MapScreen", Target.LOCKER: "Locker", Target.DOCTOR: "DoctorHologram",
	Target.WORKBENCH: "PartsWorkbench", Target.CURTAIN: "ShowerBooth", Target.CASE: "TrophyShelf",
	Target.TRANSMITTER: "Transmitter", Target.SAFE: "Safe", Target.RECORDS: "RecordBoard",
	Target.STORAGE: "Decor/Sideboard",
}

## 박사 홀로그램에게 말을 걸면 하는 말. 아무 쓸모 없는 혼잣말이다 -- 말 건 사람의 화면에만
## 뜨고, 같은 말을 연달아 하지 않는다.
const DOCTOR_LINES: Array[Array] = [
	["오늘은 왤케 머리가 비어 보이지...", DoctorVoice.CURIOUS, &"EmptyHead"],
	["와이프가 집에 들어오지 말라고 하네...", DoctorVoice.GRUMBLE, &"LockedOut"],
	["드디어 11연패를 깼어!", DoctorVoice.CHUCKLE, &"WinStreak"],
	["세계를 돌아다니고 싶다네.", DoctorVoice.AFFIRM, &"WorldTour"],
	["마요네즈는 사실 과학이라네. 진짜야.", DoctorVoice.AFFIRM, &"Science"],
	["자네, 혹시 내 안경 못 봤나? ...아, 쓰고 있었군.", DoctorVoice.CURIOUS, &"Glasses"],
	["홀로그램이라 커피를 못 마셔. 이게 사는 건가.", DoctorVoice.GRUMBLE, &"NoCoffee"],
	["어제 꿈에서 케첩이 나를 쫓아왔다네.", DoctorVoice.STARTLED, &"KetchupChase"],
	["연구비가 또 깎였어. 자네들, 오다가 뭐 값나가는 거 없었나?", DoctorVoice.GRUMBLE, &"Funding"],
	["내 박사 학위? 통신 강좌로 땄지. 비밀이네.", DoctorVoice.CHUCKLE, &"SecretDegree"],
	["점심은 먹었나? 나는 3년째 못 먹었어.", DoctorVoice.CURIOUS, &"Lunch"],
	["사실 저 지도, 나도 볼 줄 몰라.", DoctorVoice.CHUCKLE, &"MapShrug"],
	["토마토는 채소일까 과일일까... 밤새 고민했네.", DoctorVoice.CURIOUS, &"FruitOrVeg"],
	["자네들 월급은 내가 주는 게 아니야. 나한테 묻지 말게.", DoctorVoice.GRUMBLE, &"Payroll"],
	["12연패는 안 하겠지. 설마.", DoctorVoice.STARTLED, &"BadFeeling"],
	["집에 가고 싶다... 아, 못 들어가지 참.", DoctorVoice.GRUMBLE, &"GoHome"],
	["이 홀로그램 장치, 중고로 샀더니 자꾸 지지직거려.", DoctorVoice.GRUMBLE, &"SignalDrop"],
	["머스타드를 발명한 사람은 천재야. 나는 아니고.", DoctorVoice.AFFIRM, &"Mustard"],
	["조용히 좀 해 주게. 지금 아무 생각도 안 하는 중이야.", DoctorVoice.SCOLD, &"Quiet"],
	["은퇴하면 소스 가게를 차릴 걸세. 손님은 없겠지만.", DoctorVoice.CHUCKLE, &"Shop"],
]
const DOCTOR_LINE_TIME := 4.0
## 물질전송기에 물건이 올라가 감정을 시작할 때, 그 중간에, 그리고 이미 감정한 것일 때 박사가 하는 말.
const APPRAISAL_START_LINE := ["좋아, 분자 단위로 쪼개서 보지. 잠깐이면 되네.", DoctorVoice.CURIOUS, &"Inspect"]
const APPRAISAL_MID_LINES: Array[Array] = [
	["음... 이 바느질 좀 보게. 흐음.", DoctorVoice.CURIOUS, &"Stitches"],
	["금속 성분이... 잠깐, 다시 재 보지.", DoctorVoice.GRUMBLE, &"Measure"],
	["이 냄새는... 아니, 신경 쓰지 말게.", DoctorVoice.CHUCKLE, &"Smell"],
]
const APPRAISAL_KNOWN_LINE := ["이건 아까 본 거잖나. 값은 그대로일세.", DoctorVoice.GRUMBLE, &"AlreadySeen"]
## 도전과제를 이뤘을 때 박사가 하는 말.
const ACHIEVEMENT_LINE := ["오호, 기록판에 하나 더 붙여야겠군!", DoctorVoice.CHUCKLE, &"Award"]
const ACHIEVEMENT_NOTICE_SECONDS := 5.0
## 종이 통장: 종이와 잉크 색, 새 줄이 찍히는 간격, 보이는 줄 수(최근 것부터).
const PAPER := Color("f4ecd8")
const PAPER_INK := Color("2c2a33")
const PAPER_RED := Color("b23a2e")
const PAPER_BLUE := Color("2b4f8c")
const BANK_PRINT_SECONDS := 0.35
const BANK_ROWS := 14

## 이 화면이 통장에서 마지막으로 본 줄 번호가 바뀌었다. `AppRoot`가 저장한다.
signal bank_seen_changed(line: int)
var bank_seen := 0
var _case_view: OfficeDisplayCase
var _case_position := Vector3.INF
var _transmitter: OfficeTransmitter
var _transmitter_position := Vector3.INF
var _safe_position := Vector3.INF
var _records_position := Vector3.INF
## 진열장·감정 결과·통장 화면. 한 번에 하나만 뜬다.
var _panel_layer: CanvasLayer
var _panel_kind := ""
var _panel_column: VBoxContainer
var _appraisal_shown := -1
var _appraisal_mid_left := 0.0
var _bank_rows: Array[Control] = []
var _bank_print_left := 0.0
var _bank_printing := 0
var _bank_last := 0
## 꾸미기(`OfficeDecor`): 옮길 수 있는 기본 가구(경로 -> 방의 노드)와 놓인 꾸미기(id -> 노드).
var _furniture: Dictionary = {}
var _pieces: Dictionary = {}
var _pieces_root: Node3D
var _storage_position := Vector3.INF
## 바라보고 있는 놓인 꾸미기(`Target.PIECE`).
var _aimed_piece := ""
## 들고 있는 것(놓을 자리를 고르는 중). 없으면 "".
var _carry_id := ""
var _carry_rot := 0
var _carry_spot := Vector2.INF
var _carry_reason := ""
## 길을 막는지는 바닥을 다 훑어 본다: 자리나 배치가 바뀌었을 때, 아니면 0.25초마다 한 번만.
var _path_key := ""
var _path_next := 0
var _path_cut := false
var _carry_ok_shown := true
var _carry_ghost: Node3D
var _carry_grid: MeshInstance3D
var _ghost_ok: StandardMaterial3D
var _ghost_bad: StandardMaterial3D
## 놓거나 그만둔 바로 그 E가 다른 물건을 쓰지 않게 막는 때(밀리초).
var _interact_block_until := 0
## "기본 배치로 되돌리기"를 한 번 눌러 확인을 기다린다.
var _reset_armed := false
var _storage_scroll: ScrollContainer
## 들고 있을 때 놓을 자리는 몸에서 이만큼 안팎(바닥 거리)이다.
const CARRY_MIN := 1.2
const CARRY_MAX := 6.0

var _room: Node3D
var _screen_position := SCREEN_POSITION
var _locker_position := LOCKER_POSITION
var _spawns: Array = SPAWNS
## 출발까지 남은 시간(초). 세고 있지 않으면 `DEPART_COUNTDOWN`.
var depart_countdown := DEPART_COUNTDOWN
var practice_bot_count := 0
var _depart_area: Area3D
var _depart_half := Vector2(3.0, 1.3)
var _depart_height := 2.0
var _depart_sign: Label3D
var _depart_hud: Label
var _depart_fired := false
var _doctor_position := Vector3.INF
var _projection: AnimationPlayer
var _signal: ShaderMaterial
var _workbench_position := Vector3.INF
var _bench_layer: CanvasLayer
var _bench_money: Label
var _bench_buttons: Array[Button] = []
## 작업대 오른쪽의 소스통 꾸미기 칸(`Cosmetics`).
var _bench_skins: GridContainer
var _curtain: MeshInstance3D
var _curtain_open := Transform3D.IDENTITY
var _curtain_closed := Transform3D.IDENTITY
var _curtain_tween: Tween
var _shower_position := Vector3.INF
var _shower_anchor := Vector3.INF
## 사격 연습장의 월드(`MayoPrototype`, `embedded`). 사무실과 함께 만들어져 방 안에 서 있다.
var _range_world: Node3D
## 지금 이 화면의 플레이어가 연습장의 몸으로 걷고 있다. 한번 켜지면 사무실을 떠날 때까지다.
var _in_range := false
## 연습장의 몸이 지금 조작을 받고 있다(지도나 슬롯머신을 띄운 동안에는 받지 않는다).
var _range_input_free := true
## 팀원(세션 번호)마다 마지막으로 상태를 받은 때(초). 내 연습장 월드에 그 팀원의 몸이 서 있다.
var _range_peers: Dictionary = {}
## 이만큼 소식이 없으면 분사를 멈춘다. 자리에 남은 팀원의 몸은 유지한다.
const RANGE_PEER_TIMEOUT := 1.0
## 왼쪽 위의 사무실 안내판. 연습장의 몸으로 걷는 동안에는 그 월드의 HUD가 대신한다.
var _ui_panel: Control
## 옵션 화면이 스테이지에 넣는 값들(`GameOptions.apply_world`). 연습장의 월드로 넘긴다.
var camera_motion_scale := 1.0:
	set(value):
		camera_motion_scale = value
		if is_instance_valid(_range_world):
			_range_world.camera_motion_scale = value
var viewmodel_scale := 1.0:
	set(value):
		viewmodel_scale = value
		if is_instance_valid(_range_world):
			_range_world.viewmodel_scale = value
## 옆으로 긴 물건: Target -> [길이 방향(월드), 절반 길이(m)].
var _spans: Dictionary = {}
var _shower_water: GPUParticles3D
var _baths: Array[BathWater] = []
var _doctor_dialogue: DoctorDialogue
var _doctor_line := ""
var _doctor_tween: Tween
var _doctor_last := -1
var _doctor_rng := RandomNumberGenerator.new()
var _announce: Label
var _announce_left := 0.0
const Festival := preload("res://scripts/festival_ui.gd")
var _info_label: Label
var _destination: Label
var _stage_badge: Label
var _mode: Label
var _members: Label
var _connection: Label
var _prompt: PromptChip
var _wall_view: SubViewport
var _wall_map: MapCanvas
var _map_layer: CanvasLayer
var _map_bots: HBoxContainer
var _map_bot_buttons: Array[Button] = []
var _map_subtitle: Label
var _map_canvas: MapCanvas
var _map_pins: Dictionary = {}
var _map_title: Label
var _map_place: Label
var _map_blurb: Label
var _map_roster: Label
var _map_reason: Label


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_fit_room_signs()
		if session == null:
			return
		if is_instance_valid(_wall_view):
			_wall_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		_refresh_panel(session.seat_assignments())
		_refresh_case()


func _ready() -> void:
	walk_speed = OFFICE_WALK_SPEED
	run_speed = OFFICE_RUN_SPEED
	_ensure_interact_action()
	super._ready()
	if session != null and not session.team_parts_changed.is_connected(_refresh_bench):
		session.team_parts_changed.connect(_refresh_bench)
		session.team_state_changed.connect(_on_team_state_changed)
		session.office_props_changed.connect(_on_props_changed)
		session.appraisal_changed.connect(_on_appraisal_changed)
	_apply_props(false)
	_refresh_case()
	_on_appraisal_changed()
	if session != null and session.is_server():
		session.office_bodies = _body_spots


func _exit_tree() -> void:
	if session != null and session.team_parts_changed.is_connected(_refresh_bench):
		session.team_parts_changed.disconnect(_refresh_bench)
		session.team_state_changed.disconnect(_on_team_state_changed)
		session.office_props_changed.disconnect(_on_props_changed)
		session.appraisal_changed.disconnect(_on_appraisal_changed)
	if session != null and session.office_bodies == Callable(self, "_body_spots"):
		session.office_bodies = Callable()
	super._exit_tree()


func stop_music() -> void:
	$LobbyMusic.stop()


func _physics_process(delta: float) -> void:
	_update_range(delta)
	super._physics_process(delta)
	_update_departure(delta)
	var target := _target() if not _busy() and not is_carrying() else Target.NONE
	vending.highlight(target == Target.VENDING)
	if _prompt != null and not is_carrying():
		# 지도는 가까이서 중앙이 시야 밖으로 나가도 안내가 보이게 한다.
		_prompt.visible = target != Target.NONE
		_prompt.show_key = true
		_prompt.bottom_centered = target == Target.MAP or target == Target.VENDING
		_prompt.anchor = _shower_anchor if target == Target.SHOWER else _target_position(target)
		_prompt.camera = _view_camera()
		if target == Target.MAP:
			_prompt.text = "지도 열기"
		elif target == Target.LOCKER:
			_prompt.text = "락커 열기 · 캐릭터 · 모자 · 장갑 · 신발"
		elif target == Target.DOCTOR:
			_prompt.text = "박사에게 말 걸기"
		elif target == Target.WORKBENCH:
			_prompt.text = "파츠 해금하기"
		elif target == Target.CURTAIN:
			_prompt.text = "커튼 열기" if _prop_on(PROP_CURTAIN) else "커튼 닫기"
		elif target == Target.SHOWER:
			_prompt.text = "샤워기 끄기" if _prop_on(PROP_SHOWER) else "샤워기 켜기"
		elif target == Target.CASE:
			_prompt.text = "진열장 보기"
		elif target == Target.TRANSMITTER:
			_prompt.text = _transmitter_prompt()
		elif target == Target.SAFE:
			_prompt.text = "금고 열기 · 통장 보기"
		elif target == Target.RECORDS:
			_prompt.text = "도전과제 보기"
		elif target == Target.STORAGE:
			_prompt.text = "꾸미기 창고 열기"
		elif target == Target.VENDING:
			_prompt.show_key = vending.can_buy()
			_prompt.text = vending.prompt()
		elif target == Target.PIECE:
			_prompt.text = L10n.t("%s 옮기기") % L10n.t(OfficeDecor.name_of(_aimed_piece))
	if target != Target.NONE and Input.is_action_just_pressed("interact") \
			and Time.get_ticks_msec() >= _interact_block_until:
		if target == Target.MAP:
			open_map()
		elif target == Target.DOCTOR:
			talk_to_doctor()
		elif target == Target.WORKBENCH:
			open_bench()
		elif target == Target.CURTAIN:
			toggle_prop(PROP_CURTAIN)
		elif target == Target.SHOWER:
			toggle_prop(PROP_SHOWER)
		elif target == Target.CASE:
			open_case_panel()
		elif target == Target.TRANSMITTER:
			_use_transmitter()
		elif target == Target.SAFE:
			open_bankbook()
		elif target == Target.RECORDS:
			open_achievements()
		elif target == Target.LOCKER:
			open_locker()
		elif target == Target.STORAGE:
			open_storage()
		elif target == Target.VENDING:
			vending.buy()
		elif target == Target.PIECE:
			start_carry(_aimed_piece)
		else:
			character_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if is_map_open() or is_bench_open() or is_panel_open():
		if event.is_action_pressed("ui_cancel"):
			close_map()
			close_bench()
			close_panel()
			get_viewport().set_input_as_handled()
		return
	# 연습장의 몸으로 걷는 동안에는 그 월드가 마우스와 키를 받는다.
	if _in_range:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw = wrapf(_yaw - deg_to_rad(mouse_sensitivity) * motion.relative.x, -PI, PI)
		_pitch = clampf(_pitch - deg_to_rad(mouse_sensitivity) * motion.relative.y,
			deg_to_rad(-70.0), deg_to_rad(70.0))
		_apply_local_look()


func set_input_locked(locked: bool) -> void:
	super.set_input_locked(locked)
	if _in_range and is_instance_valid(_range_world):
		_range_world.set_menu_input_enabled(not locked)
	# 지도나 작업대를 띄운 채로 메뉴를 열었다 닫으면 커서는 그 화면 것이다.
	if is_map_open() or is_bench_open() or is_panel_open():
		_cursor_free = true
		_apply_mouse_mode()


# -- 지도 ----------------------------------------------------------------------

func is_map_open() -> bool:
	return _map_layer != null and is_instance_valid(_map_layer)


func open_map() -> void:
	if is_map_open() or session == null:
		return
	_prompt.hide()
	_build_map_panel()
	_cursor_free = true
	_apply_mouse_mode()
	_refresh_map()


func close_map() -> void:
	if not is_map_open():
		return
	_map_layer.queue_free()
	_map_layer = null
	_map_pins.clear()
	_map_bot_buttons.clear()
	_cursor_free = false
	_apply_mouse_mode()


# -- 샤워 부스 ------------------------------------------------------------------

func _on_props_changed() -> void:
	_apply_props(true)


func _prop_on(bit: int) -> bool:
	return session != null and (session.office_props & bit) != 0


## 소품 하나를 켜고 끈다. 방장을 거쳐 사무실의 모두에게 보인다.
func toggle_prop(bit: int) -> void:
	if session != null:
		session.request_office_prop(bit, not _prop_on(bit))


## 커튼과 샤워기를 찾아 둔다. 커튼은 레일 한쪽에 모여 있다가 닫으면 입구 폭만큼 펴진다.
func _build_shower() -> void:
	_curtain = _room.get_node_or_null("ShowerBooth/Curtain") as MeshInstance3D
	var rail := _room.get_node_or_null("ShowerBooth/CurtainRail") as MeshInstance3D
	if _curtain != null and rail != null:
		_curtain_open = _curtain.transform
		var grow := rail.get_aabb().size.z / maxf(_curtain.get_aabb().size.z, 0.05)
		_curtain_closed = _curtain_open.scaled_local(Vector3(1.0, 1.0, grow))
		_curtain_closed.origin.z = rail.position.z
	var head := _room.get_node_or_null("ShowerBooth/ShowerHead") as MeshInstance3D
	var valve := _room.get_node_or_null("ShowerBooth/Valve") as Node3D
	if head == null or valve == null:
		return
	# 세척은 헤드 아래에 선 캐릭터의 몸통, 조작 안내는 빨간 밸브를 기준으로 한다.
	_shower_position = head.get_parent_node_3d().to_global(
		Vector3(head.position.x, MayoPlayer.CAPSULE_HEIGHT * 0.5, head.position.z))
	_shower_anchor = valve.global_position
	_shower_water = WaterSpray.make(90, 0.75, 0.13, Vector2(2.6, 3.4), Vector2(0.70, 1.07))
	_shower_water.name = "ShowerWater"
	_shower_water.material_override = SHOWER_WATER
	var motion := _shower_water.process_material as ParticleProcessMaterial
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(0.124, 0.004, 0.124)
	motion.spread = 9.0
	motion.gravity = Vector3.DOWN * 7.0
	_shower_water.position.y = head.get_aabb().position.y - 0.02
	head.add_child(_shower_water)


## 소품을 세션이 말하는 상태로 맞춘다. `animate`가 아니면(처음 들어왔을 때) 바로 그 모습이다.
func _apply_props(animate: bool) -> void:
	if _curtain != null and is_instance_valid(_curtain):
		var goal := _curtain_closed if _prop_on(PROP_CURTAIN) else _curtain_open
		if _curtain_tween != null:
			_curtain_tween.kill()
		if animate and not _curtain.transform.is_equal_approx(goal):
			_curtain_tween = _curtain.create_tween()
			_curtain_tween.tween_property(_curtain, "transform", goal, CURTAIN_TIME) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			_curtain.transform = goal
	if _shower_water != null and is_instance_valid(_shower_water):
		_shower_water.emitting = _prop_on(PROP_SHOWER)


# -- 파츠 작업대 ----------------------------------------------------------------

func is_bench_open() -> bool:
	return _bench_layer != null and is_instance_valid(_bench_layer)


## 작업대 화면: 파츠마다 한 줄, 팀 돈으로 해금한다. 해금한 파츠만 축제의 상점에 나온다.
func open_bench() -> void:
	if is_bench_open() or is_map_open() or session == null:
		return
	_bench_layer = CanvasLayer.new()
	_bench_layer.name = "WorkbenchUI"
	_bench_layer.layer = 4
	add_child(_bench_layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.SHADE
	_bench_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.theme = UI.theme()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bench_layer.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var margin := _pad(22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 620.0
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	column.add_child(UI.eyebrow("장비 개조", UI.MINT))
	var heading := Label.new()
	heading.text = "파츠 작업대"
	heading.add_theme_font_size_override("font_size", 30)
	column.add_child(heading)
	var sub := Label.new()
	sub.text = "통장 돈으로 파츠를 해금합니다. 해금한 파츠는 축제의 피난처 상점에서 현금으로 살 수 있습니다. 잔액은 금고의 통장에서 확인하세요."
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_color_override("font_color", UI.MUTED)
	column.add_child(sub)
	_bench_money = Label.new()
	_bench_money.add_theme_color_override("font_color", UI.MINT)
	_bench_money.add_theme_font_size_override("font_size", 22)
	column.add_child(_bench_money)
	# 왼쪽은 파츠 해금, 오른쪽은 소스통 꾸미기.
	column.custom_minimum_size.x = 1040.0
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 22)
	column.add_child(halves)
	var parts := VBoxContainer.new()
	parts.custom_minimum_size.x = 560.0
	parts.add_theme_constant_override("separation", 8)
	halves.add_child(parts)
	_bench_buttons.clear()
	for part in range(1, Parts.CATALOG.size()):
		var choice := Button.new()
		choice.custom_minimum_size.y = 62.0
		choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.focus_mode = Control.FOCUS_NONE
		choice.pressed.connect(unlock_part.bind(part))
		parts.add_child(choice)
		_bench_buttons.push_back(choice)
	var skins := VBoxContainer.new()
	skins.name = "BottleSkins"
	skins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skins.add_theme_constant_override("separation", 8)
	halves.add_child(skins)
	skins.add_child(UI.eyebrow("소스통 꾸미기", UI.GOLD))
	skins.add_child(_panel_label("통의 색만 바뀌고 안의 소스는 그대로 보입니다. 캐릭터마다 따로 끼우고, 산 것은 팀 모두가 씁니다.",
		14, UI.MUTED))
	_bench_skins = GridContainer.new()
	_bench_skins.columns = 1
	_bench_skins.add_theme_constant_override("v_separation", 6)
	skins.add_child(_bench_skins)
	var close := Button.new()
	close.text = "닫기"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_bench)
	column.add_child(close)
	_cursor_free = true
	_apply_mouse_mode()
	_refresh_bench()


func close_bench() -> void:
	if not is_bench_open():
		return
	_bench_layer.queue_free()
	_bench_layer = null
	_bench_buttons.clear()
	_bench_skins = null
	_cursor_free = false
	_apply_mouse_mode()


## `part`를 해금해 달라고 한다. 값은 `Parts.UNLOCK_PRICES`, 팀 돈에서 나간다.
func unlock_part(part: int) -> bool:
	return session != null and session.request_part_unlock(part)


func _refresh_bench() -> void:
	if not is_bench_open() or session == null:
		return
	_bench_money.text = "통장 결제"
	for index in _bench_buttons.size():
		var part := index + 1
		var entry: Array = Parts.CATALOG[part]
		var price := int(Parts.UNLOCK_PRICES[part])
		var owned: bool = Parts.is_unlocked(session.team_parts, part)
		var choice := _bench_buttons[index]
		choice.disabled = owned or session.team_money < price
		var state := L10n.t("해금됨") if owned else (L10n.t("해금  %s") % LuxuryItems.money_text(price) \
			if session.team_money >= price else L10n.t("%s · 잔액 부족") % LuxuryItems.money_text(price))
		choice.text = "%s  ·  %s\n%s" % [L10n.t(entry[0]), state, L10n.t(entry[1]).get_slice("\n", 0)]
		if owned:
			choice.add_theme_color_override("font_disabled_color", UI.MINT)
		else:
			choice.remove_theme_color_override("font_disabled_color")
	if _bench_skins != null and is_instance_valid(_bench_skins):
		_fill_cosmetics(_bench_skins, Cosmetics.SLOT_BOTTLE)


# -- 박사 ----------------------------------------------------------------------

## 박사가 헛소리를 한마디 한다. 한 말을 돌려준다.
func talk_to_doctor() -> String:
	var pick := _doctor_rng.randi_range(0, DOCTOR_LINES.size() - 1)
	if pick == _doctor_last:
		pick = (pick + 1) % DOCTOR_LINES.size()
	_doctor_last = pick
	var entry := DOCTOR_LINES[pick]
	doctor_say(entry)
	return entry[0]


## 박사의 대화창에 한 줄을 띄우고 목소리를 낸다. 잠시 뒤 사라진다.
func doctor_say(entry: Array) -> void:
	if _doctor_dialogue == null:
		return
	var gesture: StringName = entry[2]
	if is_instance_valid(_projection):
		_projection.play(gesture, .14)
		_projection.seek(0.)
	_doctor_line = entry[0]
	_layout_doctor_dialogue()
	_doctor_dialogue.modulate.a = 1.0
	_doctor_dialogue.show()
	_doctor_dialogue.play_voice(entry[1], _doctor_rng.randf_range(0.97, 1.03))
	if _doctor_tween != null:
		_doctor_tween.kill()
	_doctor_tween = _doctor_dialogue.create_tween()
	_doctor_tween.tween_interval(DOCTOR_LINE_TIME)
	if _signal:
		_doctor_tween.parallel().tween_method(_signal_loss, .76, 0., .2)
		if gesture == &"SignalDrop":
			_doctor_tween.parallel().tween_method(_signal_loss, 1., 0., .36).set_delay(1.03)
			_doctor_tween.parallel().tween_method(_signal_loss, .85, 0., .19).set_delay(1.48)
	_doctor_tween.tween_property(_doctor_dialogue, "modulate:a", 0.0, 0.4)
	_doctor_tween.tween_callback(_doctor_dialogue.hide)


func _signal_loss(amount: float) -> void:
	_signal.set_shader_parameter(&"interference", amount)
	(_signal.next_pass as ShaderMaterial).set_shader_parameter(&"interference", amount)


## 지금 화면에 떠 있는 박사의 말. 시험이 묻는다.
func doctor_line() -> String:
	return _doctor_line if _doctor_dialogue != null and _doctor_dialogue.visible else ""


func _layout_doctor_dialogue() -> void:
	var frame := get_viewport().get_visible_rect()
	if _in_range and is_instance_valid(_range_world):
		_range_world._layout_view()
		var player_frame: Rect2 = _range_world._view_layout
		if player_frame.has_area():
			frame = player_frame
	var width := minf(710.0, frame.size.x - 48.0)
	_doctor_dialogue.set_dialogue(_doctor_line, width)
	_doctor_dialogue.place_above_player_hud(frame)


func _process(delta: float) -> void:
	_update_carry()
	if _announce_left > 0.0:
		_announce_left -= delta
		if _announce_left <= 0.0 and _announce != null:
			_announce.visible = false
	if _appraisal_mid_left > 0.0:
		_appraisal_mid_left -= delta
		if _appraisal_mid_left <= 0.0:
			var line: Array = APPRAISAL_MID_LINES[_doctor_rng.randi_range(0, APPRAISAL_MID_LINES.size() - 1)]
			doctor_say(line)
	if _panel_kind == "bank" and _bank_printing < _bank_rows.size():
		_bank_print_left -= delta
		if _bank_print_left <= 0.0:
			_print_bank_row(_bank_rows[_bank_printing])
			_bank_printing += 1
			_bank_print_left = BANK_PRINT_SECONDS
			if _bank_printing >= _bank_rows.size():
				_mark_bank_seen()


## 사무실 화면 위쪽에 잠시 표시하는 알림.
func show_notice(message: String, seconds: float) -> void:
	if _announce == null:
		return
	_announce.text = message
	_announce.visible = true
	_announce_left = seconds


## 방장이 지도에서 축제를 고른다. 팀원이 누른 것은 아무 일도 하지 않는다.
func pick_stage(stage_id: String) -> void:
	if session != null:
		session.set_selected_stage(stage_id)
	_refresh_map()


func _can_add_bots() -> bool:
	return session != null and not session.is_online() and session.selected_stage == "stage_2"


func _pick_bot_count(count: int) -> void:
	if _can_add_bots():
		practice_bot_count = count
		_refresh_panel(session.seat_assignments())


## 지금 바로 떠난다(방장만). 평소에는 출발 구역의 카운트다운이 끝날 때 불린다.
func request_start() -> void:
	if session != null and session.can_start_stage():
		start_requested.emit()


## 출발 구역 한가운데의 바닥(트럭 짐칸 바닥). 방 씬에 구역이 없으면 원점.
func depart_zone_position() -> Vector3:
	if _depart_area == null:
		return Vector3.ZERO
	return _depart_area.global_position - Vector3.UP * _depart_height * 0.5


## 트럭 짐칸(출발 구역)에 타 있는 사람 수. 높이는 보지 않는다(뛰어도 내린 것이 아니다).
func occupants_in_depart_zone() -> int:
	if _depart_area == null:
		return 0
	var to_zone := _depart_area.global_transform.affine_inverse()
	var count := 0
	for peer_id in _occupants:
		var at: Vector3 = to_zone * (_occupants[peer_id] as Node3D).global_position
		if absf(at.x) <= _depart_half.x and absf(at.z) <= _depart_half.y:
			count += 1
	return count


func _update_departure(delta: float) -> void:
	var total := _occupants.size()
	var standing := occupants_in_depart_zone()
	var dressed := session == null or (session.all_characters_chosen() and session.all_lobby_ready())
	var message := ""
	if total > 0 and standing == total and dressed:
		depart_countdown = maxf(depart_countdown - delta, 0.0)
		message = L10n.t("출발까지 %d") % ceili(depart_countdown) if depart_countdown > 0.0 else "출발!"
		if depart_countdown <= 0.0 and not _depart_fired:
			_depart_fired = true
			request_start()
	else:
		depart_countdown = DEPART_COUNTDOWN
		_depart_fired = false
		if standing > 0 and standing < total:
			message = L10n.t("트럭 탑승 %d / %d — 모두 타면 출발합니다") % [standing, total]
		elif standing > 0 and not session.all_characters_chosen():
			message = "아직 캐릭터를 고르는 팀원이 있습니다"
		elif standing > 0:
			message = "입장 중인 팀원이 있습니다"
	if _depart_hud != null:
		_depart_hud.text = message
		_depart_hud.visible = message != "" and not is_map_open()
	if _depart_sign != null:
		if total > 0 and standing == total and dressed:
			_depart_sign.text = L10n.t("출발 %d") % ceili(depart_countdown)
		else:
			_depart_sign.text = L10n.t("출발 %d/%d") % [standing, total] if standing > 0 else "출발"


## 가까이에서 바라보고 있는 것. 테스트도 이걸로 묻는다.
func interact_target() -> int:
	return _target()


func _busy() -> bool:
	return input_locked or is_map_open() or is_bench_open() or is_panel_open()


func _dress_occupant(peer_id: int, body: CharacterBody3D, index: int) -> void:
	super._dress_occupant(peer_id, body, index)
	if peer_id != _local_id():
		return
	var visual := body.get_node("Character") as Node3D
	# The mirror renders the existing animated avatar on its own render layer.
	for child in visual.find_children("*", "GeometryInstance3D", true, false):
		var geometry := child as GeometryInstance3D
		geometry.layers = 1 << (OfficeMirror.AVATAR_LAYER - 1)
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.visible = not _in_range and (session == null or session.has_character(peer_id))
	# 연습장의 몸으로 걷는 중에 사물함에서 캐릭터를 바꿨다: 그 몸도 갈아입힌다.
	if _in_range and is_instance_valid(_range_world):
		_range_world.set_character_variant(1, index)
		_range_world.set_local_character(index)


func _adopt_local(body: CharacterBody3D, seat: int) -> void:
	super._adopt_local(body, seat)
	_view_camera().set_cull_mask_value(OfficeMirror.AVATAR_LAYER, false)
	_match_range_view()


func _view_camera() -> Camera3D:
	if _camera_pivot == null or not is_instance_valid(_camera_pivot) \
			or _camera_pivot.get_child_count() == 0:
		return null
	return _camera_pivot.get_child(0) as Camera3D


## 그 대상이 있는 곳(안내가 붙는 자리). 없으면 INF.
func _target_position(target: int) -> Vector3:
	match target:
		Target.MAP: return _screen_position
		Target.LOCKER: return _locker_position
		Target.DOCTOR: return _doctor_position
		Target.WORKBENCH: return _workbench_position
		Target.CURTAIN: return _curtain.global_position if is_instance_valid(_curtain) else Vector3.INF
		Target.SHOWER: return _shower_position
		Target.CASE: return _case_position
		Target.TRANSMITTER: return _transmitter_position
		Target.SAFE: return _safe_position
		Target.RECORDS: return _records_position
		Target.STORAGE: return _storage_position
		Target.VENDING: return vending.position(vending.selected)
		Target.PIECE:
			var piece: Node3D = _pieces.get(_aimed_piece)
			return piece.global_position + Vector3.UP * 0.7 if piece != null else Vector3.INF
	return Vector3.INF


## 지금 쓸 수 있는 것. 사무실의 모든 것이 스테이지와 같은 규칙을 따른다
## (`TomatinaPlaySupport._candidate`): 그 물건에서 `OFFICE_REACH` 안에 서 있고 등지고 있지
## 않으면 되며, 여럿이면 가깝고 똑바로 보는 쪽을 고른다. 거리는 몸에서 물건까지 바닥으로 잰다
## -- 지도 스크린이나 작업대처럼 옆으로 긴 것은 그 길이의 어디에 서도 된다(`_spans`).
## 샤워기만 스테이지의 샤워처럼 그 아래(`SHOWER_REACH`)에 서야 한다.
func _target() -> int:
	var camera := _view_camera()
	if camera == null:
		return Target.NONE
	var body: Node3D = _occupants.get(_local_id())
	var stand: Vector3 = body.global_position if body != null else camera.global_position
	var facing := -camera.global_basis.z
	var best := Target.NONE
	var best_score := INF
	_aimed_piece = ""
	if vending.aim():
		return Target.VENDING
	# 놓인 꾸미기: 다가가 바라보면 E로 들어 옮긴다.
	for id: String in _pieces:
		var piece := _pieces[id] as Node3D
		var mark := piece.global_position + Vector3.UP * 0.7
		if Vector2(mark.x - stand.x, mark.z - stand.z).length() > OFFICE_REACH:
			continue
		var to_piece := mark - camera.global_position
		var facing_piece := facing.dot(to_piece.normalized()) if to_piece.length() > 0.01 else 1.0
		if facing_piece < 0.55:
			continue
		var piece_score := Vector2(mark.x - stand.x, mark.z - stand.z).length() * 0.15 + (1.0 - facing_piece)
		if piece_score < best_score and _in_sight(camera.global_position, mark, piece):
			best_score = piece_score
			best = Target.PIECE
			_aimed_piece = id
	for target in [Target.MAP, Target.LOCKER, Target.DOCTOR, Target.WORKBENCH,
			Target.CURTAIN, Target.SHOWER, Target.CASE, Target.TRANSMITTER, Target.SAFE, Target.RECORDS,
			Target.STORAGE]:
		var at := _target_position(target)
		if at == Vector3.INF:
			continue
		# 옆으로 긴 물건: 그 길이 위에서 내게 가장 가까운 점까지 잰다.
		var span: Array = _spans.get(target, [Vector3.ZERO, 0.0])
		var axis: Vector3 = span[0]
		var along := clampf((stand - at).dot(axis), -float(span[1]), float(span[1]))
		var nearest := at + axis * along
		var flat := Vector2(nearest.x - stand.x, nearest.z - stand.z).length()
		var reach := DOCTOR_REACH if target == Target.DOCTOR else OFFICE_REACH
		if flat > (SHOWER_REACH if target == Target.SHOWER else reach):
			continue
		# 어디를 보고 있는가는 안내가 붙는 자리로 잰다.
		var mark := _shower_anchor if target == Target.SHOWER else nearest
		# 큰 지도는 아래쪽을 보며 다가가도 눈높이에서 상호작용한다.
		if target == Target.MAP:
			mark.y = camera.global_position.y
		var to_mark := mark - camera.global_position
		var alignment := facing.dot(to_mark.normalized()) if to_mark.length() > 0.01 else 1.0
		if alignment < (0.05 if target == Target.MAP else -0.1):
			continue
		var score := flat * 0.15 + (1.0 - alignment)
		if score >= best_score:
			continue
		# 벽 너머의 것은 쓰지 않는다(샤워기는 그 바로 아래에 서야 하니 막힐 것이 없다).
		if target != Target.SHOWER and not _in_sight(camera.global_position, mark,
				_room.get_node_or_null(TARGET_NODES.get(target, "")) as Node3D if _room != null else null):
			continue
		best_score = score
		best = target
	if best != Target.PIECE:
		_aimed_piece = ""
	return best


## 눈에서 그 자리까지 가리는 것이 없는가. 그 자리 가까이나 대상 자체(`owner_node` 안)에 닿은 것은
## 가린 것이 아니다. 사람의 몸(나와 팀원, 사무실의 몸과 연습장의 몸)은 선이 지나간다: 지도 앞에
## 여럿이 모여도 뒷사람이 쓸 수 있다.
func _in_sight(eye: Vector3, mark: Vector3, owner_node: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(eye, mark, 1)
	var exclude: Array[RID] = []
	for peer_id in _occupants:
		exclude.push_back((_occupants[peer_id] as CollisionObject3D).get_rid())
	if is_instance_valid(_range_world):
		for shooter in _range_world._shooters.values():
			exclude.push_back((shooter.player as CollisionObject3D).get_rid())
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.position as Vector3).distance_to(mark) <= SIGHT_SLACK:
		return true
	var collider := hit.collider as Node
	return owner_node != null and collider != null and owner_node.is_ancestor_of(collider)


# -- 사격 연습장 ------------------------------------------------------------------
# 방 안에 스테이지의 월드가 하나 서 있다(`MayoPrototype`, `embedded`). 평소에는 멈춰 있고,
# 이 화면의 플레이어가 문을 지나 들어서면 그 월드의 몸으로 바뀌어 걷는다 -- 화면이 바뀌거나
# 어디로 옮겨 가는 일은 없다. 사무실의 몸은 그동안 그 자리를 따라다니며 팀원에게 보일 뿐이다.

const RANGE_SCENE_PATH := "res://office_range.tscn"
## 눈높이(몸 가운데에서)와 시야각. 스테이지의 것과 같아야 문턱에서 화면이 튀지 않는다.
const RANGE_EYE_ABOVE_CENTRE := 1.04
## 연습장의 눈이 그리는 거리. 건물의 대각선은 68 m다. 그 월드에는 스테이지의 것(소방차, 압착왕 입구,
## 발전기, 광장 표지)이 300 m 밖에 서 있어서, 기본 거리(4 km)로는 그쪽을 볼 때마다 벽 너머의 그것들을
## 177번 더 그렸다(2026-12-07).
const RANGE_VIEW_FAR := 100.0


func in_range() -> bool:
	return _in_range


func range_world() -> Node3D:
	return _range_world


func _build_range() -> void:
	var scene := load(RANGE_SCENE_PATH) as PackedScene
	if scene == null:
		return
	_range_world = scene.instantiate() as Node3D
	_range_world.name = "RangeWorld"
	_range_world.mouse_sensitivity = mouse_sensitivity
	if session != null:
		_range_world.office_balance = session.team_money
		_range_world.outfits = (session.team.get("outfits", {}) as Dictionary).duplicate(true)
	add_child(_range_world)
	var mirror := _room.get_node(PracticeRange.MIRROR_PATH) as OfficeMirror
	mirror.drawing_reflection.connect(_range_world.draw_sauce_reflection)
	vending.setup(self, _range_world, _room.get_node("Annex/Hub/Vending"))
	_range_world.embedded_body_splats.connect(_send_range_body_splats)


func _send_range_body_splats(data: PackedInt32Array) -> void:
	if session == null or not session.is_online():
		return
	for i in range(1, data.size(), 4):
		data[i] = _local_id() if data[i] == 1 else data[i] - _range_world.EMBEDDED_PEER_BASE
	session.send_range_body_splats(data)


func accept_range_body_splats(data: PackedInt32Array) -> void:
	if not is_instance_valid(_range_world) or not _range_world.load_complete:
		return
	for i in range(1, data.size(), 4):
		data[i] = 1 if data[i] == _local_id() else _range_world.EMBEDDED_PEER_BASE + data[i]
	_range_world.apply_splats(data)


## 옵션 화면이 부른다(`GameOptions.apply_world`): 시야각은 사무실의 눈과 연습장의 눈이 같이 쓴다.
func apply_view(fov_degrees: float, aspect: float) -> void:
	if is_instance_valid(_range_world):
		_range_world.apply_view(fov_degrees, aspect)
	_match_range_view()
	if is_instance_valid(_doctor_dialogue) and _doctor_dialogue.visible:
		_layout_doctor_dialogue()


func set_fps_display_visible(shown: bool) -> void:
	if is_instance_valid(_range_world):
		_range_world.set_fps_display_visible(shown)


## 사무실의 눈을 연습장의 눈과 같은 높이·시야각에 둔다.
func _match_range_view() -> void:
	var camera := _view_camera()
	if camera == null:
		return
	_camera_pivot.position.y = RANGE_EYE_ABOVE_CENTRE
	if is_instance_valid(_range_world):
		# 멈춰 있는 월드의 카메라는 값을 아직 받지 않았을 수 있다: 월드가 정해 둔 값을 읽는다.
		var fov = _range_world.get("_rendered_fov")
		if fov != null and float(fov) > 1.0:
			camera.fov = float(fov)


func _local_move() -> Vector2:
	return Vector2.ZERO if _in_range else super._local_move()


func _local_jump() -> bool:
	return false if _in_range else super._local_jump()


func _local_run() -> bool:
	return false if _in_range else super._local_run()


func _sends_lobby_input() -> bool:
	return not _in_range


## 방장: 연습장의 몸으로 걷는 참가자가 보낸 자리. 건물 안의 자리일 때만 받는다.
func accept_pin(peer_id: int, at: Vector3, yaw: float) -> void:
	if not PracticeRange.is_in_building(at):
		return
	pin_occupant(peer_id, at, yaw)


## 매 틱: 연습장의 문턱을 넘었는지 보고 몸을 바꾼다. 바뀐 뒤로는 사무실의 몸이 그 몸을
## 따라다닌다 -- 방 밖에서도. 사무실의 물건은 그 따라다니는 몸의 자리로 쓴다.
func _update_range(delta: float) -> void:
	if not is_instance_valid(_range_world) or not _range_world.load_complete:
		return
	var body := _occupants.get(_local_id()) as CharacterBody3D
	if body == null:
		if _in_range:
			_in_range = false
			_range_world.set_embedded_active(false)
			_show_office_view()
		return
	_expire_range_peers()
	vending.flight.advance(delta)
	_range_world.sync_embedded_body_splats = session != null and session.is_online()
	_follow_moving_props()
	for bath in _baths:
		bath.update(_range_world._shooters, delta)
	# 샤워기가 틀어져 있으면 그 아래에 선 사람(나와 팀원)의 몸과 안경이 씻긴다.
	if _prop_on(PROP_SHOWER) and _shower_position.is_finite():
		_range_world.wash_under_shower(_shower_position, SHOWER_REACH)
	if not _in_range:
		# 캐릭터를 고르고 나면 곧바로 그 월드의 몸이 된다: 어디에 서 있든.
		if not _busy() and (session == null or session.has_character(_local_id())):
			_enter_range(body)
		return
	# 지도·슬롯머신·작업대나 메뉴를 띄운 동안에는 연습장의 몸이 서 있는다.
	var free := not _busy()
	if free != _range_input_free:
		_range_input_free = free
		_range_world.set_menu_input_enabled(free)
	var pose: Array = _range_world.embedded_pose()
	var feet: Vector3 = pose[0]
	_yaw = float(pose[1])
	_pitch = clampf(float(pose[2]), deg_to_rad(-70.0), deg_to_rad(70.0))
	_follow_range(body, feet + Vector3.UP * OCCUPANT_HEIGHT * 0.5)
	# 사무실의 눈도 같은 곳을 본다: 무엇을 바라보는지는 그 눈으로 잰다(`_target`).
	_apply_local_look()
	# 팀원들의 화면에 설 내 몸이 따라 할 것.
	if session != null and session.is_online():
		session.send_range_state(_range_world.embedded_state())


func _enter_range(body: CharacterBody3D) -> void:
	_in_range = true
	_range_input_free = true
	# 사무실의 몸은 그림자만 남는다: 연습장의 몸과 겹쳐 서 있으므로 아무것도 막지 않아야 한다.
	body.collision_layer = 0
	body.collision_mask = 0
	body.velocity = Vector3.ZERO
	_range_world.mouse_sensitivity = mouse_sensitivity
	var character := int(_worn.get(_local_id(), 0))
	_range_world.set_character_variant(1, character)
	_range_world.set_local_character(character)
	# 연습장의 바닥(y = 0)은 사무실 바닥보다 5 cm 높다: 그 위에 세운다.
	var feet := body.position - Vector3.UP * OCCUPANT_HEIGHT * 0.5
	feet.y = maxf(feet.y, 0.0) + 0.02
	_range_world.embedded_enter(feet, _yaw, _pitch)
	# 사무실의 몸은 거울에만 비치는 층에 그려진다(`_dress_occupant`). 연습장의 눈도 그 층을
	# 보지 않아야 한다: 그 몸이 눈과 같은 자리를 따라다니므로, 보이면 제 얼굴이 화면을 덮는다.
	var eye := _range_world.get("_camera") as Camera3D
	if eye != null:
		eye.set_cull_mask_value(OfficeMirror.AVATAR_LAYER, false)
		eye.far = RANGE_VIEW_FAR
	_show_office_body(_local_id(), false)
	_follow_range(body, body.position)
	# 내가 들어오기 전에 묻은 소스를 방장에게 받는다.
	if session != null and session.is_online() and not session.is_server():
		session.request_range_snapshot()


## 움직이는 물건(커튼, 사물함 문, 옮긴 가구 등)에 얹힌 소스 면을 그 물건에 붙여 둔다:
## [면, 방 씬의 노드, 마지막으로 맞춘 자리, 노드에서 면까지]. 물건이 움직인 틱에만 옮긴다.
var _range_followers: Array = []
var _range_followers_built := false
## 꾸미기마다 그것에 얹힐 소스 면: id -> [[면, 꾸미기에서 면까지, 줄기가 맞는 층]]. 열네 가지 전부의
## 면이 연습장의 월드에 처음부터 서 있다(`PracticeRange.walls`). 놓인 꾸미기의 면만 그 꾸미기를 따라가고,
## 창고에 든 것의 면은 건물 아래로 치워 줄기도 물도 닿지 않는다. 묻은 자국은 남아 다시 놓으면 같이 나온다.
var _decor_faces := {}
## 꾸미기마다 면을 마지막으로 맞춘 자리. 치워 두었으면 false, 아직 맞추지 않았으면 없다.
var _decor_faces_at := {}


func _follow_moving_props() -> void:
	if not _range_followers_built:
		_range_followers_built = true
		var decor := OfficeDecor.PIECES_NODE + "/"
		for entry: Array in _range_world.embedded_followers():
			var path := str(entry[1])
			var offset: Transform3D = entry[2] if entry.size() > 2 else Transform3D.IDENTITY
			if path.begins_with(decor):
				if is_instance_valid(entry[0]):
					(_decor_faces.get_or_add(path.trim_prefix(decor), []) as Array).push_back(
						[entry[0], offset, (entry[0] as CollisionObject3D).collision_layer])
				continue
			var prop := _room.get_node_or_null(path) as Node3D
			if prop != null and is_instance_valid(entry[0]):
				_range_followers.push_back([entry[0], prop, Transform3D(), offset])
	for entry: Array in _range_followers:
		var prop: Node3D = entry[1]
		if not is_instance_valid(prop) or not is_instance_valid(entry[0]):
			continue
		var place := prop.global_transform
		if place != entry[2]:
			entry[2] = place
			(entry[0] as Node3D).global_transform = place * (entry[3] as Transform3D)
			(entry[0] as Node3D).visible = prop.is_visible_in_tree()
	_follow_decor()


## 놓인 꾸미기에 그 면을 붙이고, 놓이지 않은 것(창고에 들었거나 아직 꺼내지 않은 것)의 면은 치운다.
## 꾸미기가 움직이거나 놓이고 들어간 틱에만 손댄다.
func _follow_decor() -> void:
	for id: String in _decor_faces:
		var piece := _pieces.get(id) as Node3D
		var was: Variant = _decor_faces_at.get(id)
		if piece != null and is_instance_valid(piece) and piece.is_visible_in_tree():
			var place := piece.global_transform
			if was is Transform3D and was == place:
				continue
			_decor_faces_at[id] = place
			for face: Array in _decor_faces[id]:
				var wall := face[0] as CollisionObject3D
				if is_instance_valid(wall):
					wall.global_transform = place * (face[1] as Transform3D)
					wall.collision_layer = int(face[2])
					wall.visible = true
		elif not (was is bool):
			_decor_faces_at[id] = false
			for face: Array in _decor_faces[id]:
				var wall := face[0] as CollisionObject3D
				if is_instance_valid(wall):
					var offset: Transform3D = face[1]
					wall.global_transform = Transform3D(offset.basis, PracticeRange.DECOR_PARKED + offset.origin)
					wall.collision_layer = 0
					wall.visible = false


## 방장: 지금 사무실에 묻어 있는 소스. 늦게 들어온 사람에게 보낸다(`MayoNet.request_range_snapshot`).
func range_snapshot() -> Array:
	if not is_instance_valid(_range_world) or not _range_world.load_complete:
		return []
	return _range_world.painted_grid_snapshot()


## 방장이 보내 준, 내가 들어오기 전에 묻은 소스 한 면.
func accept_range_grid(index: int, cells: PackedByteArray) -> void:
	if is_instance_valid(_range_world) and _range_world.load_complete:
		_range_world.apply_grid_snapshot_part(index, cells)


## 팀원 `peer_id`가 보낸 연습장 상태. 내 월드에 그 팀원의 몸을 세우고(처음이면) 그대로 움직인다.
## 그 팀원의 사무실 몸은 그동안 그리지 않는다: 같은 자리에 병을 든 몸이 서 있다.
func accept_range_state(peer_id: int, data: PackedFloat32Array) -> void:
	if peer_id == _local_id() or not _occupants.has(peer_id) \
			or not is_instance_valid(_range_world) or not _range_world.load_complete:
		return
	var seat := 0
	if session != null:
		seat = int(session.seat_assignments().get(peer_id, 0))
	_range_world.apply_embedded_peer(peer_id, seat, data)
	_range_peers[peer_id] = Time.get_ticks_msec() * 0.001
	_show_office_body(peer_id, false)


## 늦은 위치 패킷으로 같은 팀원을 다시 만들면 몸의 소스와 입수 상태가 사라진다.
## 자리를 떠났거나 캐릭터 선택을 해제한 팀원만 사무실 기본 몸으로 돌린다.
func _expire_range_peers() -> void:
	if _range_peers.is_empty():
		return
	var now := Time.get_ticks_msec() * 0.001
	for peer_id in _range_peers.keys():
		var last := float(_range_peers[peer_id])
		if _occupants.has(peer_id):
			if now - last < RANGE_PEER_TIMEOUT:
				continue
			if session != null and session.has_character(peer_id):
				if is_finite(last):
					_range_world.idle_embedded_peer(peer_id)
					_range_peers[peer_id] = -INF
				continue
		_range_peers.erase(peer_id)
		vending.purchases.erase(peer_id)
		if is_instance_valid(_range_world):
			_range_world.remove_embedded_peer(int(peer_id))
		_show_office_body(int(peer_id), true)


func _show_office_body(peer_id: int, shown: bool) -> void:
	var body := _occupants.get(peer_id) as CharacterBody3D
	if body == null:
		return
	# Keep the lobby capsule for seat/truck tracking. Leaving its layer on
	# makes it intercept bottles and sauce instead of the identical, paintable
	# range capsule. Restore TruckLobby's default layer on a return to the lobby.
	var layer := 1 if shown else 0
	if body.collision_layer != layer:
		body.collision_layer = layer
	var visual := body.get_node_or_null("Character") as Node3D
	if visual != null:
		visual.visible = shown and (session == null or session.has_character(peer_id))


## 사무실의 몸을 연습장의 몸이 선 곳에 둔다. 몸을 걷게 하는 쪽(방장, 혼자일 때는 자기)에게
## 그 자리를 알린다.
func _follow_range(body: CharacterBody3D, centre: Vector3) -> void:
	body.position = centre
	body.rotation.y = _yaw
	_yaws[_local_id()] = _yaw
	if session != null and session.is_online() and not session.is_server():
		session.send_lobby_pin(centre, _yaw)
	else:
		pin_occupant(_local_id(), centre, _yaw)


func _show_office_view() -> void:
	var camera := _view_camera()
	if camera != null:
		camera.make_current()
	_apply_local_look()
	if _ui_panel != null:
		_ui_panel.visible = true
	_apply_mouse_mode()


# -- TruckLobby가 부르는 것 -------------------------------------------------------

func _seat_pose(seat: int) -> Dictionary:
	return _spawns[seat % _spawns.size()]


func _fit_room_signs() -> void:
	for path: String in SIGN_AREAS:
		var sign := _room.get_node_or_null(path) as Label3D
		if sign != null:
			FittedLabel.fit_within(sign, SIGN_AREAS[path])


func _build_truck() -> void:
	_room = ROOM_SCENE.instantiate() as Node3D
	_room.name = "Room"
	add_child(_room)
	_install_projection(_room.get_node("DoctorHologram"))
	_fit_room_signs()
	var screen := _room.get_node_or_null("MapScreen/Screen") as MeshInstance3D
	if screen != null:
		_screen_position = screen.global_position
		var bounds := screen.get_aabb().size
		_spans[Target.MAP] = [screen.global_basis.x.normalized(), bounds.x * .5]
		_mount_wall_map(screen)
	var spawn_root := _room.get_node_or_null("Spawns")
	if spawn_root != null:
		var spawns: Array = []
		for child in spawn_root.get_children():
			var marker := child as Node3D
			if marker != null:
				spawns.push_back({"position": marker.global_position,
					"yaw": marker.global_rotation.y})
		if not spawns.is_empty():
			_spawns = spawns
	_build_shower()
	for pool in ["Hot", "Cold"]:
		var water := _room.get_node("Annex/ShowerRoom/Bathhouse/%s/Water" % pool) as MeshInstance3D
		_baths.append(BathWater.new(water))
	_build_case_and_transmitter()
	_build_decor()
	_depart_area = _room.get_node_or_null("Departure/DepartArea") as Area3D
	_depart_sign = _room.get_node_or_null("Departure/Label") as Label3D
	if _depart_area != null:
		var shape_node := _depart_area.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if shape_node != null and shape_node.shape is BoxShape3D:
			var size := (shape_node.shape as BoxShape3D).size
			_depart_half = Vector2(size.x, size.z) * 0.5
			_depart_height = size.y
	_build_range()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	_ui_panel = panel
	panel.name = "FestivalPass"
	panel.theme = UI.theme()
	panel.add_theme_stylebox_override("panel", Festival.card(Festival.NAVY, 16, 4))
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size.x = 334
	layer.add_child(panel)
	var margin := _pad(7)
	panel.add_child(margin)
	var ticket := VBoxContainer.new()
	ticket.add_theme_constant_override("separation", 0)
	margin.add_child(ticket)
	ticket.add_child(Festival.header("사무실", true))
	var inset := _pad(9)
	ticket.add_child(inset)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	inset.add_child(column)
	var route := HBoxContainer.new()
	route.add_theme_constant_override("separation", 10)
	column.add_child(route)
	_stage_badge = Festival.label("", 15, Festival.INK, true)
	_stage_badge.add_theme_stylebox_override("normal", UI.box(Festival.AQUA, Color.TRANSPARENT, 6, 7))
	_stage_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	route.add_child(_stage_badge)
	_destination = Festival.label("", 22, Festival.CREAM, true)
	route.add_child(_destination)
	_hint_label = Festival.label("", 17, Festival.CREAM)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint_label)
	column.add_child(Festival.rule())
	var party := HBoxContainer.new()
	column.add_child(party)
	_mode = Festival.label("", 16, Festival.GOLD)
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party.add_child(_mode)
	_members = Festival.label("", 16, Festival.CREAM)
	party.add_child(_members)
	_info_label = Festival.label("", 16)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info_label)
	_connection = Festival.label("", 15, Festival.FADED)
	_connection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_connection)
	column.add_child(Festival.rule())
	column.add_child(Festival.label("F4  조작표       Esc  환경 설정", 15, Festival.FADED))
	refresh_control_labels()
	_prompt = PromptChip.new()
	_prompt.visible = false
	layer.add_child(_prompt)
	_depart_hud = Label.new()
	_depart_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_depart_hud.add_theme_font_size_override("font_size", 34)
	_depart_hud.add_theme_color_override("font_color", UI.GOLD)
	_depart_hud.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_depart_hud.position = Vector2(-400.0, 96.0)
	_depart_hud.size = Vector2(800.0, 48.0)
	_depart_hud.visible = false
	layer.add_child(_depart_hud)
	_announce = Label.new()
	_announce.name = "OfficeNotice"
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce.add_theme_font_size_override("font_size", 38)
	_announce.add_theme_color_override("font_color", Color("fff3c4"))
	_announce.add_theme_color_override("font_outline_color", Color("7a3b12"))
	_announce.add_theme_constant_override("outline_size", 10)
	_announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_announce.position = Vector2(-400.0, 150.0)
	_announce.size = Vector2(800.0, 54.0)
	_announce.visible = false
	layer.add_child(_announce)
	_doctor_dialogue = DoctorDialogue.new()
	_doctor_dialogue.speaker_name = "소세지 박사"
	layer.add_child(_doctor_dialogue)
	_doctor_dialogue.hide()
	get_viewport().size_changed.connect(_layout_doctor_dialogue)
	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 24)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-8.0, -16.0)
	layer.add_child(cross)


func refresh_control_labels() -> void:
	if _hint_label != null:
		_hint_label.text = "축제 지도에서 목적지를 확인하세요.\n모두 트럭에 타면 출발!"


func _refresh_hint() -> void:
	refresh_control_labels()


func _refresh_panel(assignments: Dictionary) -> void:
	if session == null:
		return
	# 아직 고르는 중인 사람은 이름표만 떠 있다: 자리 번호로 정한 임시 모습은 남이 이미
	# 고른 캐릭터와 겹쳐 보일 수 있다. 연습장의 몸으로 걷는 사람(나, 연습장 상태를 보내오는 팀원)의
	# 사무실 몸은 숨긴 채 둔다: 같은 자리에 그 몸이 서 있다(`_enter_range`, `accept_range_state`).
	# 내 사무실 몸은 다시 숨겨 주는 곳이 없어, 팀원이 들어오면 거울에 내 몸이 둘 겹쳐 보였다.
	for peer_id in _occupants:
		var visual := (_occupants[peer_id] as Node).get_node_or_null("Character") as Node3D
		if visual != null:
			var walking_range: bool = _in_range if int(peer_id) == _local_id() \
				else _range_peers.has(peer_id)
			visual.visible = session.has_character(int(peer_id)) and not walking_range
	refresh_control_labels()
	if _info_label != null:
		var stage := session.selected_stage
		var destination := L10n.t(StageRegistry.display_name(stage))
		_stage_badge.text = destination.get_slice(" · ", 0)
		_destination.text = destination.get_slice(" · ", 1)
		_mode.text = "혼자하기"
		if session.is_online():
			_mode.text = "같이하기 · 방장" if session.is_server() else "같이하기 · 참가자"
		_members.text = L10n.t("참가자  %d / %d") % [assignments.size(), MayoNet.MAX_CLIENTS + 1]
		_info_label.text = _roster_text(assignments, false)
		_connection.visible = session.is_online() and session.is_server()
		if _connection.visible:
			_connection.text = session.connection_summary()
	_refresh_progress()
	_refresh_bench()
	_refresh_map()


func _on_team_state_changed() -> void:
	_refresh_progress()
	_refresh_bench()
	_refresh_case()
	refresh_outfits()
	if is_instance_valid(_range_world) and session != null:
		_range_world.office_balance = session.team_money
		_range_world.outfits = (session.team.get("outfits", {}) as Dictionary).duplicate(true)
		_range_world.refresh_outfits()
	if _panel_kind == "locker" and is_instance_valid(_panel_column):
		_fill_locker(_panel_column)
	_apply_layout()
	if _panel_kind == "storage" and is_instance_valid(_panel_column):
		_fill_storage(_panel_column)


# -- 락커(캐릭터·모자·장갑·신발)와 꾸미기 상점 ---------------------------------------------

## 락커에서 보고 있는 꾸미기 자리(모자, 장갑, 신발). 패널에 스크롤이 없어 한 번에 한 자리만 펼친다.
var _locker_slot := Cosmetics.SLOT_HAT
## 락커 탭: 자리, 탭 이름, 빈칸 이름, 입는 동사, 설명.
const LOCKER_TABS := [
	["hat", "모자", "모자 없음", "쓰기", "모자는 캐릭터마다 따로 씁니다."],
	["hands", "장갑", "맨손", "끼기", "장갑은 캐릭터마다 따로 낍니다. 모습만 바뀌고 능력은 그대로예요."],
	["feet", "신발", "맨발", "신기", "신발은 캐릭터마다 따로 신습니다. 모습만 바뀌고 능력은 그대로예요."],
]


## 락커: 캐릭터 바꾸기와 모자·장갑·신발(`Cosmetics`). 꾸미기는 캐릭터마다 따로 하고 목욕탕 거울로 본다.
func open_locker() -> void:
	if session == null:
		return
	_fill_locker(_open_panel("locker", 640.0))


func _fill_locker(column: VBoxContainer) -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	column.add_child(UI.eyebrow("락커", UI.MINT))
	column.add_child(_panel_label("옷장", 30, UI.CREAM))
	var change := Button.new()
	change.name = "ChangeCharacter"
	change.text = "캐릭터 바꾸기"
	change.focus_mode = Control.FOCUS_NONE
	change.custom_minimum_size.y = 50.0
	UI.primary(change)
	change.pressed.connect(_change_character)
	column.add_child(change)
	var tabs := HBoxContainer.new()
	tabs.name = "LockerTabs"
	tabs.add_theme_constant_override("separation", 6)
	column.add_child(tabs)
	var tab_entry: Array = LOCKER_TABS[0]
	for entry: Array in LOCKER_TABS:
		var tab := Button.new()
		tab.name = "LockerTab_%s" % entry[0]
		tab.text = entry[1]
		tab.focus_mode = Control.FOCUS_NONE
		tab.custom_minimum_size.y = 40.0
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_pressed = entry[0] == _locker_slot
		tab.disabled = entry[0] == _locker_slot
		if entry[0] == _locker_slot:
			tab_entry = entry
			tab.add_theme_color_override("font_disabled_color", UI.GOLD)
		tab.pressed.connect(_show_locker_slot.bind(str(entry[0])))
		tabs.add_child(tab)
	column.add_child(_panel_label(L10n.t("%s 산 것은 팀 모두가 쓸 수 있고, 값은 통장에서 나갑니다. ") % L10n.t(tab_entry[4])
		+ L10n.t("입은 모습은 목욕탕 거울에서 확인하세요."), 14, UI.MUTED))
	var grid := GridContainer.new()
	grid.name = {"hat": "Hats", "hands": "Gloves", "feet": "Shoes"}[_locker_slot]
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	column.add_child(grid)
	_fill_cosmetics(grid, _locker_slot)
	_panel_close_button(column)


func _show_locker_slot(slot: String) -> void:
	_locker_slot = slot
	if _panel_kind == "locker" and is_instance_valid(_panel_column):
		_fill_locker(_panel_column)


func _change_character() -> void:
	close_panel()
	character_requested.emit()


## 꾸미기 칸을 채운다: 기본 모습 하나와 그 자리의 꾸미기 전부. 가진 것은 쓰기, 아닌 것은 사기.
func _fill_cosmetics(grid: GridContainer, slot: String) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var mine := session.character_of(session.local_id()) if session.has_character(session.local_id()) else -1
	grid.add_child(_cosmetic_button(slot, "", mine))
	for id in Cosmetics.ids(slot):
		grid.add_child(_cosmetic_button(slot, id, mine))


func _cosmetic_button(slot: String, id: String, character: int) -> Button:
	var button := Button.new()
	button.name = "Cosmetic_%s" % (id if not id.is_empty() else slot + "_none")
	button.custom_minimum_size = Vector2(0.0, 50.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var owned: bool = id.is_empty() or (session.team.owned as PackedStringArray).has(id)
	var worn: bool = character >= 0 and str(Cosmetics.outfit_of(session.team, character).get(slot, "")) == id
	var price := Cosmetics.price_of(id)
	var tab := _locker_tab(slot)
	var label := Cosmetics.name_of(id) if not id.is_empty() else (str(tab[2]) if not tab.is_empty() else "기본 병")
	var state := ""
	if worn:
		state = "지금 모습"
	elif owned:
		state = str(tab[3]) if not tab.is_empty() else "끼우기"
	elif price <= 0:
		state = "도전과제 보상"
	elif session.team_money >= price:
		state = L10n.t("사기  %s") % LuxuryItems.money_text(price)
	else:
		state = L10n.t("%s · 잔액 부족") % LuxuryItems.money_text(price)
	button.text = "%s  ·  %s" % [L10n.t(label), L10n.t(state)]
	button.disabled = worn or character < 0 or (not owned and (price <= 0 or session.team_money < price))
	if worn:
		button.add_theme_color_override("font_disabled_color", UI.MINT)
	if slot == Cosmetics.SLOT_BOTTLE:
		button.icon = _bottle_swatch(id)
	elif slot == Cosmetics.SLOT_HANDS or slot == Cosmetics.SLOT_FEET:
		button.icon = _shell_swatch(id)
	button.pressed.connect(_use_cosmetic.bind(slot, id, owned))
	return button


## 가진 것은 쓰고, 아닌 것은 산다(산 사람의 캐릭터가 바로 쓴다).
func _use_cosmetic(slot: String, id: String, owned: bool) -> void:
	if session == null:
		return
	if owned:
		session.request_outfit(slot, id)
	else:
		session.request_cosmetic_buy(id)


static func _locker_tab(slot: String) -> Array:
	for entry: Array in LOCKER_TABS:
		if entry[0] == slot:
			return entry
	return []


## 장갑·신발 견본: 구역 색을 위에서 아래로 쌓는다(장갑: 손, 손목 / 신발: 윗부분, 앞코, 밑창).
## 빈칸(맨손, 맨발)은 살색.
static func _shell_swatch(id: String) -> ImageTexture:
	var style: Dictionary = CosmeticShell.GLOVES.get(id, CosmeticShell.SHOES.get(id, {}))
	var bands: Array[Color] = []
	for zone in ["hand", "cuff", "arm", "shaft", "upper", "toe", "sole"]:
		if style.has(zone):
			bands.push_back(style[zone][0])
	if bands.is_empty():
		bands.push_back(Color("f0c3a0"))
	var image := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var each := 24 / bands.size()
	for index in bands.size():
		var height := each if index < bands.size() - 1 else 24 - each * index
		image.fill_rect(Rect2i(2, 2 + each * index, 24, height), bands[index])
	return ImageTexture.create_from_image(image)


static func _bottle_swatch(id: String) -> ImageTexture:
	var entry: Array = Cosmetics.BOTTLES.get(id, [])
	var tube: Color = entry[2] if not entry.is_empty() else Color("e5e7e5")
	var cap: Color = entry[3] if not entry.is_empty() else Color("ffc821")
	var image := Image.create(24, 36, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(3, 11, 18, 25), tube)
	image.fill_rect(Rect2i(5, 4, 14, 7), cap)
	image.fill_rect(Rect2i(10, 0, 4, 4), cap.darkened(0.3))
	return ImageTexture.create_from_image(image)


# -- 꾸미기: 배치, 꾸미기 창고, 들고 놓기 ---------------------------------------------
# 배치는 팀 진행의 `layout`이다(`OfficeDecor`). 방장이 바꾸면 화면마다 `_apply_layout`으로 세운다.
# 놓는 사람의 화면에서는 들고 있는 물건이 반투명 모형으로 바라보는 바닥에 0.5 m 칸에 맞춰
# 붙어 다니고(놓을 수 없으면 붉다), E로 놓으면 방장에게 부탁한다. 실제 가구는 그때 옮겨진다.

## 검사용: 놓을 자리를 화면 대신 이 바닥(x, z)으로 고른다. INF면 바라보는 곳.
var carry_aim := Vector2.INF


func _build_decor() -> void:
	for id in OfficeDecor.furniture_ids():
		var node := _room.get_node_or_null(id) as Node3D
		if node != null:
			_furniture[id] = node
	_pieces_root = Node3D.new()
	_pieces_root.name = OfficeDecor.PIECES_NODE
	_room.add_child(_pieces_root)
	var terminal := _room.get_node_or_null("Decor/Sideboard/StorageTerminal") as Node3D
	if terminal != null:
		_storage_position = terminal.global_transform * Vector3(0.0, 0.55, 0.05)
		_spans[Target.STORAGE] = [terminal.global_basis.x.normalized(), 1.0]
	_ghost_ok = OfficeDecor.ghost_material(Color(0.45, 1.0, 0.62, 0.4))
	_ghost_bad = OfficeDecor.ghost_material(Color(1.0, 0.32, 0.28, 0.42))
	_apply_layout()


## 팀 진행의 배치대로 가구를 옮기고 꾸미기를 세운다. 처음과 배치가 바뀔 때마다.
func _apply_layout() -> void:
	if _room == null or _pieces_root == null:
		return
	var state: Dictionary = session.team if session != null else OfficeEconomy.empty_state()
	var spots := OfficeDecor.placements(state)
	for id: String in _furniture:
		var at: Array = spots.get(id, [])
		var place := OfficeDecor.home_of(id) if at.is_empty() \
			else OfficeDecor.transform_of(id, float(at[0]), float(at[1]), int(at[2]))
		(_furniture[id] as Node3D).global_transform = _room.global_transform * place
	for id: String in _pieces.keys():
		if not spots.has(id):
			(_pieces[id] as Node3D).queue_free()
			_pieces.erase(id)
	for id in OfficeDecor.placed_items(state):
		var piece: Node3D = _pieces.get(id)
		if piece == null:
			piece = OfficeDecor.build(id)
			_pieces_root.add_child(piece)
			_pieces[id] = piece
		var at: Array = spots[id]
		piece.global_transform = _room.global_transform \
			* OfficeDecor.transform_of(id, float(at[0]), float(at[1]), int(at[2]))
	_read_targets()
	_push_out_local()


func _install_projection(projector: Node3D) -> void:
	# Only replace the projected light. Keep the original movable furniture,
	# emitter, collision, labels, and sauce receivers.
	projector.get_node("Doctor").hide()
	projector.get_node("Beam").hide()
	var light := Node3D.new()
	light.name = "Projection"
	projector.add_child(light)
	const Motion := preload("res://scripts/cast_motion.gd")
	var bank := Motion.library("Office_Doctor") as Motion
	_projection = bank.standalone(light)
	_signal = ShaderMaterial.new()
	_signal.shader = PROJECTION_CRT
	var strips := ShaderMaterial.new()
	strips.shader = PROJECTION_CRT
	strips.set_shader_parameter(&"displaced", true)
	_signal.next_pass = strips
	for mesh: MeshInstance3D in light.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = _signal
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_projection.playback_default_blend_time = .12
	for key in bank.get_animation_list():
		if key != &"Idle":
			_projection.animation_set_next(key, &"Idle")
	_projection.play(&"Idle")


## 옮길 수 있는 가구에 붙은 안내 자리. 배치가 바뀔 때마다 다시 읽는다.
func _read_targets() -> void:
	var locker := _room.get_node_or_null("Locker/Body") as Node3D
	if locker != null:
		_locker_position = locker.global_position
	var bench := _room.get_node_or_null("PartsWorkbench/Top") as Node3D
	if bench != null:
		_workbench_position = bench.global_position + Vector3.UP * 0.6
		_spans[Target.WORKBENCH] = [bench.global_basis.x.normalized(), 1.6]
	var doctor := _room.get_node_or_null("DoctorHologram") as Node3D
	if doctor != null:
		_doctor_position = doctor.global_position + Vector3.UP * 1.5
	var shelf := _room.get_node_or_null("TrophyShelf") as Node3D
	if shelf != null and _case_view != null:
		_case_position = shelf.global_transform * Vector3(0.0, 1.5, 0.75)
		_spans[Target.CASE] = [shelf.global_basis.x.normalized(), 2.2]
	var pad := _room.get_node_or_null("Transmitter/PadTop") as Node3D
	if pad != null and _transmitter != null:
		_transmitter_position = pad.global_position + Vector3.UP * 0.8
	# 금고 문은 굽는 동안 금고의 다른 상자와 한 덩어리(`BakedDecor`)로 합쳐져 따로 남지 않는다:
	# 금고 자리에서 문 앞면(`maps/command.tscn`의 Safe/Door)을 잰다.
	var safe := _room.get_node_or_null("Safe") as Node3D
	if safe != null:
		_safe_position = safe.global_transform * SAFE_DOOR_OFFSET


## 사람들이 선 바닥(x, z). 방장은 이 위에 놓지 않는다(`MayoNet.office_bodies`).
func _body_spots() -> Array:
	var out: Array = []
	for peer_id in _occupants:
		var body := _occupants[peer_id] as Node3D
		if is_instance_valid(body):
			out.push_back(Vector2(body.global_position.x, body.global_position.z))
	return out


## 몸을 막는 것이 덮는 바닥: 놓인 가구와 꾸미기(납작한 러그는 빼고), 붙박이.
func _solid_rects() -> Array[Rect2]:
	if session == null:
		return []
	return OfficeDecor.solid_rects(OfficeDecor.placements(session.team))


## 배치가 바뀌어 내 몸이 가구 안에 들어갔으면 가장 가까운 빈 바닥으로 옮긴다. 방장이 사람 선 곳에는
## 놓지 않지만, 부탁이 가는 사이에 걸어 들어온 사람이 있을 수 있다.
func _push_out_local() -> void:
	if not _in_range or not is_instance_valid(_range_world) or not _range_world.load_complete:
		return
	var pose: Array = _range_world.embedded_pose()
	var feet: Vector3 = pose[0]
	var rects := _solid_rects()
	if _free_for_body(Vector2(feet.x, feet.z), rects):
		return
	for ring in range(1, 16):
		for step in 12:
			var angle := TAU * step / 12.0
			var spot := Vector2(feet.x, feet.z) + Vector2(cos(angle), sin(angle)) * 0.4 * ring
			if OfficeDecor.ROOM.grow(-OfficeDecor.BODY_RADIUS).has_point(spot) and _free_for_body(spot, rects):
				_range_world.embedded_enter(Vector3(spot.x, feet.y, spot.y), float(pose[1]), float(pose[2]))
				return


func _free_for_body(spot: Vector2, rects: Array[Rect2]) -> bool:
	for rect in rects:
		if rect.grow(OfficeDecor.BODY_RADIUS * 0.8).has_point(spot):
			return false
	return true


## 꾸미기 창고: 창고에 있는 꾸미기를 꺼내고, 놓인 것과 기본 가구를 옮기고, 꾸미기를 산다.
func open_storage() -> void:
	if session == null:
		return
	_reset_armed = false
	_fill_storage(_open_panel("storage", 760.0))


func _fill_storage(column: VBoxContainer) -> void:
	var keep := _storage_scroll.scroll_vertical if is_instance_valid(_storage_scroll) else 0
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var state: Dictionary = session.team
	column.add_child(UI.eyebrow("꾸미기 창고", UI.MINT))
	column.add_child(_panel_label("사무실 꾸미기", 30, UI.CREAM))
	column.add_child(_panel_label((L10n.t("고른 물건은 바라보는 바닥에 나타나요. %s 놓기 · 휠이나 Q 돌리기 · Esc 그만두기. ")
		+ L10n.t("바닥의 0.5 m 칸에 맞춰 놓이고, 놓인 꾸미기는 다가가서 %s로 다시 들 수 있어요.")) % [
		Controls.key_label("interact", "E"), Controls.key_label("interact", "E")], 14, UI.MUTED))
	_storage_scroll = ScrollContainer.new()
	_storage_scroll.name = "StorageScroll"
	_storage_scroll.custom_minimum_size = Vector2(0.0, 430.0)
	_storage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_storage_scroll)
	var list := VBoxContainer.new()
	list.name = "StorageList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	_storage_scroll.add_child(list)
	list.add_child(UI.eyebrow("창고에 있는 것", UI.GOLD))
	var stored := OfficeDecor.stored_ids(state)
	if stored.is_empty():
		list.add_child(_panel_label("비어 있어요. 도전과제 보상과 산 꾸미기가 여기에 들어와요.", 14, UI.MUTED))
	var stored_grid := _storage_grid(list, "Stored")
	for id in stored:
		stored_grid.add_child(_storage_button("Take_" + id, L10n.t("%s  ·  꺼내 놓기") % L10n.t(OfficeDecor.name_of(id)),
			start_carry.bind(id)))
	var placed := OfficeDecor.placed_items(state)
	if not placed.is_empty():
		list.add_child(UI.eyebrow("놓인 꾸미기", UI.GOLD))
		var placed_grid := _storage_grid(list, "Placed")
		for id in placed:
			placed_grid.add_child(_storage_button("Move_" + id, L10n.t("%s  ·  옮기기") % L10n.t(OfficeDecor.name_of(id)),
				start_carry.bind(id)))
			placed_grid.add_child(_storage_button("Store_" + id, L10n.t("%s  ·  창고에 넣기") % L10n.t(OfficeDecor.name_of(id)),
				_store_piece.bind(id)))
	list.add_child(UI.eyebrow("기본 가구", UI.GOLD))
	var furniture_grid := _storage_grid(list, "Furniture")
	for id in OfficeDecor.furniture_ids():
		furniture_grid.add_child(_storage_button("Move_" + id.replace("/", "_"),
			L10n.t("%s  ·  옮기기") % L10n.t(OfficeDecor.name_of(id)), start_carry.bind(id)))
	list.add_child(UI.eyebrow("꾸미기 가게", UI.GOLD))
	list.add_child(_panel_label("정가예요. 값은 통장에서 나가고, 산 꾸미기는 창고에 들어가요.", 14, UI.MUTED))
	var shop_grid := _storage_grid(list, "Shop")
	var owned := PackedStringArray(state.get("owned", PackedStringArray()))
	for id in OfficeDecor.shop_ids():
		var price := OfficeDecor.price_of(id)
		var text := L10n.t("%s  ·  사기  %s") % [L10n.t(OfficeDecor.name_of(id)), LuxuryItems.money_text(price)]
		if owned.has(id):
			text = L10n.t("%s  ·  가지고 있음") % L10n.t(OfficeDecor.name_of(id))
		elif session.team_money < price:
			text = L10n.t("%s  ·  %s · 잔액 부족") % [L10n.t(OfficeDecor.name_of(id)), LuxuryItems.money_text(price)]
		var buy := _storage_button("Buy_" + id, text, _buy_decor.bind(id))
		buy.disabled = owned.has(id) or session.team_money < price
		shop_grid.add_child(buy)
	for id in OfficeDecor.reward_ids():
		if not owned.has(id):
			var reward := _storage_button("Reward_" + id, L10n.t("%s  ·  도전과제 보상") % L10n.t(OfficeDecor.name_of(id)), Callable())
			reward.disabled = true
			shop_grid.add_child(reward)
	var reset := Button.new()
	reset.name = "ResetLayout"
	reset.text = "정말 되돌릴까요? 한 번 더 누르세요" if _reset_armed else "기본 배치로 되돌리기"
	reset.focus_mode = Control.FOCUS_NONE
	reset.custom_minimum_size.y = 46.0
	reset.disabled = (state.get("layout", []) as Array).is_empty()
	reset.pressed.connect(_press_reset)
	column.add_child(reset)
	column.add_child(_panel_label("가구를 처음 자리로 돌려놓고, 놓인 꾸미기는 모두 창고에 넣어요.", 13, UI.MUTED))
	_panel_close_button(column)
	_storage_scroll.set_deferred("scroll_vertical", keep)


func _storage_grid(list: VBoxContainer, grid_name: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = grid_name
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	list.add_child(grid)
	return grid


func _storage_button(button_name: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _buy_decor(id: String) -> void:
	if session != null:
		session.request_decor_buy(id)


func _store_piece(id: String) -> void:
	if session != null:
		session.request_decor_store(id)


func _press_reset() -> void:
	if not _reset_armed:
		_reset_armed = true
		if _panel_kind == "storage" and is_instance_valid(_panel_column):
			_fill_storage(_panel_column)
		return
	_reset_armed = false
	if session != null:
		session.request_layout_reset()


func is_carrying() -> bool:
	return _carry_id != ""


## 들고 있는 것과, 지금 고른 자리(원점 x, z)와 돌림, 놓을 수 없는 까닭(놓을 수 있으면 "").
func carry_state() -> Dictionary:
	return {"id": _carry_id, "spot": _carry_spot, "rot": _carry_rot, "reason": _carry_reason}


## 물건 하나를 든다: 창고의 꾸미기, 놓인 꾸미기, 기본 가구. 놓을 자리를 고르는 동안 반투명 모형이
## 바라보는 바닥을 따라다닌다. 새로 꺼낸 꾸미기는 나를 보게, 놓여 있던 것은 그 방향 그대로 든다.
func start_carry(id: String) -> void:
	if session == null or not OfficeDecor.owns(session.team, id):
		return
	close_panel()
	cancel_carry()
	var spots := OfficeDecor.placements(session.team)
	var source: Node3D = _furniture.get(id, _pieces.get(id))
	var model: Node3D = null
	if source == null:
		model = OfficeDecor.build(id, false)
		source = model
	_carry_ghost = OfficeDecor.ghost_of(source)
	if model != null:
		model.free()
	_carry_ghost.name = "CarryGhost"
	add_child(_carry_ghost)
	OfficeDecor.tint_ghost(_carry_ghost, _ghost_ok)
	_carry_grid = MeshInstance3D.new()
	_carry_grid.name = "CarryGrid"
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.0, 6.0)
	_carry_grid.mesh = plane
	_carry_grid.material_override = OfficeDecor.grid_material()
	_carry_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_carry_grid)
	_carry_id = id
	_carry_rot = int(spots[id][2]) if spots.has(id) else _facing_rot(id)
	_carry_ok_shown = true
	_carry_spot = Vector2.INF
	_update_carry()


## 들고 있던 것을 내려놓지 않고 그만둔다. 아무것도 바뀌지 않는다.
func cancel_carry() -> void:
	if is_instance_valid(_carry_ghost):
		_carry_ghost.queue_free()
	if is_instance_valid(_carry_grid):
		_carry_grid.queue_free()
	_carry_ghost = null
	_carry_grid = null
	if _carry_id != "":
		_interact_block_until = Time.get_ticks_msec() + 250
	_carry_id = ""
	_carry_reason = ""
	_carry_spot = Vector2.INF
	if _prompt != null:
		_prompt.visible = false


func rotate_carry(step: int) -> void:
	if _carry_id == "":
		return
	_carry_rot = posmod(_carry_rot + step, 4)
	_update_carry()


## 고른 자리에 놓아 달라고 방장에게 부탁한다. 놓을 수 없는 자리면 까닭을 띄우고 계속 든다.
func place_carry() -> bool:
	if _carry_id == "" or session == null:
		return false
	_update_carry()
	if not _carry_reason.is_empty():
		show_notice(_carry_reason, 1.6)
		return false
	var sent := session.request_decor_place(_carry_id, _carry_spot.x, _carry_spot.y, _carry_rot)
	cancel_carry()
	return sent


## 새로 꺼낸 꾸미기의 앞(+Z)이 나를 보게 하는 돌림.
func _facing_rot(id: String) -> int:
	var camera := _view_camera()
	if camera == null:
		return 0
	var back := camera.global_basis.z
	var yaw := atan2(back.x, back.z) - atan2(OfficeDecor.home_of(id).basis.z.x, OfficeDecor.home_of(id).basis.z.z)
	return posmod(roundi(yaw / (PI * 0.5)), 4)


## 놓을 자리로 볼 바닥(x, z): 바라보는 쪽 바닥, 몸에서 `CARRY_MIN`~`CARRY_MAX` 안.
func _aim_floor() -> Vector2:
	if carry_aim.is_finite():
		return carry_aim
	var camera := _view_camera()
	var body: Node3D = _occupants.get(_local_id())
	if camera == null:
		return Vector2.ZERO
	var stand := body.global_position if body != null else camera.global_position
	var forward := -camera.global_basis.z
	var flat := Vector2(forward.x, forward.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector2(0.0, -1.0)
	var reach := CARRY_MAX
	if forward.y < -0.02:
		var hit := camera.global_position + forward * (-camera.global_position.y / forward.y)
		reach = Vector2(hit.x - stand.x, hit.z - stand.z).length()
	return Vector2(stand.x, stand.z) + flat * clampf(reach, CARRY_MIN, CARRY_MAX)


func _update_carry() -> void:
	if _carry_id == "":
		return
	if session == null or not OfficeDecor.owns(session.team, _carry_id) or _busy():
		cancel_carry()
		return
	var spot := OfficeDecor.snap(_carry_id, _aim_floor(), _carry_rot)
	_carry_spot = spot
	var bodies := _body_spots()
	_carry_reason = OfficeDecor.blocked(session.team, _carry_id, spot.x, spot.y, _carry_rot, bodies, false)
	if _carry_reason.is_empty():
		var key := "%s %s %d %d" % [_carry_id, spot, _carry_rot, str(session.team.layout).hash()]
		var now := Time.get_ticks_msec()
		if key != _path_key or now >= _path_next:
			_path_key = key
			_path_next = now + 250
			_path_cut = OfficeDecor.cuts_path(session.team, _carry_id, spot.x, spot.y, _carry_rot, bodies)
		if _path_cut:
			_carry_reason = OfficeDecor.PATH_REASON
	var place := _room.global_transform * OfficeDecor.transform_of(_carry_id, spot.x, spot.y, _carry_rot)
	if is_instance_valid(_carry_ghost):
		_carry_ghost.global_transform = place
		var ok := _carry_reason.is_empty()
		if ok != _carry_ok_shown:
			_carry_ok_shown = ok
			OfficeDecor.tint_ghost(_carry_ghost, _ghost_ok if ok else _ghost_bad)
	var rect := OfficeDecor.rect_at(_carry_id, spot.x, spot.y, _carry_rot)
	if is_instance_valid(_carry_grid):
		_carry_grid.global_position = _room.global_transform * Vector3(rect.get_center().x, 0.07, rect.get_center().y)
	if _prompt != null:
		_prompt.visible = true
		_prompt.show_key = _carry_reason.is_empty()
		_prompt.bottom_centered = false
		_prompt.camera = _view_camera()
		_prompt.anchor = place.origin + Vector3.UP * (OfficeDecor.height_of(_carry_id) + 0.35)
		_prompt.text = L10n.t("%s 놓기 · 휠/Q 돌리기 · Esc 그만두기") % L10n.t(OfficeDecor.name_of(_carry_id)) \
			if _carry_reason.is_empty() else _carry_reason


## 드는 동안의 키: E 놓기, 휠/Q 돌리기, Esc 그만두기. 연습장의 월드보다 먼저 받아 거기로 가지 않게 한다
## (휠은 그 월드에서 지닌물건 칸을 고르는 키다).
func _input(event: InputEvent) -> void:
	if _carry_id == "" or input_locked:
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		place_carry()
	elif event.is_action_pressed("ui_cancel"):
		cancel_carry()
	elif event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		rotate_carry(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q:
		rotate_carry(1)
	else:
		return
	get_viewport().set_input_as_handled()


# -- 진열장 · 물질전송기 · 통장 --------------------------------------------------

func _build_case_and_transmitter() -> void:
	var shelf := _room.get_node_or_null("TrophyShelf") as Node3D
	var slot_root := _room.get_node_or_null("TrophyShelf/CaseSlots")
	if shelf != null and slot_root != null:
		var markers: Array[Node3D] = []
		for child in slot_root.get_children():
			if child is Node3D:
				markers.push_back(child)
		_case_view = OfficeDisplayCase.new()
		_case_view.name = "DisplayCaseView"
		shelf.add_child(_case_view)
		_case_view.setup(markers)
	var pad := _room.get_node_or_null("Transmitter/PadTop") as Node3D
	if pad != null:
		_transmitter = OfficeTransmitter.new()
		_transmitter.name = "TransmitterView"
		pad.add_child(_transmitter)
	var board := _room.get_node_or_null("RecordBoard") as Node3D
	if board != null:
		_records_position = board.global_transform * Vector3(0.0, 1.7, 0.4)
		_spans[Target.RECORDS] = [board.global_basis.x.normalized(), 2.0]


func _refresh_case() -> void:
	if _case_view != null and session != null:
		_case_view.refresh(session.team.case, session.appraisal_index)
	if _panel_kind == "case" and is_instance_valid(_panel_column):
		_fill_case_panel(_panel_column)
	elif _panel_kind == "achievements" and is_instance_valid(_panel_column):
		_fill_achievements(_panel_column)


## 도전과제 판(기록판 앞에서 E): 조건, 진행도, 보상. 기록판에는 이름과 진행도만 적혀 있다.
func open_achievements() -> void:
	if session == null:
		return
	_fill_achievements(_open_panel("achievements", 640.0))


func _fill_achievements(column: VBoxContainer) -> void:
	var previous := column.get_node_or_null("AchievementScroll") as ScrollContainer
	var keep := previous.scroll_vertical if previous else 0
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var team: Dictionary = session.team
	var achieved: PackedStringArray = team.get("achievements", PackedStringArray())
	column.add_child(UI.eyebrow("기록판", UI.MINT))
	column.add_child(_panel_label(L10n.t("도전과제 %d / %d") % [achieved.size(), TeamAchievements.LIST.size()], 30, UI.CREAM))
	var scroll := ScrollContainer.new()
	scroll.name = "AchievementScroll"
	scroll.custom_minimum_size.y = clampf(get_viewport().get_visible_rect().size.y - 260, 300, 570)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_theme_constant_override("separation", 10)
	scroll.add_child(entries)
	for entry in TeamAchievements.LIST:
		var id: String = entry[0]
		var done := achieved.has(id)
		var row := VBoxContainer.new()
		row.name = "Achievement_%s" % id
		row.add_theme_constant_override("separation", 2)
		entries.add_child(row)
		var head := HBoxContainer.new()
		row.add_child(head)
		var title := _panel_label(str(entry[1]), 20, UI.GOLD if done else UI.CREAM)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var at := TeamAchievements.progress(team, id)
		var status := _panel_label("달성" if done else "%d / %d" % [at.x, at.y], 18, UI.MINT if done else UI.MUTED)
		status.name = "Status"
		head.add_child(status)
		row.add_child(_panel_label(str(entry[2]), 14, UI.MUTED))
		if at.y > 1 and not done:
			var bar := ProgressBar.new()
			bar.max_value = at.y
			bar.value = at.x
			bar.show_percentage = false
			bar.custom_minimum_size.y = 8.0
			row.add_child(bar)
		var reward := L10n.t("보상  %s · %s") % [L10n.t(entry[4]), L10n.t("받음") if done else L10n.t("아직")]
		row.add_child(_panel_label(reward, 14, UI.GOLD if done else UI.MUTED))
	var clears: Array[String] = []
	for stage_id in StageRegistry.available_ids():
		clears.push_back(L10n.t("%s %d회") % [L10n.t(StageRegistry.display_name(stage_id)).get_slice(" · ", 1),
			int((team.get("clears", {}) as Dictionary).get(stage_id, 0))])
	column.add_child(_panel_label(L10n.t("완료한 축제  ") + " · ".join(clears), 15, UI.MUTED))
	_panel_close_button(column)
	scroll.set_deferred("scroll_vertical", keep)


## 물건을 팔아 도전과제를 이뤘다(`AppRoot`이 `MayoNet.achievements_earned`를 넘겨준다).
## 화면 위쪽 알림과 박사의 한마디. 도전과제 판이 열려 있으면 다시 채운다.
func announce_achievements(ids: PackedStringArray) -> void:
	var lines: Array[String] = []
	for id in ids:
		lines.push_back("%s\n%s" % [TeamAchievements.earned_line(id), L10n.t(TeamAchievements.reward_place_of(id))])
	if lines.is_empty():
		return
	show_notice("\n".join(lines), ACHIEVEMENT_NOTICE_SECONDS)
	doctor_say(ACHIEVEMENT_LINE)
	_refresh_progress()


func _transmitter_prompt() -> String:
	if session == null or session.appraisal_index < 0:
		return "물질전송기 · 진열장 물건 올리기"
	if session.appraisal_left > 0.0:
		return "감정하는 중..."
	return "감정 결과 · 팔기 / 두기" if session.appraisal_peer == session.local_id() else "감정 결과 · 올린 사람이 고르는 중"


func _use_transmitter() -> void:
	if session == null:
		return
	if session.appraisal_index < 0:
		open_case_panel()
	elif session.appraisal_left <= 0.0 and session.appraisal_peer == session.local_id():
		open_appraisal_choice()
	else:
		show_notice("물질전송기가 다른 물건을 감정하고 있어요", 2.0)


## 방장의 감정 상태가 바뀌었다(`MayoNet.appraisal_changed`): 전송기 연출, 박사의 말, 결과 화면.
func _on_appraisal_changed() -> void:
	_refresh_case()
	if session == null or _transmitter == null:
		return
	var index: int = session.appraisal_index
	var records: Array = session.team.case
	if index < 0:
		if _appraisal_shown >= 0 and _transmitter.busy():
			var kept := _appraisal_shown < records.size() and not (records[_appraisal_shown] as Dictionary).is_empty()
			var home := _case_view.slot_position(_appraisal_shown) if _case_view != null and kept else Vector3.INF
			_transmitter.finish(not kept, home)
		_appraisal_shown = -1
		_appraisal_mid_left = 0.0
		if _panel_kind == "appraisal":
			close_panel()
		return
	if index >= records.size() or (records[index] as Dictionary).is_empty():
		return
	var record: Dictionary = records[index]
	if _appraisal_shown != index:
		_appraisal_shown = index
		var from := _case_view.slot_position(index) if _case_view != null else Vector3.INF
		var running: bool = session.appraisal_left > 0.0
		_transmitter.begin(record, from, session.appraisal_left)
		if running:
			doctor_say(APPRAISAL_START_LINE)
			_appraisal_mid_left = session.appraisal_left * 0.5
		else:
			doctor_say(APPRAISAL_KNOWN_LINE)
	elif session.appraisal_left <= 0.0 and not _transmitter.revealed():
		_transmitter.reveal(record)
		_appraisal_mid_left = 0.0
		var line := appraisal_line(record)
		doctor_say(line)
	if session.appraisal_left <= 0.0 and session.appraisal_peer == session.local_id() \
			and _panel_kind != "appraisal" and not input_locked:
		open_appraisal_choice()


## 감정 결과에 맞는 [말, 목소리, 동작].
static func appraisal_line(record: Dictionary) -> Array:
	var kind := int(record.get("kind", 0))
	if kind == LuxuryItems.Kind.INES_WALLET:
		return ["이네스 씨 지갑이잖나... 진짜 가죽이군. 자네들 양심은 어디 두고 왔나?", DoctorVoice.SCOLD, &"Wallet"]
	if kind == LuxuryItems.Kind.INES_BAG:
		return ["이네스 씨 가방... 짝퉁일세. 그냥 돌려주지 그랬나.", DoctorVoice.GRUMBLE, &"Bag"]
	if kind == LuxuryItems.Kind.INES_KEYS:
		return ["열쇠목걸이라... 줄은 도금이고, 열쇠는 그냥 열쇠야. 이걸 나더러 감정하라고?", DoctorVoice.GRUMBLE, &"Keys"]
	if not bool(record.get("genuine", false)):
		return ["가짜야. 시장 바닥에서 산 거로군.", DoctorVoice.CHUCKLE, &"Fake"]
	if int(record.get("value", 0)) >= 2000:
		return ["진품이야! 이거면 연구비 걱정은 당분간 끝이로군!", DoctorVoice.STARTLED, &"Jackpot"]
	return ["진품이군. 나쁘지 않아, 나쁘지 않아.", DoctorVoice.AFFIRM, &"Genuine"]


func is_panel_open() -> bool:
	return _panel_layer != null and is_instance_valid(_panel_layer)


## 지금 떠 있는 화면: "case", "appraisal", "bank", 없으면 "".
func panel_kind() -> String:
	return _panel_kind if is_panel_open() else ""


func close_panel() -> void:
	if not is_panel_open():
		return
	_panel_layer.queue_free()
	_panel_layer = null
	_panel_kind = ""
	_panel_column = null
	_bank_rows.clear()
	_cursor_free = false
	_apply_mouse_mode()


## 화면 가운데에 판 하나를 띄우고 그 안의 세로줄을 돌려준다. `paper`면 종이 통장 모양.
func _open_panel(kind: String, width: float, paper := false) -> VBoxContainer:
	close_panel()
	close_map()
	close_bench()
	_panel_kind = kind
	_panel_layer = CanvasLayer.new()
	_panel_layer.name = "OfficePanel"
	_panel_layer.layer = 4
	add_child(_panel_layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.SHADE
	_panel_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.theme = UI.theme()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_layer.add_child(centre)
	var panel := PanelContainer.new()
	if paper:
		panel.add_theme_stylebox_override("panel", UI.box(PAPER, Color("c9b48a"), 6))
	centre.add_child(panel)
	var margin := _pad(22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = width
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	_panel_column = column
	_cursor_free = true
	_apply_mouse_mode()
	return column


func _panel_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel_close_button(column: VBoxContainer) -> void:
	var close := Button.new()
	close.text = "닫기"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_panel)
	column.add_child(close)


## 진열장 화면: 10칸을 보여 주고, 고른 물건을 물질전송기에 올린다.
func open_case_panel() -> void:
	if session == null:
		return
	_fill_case_panel(_open_panel("case", 740.0))


func _fill_case_panel(column: VBoxContainer) -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var team: Dictionary = session.team
	column.add_child(UI.eyebrow("감정 · 판매", UI.GOLD))
	column.add_child(_panel_label("진열장", 30, UI.CREAM))
	column.add_child(_panel_label((L10n.t("물건을 고르면 물질전송기에 올립니다. 처음 올린 것은 %d초 동안 감정하고, ")
		+ L10n.t("감정한 것은 바로 팔지 고릅니다. 판 돈은 통장에 들어갑니다.  빈칸 %d / %d"))
		% [int(session.APPRAISAL_SECONDS), OfficeEconomy.case_free(team), OfficeEconomy.CASE_SIZE], 15, UI.MUTED))
	var busy: bool = session.appraisal_index >= 0
	if busy:
		column.add_child(_panel_label("물질전송기가 다른 물건을 감정하고 있습니다.", 15, UI.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for index in OfficeEconomy.CASE_SIZE:
		var record: Dictionary = team.case[index]
		var pick := Button.new()
		pick.name = "Slot%d" % index
		pick.custom_minimum_size = Vector2(136.0, 84.0)
		pick.focus_mode = Control.FOCUS_NONE
		pick.text = "%d\n%s" % [index + 1, LuxuryItems.tag_text(record) if not record.is_empty() else L10n.t("빈칸")]
		pick.disabled = record.is_empty() or busy
		pick.pressed.connect(_send_to_transmitter.bind(index))
		grid.add_child(pick)
	_panel_close_button(column)


func _send_to_transmitter(index: int) -> void:
	if session != null and session.request_appraisal(index):
		close_panel()


## 감정 결과: 올린 사람이 팔지 진열장에 둘지 고른다.
func open_appraisal_choice() -> void:
	if session == null or session.appraisal_index < 0 or session.appraisal_left > 0.0 \
			or session.appraisal_peer != session.local_id():
		return
	var record: Dictionary = session.team.case[session.appraisal_index]
	if record.is_empty():
		return
	var genuine := bool(record.get("genuine", false))
	var price := LuxuryItems.money_text(int(record.get("value", 0)))
	var column := _open_panel("appraisal", 520.0)
	column.add_child(UI.eyebrow("물질전송기", UI.MINT))
	column.add_child(_panel_label("감정 결과", 30, UI.CREAM))
	column.add_child(_panel_label(LuxuryItems.name_of(int(record.kind)), 24, UI.CREAM))
	column.add_child(_panel_label((L10n.t("진품 · %s") if genuine else L10n.t("가품 · %s")) % price, 26,
		UI.GOLD if genuine else UI.MUTED))
	var sell := Button.new()
	sell.name = "Sell"
	sell.text = L10n.t("팔기 · 통장에 %s 입금") % price
	sell.focus_mode = Control.FOCUS_NONE
	sell.custom_minimum_size.y = 52.0
	UI.primary(sell)
	sell.pressed.connect(_choose_appraisal.bind(true))
	column.add_child(sell)
	var keep := Button.new()
	keep.name = "Keep"
	keep.text = "진열장에 두기 · 이름표를 달아 둡니다"
	keep.focus_mode = Control.FOCUS_NONE
	keep.custom_minimum_size.y = 46.0
	keep.pressed.connect(_choose_appraisal.bind(false))
	column.add_child(keep)


func _choose_appraisal(sell: bool) -> void:
	if session != null:
		session.request_appraisal_choice(sell)
	close_panel()


## 통장(금고 안). 팀 돈은 여기서만 보인다. 마지막으로 본 뒤 찍힌 줄은 열 때 하나씩 인쇄된다.
func open_bankbook() -> void:
	if session == null:
		return
	var column := _open_panel("bank", 700.0, true)
	column.add_child(_panel_label("소세지 연구소 · 보통예금 통장", 26, PAPER_INK))
	column.add_child(_panel_label("예금주  소세지 박사와 팀원들", 15, PAPER_INK.lightened(0.35)))
	column.add_child(_bank_row("번호", "내용", "금액", "잔액", PAPER_INK.lightened(0.35), 14))
	var ledger: Array = session.team.ledger
	var shown := ledger.slice(maxi(ledger.size() - BANK_ROWS, 0))
	_bank_rows.clear()
	_bank_last = 0
	for line: Dictionary in shown:
		var amount := int(line.get("amount", 0))
		var row := _bank_row(str(int(line.get("n", 0))), OfficeEconomy.ledger_caption(str(line.get("text", ""))),
			("+" if amount >= 0 else "") + LuxuryItems.money_text(amount),
			LuxuryItems.money_text(int(line.get("balance", 0))), PAPER_BLUE if amount >= 0 else PAPER_RED, 16)
		column.add_child(row)
		_bank_last = maxi(_bank_last, int(line.get("n", 0)))
		if int(line.get("n", 0)) > bank_seen:
			row.modulate.a = 0.0
			_bank_rows.push_back(row)
	if shown.is_empty():
		column.add_child(_panel_label("아직 찍힌 줄이 없습니다.", 16, PAPER_INK.lightened(0.35)))
	var balance := _panel_label(L10n.t("잔액  %s") % LuxuryItems.money_text(session.team_money), 28, PAPER_INK)
	balance.name = "Balance"
	balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(balance)
	_panel_close_button(column)
	_bank_printing = 0
	_bank_print_left = 0.25
	if _bank_rows.is_empty():
		_mark_bank_seen()


func _bank_row(number: String, text: String, amount: String, balance: String, tint: Color,
		size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for cell: Array in [[number, 52.0, HORIZONTAL_ALIGNMENT_RIGHT, PAPER_INK],
			[text, 300.0, HORIZONTAL_ALIGNMENT_LEFT, PAPER_INK],
			[amount, 140.0, HORIZONTAL_ALIGNMENT_RIGHT, tint],
			[balance, 140.0, HORIZONTAL_ALIGNMENT_RIGHT, PAPER_INK]]:
		var label := Label.new()
		label.text = cell[0]
		label.custom_minimum_size.x = cell[1]
		label.horizontal_alignment = cell[2]
		label.clip_text = true
		label.add_theme_color_override("font_color", cell[3])
		var points := size
		var font := label.get_theme_default_font()
		while points > 11 and font.get_string_size(L10n.t(cell[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > cell[1]:
			points -= 1
		label.add_theme_font_size_override("font_size", points)
		row.add_child(label)
	return row


## 한 줄이 찍힌다: 나타나며 글자가 왼쪽부터 차오른다.
func _print_bank_row(row: Control) -> void:
	if not is_instance_valid(row):
		return
	row.modulate.a = 1.0
	for child in row.get_children():
		var label := child as Label
		if label == null:
			continue
		label.visible_ratio = 0.0
		label.create_tween().tween_property(label, "visible_ratio", 1.0, 0.25)


func _mark_bank_seen() -> void:
	if _bank_last > bank_seen:
		bank_seen = _bank_last
		bank_seen_changed.emit(bank_seen)


## 기록판은 도전과제 판이다: 이룬 것과 진행도, 그리고 축제별 완료 횟수(`TeamAchievements`).
## 돈은 여기에 적지 않는다 -- 금고의 통장에서만 본다.
func _refresh_progress() -> void:
	if _room == null or session == null:
		return
	var shelf := _room.get_node_or_null("TrophyShelf")
	if shelf != null:
		for child in shelf.get_children():
			if String(child.name).begins_with("Trophy_") and child is Node3D:
				(child as Node3D).visible = false
	var records := _room.get_node_or_null("RecordBoard/Records") as Label3D
	if records != null:
		records.text = achievement_board_text(session.team)
		FittedLabel.fit_within(records, RECORD_AREA)
	var title := _room.get_node_or_null("RecordBoard/Title") as Label3D
	if title != null:
		title.text = "도전과제"


## 기록판에 적는 글. 이룬 것은 "달성"과 보상 이름, 아직인 것은 진행도.
static func achievement_board_text(state: Dictionary) -> String:
	var lines: Array[String] = []
	for entry in TeamAchievements.LIST:
		var id: String = entry[0]
		if (state.get("achievements", PackedStringArray()) as PackedStringArray).has(id):
			lines.push_back(L10n.t("달성  %s · %s") % [L10n.t(entry[1]), L10n.t(entry[4])])
		else:
			var at := TeamAchievements.progress(state, id)
			lines.push_back("%d/%d  %s" % [at.x, at.y, L10n.t(entry[1])])
	var clears: Array[String] = []
	for stage_id in StageRegistry.available_ids():
		clears.push_back(L10n.t("%s %d회") % [L10n.t(StageRegistry.display_name(stage_id)).get_slice(" · ", 1),
			int((state.get("clears", {}) as Dictionary).get(stage_id, 0))])
	lines.push_back("")
	lines.push_back(" · ".join(clears))
	return "\n".join(lines)


func _on_status(_message: String) -> void:
	_refresh_roster()


# -- 내부 ----------------------------------------------------------------------

func _roster_text(assignments: Dictionary, include_count := true) -> String:
	var lines: Array[String] = []
	if include_count:
		lines.push_back(L10n.t("참가자 %d / %d") % [assignments.size(), MayoNet.MAX_CLIENTS + 1])
	var ids: Array = assignments.keys()
	ids.sort_custom(func(a, b): return int(assignments[a]) < int(assignments[b]))
	for peer_id in ids:
		var who := "P%d" % int(peer_id)
		if int(peer_id) == 1:
			who += L10n.t(" (방장)")
		if int(peer_id) == _local_id():
			who += L10n.t(" · 나")
		lines.push_back("%s — %s" % [who,
			L10n.t(CharacterSelectScript.NAMES[session.character_of(int(peer_id))])
			if session.has_character(int(peer_id)) else L10n.t("캐릭터 고르는 중")])
	if _can_add_bots() and practice_bot_count > 0:
		lines.push_back(L10n.t("연습 봇 %d명 · 출발 시 합류") % practice_bot_count)
	return "\n".join(lines)


## 목적지가 바뀔 때만 한 번 그린다. 다른 로비와 화면이나 입력을 공유하지 않는다.
func _mount_wall_map(screen: MeshInstance3D) -> void:
	_wall_view = SubViewport.new()
	_wall_view.name = "FestivalWallMap"
	_wall_view.disable_3d = true
	_wall_view.gui_disable_input = true
	_wall_view.size = Vector2i(MapCanvas.CHART.get_size())
	_wall_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_wall_view)
	_wall_map = MapCanvas.new()
	_wall_map.size = _wall_view.size
	_wall_view.add_child(_wall_map)
	var material := screen.get_active_material(0).duplicate() as ShaderMaterial
	var bounds := screen.get_aabb().size
	material.set_shader_parameter("screen_size", Vector2(bounds.x, bounds.y))
	material.set_shader_parameter("chart", _wall_view.get_texture())
	screen.material_override = material


func _build_map_panel() -> void:
	_map_layer = CanvasLayer.new()
	_map_layer.name = "FestivalMapUI"
	_map_layer.layer = 4
	add_child(_map_layer)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = UI.SHADE
	_map_layer.add_child(dim)
	var centre := CenterContainer.new()
	centre.theme = UI.theme()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_layer.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var margin := _pad(22)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var host := session.is_server()
	# 토마티나의 연습 봇 설정이 나타나도 지도와 클릭 위치는 고정한다.
	var header := HBoxContainer.new()
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(UI.eyebrow("출격 브리핑"))
	var heading := Label.new()
	heading.text = "축제 지도"
	heading.add_theme_font_size_override("font_size", 30)
	titles.add_child(heading)
	_map_subtitle = Label.new()
	_map_subtitle.add_theme_color_override("font_color", UI.MUTED)
	titles.add_child(_map_subtitle)
	_map_bots = HBoxContainer.new()
	_map_bots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_map_bots.add_theme_constant_override("separation", 10)
	header.add_child(_map_bots)
	var bot_label := UI.eyebrow("연습 봇")
	bot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_map_bots.add_child(bot_label)
	var bot_group := ButtonGroup.new()
	for count in range(MayoNet.MAX_CLIENTS + 1):
		var button := Button.new()
		button.text = L10n.t("%d명") % count
		button.toggle_mode = true
		button.button_group = bot_group
		button.custom_minimum_size.y = 42.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_pick_bot_count.bind(count))
		_map_bots.add_child(button)
		_map_bot_buttons.append(button)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	column.add_child(body)
	_map_canvas = MapCanvas.new()
	_map_canvas.custom_minimum_size = MAP_SIZE
	_map_canvas.size = MAP_SIZE
	_map_canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(_map_canvas)
	for stage_id in StageRegistry.available_ids():
		var pin := _map_canvas.add_pin_button(stage_id, host)
		pin.pressed.connect(pick_stage.bind(stage_id))
		_map_pins[stage_id] = pin
	var detail := VBoxContainer.new()
	detail.custom_minimum_size = Vector2(300.0, 0.0)
	detail.add_theme_constant_override("separation", 8)
	body.add_child(detail)
	detail.add_child(UI.eyebrow("목적지", UI.GOLD))
	_map_title = Label.new()
	_map_title.add_theme_font_size_override("font_size", 22)
	_map_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_map_title)
	_map_place = Label.new()
	_map_place.add_theme_color_override("font_color", UI.MINT)
	detail.add_child(_map_place)
	_map_blurb = Label.new()
	_map_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_blurb.add_theme_font_size_override("font_size", 16)
	_map_blurb.add_theme_color_override("font_color", UI.MUTED)
	detail.add_child(_map_blurb)
	detail.add_child(HSeparator.new())
	_map_roster = Label.new()
	detail.add_child(_map_roster)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(spacer)
	_map_reason = Label.new()
	_map_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_reason.add_theme_color_override("font_color", UI.GOLD)
	detail.add_child(_map_reason)
	var close := Button.new()
	close.text = "닫기  (Esc)"
	close.custom_minimum_size.y = 40.0
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_map)
	detail.add_child(close)


func _refresh_map() -> void:
	if session == null:
		return
	if _wall_map != null and _wall_map.set_destination(session.selected_stage):
		_wall_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not is_map_open():
		return
	_map_bots.visible = _can_add_bots()
	for count in _map_bot_buttons.size():
		_map_bot_buttons[count].set_pressed_no_signal(count == practice_bot_count)
	_map_subtitle.text = "갈 축제를 고르세요." if session.is_server() else "방장이 갈 축제를 고릅니다."
	if not session.is_online() and not _map_bots.visible:
		_map_subtitle.text = "연습 봇은 토마티나에서 추가할 수 있습니다."
	var stage_id := session.selected_stage
	for id in _map_pins:
		(_map_pins[id] as Button).set_pressed_no_signal(id == stage_id)
	_map_canvas.set_destination(stage_id)
	_map_title.text = StageRegistry.display_name(stage_id)
	_map_place.text = StageRegistry.place(stage_id)
	_map_blurb.text = StageRegistry.blurb(stage_id)
	_map_roster.text = _roster_text(session.seat_assignments())
	if not session.all_characters_chosen():
		_map_reason.text = "아직 캐릭터를 고르는 팀원이 있습니다."
	elif not session.all_lobby_ready():
		_map_reason.text = "입장 중인 팀원이 있습니다."
	else:
		_map_reason.text = "모두 트럭에 타면 떠납니다."


func _pad(amount: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, amount)
	return margin


func _ensure_interact_action() -> void:
	if InputMap.has_action("interact"):
		return
	InputMap.add_action("interact")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	InputMap.action_add_event("interact", key)


## 물건 옆에 띄우되, 화면보다 넓어질 수 있는 지도는 아래쪽에 작게 고정한다.
class PromptChip extends Control:
	var bottom_centered := false
	var text := ""
	var show_key := true
	var anchor := Vector3.INF
	var camera: Camera3D
	var _plate := UI.box(Color(0.07, 0.11, 0.14, 0.93), UI.EDGE, 10)
	var _key_box := UI.box(Color("443632"), UI.ACCENT, 7)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		if text.is_empty() or not is_instance_valid(camera):
			return
		var zoom := 1.35 if bottom_centered else 2.0
		var font := ThemeDB.fallback_font
		var caption := tr(text)
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, roundi(17 * zoom)).x
		var key_text := Controls.key_label("interact", "E")
		var key_width := maxf(25 * zoom, font.get_string_size(key_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, roundi(15 * zoom)).x + 8 * zoom)
		var lead := key_width + 18 * zoom if show_key else 12 * zoom
		var chip := Vector2(width + lead + 19 * zoom, 38 * zoom)
		var corner := Vector2((size.x - chip.x) * .5, size.y * .74 - chip.y * .5)
		if not bottom_centered:
			if not anchor.is_finite() or camera.is_position_behind(anchor):
				return
			var at := camera.unproject_position(anchor)
			if not Rect2(Vector2.ZERO, size).has_point(at):
				return
			var clear := camera.unproject_position(anchor + camera.global_basis.x * .2).x - at.x
			corner = (at + Vector2(maxf(clear, 0.0) + 12.0, -chip.y * .5)).clamp(Vector2.ZERO, size - chip)
		draw_style_box(_plate, Rect2(corner, chip))
		if show_key:
			var key := Rect2(corner + Vector2(8.0, 7.0) * zoom, Vector2(key_width, 24.0 * zoom))
			draw_style_box(_key_box, key)
			draw_string(font, key.position + Vector2(0.0, 17.0 * zoom), key_text,
				HORIZONTAL_ALIGNMENT_CENTER, key.size.x, roundi(15 * zoom), UI.CREAM)
		draw_string(font, corner + Vector2(lead, 25.0 * zoom), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, roundi(17 * zoom), UI.CREAM)
