class_name MayoTutorial
extends Node

const L10n := preload("res://scripts/i18n/language.gd")

## 신입 요원 속성 과정: 튜토리얼의 수업 진행.
##
## 방장이 단계(`Stage`)를 올리고, 나머지 화면은 단계를 받아 같은 문을 열고 같은 목표를 띄운다.
## 이동과 시점은 언제나 플레이어의 것이다. 컷신으로 멈추지 않고, 정해진 행동을 해내면 다음으로
## 넘어간다. 박사의 말은 진행을 붙잡지 않으며, 지나간 단계의 말은 띄우지 않고 버린다.
##
## 무대의 모습과 좌표는 `scripts/tutorial_course.gd`, 화면 표시는 `scripts/tutorial_hud.gd`에 있다.

const Course := preload("res://scripts/tutorial_course.gd")
const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")
const GameOptions := preload("res://scripts/game_options.gd")
const STAMP := preload("res://assets/audio/tutorial/stamp.wav")
const LEVER := preload("res://assets/audio/slot/lever.wav")
const PLANK_DROP := preload("res://assets/audio/tutorial/plank_drop.wav")
const CONTAINER_BURST := preload("res://assets/audio/tutorial/container_burst.wav")
const BARRICADE_SMASH := preload("res://assets/audio/tutorial/barricade_smash.wav")
const TOAST_POP := preload("res://assets/audio/tutorial/toast_pop.wav")

static var disabled := false
static var _tinted := {}

## 순서가 곧 진행 순서다. 앞 단계의 말을 버리는 일도 이 순서로 정한다.
enum Stage { IDLE, WALK, JUMP, RUN_JUMP, GET_SAUCE, FIRST_SHOT, FIRST_FIGHT, MAYO_DARE, MAYO_FLOOR,
	GET_MUSTARD, MUSTARD, GET_KETCHUP, KETCHUP, WIPE, SHAKE, REFILL,
	MONSTER_CUE, MONSTER_ARRIVES, RUN, TRAPPED, FINAL_FIGHT, OUTRO, COMPLETE }

const KIND_RUSHER := 0
const KIND_BRUISER := 1
## Stage 2 bodies, spawned down the same road (`MayoPrototype.tutorial_add_enemy`)
## so every peer appends them in the same order. The ball is not here: a bowler
## brings its own.
const KIND_TOMATO_GRUNT := 2
const KIND_TOMATO_BRUTE := 3
const KIND_BOWLING_TOMATO := 4
const KIND_KETCHUP_SPITTER := 5
const KIND_CAPRESE_CRAWLER := 6
const KIND_PRESS_KING := 7
## 터지는 것(과숙)이 섞이지 않은 일반 토마토. 크기는 몸의 번호로 정해지므로, 종류로 알려야 모든 피어가 같은
## 번호에 같은 몸을 짓는다(`MayoPrototype.OVERRIPE_AFTER_KILLS`).
const KIND_FRESH_GRUNT := 8
## 수업용 몸. 스테이지의 몸과 번호가 겹치지 않게 음수를 쓴다. 무엇이 다른지는 `prepare_body`.
const KIND_SCARECROW := -1
const KIND_STALE_TOAST := -2
const KIND_BURNT_TOAST := -3
const KIND_STALE_BURGER := -4

## 모든 화면에서 함께 나는 일(`MayoPrototype.tutorial_effect`).
const EFFECT_THUMP := 0
const EFFECT_WEDGE := 1
## 토스터가 굽기 시작한다. 토스터 번호를 더해 쓴다.
const EFFECT_COOK := 2
const EFFECT_LAST := EFFECT_COOK + 2

const INTRO_DELAY := 0.6
const NEAR_DOCTOR := 3.9
## 틈에 이만큼 떨어지면 널빤지를 놓아 준다(함께 하는 사람 모두의 합).
const PLANK_FALLS := 3
## 뛰라는데도 마요네즈 위를 이만큼 걸으면 박사가 한 번 더 부추긴다.
const CREEP_SECONDS := 0.6
const SHOT_SECONDS := 0.8
const COOK_SECONDS := 1.7
const TOAST_GAP := 0.45
const RING_DROP_HEIGHT := 6.0
const LOW_BOTTLE := 0.18
## 창 너머 허수아비에 이만큼 닿으면 맞힌 것으로 친다. 제대로 흔든 한 번이면 채운다.
const WINDOW_HITS := 30
const TARGET_REST := 1.2
const BURGER_HEALTH := 600.0
## 머스타드 수업의 토스트. 보통 토스트(52)보다 조금 질겨서, 느려진 모습을 보고 나서 쓰러진다.
const STALE_TOAST_HEALTH := 70.0
## 햄버거의 체력이 이 아래로 떨어지면 상자를 부수고 나온다. 때리지 않아도 시간이 되면 나온다.
const SMASH_AT := 0.6
const SMASH_SECONDS := 20.0
const EXAM_WAVES := 2
const HINT_SECONDS := 15.0
const CERTIFICATE_SECONDS := 20.0
## 이만큼 남으면 가까운 매대를 짚어 준다.
const NEARLY_EMPTY := 0.15
## 싸움이 이보다 길어지면 남은 놈이 어디 있는지 짚어 준다.
const LOST_SECONDS := 18.0

const LESSON_NAMES := ["", "몸풀기", "마요네즈", "미끄럼 골목", "머스타드", "케찹",
	"흔들어 쏘기", "보충", "기말고사", "졸업"]
## 단계마다 [몇 교시, 박사가 서는 자리, 다시 서는 마당, 목표].
## 목표의 `{…}`는 HUD가 키 모양으로 그린다.
const PLAN := {
	Stage.IDLE: [0, Course.Spot.WARMUP, Course.Yard.WARMUP, ""],
	Stage.WALK: [1, Course.Spot.WARMUP, Course.Yard.WARMUP, "{mouse} 둘러보고 {move} 박사에게 걸어가기"],
	Stage.JUMP: [1, Course.Spot.WARMUP, Course.Yard.WARMUP, "{jump} 상자를 딛고 발판 위로 뛰어오르기"],
	Stage.RUN_JUMP: [1, Course.Spot.GAP, Course.Yard.WARMUP, "{run} 누른 채 달리다가 끝에서 {jump} 건너뛰기"],
	Stage.GET_SAUCE: [2, Course.Spot.MAYO, Course.Yard.MAYO, "마요네즈 매대 앞에서 {interact} 소스통 들기"],
	Stage.FIRST_SHOT: [2, Course.Spot.MAYO, Course.Yard.MAYO, "허수아비에게 다가가 {lmb} 꾹 눌러 쏘기"],
	Stage.FIRST_FIGHT: [2, Course.Spot.MAYO, Course.Yard.MAYO, "{lmb} 토스트에 소스를 뿌려 쓰러뜨리기"],
	Stage.MAYO_DARE: [3, Course.Spot.ALLEY, Course.Yard.ALLEY, "{run} 누른 채 골목을 냅다 달려 지나가기"],
	Stage.MAYO_FLOOR: [3, Course.Spot.ALLEY, Course.Yard.ALLEY, "{run} 놓고, 마요네즈 골목을 걸어서 건너기"],
	Stage.GET_MUSTARD: [4, Course.Spot.MUSTARD, Course.Yard.MUSTARD, "머스타드 매대 앞에서 {interact} 바꿔 들기"],
	Stage.MUSTARD: [4, Course.Spot.MUSTARD, Course.Yard.MUSTARD, "{lmb} 머스타드로 느리게 만들어 쓰러뜨리기"],
	Stage.GET_KETCHUP: [5, Course.Spot.KETCHUP, Course.Yard.KETCHUP, "케찹 매대 앞에서 {interact} 바꿔 들기"],
	Stage.KETCHUP: [5, Course.Spot.KETCHUP, Course.Yard.KETCHUP, "{lmb} 가운데 허수아비만 계속 쏴서 터뜨리기"],
	Stage.WIPE: [5, Course.Spot.KETCHUP, Course.Yard.KETCHUP, "{wipe} 고글 닦기"],
	Stage.SHAKE: [6, Course.Spot.SHAKE, Course.Yard.SHAKE, "{rmb} 누른 채 마우스를 흔들고, 놓은 뒤 {lmb} 창 너머 허수아비 맞히기"],
	Stage.REFILL: [7, Course.Spot.SUPPLY, Course.Yard.SUPPLY, "마음에 드는 매대에서 {interact} 소스 채우기"],
	Stage.MONSTER_CUE: [7, Course.Spot.SUPPLY, Course.Yard.SUPPLY, "박사의 마무리 말씀 듣기"],
	Stage.MONSTER_ARRIVES: [8, Course.Spot.SUPPLY, Course.Yard.SUPPLY, "{mouse} 뒤를 보기"],
	Stage.RUN: [8, Course.Spot.SUPPLY, Course.Yard.SUPPLY, "{run} 트럭 옆 틈으로 달리기"],
	Stage.TRAPPED: [8, Course.Spot.EXAM, Course.Yard.EXAM, "{lmb} 틈에 낀 햄버거에 소스 쏟아붓기"],
	Stage.FINAL_FIGHT: [8, Course.Spot.EXAM, Course.Yard.EXAM, "햄버거 쓰러뜨리기 · 등 뒤에서 쏘면 더 아프다"],
	Stage.OUTRO: [9, Course.Spot.FAREWELL, Course.Yard.FAREWELL, "{interact} 노즐을 끼워 보고, 퇴근하는 문으로 나가기"],
	Stage.COMPLETE: [9, Course.Spot.FAREWELL, Course.Yard.FAREWELL, ""],
}
## 그 단계에서 들고 있어야 하는 소스(`STATION_SAUCES` 번호). 매대 번호와도 같다.
const STAGE_SAUCE := {Stage.GET_MUSTARD: 1, Stage.MUSTARD: 1, Stage.GET_KETCHUP: 2, Stage.KETCHUP: 2}
## 쏘다가 통을 비울 수 있는 단계.
const FIRING_STAGES := [Stage.FIRST_SHOT, Stage.FIRST_FIGHT, Stage.MUSTARD, Stage.KETCHUP,
	Stage.TRAPPED, Stage.FINAL_FIGHT]

enum Say { HELLO, PLACE, JUMP, RUN_JUMP, FELL_SHORT, PLANK, GET_SAUCE, FIRST_SHOT, FIRST_FIGHT, FIGHT_TIP, EMPTY,
	MAYO_DARE, DARE_AGAIN, SLIPPED, LET_GO, NO_SLIP, GET_MUSTARD, MUSTARD, MUSTARD_FLOOR, MUSTARD_AGAIN,
	GET_KETCHUP, KETCHUP, KETCHUP_AGAIN, WIPE, WIPE_TEAM, SHAKE, SHAKE_HOW, SHAKE_HARDER, TOP_UP, SHAKE_DONE,
	REFILL, EXAM_OVER, WHAT_NOISE, BEHIND, RUN, TRAPPED, SMASHED, FOUGHT_EARLY, FELL, ALMOST,
	PASSED, GIFT, BYE,
	NOZZLE_STANDARD, NOZZLE_FAN, NOZZLE_FOCUS, NOZZLE_BURST, NOZZLE_ARC, NOZZLE_CANNON, NOZZLE_SNIPER }

const Cue := DoctorDialogue.VoiceCue
## 박사의 말과 목소리. 번호만 보내고 글은 양쪽이 같은 표에서 찾는다.
const LINES := [
	["왔군, 신입! 나는 소세지 박사라네. 홀로그램이라 악수는 못 해.", Cue.CHUCKLE],
	["여긴 문 닫은 야시장일세. 연구비가 모자라서 훈련장으로 빌렸지. 이리 가까이 와 보게.", Cue.GRUMBLE],
	["다리는 멀쩡하군! 이번엔 {jump} 키일세. 상자를 딛고 저 발판 위로 뛰어오르게.", Cue.AFFIRM],
	["이쪽으로 건너오게! 걷다가 뛰면 모자라니, {run} 키를 누른 채 달리다가 끝에서 {jump}!", Cue.URGENT],
	["모자랐군! 벽 쪽 상자를 딛고 다시 올라오게. {run} 키를 누른 채 달려야 닿는다네.", Cue.CHUCKLE],
	["…널빤지를 놓아 주겠네. 성적표에는 안 적을 테니 조용히 건너오게.", Cue.GRUMBLE],
	["1교시 통과! 저 매대에서 소스통을 하나 들게. 음식 괴물은 소스를 뒤집어써야 쓰러지거든.", Cue.AFFIRM],
	["허수아비한테 다가가서 꾹 눌러 쏘게. 조준점이 초록빛이 되면 닿는 거리라네.", Cue.CURIOUS],
	["좋은 손목일세! 그럼 진짜를 굽겠네. 토스트 나가신다!", Cue.CHUCKLE],
	["소스가 끊기는 건 통이 숨을 고르는 걸세. 계속 누르고 있으면 또 나온다네.", Cue.CURIOUS],
	["통이 비었군! 매대로 가게. 얼마든지 다시 채워 준다네.", Cue.GRUMBLE],
	["이제 골목만 지나면 된다네. 바닥의 허연 건 신경 쓰지 말고, {run} 키를 누른 채 냅다 달리게!", Cue.URGENT],
	["뭘 그리 조심하나? {run} 키를 누르고 시원하게 달려 보게!", Cue.SCOLD],
	["껄껄껄, 속았지! 마요네즈 위에서 뛰면 그렇게 된다네. 벽에도 써 붙여 놨건만.", Cue.CHUCKLE],
	["이제 {run} 키를 놓고 걷게. 걸으면 안 넘어진다네. 자네가 뿌린 마요네즈도 마찬가지일세.", Cue.CURIOUS],
	["…안 속는군. 눈치가 빠르구먼. 맞네, 마요네즈 위에서는 그렇게 걷는 걸세.", Cue.STARTLED],
	["이번엔 머스타드일세. 저 매대에서 바꿔 들게.", Cue.AFFIRM],
	["사흘 묵은 토스트라네. 아주 빠르니 머스타드로 발부터 묶게!", Cue.URGENT],
	["봤나? 걸음이 절반으로 느려지지. 바닥에 뿌려 둬도 밟는 놈은 느려진다네. 물론 자네도.", Cue.CURIOUS],
	["머스타드로 잡아 보라니까! 하나 더 굽겠네.", Cue.SCOLD],
	["마지막은 케찹. 한 놈한테 몰아 쏘면 묻은 케찹이 뭉쳐서 펑 터진다네.", Cue.AFFIRM],
	["가운데 허수아비만 계속 쏘게. 둘러싼 탄 토스트까지 한 번에 날아갈 걸세!", Cue.CURIOUS],
	["하나씩 잡으면 해 지겠네. 가운데 허수아비를 노리게!", Cue.SCOLD],
	["대단하지? 대신 가까이 있으면 고글이 그 꼴이 된다네. {wipe} 키로 닦게.", Cue.CHUCKLE],
	["동료한테 소스를 쏴도 그렇게 되네. 앞에 동료가 있으면 비켜서 쏘게.", Cue.SCOLD],
	["자네 통을 거의 비워 뒀네. 그대로 저 창 너머 허수아비를 쏴 보게.", Cue.GRUMBLE],
	["막혔지? 얼마 안 남으면 자꾸 그런다네. 우클릭을 누른 채 마우스를 마구 흔들고, 놓자마자 쏘게!", Cue.URGENT],
	["살살 말고! 팔이 빠지게 흔들어야 뚫린다네.", Cue.SCOLD],
	["벌써 다 썼나? 조금 더 부어 주겠네.", Cue.GRUMBLE],
	["뻥 뚫렸군! 흔들고 쏘면 꽉 찬 통처럼 세게 나간다네. 그 손맛을 기억해 두게.", Cue.CHUCKLE],
	["이제 통을 채우게. 매대가 셋이니 마음에 드는 소스로 고르게나.", Cue.AFFIRM],
	["좋아, 이걸로 훈련은 모두 끝…", Cue.AFFIRM],
	["…방금 무슨 소리였나?", Cue.STARTLED],
	["뒤! 뒤를 보게! 작년에 두고 간 햄버거가 깨어났어!", Cue.STARTLED],
	["저건 교육 과정에 없네! {run} 키를 누르고 트럭 옆 틈으로 달리게!", Cue.URGENT],
	["끼었군! 저 덩치는 그 틈을 못 지나가. 지금 쏘게!", Cue.AFFIRM],
	["상자가 부서진다! 떨어져! 등 뒤를 노리면 더 아파한다네!", Cue.STARTLED],
	["도망치라니까 싸우고 있나?! 좋아, 그럼 지금 끝장내게!", Cue.STARTLED],
	["일어나게! 소스통은 내가 채워 놨네.", Cue.SCOLD],
	["거의 다 됐어! 그대로 마무리하게!", Cue.URGENT],
	["…합격! 원래 시험은 필기였는데, 이걸로 치지.", Cue.CHUCKLE],
	["통을 채워 뒀네. 안에 있는 노즐을 하나씩 끼워 보게. 무엇에 쓰는 물건인지 알려 주지.", Cue.CURIOUS],
	["사무실에서 보세, 신입. 아니, 요원.", Cue.AFFIRM],
	# 노즐을 끼울 때 하는 말. 순서는 `SauceParts.Part`와 같고, 수치는 그 파일의 상수에서 왔다.
	["기본 노즐일세. 누르고 있는 동안 고르게 나가지. 특기는 없지만 흠도 없다네.", Cue.AFFIRM],
	["3갈래 노즐! 세 줄기가 한꺼번에 나가니 떼거리한테 좋지. 대신 소스를 두 배로 먹는다네.", Cue.CURIOUS],
	["집중 노즐! 가늘고 멀리 나가니, 멀찍이서 한 놈만 노리게.", Cue.AFFIRM],
	["점사 밸브일세. 누를 때마다 세 발씩 나가지. 꾹 누르지 말고 딱딱 끊어 쏘게.", Cue.CURIOUS],
	["박격포 캡! 둥글게 날아가 터지네. 동료도 맞으니 조심하게.", Cue.URGENT],
	["대포형 소스통일세. 묵직하게 날아가 터지지. 한 발에 통의 4분의 1을 먹으니 아껴 쏘게.", Cue.CHUCKLE],
	["저격 노즐! 휠을 누르고 있으면 멀리 보이지. 한 발이 세 놈까지 꿰뚫는다네.", Cue.CURIOUS],
]
## 한동안 진전이 없으면 다시 하는 말.
const HINTS := {
	Stage.WALK: Say.PLACE, Stage.JUMP: Say.JUMP, Stage.RUN_JUMP: Say.RUN_JUMP, Stage.GET_SAUCE: Say.GET_SAUCE,
	Stage.FIRST_SHOT: Say.FIRST_SHOT, Stage.FIRST_FIGHT: Say.FIGHT_TIP, Stage.MAYO_DARE: Say.DARE_AGAIN,
	Stage.MAYO_FLOOR: Say.LET_GO,
	Stage.GET_MUSTARD: Say.GET_MUSTARD, Stage.GET_KETCHUP: Say.GET_KETCHUP, Stage.KETCHUP: Say.KETCHUP,
	Stage.WIPE: Say.WIPE, Stage.SHAKE: Say.SHAKE_HOW, Stage.REFILL: Say.REFILL, Stage.RUN: Say.RUN,
	Stage.OUTRO: Say.GIFT,
}
const LINE_GAP := 0.3
const LINE_FADE := 0.3
const TAG_ALWAYS := 0

var world: Node3D
var course: Course
var stage: int = Stage.IDLE
var fight_enemies := PackedInt32Array()
var monster_index := -1
var acquired: Array[int] = []
var supplied: Array[int] = []
var slipped: Array[int] = []
var monster_trapped := false
var trap_position := Vector3.ZERO
var barricade_broken := false
## 햄버거보다 먼저 틈을 빠져나간 사람이 있다.
var gap_crossed := false
var certificate_open := false
## 1교시의 틈에 널빤지를 놓아 주었다.
var plank_down := false
## 지금 단계의 진척. HUD가 읽는다. 목표가 0이면 표시하지 않는다.
var progress := 0
var goal := 0
## 수료증에 적는 것.
var play_seconds := 0.0
var slip_count := 0
var fall_count := 0

var lines_shown := 0
var stomps_heard := 0
var impacts_heard := 0

var _clock := 0.0
var _stage_clock := 0.0
var _quiet_clock := 0.0
var _cue_step := 0
var _station := -1
## 1교시의 틈: 지금 떨어져 있는 사람과, 모두가 떨어진 횟수.
var _in_gap: Array[int] = []
var _gap_falls := 0
var _creep_time := 0.0
var _dared_again := false
## 졸업 마당에서 사람마다 끼고 있던 노즐.
var _nozzles := {}
var _shot_time := 0.0
var _hit_this_tick := false
var _mustard_used := false
var _wave := 0
var _toaster := -1
var _toast_kind := KIND_RUSHER
var _toast_left := 0
var _toast_wait := 0.0
var _toast_slot := 0
var _ring_left := 0
var _ring_wait := 0.0
var _burst_clock := -1.0
var _window_hits := 0
var _shake_told := false
var _scold_wait := 0.0
var _empty_clock := 0.0
var _warned_low := false
var _certificate_clock := 0.0
var _down: Array[int] = []
## 허수아비: 몸 번호 → 마지막으로 맞은 뒤 지난 시간.
var _targets := {}
var _lure: Marker3D
var _voice: AudioStreamPlayer

var _line := -1
var _line_left := 0.0
var _line_gap := 0.0
var _line_tag := TAG_ALWAYS
var _line_queue: Array[Array] = []


func _ready() -> void:
	name = "Tutorial"
	_lure = Marker3D.new()
	_lure.name = "BurgerLure"
	add_child(_lure)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"SFX"
	_voice.volume_db = -5.0
	add_child(_voice)
	course.plank_laid.connect(func() -> void: _play(PLANK_DROP))


func reset_session() -> void:
	stage = Stage.IDLE
	fight_enemies.clear()
	monster_index = -1
	acquired.clear()
	supplied.clear()
	slipped.clear()
	monster_trapped = false
	trap_position = Vector3.ZERO
	barricade_broken = false
	gap_crossed = false
	certificate_open = false
	plank_down = false
	play_seconds = 0.0
	slip_count = 0
	fall_count = 0
	_clock = 0.0
	_in_gap.clear()
	_gap_falls = 0
	_targets.clear()
	_down.clear()
	_line_queue.clear()
	_line = -1
	_line_left = 0.0
	_line_gap = 0.0
	lines_shown = 0
	stomps_heard = 0
	impacts_heard = 0
	_clear_stage_work()
	choose_station(world.refill_stations())
	_show_stage(true)


## 단계가 바뀔 때마다 지우는 것들.
func _clear_stage_work() -> void:
	_stage_clock = 0.0
	_quiet_clock = 0.0
	_cue_step = 0
	_creep_time = 0.0
	_dared_again = false
	_nozzles.clear()
	_shot_time = 0.0
	_mustard_used = false
	_wave = 0
	_toaster = -1
	_toast_left = 0
	_toast_wait = 0.0
	_ring_left = 0
	_ring_wait = 0.0
	_burst_clock = -1.0
	_window_hits = 0
	_shake_told = false
	_scold_wait = 0.0
	_empty_clock = 0.0
	_warned_low = false
	_certificate_clock = 0.0
	progress = 0
	goal = 0


func is_enabled() -> bool:
	return not disabled


func is_running() -> bool:
	return not disabled and stage != Stage.IDLE


func is_complete() -> bool:
	return stage == Stage.COMPLETE


func allows_looking() -> bool:
	return true


func has_bottle(peer_id: int) -> bool:
	return disabled or acquired.has(peer_id)


func allows_firing(peer_id := 0) -> bool:
	if peer_id == 0 and world._local != null:
		peer_id = world._local.peer_id
	return has_bottle(peer_id) and not certificate_open


## 햄버거는 쫓아오기 시작한 뒤에만 아프다. 토스트는 언제나 평소대로다.
func allows_contact_damage(enemy: MayoEnemy, _player: MayoPlayer) -> bool:
	return enemy != _monster() or stage in [Stage.RUN, Stage.FINAL_FIGHT]


func _is_authority() -> bool:
	return world != null and world.call("_is_authority")


func lesson() -> int:
	return int(PLAN[stage][0])


# ---------------------------------------------------------------------------
# 진행
# ---------------------------------------------------------------------------

func advance(delta: float) -> void:
	if disabled or world == null or course == null:
		return
	_clock += delta
	_stage_clock += delta
	_quiet_clock += delta
	if stage != Stage.IDLE and not certificate_open:
		play_seconds += delta
	_advance_lines(delta)
	_clear_corpses()
	if stage == Stage.SHAKE:
		_keep_bottles_low(delta)
	elif stage == Stage.OUTRO:
		_explain_nozzles()
	if not _is_authority():
		return
	_scold_wait = maxf(_scold_wait - delta, 0.0)
	_tend_targets(delta)
	_note_falls()
	_note_empty_bottles()
	_advance_toaster(delta)
	_advance_ring(delta)
	match stage:
		Stage.IDLE:
			if _clock >= INTRO_DELAY:
				_enter(Stage.WALK)
		Stage.WALK:
			if _anyone(func(player: MayoPlayer) -> bool:
					return _flat_gap(player.global_position, Course.SPOTS[Course.Spot.WARMUP]) < NEAR_DOCTOR \
						or player.global_position.z < Course.STEP_FRONT + 1.0):
				_enter(Stage.JUMP)
		Stage.JUMP:
			if _anyone(func(player: MayoPlayer) -> bool: return Course.on_deck(player.global_position)):
				_enter(Stage.RUN_JUMP)
		Stage.RUN_JUMP:
			_note_gap()
			if _anyone(func(player: MayoPlayer) -> bool: return Course.is_across(player.global_position)):
				_enter(Stage.GET_SAUCE)
		Stage.GET_SAUCE:
			_note_gap()
			if _everyone_in(acquired):
				_enter(Stage.FIRST_SHOT)
		Stage.FIRST_SHOT:
			_watch_first_shot(delta)
		Stage.FIRST_FIGHT:
			_count_fight()
			if _fight_over():
				_enter(Stage.MAYO_DARE)
		Stage.MAYO_DARE:
			_watch_dare(delta)
		Stage.MAYO_FLOOR:
			if _anyone(func(player: MayoPlayer) -> bool: return player.global_position.z < Course.ALLEY_PASSED_Z):
				_enter(Stage.GET_MUSTARD)
		Stage.GET_MUSTARD:
			if _everyone_holds(STAGE_SAUCE[stage]):
				_enter(Stage.MUSTARD)
		Stage.MUSTARD:
			_watch_mustard()
		Stage.GET_KETCHUP:
			if _everyone_holds(STAGE_SAUCE[stage]):
				_enter(Stage.KETCHUP)
		Stage.KETCHUP:
			_watch_ketchup()
		Stage.WIPE:
			if _stage_clock > 0.5 and _everyone(func(player: MayoPlayer) -> bool:
					return player.visor == null or player.visor.painted_cell_count() == 0):
				_enter(Stage.SHAKE)
		Stage.SHAKE:
			_watch_shake()
		Stage.REFILL:
			_count_full_bottles()
			if _everyone_in(supplied) and _everyone(func(player: MayoPlayer) -> bool:
					return player.global_position.z < Course.CHECKPOINTS[Course.Yard.SUPPLY].z + 1.0):
				_enter(Stage.MONSTER_CUE)
		Stage.MONSTER_CUE:
			_watch_cue()
		Stage.MONSTER_ARRIVES:
			_lead_burger_out()
			if _stage_clock >= 3.4 or _stage_clock >= 1.3 and (_party_sees_monster() or _party_is_escaping()):
				_enter(Stage.RUN)
		Stage.RUN:
			_watch_escape()
		Stage.TRAPPED:
			_watch_trapped()
		Stage.FINAL_FIGHT:
			_watch_final_fight()
		Stage.OUTRO:
			_watch_exit(delta)
	_hit_this_tick = false
	_repeat_hint()


func _enter(next: int) -> void:
	if stage == next:
		return
	_drop_before(next)
	stage = next
	_clear_stage_work()
	fight_enemies.clear()
	world.tutorial_broadcast_cancel(next)
	for peer_id in world.shooter_ids():
		var player: MayoPlayer = world.shooter_for(peer_id).player
		if player.state != MayoPlayer.State.DEAD:
			player.heal_to_full()
	match stage:
		Stage.WALK:
			_say(Say.HELLO)
			_say(Say.PLACE)
		Stage.JUMP:
			_say(Say.JUMP)
		Stage.RUN_JUMP:
			_say_now(Say.RUN_JUMP)
		Stage.GET_SAUCE:
			_add_target(Course.TARGET_MAYO)
			_say(Say.GET_SAUCE)
		Stage.FIRST_SHOT:
			goal = 100
			_say(Say.FIRST_SHOT)
		Stage.FIRST_FIGHT:
			goal = _party() + 1
			_cook(Course.Toaster.MAYO, KIND_RUSHER, goal)
			_say(Say.FIRST_FIGHT)
			_say(Say.FIGHT_TIP)
		Stage.MAYO_DARE:
			_say(Say.MAYO_DARE)
		Stage.MAYO_FLOOR:
			_say_now(Say.SLIPPED, true)
			_say(Say.LET_GO)
		Stage.GET_MUSTARD:
			if slipped.is_empty():
				_say(Say.NO_SLIP)
			_say(Say.GET_MUSTARD)
		Stage.MUSTARD:
			goal = _party() + 2
			_say_now(Say.MUSTARD)
		Stage.GET_KETCHUP:
			_add_target(Course.TARGET_KETCHUP)
			_say(Say.GET_KETCHUP)
		Stage.KETCHUP:
			goal = 6
			_ring_left = Course.RING_DEGREES.size()
			_say_now(Say.KETCHUP)
		Stage.WIPE:
			_dirty_goggles()
			_say_now(Say.WIPE)
			_say(Say.WIPE_TEAM)
		Stage.SHAKE:
			_add_target(Course.TARGET_WINDOW)
			goal = 100
			_say(Say.SHAKE)
		Stage.REFILL:
			supplied.clear()
			goal = _party() if _party() > 1 else 0
			_say_now(Say.SHAKE_DONE, true)
			_say(Say.REFILL)
		Stage.MONSTER_CUE:
			_say_now(Say.EXAM_OVER)
		Stage.MONSTER_ARRIVES:
			monster_index = world.tutorial_spawn_enemy(KIND_STALE_BURGER, Course.CONTAINER_AT)
			_lure.global_position = Course.CONTAINER_EXIT
			_say_now(Say.BEHIND)
		Stage.RUN:
			# 뒤를 보라는 말이 아직 나오는 중이면 끝까지 듣고 이어서 달리라고 한다.
			_say(Say.RUN)
		Stage.TRAPPED:
			_say_now(Say.TRAPPED)
		Stage.FINAL_FIGHT:
			_release_burger()
			_say_now(Say.SMASHED if barricade_broken else Say.FOUGHT_EARLY)
		Stage.OUTRO:
			_add_target(Course.TARGET_FAREWELL)
			_say_now(Say.PASSED)
			_say(Say.GIFT)
	_show_stage()
	_push_state()


## 단계에 맞게 무대를 맞춘다. 모든 화면이 같은 단계에서 같은 모습을 낸다.
func _show_stage(instant := false) -> void:
	if course == null:
		return
	course.set_gate(Course.Gate.MAYO, stage >= Stage.GET_SAUCE, instant)
	course.set_gate(Course.Gate.ALLEY, stage >= Stage.MAYO_DARE, instant)
	course.set_gate(Course.Gate.KETCHUP, stage >= Stage.GET_KETCHUP, instant)
	course.set_gate(Course.Gate.SHAKE, stage >= Stage.SHAKE, instant)
	course.set_gate(Course.Gate.SUPPLY, stage >= Stage.REFILL, instant)
	course.set_gate(Course.Gate.FAREWELL, stage >= Stage.OUTRO, instant)
	var burst := stage == Stage.MONSTER_ARRIVES and not instant
	course.set_container_open(stage >= Stage.MONSTER_ARRIVES, instant)
	var smashed := barricade_broken and not course.barricade_is_broken() and not instant
	course.set_barricade_broken(barricade_broken, instant)
	course.set_plank(plank_down)
	if stage == Stage.OUTRO:
		# 노즐을 시험해 볼 만큼 채워 준다. 소스 양은 화면마다 따로 센다.
		for shooter in world._shooters.values():
			shooter.sauce = 1.0
	course.move_doctor(PLAN[stage][1] if stage != Stage.IDLE else -1, instant)
	course.set_doctor_alarmed(stage in [Stage.MONSTER_ARRIVES, Stage.RUN])
	if burst:
		_play(CONTAINER_BURST)
		_shake_view(1.6, 0.6, Course.CONTAINER_AT)
	if smashed:
		_play(BARRICADE_SMASH)
		_shake_view(2.0, 0.7, Course.GAP_FRONT)


## 틈에 떨어진 사람에게 달려서 뛰라고 하고, 여러 번 떨어지면 널빤지를 놓아 준다. 여기서 막히면
## 다음 수업을 하나도 못 하기 때문이다.
func _note_gap() -> void:
	for peer_id in world.shooter_ids():
		var at: Vector3 = world.shooter_for(peer_id).player.global_position
		if not Course.is_over_gap(at):
			_in_gap.erase(peer_id)
		elif Course.in_gap(at) and not _in_gap.has(peer_id):
			_in_gap.append(peer_id)
			_gap_falls += 1
			if plank_down:
				continue
			plank_down = _gap_falls >= PLANK_FALLS
			_say_now(Say.PLANK if plank_down else Say.FELL_SHORT)
			course.set_plank(plank_down)
			_push_state()


## 박사의 장난: 마요네즈가 깔린 골목을 달려서 지나가라고 시킨다. 넘어지면(`note_slip`) 그제야 걸으라고
## 알려 준다. 속지 않고 걸어서 건넌 사람은 그대로 지나간다.
func _watch_dare(delta: float) -> void:
	for peer_id in world.shooter_ids():
		var player: MayoPlayer = world.shooter_for(peer_id).player
		var z := player.global_position.z
		if z < Course.ALLEY_PASSED_Z:
			_enter(Stage.GET_MUSTARD)
			return
		if z < Course.SPILL_FRONT and player.state == MayoPlayer.State.NORMAL and not player.is_running():
			_creep_time += delta
	if _creep_time >= CREEP_SECONDS and not _dared_again:
		_dared_again = true
		_say_now(Say.DARE_AGAIN)


## 노즐을 바꿔 끼우면 통을 채워 주고, 끼운 사람의 화면에서 박사가 그 노즐을 설명한다. 소스 양처럼
## 화면마다 따로 본다: 누가 무엇을 끼웠는지는 이미 모든 화면이 안다.
func _explain_nozzles() -> void:
	for peer_id in world.shooter_ids():
		var shooter = world.shooter_for(peer_id)
		var before: int = _nozzles.get(peer_id, shooter.sauce_part)
		_nozzles[peer_id] = shooter.sauce_part
		if before == shooter.sauce_part:
			continue
		# 노즐을 갈아 끼우는 동안에는 노즐을 끼워 보라고 다시 말하지 않는다.
		_quiet_clock = 0.0
		shooter.sauce = 1.0
		if shooter == world._local and not certificate_open:
			_start_now(Say.NOZZLE_STANDARD + shooter.sauce_part, stage)
			lines_shown += 1


func _watch_first_shot(delta: float) -> void:
	if _hit_this_tick:
		_shot_time += delta
		_quiet_clock = 0.0
		_set_progress(mini(int(_shot_time / SHOT_SECONDS * 10.0) * 10, 100))
	if _shot_time >= SHOT_SECONDS:
		_enter(Stage.FIRST_FIGHT)


func _watch_mustard() -> void:
	_count_fight()
	if _toast_left > 0 or _alive_in_fight() > 0:
		return
	_wave += 1
	if _wave == 1:
		_cook(Course.Toaster.MUSTARD, KIND_STALE_TOAST, 1)
	elif _wave == 2:
		_say(Say.MUSTARD_FLOOR if _mustard_used else Say.MUSTARD_AGAIN)
		_cook(Course.Toaster.MUSTARD, KIND_STALE_TOAST, _party() + 1)
	elif _mustard_used:
		_enter(Stage.GET_KETCHUP)
	else:
		goal += 1
		_say_now(Say.MUSTARD_AGAIN)
		_cook(Course.Toaster.MUSTARD, KIND_STALE_TOAST, 1)


func _watch_ketchup() -> void:
	if _burst_clock >= 0.0:
		if _clock - _burst_clock >= 1.5:
			for index in fight_enemies:
				_finish_off(index)
			_enter(Stage.WIPE)
		return
	var target := _target_enemy()
	if target != null:
		_set_progress(mini(target.ketchup_stacks, goal))
	if _ring_left <= 0 and not fight_enemies.is_empty() and _alive_in_fight() == 0:
		# 하나씩 다 잡아 버렸다: 다시 둘러세우고 가운데를 노리라고 한다.
		fight_enemies.clear()
		_ring_left = Course.RING_DEGREES.size()
		_ring_wait = 1.4
		_say_now(Say.KETCHUP_AGAIN)


## 이 수업에서는 제대로 흔든 발사만 나간다(`clogs`). 쏴 보고 막힌 것을 안 다음에 방법을 알려 준다.
func _watch_shake() -> void:
	var clogged := false
	var weak := false
	for shooter in world._shooters.values():
		clogged = clogged or shooter.nozzle == world.Nozzle.CAUGHT
		weak = weak or (shooter.bottle_boosting and shooter.bottle_boost_strength < world.BOTTLE_UNCLOG_SHARE)
	if not _shake_told and (clogged or _stage_clock > 9.0):
		_shake_told = true
		_scold_wait = 5.0
		_say_now(Say.SHAKE_HOW)
	elif weak and _scold_wait <= 0.0:
		_scold_wait = 6.0
		_say_now(Say.SHAKE_HARDER)
	_set_progress(mini(_window_hits * 10 / WINDOW_HITS, 10) * 10)
	if _window_hits >= WINDOW_HITS:
		_enter(Stage.REFILL)


## 흔들기 수업의 노즐은 흔들기 전까지 막혀 있다. 평소에는 소스가 적을 때 가끔 막힌다.
func clogs() -> bool:
	return stage == Stage.SHAKE


## 이미 가득 찬 통에는 매대가 더 채워 주지 않는다. 그 사람은 채운 것으로 친다.
func _count_full_bottles() -> void:
	for peer_id in world.shooter_ids():
		if world.shooter_for(peer_id).sauce >= 0.97 and not supplied.has(peer_id):
			supplied.push_back(peer_id)
			_push_state()


func _watch_cue() -> void:
	var at := Course.CONTAINER_AT
	match _cue_step:
		0:
			if _stage_clock >= 2.6:
				_cue_step = 1
				_effect(EFFECT_THUMP, at)
		1:
			if _stage_clock >= 3.7:
				_cue_step = 2
				_effect(EFFECT_THUMP, at)
				_say_now(Say.WHAT_NOISE)
		2:
			if _stage_clock >= 5.0:
				_cue_step = 3
				_effect(EFFECT_THUMP, at)
		3:
			if _stage_clock >= 5.9:
				_enter(Stage.MONSTER_ARRIVES)


func _watch_escape() -> void:
	var monster := _monster()
	if monster == null or not monster.is_alive():
		_enter(Stage.OUTRO)
		return
	if not gap_crossed:
		_lead_burger_out()
		gap_crossed = _anyone(func(player: MayoPlayer) -> bool: return player.global_position.z < Course.GAP_PASSED_Z)
		if gap_crossed:
			# 사람이 어느 쪽으로 비켜서든 햄버거는 틈으로 온다.
			_lure.global_position = Course.GAP_FRONT
			monster.bait = _lure
			_stage_clock = 0.0
			_push_state()
		elif monster.health_fraction() <= SMASH_AT:
			_enter(Stage.FINAL_FIGHT)
		return
	var at := monster.global_position
	var arrived := absf(at.x) < monster.radius + 0.5 and at.z <= Course.BLOCK_FRONT + monster.radius + 0.6
	if arrived or _stage_clock >= 16.0:
		monster_trapped = true
		trap_position = Vector3(at.x, at.y, at.z) if arrived \
			else Vector3(0.0, monster.stand_height(), Course.BLOCK_FRONT + monster.radius)
		monster.bait = null
		monster.set_tutorial_trapped(true, trap_position)
		_effect(EFFECT_WEDGE, trap_position)
		_enter(Stage.TRAPPED)


func _watch_trapped() -> void:
	var monster := _monster()
	if monster == null or not monster.is_alive():
		_enter(Stage.OUTRO)
	elif monster.health_fraction() <= SMASH_AT or _stage_clock >= SMASH_SECONDS:
		barricade_broken = true
		_enter(Stage.FINAL_FIGHT)


func _release_burger() -> void:
	monster_trapped = false
	var monster := _monster()
	if monster == null:
		return
	monster.set_tutorial_trapped(false, trap_position)


## 이 무대에는 길찾기가 없고, 벽에 정면으로 닿은 몸은 미끄러지지 않고 멈춘다. 장벽 너머의 사람을
## 곧장 쫓게 두면 햄버거가 트럭에 걸려 서므로, 부서진 상자 자리를 다 지날 때까지 앞길을 잡아 준다.
## 사람이 그 길목에 서 있으면 놓아 주어 때리게 한다.
func _lead_through_breach(monster: MayoEnemy) -> void:
	var at := monster.global_position
	var prey := _nearest_standing(at)
	var lead: Node3D = null
	if barricade_broken and prey != null:
		const ARMS := MayoEnemy.BURGER_WIDTH * 0.5
		var goal := prey.global_position
		var ahead := goal.z < Course.BLOCK_FRONT and at.z > Course.BLOCK_BACK - ARMS if goal.z < at.z \
			else goal.z > Course.BLOCK_BACK and at.z < Course.BLOCK_FRONT + ARMS
		var at_hand := _flat_gap(at, goal) < ARMS + 1.6 and absf(goal.x - Course.BREACH_X) < 3.0
		if ahead and not at_hand:
			_lure.global_position = Vector3(Course.BREACH_X, 0.0, at.z + 2.0 * signf(goal.z - at.z))
			lead = _lure
	if monster.bait != lead:
		monster.bait = lead


func _watch_final_fight() -> void:
	var monster := _monster()
	if monster == null or not monster.is_alive():
		for index in fight_enemies:
			_finish_off(index)
		_toast_left = 0
		_enter(Stage.OUTRO)
		return
	_lead_through_breach(monster)
	if not _warned_low and monster.health_fraction() <= 0.25:
		_warned_low = true
		_say_now(Say.ALMOST)
	if not barricade_broken or _toast_left > 0 or _alive_in_fight() > 0 or _wave >= EXAM_WAVES:
		return
	if _stage_clock >= 3.5 + 9.0 * float(_wave):
		_wave += 1
		_cook(Course.Toaster.EXAM, KIND_RUSHER, _party() + 1)


func _watch_exit(delta: float) -> void:
	if certificate_open:
		_certificate_clock += delta
		if _certificate_clock >= CERTIFICATE_SECONDS:
			finish()
		return
	if _anyone(func(player: MayoPlayer) -> bool:
			return player.global_position.z < Course.FINISH_Z and absf(player.global_position.x - Course.EXIT_DOOR.x) < 1.9):
		certificate_open = true
		_say_now(Say.BYE)
		_push_state()


## 수료증을 닫았다(Space·E 또는 시간이 다 됨).
func finish() -> void:
	if _is_authority() and stage == Stage.OUTRO:
		_enter(Stage.COMPLETE)


func _repeat_hint() -> void:
	if _quiet_clock < HINT_SECONDS or not _lines_done() or certificate_open:
		return
	_quiet_clock = 0.0
	if HINTS.has(stage) and not (stage == Stage.RUN and gap_crossed or stage == Stage.RUN_JUMP and plank_down):
		_say(HINTS[stage])


# ---------------------------------------------------------------------------
# 수업에 쓰는 몸
# ---------------------------------------------------------------------------

## `kind`에 맞게 몸을 고친다. 모든 화면이 몸을 만들 때 부른다.
static func prepare_body(enemy: MayoEnemy, kind: int, at: Vector3, walk_speed: float) -> void:
	match kind:
		KIND_SCARECROW:
			# 쏘는 사람 쪽을 본다: 마당에서는 +z, 창 너머 칸에서는 +x.
			enemy.facing_yaw = -PI * 0.5 if at.x < Course.YARDS[Course.Yard.SHAKE][2] * -1.0 - 3.0 else PI
		KIND_STALE_TOAST:
			_set_health(enemy, STALE_TOAST_HEALTH)
			enemy.contact_damage = 7.0
			enemy.match_player_speed(walk_speed, 1.25)
			_tint(enemy, Color(0.72, 0.86, 1.0))
		KIND_BURNT_TOAST:
			_set_health(enemy, 10.0)
			enemy.move_speed = 0.0
			enemy.sight_range = 0.0
			enemy.give_up_range = 0.0
			enemy.shove_speed = 0.0
			enemy.contact_permission = _never
			var inward := Course.TARGET_KETCHUP - at
			enemy.facing_yaw = atan2(-inward.x, -inward.z)
			_tint(enemy, Color(0.34, 0.27, 0.27))
		KIND_STALE_BURGER:
			enemy.solo_health = BURGER_HEALTH
			_set_health(enemy, BURGER_HEALTH)
			enemy.match_player_speed(walk_speed, 0.85)
			enemy.facing_yaw = PI * 0.5
			_tint(enemy, Color(0.74, 0.84, 1.0))
	enemy.rotation.y = enemy.facing_yaw


static func _never(_enemy: MayoEnemy, _target: MayoPlayer) -> bool:
	return false


static func _set_health(enemy: MayoEnemy, amount: float) -> void:
	enemy.solo_health = amount
	enemy.max_health = amount
	enemy.health = amount


## 같은 색으로 물들인 재질은 함께 쓴다(`enemy_ink.gd`처럼).
static func _tint(enemy: MayoEnemy, tint: Color) -> void:
	if enemy._visual_root == null:
		return
	for view: MeshInstance3D in enemy._visual_root.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for surface in view.mesh.get_surface_count():
			var ink := view.get_surface_override_material(surface) as ShaderMaterial
			if ink == null or ink.get_shader_parameter("pigment") == null:
				continue
			var key := [ink, tint]
			if not _tinted.has(key):
				var own := ink.duplicate() as ShaderMaterial
				own.set_shader_parameter("pigment", (ink.get_shader_parameter("pigment") as Color) * tint)
				_tinted[key] = own
			view.set_surface_override_material(surface, _tinted[key])


## 몸 하나가 목록에 붙었다. 모든 화면에서 불린다.
func body_added(index: int, kind: int, at: Vector3) -> void:
	if course == null or stage == Stage.IDLE or at.y < 1.0 or kind == KIND_BURNT_TOAST:
		return
	# 토스터에서 튀어나왔다.
	var enemy: MayoEnemy = world.enemy_at(index)
	enemy.velocity.y = 7.2
	course.pop_toast(at)
	_play(TOAST_POP)


func _add_target(at: Vector3) -> void:
	var index: int = world.tutorial_spawn_enemy(KIND_SCARECROW, at)
	if index >= 0:
		_targets[index] = 0.0


## 지금 수업의 허수아비: 가장 나중에 세운 것.
func _target_index() -> int:
	var latest := -1
	for index: int in _targets:
		latest = maxi(latest, index)
	return latest


func _target_enemy() -> MayoEnemy:
	var index := _target_index()
	return world.enemy_at(index) if index >= 0 else null


## 맞지 않고 있으면 허수아비의 체력이 도로 찬다.
func _tend_targets(delta: float) -> void:
	for index: int in _targets:
		_targets[index] = float(_targets[index]) + delta
		var enemy: MayoEnemy = world.enemy_at(index)
		if enemy != null and _targets[index] >= TARGET_REST and enemy.health < enemy.max_health:
			enemy.health = enemy.max_health


func _cook(toaster: int, kind: int, count: int) -> void:
	_toaster = toaster
	_toast_kind = kind
	_toast_left = count
	_toast_wait = COOK_SECONDS
	_effect(EFFECT_COOK + toaster, Course.TOASTERS[toaster][0])


func _advance_toaster(delta: float) -> void:
	if _toast_left <= 0:
		return
	_toast_wait -= delta
	if _toast_wait > 0.0:
		return
	_toast_wait = TOAST_GAP
	_toast_left -= 1
	_toast_slot += 1
	var index: int = world.tutorial_spawn_enemy(_toast_kind, Course.toaster_slot(_toaster, _toast_slot))
	if index >= 0:
		fight_enemies.push_back(index)
		_push_state()


func _advance_ring(delta: float) -> void:
	if _ring_left <= 0:
		return
	_ring_wait -= delta
	if _ring_wait > 0.0:
		return
	_ring_wait = 0.13
	_ring_left -= 1
	var index: int = world.tutorial_spawn_enemy(KIND_BURNT_TOAST,
		Course.ring_position(_ring_left) + Vector3.UP * RING_DROP_HEIGHT)
	if index >= 0:
		fight_enemies.push_back(index)


func _alive_in_fight() -> int:
	var alive := 0
	for index in fight_enemies:
		var enemy: MayoEnemy = world.enemy_at(index)
		if enemy != null and enemy.is_alive():
			alive += 1
	return alive


## 스테이지에서는 시신이 벽이다. 여기 문과 틈은 좁아서 길을 막지 않게 한다.
func _clear_corpses() -> void:
	for index in world.enemy_count():
		if not world.enemy_at(index).is_alive():
			world.tutorial_clear_corpse(index)


func _count_fight() -> void:
	_set_progress(fight_enemies.size() - _alive_in_fight())


func _fight_over() -> bool:
	return _toast_left <= 0 and not fight_enemies.is_empty() and _alive_in_fight() == 0


func _finish_off(index: int) -> void:
	var enemy: MayoEnemy = world.enemy_at(index)
	if enemy != null and enemy.is_alive():
		enemy.take_sauce_hit(Vector3.INF, 99999.0)


func _monster() -> MayoEnemy:
	return world.enemy_at(monster_index) if monster_index >= 0 else null


## 컨테이너 안에서 곧장 걸으면 옆벽에 걸린다: 문 앞까지 나온 다음부터 사람을 쫓는다.
func _lead_burger_out() -> void:
	var monster := _monster()
	if monster == null:
		return
	var inside := monster.global_position.x > Course.CONTAINER_AT.x - Course.CONTAINER_SIZE.x * 0.5 - 1.4
	monster.bait = _lure if inside else null


func targets_for(enemy: MayoEnemy, targets: Array) -> Array:
	if enemy != _monster():
		return targets
	if monster_trapped:
		return []
	if stage != Stage.RUN:
		return targets
	# 뒤에 남은 동료보다 앞서 달아나는 사람을 쫓는다.
	var leading: MayoPlayer
	for candidate: MayoPlayer in targets:
		if leading == null or candidate.global_position.z < leading.global_position.z:
			leading = candidate
	return [leading] if leading != null else []


## 상자가 부서지기 전까지 햄버거는 틈을 지나지 못한다.
func holds_bruiser(enemy: MayoEnemy) -> bool:
	return enemy == _monster() and not barricade_broken and enemy.is_alive() and not enemy.tutorial_trapped


func _party_is_escaping() -> bool:
	return _anyone(func(player: MayoPlayer) -> bool:
		return player.state == MayoPlayer.State.NORMAL and player.movement_input().length_squared() > 0.0 \
			and player.frame_movement.z < -0.01)


func _party_sees_monster() -> bool:
	var monster := _monster()
	if monster == null:
		return false
	for peer_id in world.shooter_ids():
		var shooter = world.shooter_for(peer_id)
		var to_monster: Vector3 = monster.global_position - shooter.aim_pivot.global_position
		var forward := -Basis.from_euler(Vector3(shooter.aim_pitch, shooter.aim_yaw, 0.0)).z
		if forward.dot(to_monster.normalized()) < 0.8:
			continue
		var ray := PhysicsRayQueryParameters3D.create(shooter.aim_pivot.global_position,
			monster.global_position, 1, [shooter.player.get_rid()])
		var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.collider == monster:
			return true
	return false


# ---------------------------------------------------------------------------
# 사람
# ---------------------------------------------------------------------------

func _party() -> int:
	return maxi(1, world.party_size())


func _anyone(test: Callable) -> bool:
	for peer_id in world.shooter_ids():
		if test.call(world.shooter_for(peer_id).player):
			return true
	return false


func _everyone(test: Callable) -> bool:
	var ids: Array = world.shooter_ids()
	for peer_id in ids:
		if not test.call(world.shooter_for(peer_id).player):
			return false
	return not ids.is_empty()


func _everyone_in(peers: Array[int]) -> bool:
	var ids: Array = world.shooter_ids()
	for peer_id in ids:
		if not peers.has(peer_id):
			return false
	return not ids.is_empty()


func _everyone_holds(sauce: int) -> bool:
	var ids: Array = world.shooter_ids()
	for peer_id in ids:
		if world.shooter_for(peer_id).sauce_kind != world.STATION_SAUCES[sauce]:
			return false
	return not ids.is_empty()


func _nearest_standing(from: Vector3) -> MayoPlayer:
	var best: MayoPlayer = null
	for peer_id in world.shooter_ids():
		var player: MayoPlayer = world.shooter_for(peer_id).player
		if player.state != MayoPlayer.State.DEAD and (best == null
				or _flat_gap(from, player.global_position) < _flat_gap(from, best.global_position)):
			best = player
	return best


static func _flat_gap(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()


func _note_falls() -> void:
	for peer_id in world.shooter_ids():
		var player: MayoPlayer = world.shooter_for(peer_id).player
		var dead := player.state == MayoPlayer.State.DEAD
		if dead and not _down.has(peer_id):
			_down.append(peer_id)
			fall_count += 1
		elif not dead and _down.has(peer_id):
			_down.erase(peer_id)
			_say_now(Say.FELL, true)


## 보충은 7교시에 배우지만, 그 전에 통을 비우는 사람도 있다.
func _note_empty_bottles() -> void:
	if not stage in FIRING_STAGES or _scold_wait > 0.0:
		return
	for peer_id in world.shooter_ids():
		if has_bottle(peer_id) and world.shooter_for(peer_id).sauce <= world.spluttering_level:
			_scold_wait = 20.0
			_say_now(Say.EMPTY)
			return


## 쓰러진 사람이 다시 서는 자리. 지금 수업의 마당 어귀다.
func respawn_position(slot: int) -> Vector3:
	var yard: int = PLAN[stage][2]
	if stage == Stage.FINAL_FIGHT and not barricade_broken:
		yard = Course.Yard.SUPPLY
	var at := Course.checkpoint(yard, slot)
	if stage == Stage.RUN and _monster() != null:
		var ahead := Vector3(at.x, at.y, Course.BLOCK_FRONT + 3.2)
		if _flat_gap(_monster().global_position, ahead) > 9.0:
			return ahead
	return at


## 터진 케찹을 등지고 있었어도 고글은 더러워진다.
func _dirty_goggles() -> void:
	for peer_id in world.shooter_ids():
		var player: MayoPlayer = world.shooter_for(peer_id).player
		if player.visor == null or player.visor.coverage() > 0.12:
			continue
		for blot: Vector3 in [Vector3(-0.24, 0.1, -0.75), Vector3(0.27, -0.1, -0.75), Vector3(0.05, 0.22, -0.75)]:
			world._record_visor_splat(player, player.visor.to_global(blot), ContaminationGrid.KIND_KETCHUP)


## 흔들기 수업 동안 통은 거의 빈 채로 둔다. 다 비우면 조금 채워 준다. 소스 양은 화면마다 따로
## 세므로 모두가 같은 규칙을 돌린다.
func _keep_bottles_low(delta: float) -> void:
	var empty := false
	for shooter in world._shooters.values():
		shooter.sauce = minf(shooter.sauce, LOW_BOTTLE)
		empty = empty or (shooter.sauce <= world.spluttering_level + 0.005 and not shooter.was_firing)
	_empty_clock = _empty_clock + delta if empty else 0.0
	if _empty_clock < 0.8:
		return
	_empty_clock = 0.0
	for shooter in world._shooters.values():
		shooter.sauce = maxf(shooter.sauce, LOW_BOTTLE)
	_say_now(Say.TOP_UP)


# ---------------------------------------------------------------------------
# 월드가 알려 주는 일
# ---------------------------------------------------------------------------

func note_slip(peer_id: int) -> void:
	if not _is_authority():
		return
	slip_count += 1
	var shooter = world.shooter_for(peer_id)
	if shooter == null or not stage in [Stage.MAYO_DARE, Stage.MAYO_FLOOR]:
		return
	if stage == Stage.MAYO_DARE:
		# 싸우며 자기가 뿌린 마요네즈에 넘어진 것은 박사의 장난에 걸린 것이 아니다.
		if shooter.player.global_position.z > Course.SPILL_FRONT + 1.0:
			return
		slipped.push_back(peer_id)
		_enter(Stage.MAYO_FLOOR)
		# 웃는 동안에도 계속 달려서 또 넘어지면, 웃음을 끊고 달리기 키를 놓으라고 한다.
		_scold_wait = 3.0
	elif _scold_wait <= 0.0:
		_say_now(Say.LET_GO)
		_scold_wait = 5.0


## 소스가 몸에 닿았다(방장만). 초당 백 번 넘게 불린다.
func note_enemy_hit(enemy: MayoEnemy, sauce: int) -> void:
	_hit_this_tick = true
	var target := _target_enemy()
	if enemy == target:
		_targets[_target_index()] = 0.0
		if stage == Stage.SHAKE:
			_window_hits += 1
	elif stage == Stage.MUSTARD and sauce == ContaminationGrid.KIND_MUSTARD:
		_mustard_used = true


## 케찹이 쌓여 몸이 터졌다(방장만).
func note_burst(_enemy: MayoEnemy) -> void:
	if stage == Stage.KETCHUP and _burst_clock < 0.0:
		_burst_clock = _clock
		_set_progress(goal)


func _effect(kind: int, at: Vector3) -> void:
	world.tutorial_effect(kind, at)


func apply_effect(kind: int) -> void:
	match kind:
		EFFECT_THUMP:
			stomps_heard += 1
			course.rumble()
		EFFECT_WEDGE:
			impacts_heard += 1
		_:
			course.cook_toast(kind - EFFECT_COOK, true)
			_play(LEVER)


func _play(stream: AudioStream, pitch := 1.0) -> void:
	_voice.stream = stream
	_voice.pitch_scale = pitch
	_voice.play()


## 수업 하나를 마쳤다는 소리. HUD가 도장을 찍을 때 부른다.
func play_chime() -> void:
	_play(STAMP)


func _shake_view(degrees: float, seconds: float, from: Vector3) -> void:
	var shooter = world._local
	if shooter == null:
		return
	shooter.shake_span = seconds
	shooter.shake_left = seconds
	shooter.shake_degrees = degrees
	shooter.shake_direction = (from - shooter.player.global_position).normalized()


# ---------------------------------------------------------------------------
# 매대
# ---------------------------------------------------------------------------

func choose_station(_stations: Array) -> void:
	_station = world._tutorial_start_station


func station_index() -> int:
	return _station


func note_refill(peer_id: int, _station_used: int) -> void:
	if not _is_authority():
		return
	if not acquired.has(peer_id):
		acquired.push_back(peer_id)
	if stage == Stage.REFILL and not supplied.has(peer_id):
		supplied.push_back(peer_id)
		if goal > 0:
			progress = supplied.size()
	_push_state()


func peer_joined(peer_id: int) -> void:
	if not _is_authority():
		return
	var shooter = world.shooter_for(peer_id)
	if stage <= Stage.GET_SAUCE:
		shooter.sauce = 0.0
	elif not acquired.has(peer_id):
		acquired.push_back(peer_id)
	_push_state()


func peer_left(peer_id: int) -> void:
	acquired.erase(peer_id)
	supplied.erase(peer_id)
	slipped.erase(peer_id)
	_down.erase(peer_id)
	if _is_authority():
		_push_state()


# ---------------------------------------------------------------------------
# HUD가 읽는 것
# ---------------------------------------------------------------------------

enum Crossing { DONE, STEPS, DECK, GAP }

## 1교시에서 이 화면의 사람이 선 곳. 한 사람만 건너가도 단계는 넘어가므로, 아직 틈 앞에 남은 사람에게는
## 소스통을 들라는 말보다 건너오는 일을 먼저 보여 준다.
func _local_crossing() -> int:
	if not stage in [Stage.JUMP, Stage.RUN_JUMP, Stage.GET_SAUCE] or course == null or world._local == null:
		return Crossing.DONE
	var at: Vector3 = world._local.player.global_position
	if Course.is_across(at):
		return Crossing.DONE
	if Course.in_gap(at):
		return Crossing.GAP
	return Crossing.DECK if Course.on_deck(at) or Course.is_over_gap(at) else Crossing.STEPS


## 이 화면의 사람이 지금 단계에서 가야 할 매대. 없으면 -1.
func _local_station() -> int:
	var shooter = world._local
	if shooter == null:
		return -1
	if stage == Stage.GET_SAUCE:
		return -1 if acquired.has(shooter.peer_id) or _local_crossing() != Crossing.DONE else _station
	if STAGE_SAUCE.has(stage):
		var sauce: int = STAGE_SAUCE[stage]
		if shooter.sauce_kind != world.STATION_SAUCES[sauce]:
			return sauce
	if stage == Stage.REFILL and not supplied.has(shooter.peer_id):
		return _nearest_station(Course.Yard.SUPPLY)
	if stage in FIRING_STAGES and shooter.sauce < NEARLY_EMPTY:
		return _nearest_station(Course.yard_at(shooter.player.global_position))
	return -1


func _nearest_station(yard: int) -> int:
	var best := -1
	var nearest := INF
	for index in Course.STATIONS.size():
		if Course.station_yard(index) != yard:
			continue
		var gap := _flat_gap(world._local.player.global_position, world.refill_stations()[index]["position"])
		if gap < nearest:
			nearest = gap
			best = index
	return best


## 바꿔 들 소스가 있는가. 채우기만 하면 되는 때는 아니다.
func _needs_other_sauce() -> bool:
	return STAGE_SAUCE.has(stage) and world._local != null \
		and world._local.sauce_kind != world.STATION_SAUCES[STAGE_SAUCE[stage]]


func marker_position() -> Vector3:
	var station := _local_station()
	if station >= 0:
		var front: Dictionary = world.refill_stations()[station]
		return front["position"]
	match stage:
		Stage.WALK:
			return Course.SPOTS[Course.Spot.WARMUP] + Vector3.UP * 2.7
		Stage.JUMP, Stage.RUN_JUMP, Stage.GET_SAUCE:
			match _local_crossing():
				Crossing.STEPS:
					return Vector3(0.0, Course.DECK_HIGH + 1.0, Course.DECK_FRONT - 1.0)
				Crossing.DECK:
					return Vector3(0.0, Course.DECK_HIGH + 1.2, (Course.GAP_FAR + Course.DECK_BACK) * 0.5)
				Crossing.GAP:
					var side := -1.0 if world._local.player.global_position.x < 0.0 else 1.0
					return Vector3(side * Course.PIT_STEP.x, Course.STEP_HIGH + 0.9, Course.PIT_STEP.z)
			return Vector3.INF
		Stage.FIRST_SHOT, Stage.KETCHUP, Stage.SHAKE:
			var target := _target_enemy()
			return target.global_position + Vector3.UP * 1.9 if target != null else Vector3.INF
		Stage.FIRST_FIGHT, Stage.MUSTARD:
			# 토스트가 어디 박혀 있어도 찾을 수 있게, 오래 걸리면 남은 것을 짚어 준다.
			return _last_enemy_position() if _stage_clock > LOST_SECONDS else Vector3.INF
		Stage.FINAL_FIGHT:
			return _monster().global_position + Vector3.UP * 1.6 \
				if _stage_clock > LOST_SECONDS and _monster() != null else Vector3.INF
		Stage.MAYO_DARE, Stage.MAYO_FLOOR:
			return Vector3(0.0, 1.4, Course.ALLEY_PASSED_Z - 0.8)
		Stage.MONSTER_ARRIVES, Stage.RUN:
			return Vector3.INF if _local_past(Course.GAP_PASSED_Z) \
				else Vector3(0.0, 1.5, (Course.BLOCK_FRONT + Course.BLOCK_BACK) * 0.5)
		Stage.OUTRO:
			return Course.EXIT_DOOR + Vector3(0.0, 2.2, 0.8)
	return Vector3.INF


func _local_past(z: float) -> bool:
	return world._local != null and world._local.player.global_position.z < z


func _last_enemy_position() -> Vector3:
	for index in fight_enemies:
		var enemy: MayoEnemy = world.enemy_at(index)
		if enemy != null and enemy.is_alive():
			return enemy.global_position + Vector3.UP
	return Vector3.INF


func marker_label() -> String:
	var station := _local_station()
	if station >= 0:
		return str(world.SAUCE_NAMES[Course.station_sauce(station)]) \
			if stage == Stage.GET_SAUCE or _needs_other_sauce() else "소스 채우기"
	match stage:
		Stage.WALK:
			return "소세지 박사"
		Stage.JUMP, Stage.RUN_JUMP, Stage.GET_SAUCE:
			return {Crossing.STEPS: "발판 위로", Crossing.DECK: "건너편", Crossing.GAP: "다시 올라가기"}.get(_local_crossing(), "")
		Stage.FIRST_SHOT, Stage.KETCHUP:
			return "허수아비"
		Stage.SHAKE:
			return "창 너머 허수아비"
		Stage.FIRST_FIGHT, Stage.MUSTARD:
			return "남은 토스트"
		Stage.FINAL_FIGHT:
			return "햄버거"
		Stage.MAYO_DARE:
			return "저 끝까지!"
		Stage.MAYO_FLOOR:
			return "걸어서 건너기"
		Stage.MONSTER_ARRIVES, Stage.RUN:
			return "틈으로!"
		Stage.OUTRO:
			return "퇴근하는 문"
	return ""


func marker_color() -> Color:
	var station := _local_station()
	if station >= 0:
		var tint: Color = world.SAUCE_TINTS[world.STATION_SAUCES[Course.station_sauce(station)]]
		return tint.lightened(0.25)
	return Color("ff8065") if stage in [Stage.MONSTER_ARRIVES, Stage.RUN] else Color("8fe38f")


func threat_position() -> Vector3:
	if stage in [Stage.MONSTER_ARRIVES, Stage.RUN] and _monster() != null:
		return _monster().global_position
	return Vector3.INF


## 목표 글. `{…}`가 그대로 들어 있다: HUD는 키 모양으로 그리고, 다른 곳은 `objective_text`를 쓴다.
func objective() -> String:
	var shooter = world._local
	if shooter != null and world.party_size() > 1:
		if stage == Stage.GET_SAUCE and acquired.has(shooter.peer_id) \
				or stage == Stage.REFILL and supplied.has(shooter.peer_id):
			return "동료가 소스통을 고를 때까지 기다리기"
	match _local_crossing():
		Crossing.STEPS:
			return PLAN[Stage.JUMP][3]
		Crossing.DECK:
			return "널빤지로 건너가기" if plank_down else PLAN[Stage.RUN_JUMP][3]
		Crossing.GAP:
			return "벽 쪽 상자를 딛고 {jump} 다시 올라가기"
	if stage in [Stage.MUSTARD, Stage.KETCHUP] and _needs_other_sauce():
		return PLAN[Stage.GET_MUSTARD if stage == Stage.MUSTARD else Stage.GET_KETCHUP][3]
	if stage == Stage.RUN and _local_past(Course.GAP_PASSED_Z):
		return "돌아서서 {lmb} 쏠 준비"
	return PLAN[stage][3]


func objective_text() -> String:
	return spell_keys(objective())


static func key_name(token: String) -> String:
	match token:
		"run":
			return GameOptions.key_label("run", "Shift")
		"jump":
			return GameOptions.key_label("jump", "Space")
		"interact":
			return GameOptions.key_label("interact", "E")
		"wipe":
			return GameOptions.key_label("wipe_screen", "R")
		"move":
			return " ".join([GameOptions.key_label("move_forward", "W"), GameOptions.key_label("move_left", "A"),
				GameOptions.key_label("move_backward", "S"), GameOptions.key_label("move_right", "D")])
		"lmb":
			return L10n.t("좌클릭")
		"rmb":
			return L10n.t("우클릭")
		"mouse":
			return L10n.t("마우스")
	return token


static func spell_keys(text: String) -> String:
	text = L10n.t(text)
	for token in ["run", "jump", "interact", "wipe", "move", "lmb", "rmb", "mouse"]:
		text = text.replace("{%s}" % token, "[%s]" % key_name(token))
	return text


func current_line_id() -> int:
	return _line


func current_line() -> String:
	return spell_keys(LINES[_line][0]) if _line >= 0 and _line < LINES.size() else ""


func current_voice() -> int:
	return LINES[_line][1] if _line >= 0 and _line < LINES.size() else Cue.CURIOUS


func current_line_alpha() -> float:
	return clampf(_line_left / LINE_FADE, 0.0, 1.0)


# ---------------------------------------------------------------------------
# 박사의 말
# ---------------------------------------------------------------------------

## 읽는 데 걸리는 만큼 띄운다.
static func line_seconds(line_id: int) -> float:
	return clampf(1.4 + 0.085 * float(str(LINES[line_id][0]).length()), 2.4, 6.5)


func _lines_done() -> bool:
	return _line_queue.is_empty() and _line_left <= 0.0


## `keep`인 말은 단계가 넘어가도 버리지 않는다.
func _say(line_id: int, keep := false) -> void:
	if not _is_authority():
		return
	var tag := TAG_ALWAYS if keep else stage
	_line_queue.push_back([line_id, tag])
	lines_shown += 1
	world.tutorial_broadcast_line(line_id, false, tag)


## 기다릴 수 없는 말. 줄 서 있던 말을 밀어내고 바로 띄운다.
func _say_now(line_id: int, keep := false) -> void:
	if not _is_authority():
		return
	var tag := TAG_ALWAYS if keep else stage
	_start_now(line_id, tag)
	lines_shown += 1
	world.tutorial_broadcast_line(line_id, true, tag)


func _start_now(line_id: int, tag: int) -> void:
	_line_queue.clear()
	_line = line_id
	_line_tag = tag
	_line_left = line_seconds(line_id)
	_line_gap = 0.0


## `next`보다 앞선 단계의 말을 모두 버린다. 뒤를 보라는 말만은 달리라는 말 앞에서 끝까지 나온다.
func _drop_before(next: int) -> void:
	_line_queue = _line_queue.filter(func(entry: Array) -> bool:
		return int(entry[1]) == TAG_ALWAYS or int(entry[1]) >= next)
	if _line >= 0 and _line_tag != TAG_ALWAYS and _line_tag < next \
			and not (next == Stage.RUN and _line_tag == Stage.MONSTER_ARRIVES):
		_line_left = minf(_line_left, LINE_FADE)


func cancel_lines(tag: int) -> void:
	if not _is_authority():
		_drop_before(tag)


## 방장이 보낸 말. 방장 자신은 `_say`에서 이미 줄에 넣었다.
func show_line(line_id: int, urgent := false, tag := TAG_ALWAYS) -> void:
	if _is_authority() or line_id < 0 or line_id >= LINES.size():
		return
	lines_shown += 1
	if urgent:
		_start_now(line_id, tag)
	else:
		_line_queue.push_back([line_id, tag])


func _advance_lines(delta: float) -> void:
	if _line_left > 0.0:
		_line_left = maxf(_line_left - delta, 0.0)
		if _line_left <= 0.0:
			_line = -1
			_line_gap = LINE_GAP
		return
	if _line_gap > 0.0:
		_line_gap = maxf(_line_gap - delta, 0.0)
		return
	if _line_queue.is_empty():
		return
	var entry: Array = _line_queue.pop_front()
	_line = int(entry[0])
	_line_tag = int(entry[1])
	_line_left = line_seconds(_line)
	_quiet_clock = minf(_quiet_clock, HINT_SECONDS * 0.5)


# ---------------------------------------------------------------------------
# 함께 하기
# ---------------------------------------------------------------------------

func _set_progress(value: int) -> void:
	if value == progress:
		return
	progress = value
	_quiet_clock = 0.0
	_push_state()


const STATE_VERSION := 4
const STATE_HEAD := 14

## 길이가 정해진 앞부분 뒤에 [개수, 값…]인 묶음 넷이 온다.
func state() -> PackedInt32Array:
	var flags := int(monster_trapped) | int(barricade_broken) << 1 | int(gap_crossed) << 2 | int(certificate_open) << 3 \
		| int(plank_down) << 4
	var data := PackedInt32Array([STATE_VERSION, stage, monster_index, flags, _station,
		roundi(trap_position.x * 100.0), roundi(trap_position.y * 100.0), roundi(trap_position.z * 100.0),
		progress, goal, int(play_seconds), slip_count, fall_count, _target_index()])
	for values in [fight_enemies, acquired, supplied, slipped]:
		data.push_back(values.size())
		data.append_array(PackedInt32Array(values))
	return data


## 끝까지 읽어 본 다음에야 값을 바꾼다. 잘린 꾸러미가 진행을 반만 바꾸는 일이 없다.
func apply_state(data: PackedInt32Array) -> void:
	if data.size() < STATE_HEAD + 4 or data[0] != STATE_VERSION \
			or data[1] < Stage.IDLE or data[1] > Stage.COMPLETE:
		return
	var groups: Array[Array] = []
	var cursor := STATE_HEAD
	for group in 4:
		if cursor >= data.size():
			return
		var count := data[cursor]
		cursor += 1
		if count < 0 or count > 128 or cursor + count > data.size():
			return
		groups.push_back(Array(data.slice(cursor, cursor + count)))
		cursor += count
	if data[4] < 0 or data[4] >= world.refill_stations().size():
		return
	var moved := stage != data[1]
	# 중간에 들어온 사람에게는 문이 열리는 모습 없이 열린 문을 보여 준다.
	var caught_up := moved and data[1] - stage > 1 and stage == Stage.IDLE
	stage = data[1]
	if moved:
		_clear_stage_work()
	monster_index = data[2]
	monster_trapped = data[3] & 1 != 0
	barricade_broken = data[3] & 2 != 0
	gap_crossed = data[3] & 4 != 0
	certificate_open = data[3] & 8 != 0
	plank_down = data[3] & 16 != 0
	course.set_plank(plank_down)
	_station = data[4]
	trap_position = Vector3(data[5], data[6], data[7]) / 100.0
	progress = data[8]
	goal = data[9]
	play_seconds = float(data[10])
	slip_count = data[11]
	fall_count = data[12]
	if data[13] >= 0 and not _targets.has(data[13]):
		_targets[data[13]] = 0.0
	fight_enemies = PackedInt32Array(groups[0])
	acquired.assign(groups[1])
	supplied.assign(groups[2])
	slipped.assign(groups[3])
	if _monster() != null:
		_monster().set_tutorial_trapped(monster_trapped, trap_position)
	if moved:
		_show_stage(caught_up)


func _push_state() -> void:
	world.tutorial_broadcast_state()
