class_name TutorialCourse
extends Node3D

## 튜토리얼 무대: 소세지 박사가 빌린 문 닫은 야시장 훈련장.
##
## 플레이어는 +z 끝에서 출발해 -z 쪽으로 걸어간다. 마당마다 수업이 하나씩 있고, 마당 사이의
## 미닫이문은 수업이 끝나면 열린다. 이 파일은 무대(벽·문·소품)와 좌표, 그리고 문이 열리고 상자가
## 부서지는 모습만 갖는다. 언제 열고 부술지는 `scripts/tutorial.gd`가 단계 번호를 보고 정하므로,
## 단계가 같은 화면은 무대도 같다.

const TOON := preload("res://assets/cartoon/office_toon.gdshader")
const HOLOGRAM := preload("res://assets/cartoon/office_hologram.gdshader")

const WALL_HEIGHT := 5.0
const WALL_THICK := 0.6
## 문 위로 남는 벽의 아랫면.
const GATE_HEIGHT := 3.6
## 벽 위의 보이지 않는 막. 높은 소품을 밟고 마당을 건너뛰지 못하게 한다.
const GUARD_TOP := 14.0

enum Yard { WARMUP, MAYO, ALLEY, MUSTARD, KETCHUP, SHAKE, SUPPLY, EXAM, FAREWELL }
## 마당마다 [앞(+z) 끝, 뒤(-z) 끝, 안쪽 절반 너비, 벽 색, 띠 색]. 벽 색은 그 마당에서 쓰는 소스가
## 잘 보이는 색으로 골랐다.
const YARDS := [
	[66.0, 34.0, 11.0, Color("4f7387"), Color("f2c14e")],
	[34.0, 8.0, 11.0, Color("3f7f86"), Color("fff0a8")],
	[8.0, -6.0, 2.0, Color("56606f"), Color("fff0a8")],
	[-6.0, -30.0, 11.0, Color("4a5f93"), Color("e8c53a")],
	[-30.0, -54.0, 11.0, Color("5d8a6c"), Color("d8483a")],
	[-54.0, -72.0, 8.0, Color("6a5d92"), Color("ff9fb2")],
	[-72.0, -100.0, 14.0, Color("487a8c"), Color("ffa552")],
	[-100.0, -134.0, 14.0, Color("59617a"), Color("ff6b57")],
	[-134.0, -148.0, 8.0, Color("4e8a7c"), Color("85dac0")],
]
## 마당 사이의 벽: [z, 통로 너비, 미닫이문이 있는가, 문 위 간판].
const PASSAGES := [
	[34.0, 5.0, true, "2교시 · 마요네즈"],
	[8.0, 4.0, true, "3교시 · 미끄럼 골목"],
	[-6.0, 4.0, false, "4교시 · 머스타드"],
	[-30.0, 5.0, true, "5교시 · 케찹"],
	[-54.0, 5.0, true, "6교시 · 흔들어 쏘기"],
	[-72.0, 5.0, true, "7교시 · 보충"],
	[-134.0, 5.0, true, "졸업 마당"],
]
## 미닫이문의 번호. `PASSAGES`에서 문이 있는 것만 차례로 센 것이다.
enum Gate { MAYO, ALLEY, KETCHUP, SHAKE, SUPPLY, FAREWELL }

const FLOOR_WIDTH := 36.0
const FLOOR_FRONT := 67.0
const FLOOR_BACK := -149.0
## 세 소스가 모두 또렷하게 보이는 어두운 회갈색.
const FLOOR_COLOR := Color("6a6763")

## 매대 한 칸. 모양은 `MayoPrototype._create_stall`이 짓고, 여기서는 그 치수로 자리만 정한다.
const BAY := StreetMap.STALL_FOOTPRINT_M * StreetMap.STALL_SCALE
const COUNTER_HIGH := StreetMap.STALL_COUNTER_HEIGHT_M * StreetMap.STALL_SCALE
const COUNTER_DEEP := StreetMap.STALL_COUNTER_DEPTH_M * StreetMap.STALL_SCALE
const STALL_EAVES := StreetMap.STALL_EAVES_M * StreetMap.STALL_SCALE

## 소스를 받는 매대: [노드 이름, 마당, 어느 쪽 벽(-1 왼쪽, 1 오른쪽), z, 소스(`STATION_SAUCES`
## 번호), 매대 모양]. 첫 번째가 처음 소스통을 집는 마요네즈 매대이고, 앞의 셋은 매대 번호와 소스
## 번호가 같다.
const STATIONS := [
	["TutorialSauceStation", Yard.MAYO, -1.0, 22.0, 0, 1],
	["MustardStall", Yard.MUSTARD, 1.0, -14.0, 1, 2],
	["KetchupStall", Yard.KETCHUP, -1.0, -37.5, 2, 3],
	["SupplyMayoStall", Yard.SUPPLY, -1.0, -79.5, 0, 1],
	["SupplyMustardStall", Yard.SUPPLY, -1.0, -86.0, 1, 2],
	["SupplyKetchupStall", Yard.SUPPLY, -1.0, -92.5, 2, 3],
	["ExamMayoStall", Yard.EXAM, 1.0, -112.0, 0, 1],
	["ExamMustardStall", Yard.EXAM, 1.0, -118.5, 1, 2],
	["ExamKetchupStall", Yard.EXAM, 1.0, -125.0, 2, 3],
]

## 1교시의 발판 둘과 그 사이의 틈. 상자를 딛고 앞 발판에 뛰어오른 다음(점프), 틈을 달려서
## 뛰어넘는다(달리며 점프). 발판은 바닥에서 한 번에 뛰어오를 수 없게 높다. 한 번 뛰면 걷다가는
## 약 4 m, 달리다가는 약 8 m를 날므로, 틈은 달려야만 닿는 너비다.
const STEP_FRONT := 53.6
const DECK_FRONT := 52.0
const GAP_NEAR := 46.5
const GAP_FAR := 40.9
const DECK_BACK := 37.5
const STEP_HIGH := 1.1
const DECK_HIGH := 2.2
## 틈에 떨어진 사람이 앞 발판으로 되돌아 올라가는 상자. 양쪽 벽에 하나씩 있다.
const PIT_STEP := Vector3(9.8, STEP_HIGH, GAP_NEAR - 0.6)
const PIT_STEP_SIZE := Vector3(2.4, STEP_HIGH, 1.2)
## 여러 번 떨어진 사람에게 놓아 주는 널빤지의 너비.
const PLANK_WIDE := 2.0

const TARGET_MAYO := Vector3(2.5, 0.0, 16.5)
const TARGET_KETCHUP := Vector3(1.0, 0.0, -45.0)
## 바싹 탄 토스트가 허수아비를 둘러싸는 거리와 각도(도). 앞쪽(+z)은 쏘는 길이라 비운다.
const RING_RADIUS := 2.5
const RING_DEGREES := [75.0, 120.0, 158.0, 202.0, 240.0, 285.0]

## 흔들어 쏘기 창. 너머의 허수아비는 창 앞에 서면 유효 거리 안이다.
const WINDOW_Z := -63.0
const WINDOW_WIDTH := 5.6
const WINDOW_LOW := 1.0
const WINDOW_HIGH := 3.1
const ALCOVE_BACK := -15.3
const ALCOVE_HALF := 5.0
const TARGET_WINDOW := Vector3(-12.9, 0.0, WINDOW_Z)

## 마요네즈를 엎지른 골목. 두 값 사이는 너비 전체가 미끄럽다.
const SPILL_FRONT := 6.4
const SPILL_BACK := -4.4
const ALLEY_PASSED_Z := -5.4

## 대형 토스터: [자리, 바라보는 곳].
const TOASTERS := [
	[Vector3(7.4, 0.0, 12.2), Vector3(0.0, 0.0, 21.0)],
	[Vector3(-7.4, 0.0, -25.8), Vector3(0.0, 0.0, -16.0)],
	[Vector3(-9.4, 0.0, -128.6), Vector3(0.0, 0.0, -117.0)],
]
enum Toaster { MAYO, MUSTARD, EXAM }
const TOASTER_SIZE := Vector3(3.8, 2.1, 2.0)

## 작년 햄버거가 든 냉동 컨테이너. 문은 -x 쪽으로 넘어진다.
const CONTAINER_AT := Vector3(11.3, 0.0, -87.0)
const CONTAINER_SIZE := Vector3(5.0, 3.5, 8.6)
const CONTAINER_DOOR := Vector2(5.8, 3.1)
const CONTAINER_EXIT := Vector3(3.0, 0.0, -87.0)

## 트럭과 상자로 막은 곳. 사람만 지나갈 만한 틈이 가운데에 있다.
const BLOCK_FRONT := -100.0
const BLOCK_BACK := -103.2
const HALF_GAP := 0.9
const GAP_PASSED_Z := BLOCK_BACK - 0.9
const GAP_FRONT := Vector3(0.0, 0.0, BLOCK_FRONT + 1.0)
## 상자가 부서진 뒤 트럭과 창고 사이에 나는 길의 가운데.
const BREACH_X := 2.5

## 오늘의 시간표 칠판의 안쪽 크기.
const TIMETABLE_SIZE := Vector2(6.4, 3.1)

const EXIT_DOOR := Vector3(4.2, 0.0, -148.0)
const FINISH_Z := -145.6
const PART_RACK := Vector3(-3.4, 1.12, -142.6)
const PART_RACK_SPACING := 1.15
const TARGET_FAREWELL := Vector3(-3.4, 0.0, -146.4)

## 박사 홀로그램이 서는 자리. 단계마다 어디에 서는지는 `MayoTutorial.PLAN`에 있다.
enum Spot { WARMUP, GAP, MAYO, ALLEY, MUSTARD, KETCHUP, SHAKE, SUPPLY, EXAM, FAREWELL }
const SPOTS := [
	Vector3(2.9, 0.0, 56.4),
	Vector3(6.0, DECK_HIGH, 38.6),
	Vector3(5.4, 0.0, 28.0),
	Vector3(-5.2, 0.0, 12.6),
	Vector3(-5.6, 0.0, -11.0),
	Vector3(6.6, 0.0, -35.4),
	Vector3(4.8, 0.0, -60.0),
	Vector3(5.2, 0.0, -77.6),
	Vector3(-9.2, 0.0, -107.0),
	Vector3(5.2, 0.0, -138.4),
]

## 쓰러졌을 때 다시 서는 자리(마당별). 골목에서는 골목 앞 마당으로 돌아간다.
const CHECKPOINTS := [
	Vector3(0.0, 0.0, 63.4),
	Vector3(0.0, 0.0, 31.0),
	Vector3(0.0, 0.0, 11.4),
	Vector3(0.0, 0.0, -8.6),
	Vector3(0.0, 0.0, -33.0),
	Vector3(0.0, 0.0, -57.0),
	Vector3(0.0, 0.0, -75.0),
	Vector3(3.4, 0.0, -128.5),
	Vector3(0.0, 0.0, -137.0),
]
const SPAWN_OFFSETS := [-2.4, -0.8, 0.8, 2.4]

const WOOD := Color("b98552")
const WOOD_DARK := Color("7d5535")
const METAL := Color("38434c")
const CHROME := Color("cfd9dc")
const CREAM := Color("fff2dd")
const INK := Color("1c262c")
const LAMP_RED := Color("ff5a48")
const LAMP_GREEN := Color("5fe08a")
const BULBS := [Color("ffd27a"), Color("ff9a6b"), Color("8fe3d0"), Color("ffe9a8")]
const FLAGS := [Color("f2c14e"), Color("e8604c"), Color("5fb7a5"), Color("fff0d0"), Color("6f8fd0")]

## 널빤지가 틈에 놓였다.
signal plank_laid

var world: Node3D
var _materials: Dictionary[String, ShaderMaterial] = {}
var _frame_meshes: Dictionary[String, ArrayMesh] = {}
## 매대마다 `refill_stations()`의 번호는 `STATIONS`의 번호와 같다(이 무대가 처음 만드는 매대들이다).
var _gates: Array[Dictionary] = []
var _toasters: Array[Dictionary] = []
var _container_shell: Array[Node3D] = []
var _container_homes: Array[Vector3] = []
var _container_door: ContaminableObject
var _container_open := false
var _container_fall := 0.0
var _rumble_left := 0.0
var _breakables: Array[ContaminableObject] = []
var _barricade_broken := false
var _plank: ContaminableObject
var _plank_down := false
var _plank_wanted := false
var _impact_left := 0.0
var _debris: Array[Dictionary] = []
var _doctor: Node3D
var _doctor_light: OmniLight3D
var _doctor_materials: Array[ShaderMaterial] = []
var _doctor_spot := -1
var _doctor_wanted := -1
var _doctor_scale := 0.0
var _wheel: Node3D
var _wires: Array[Transform3D] = []
var _bulbs: Array = []
var _flags: Array = []
var _clock := 0.0


# ---------------------------------------------------------------------------
# 좌표
# ---------------------------------------------------------------------------

static func floor_plane() -> Dictionary:
	return {"size": Vector2(FLOOR_WIDTH, FLOOR_FRONT - FLOOR_BACK),
		"centre": Vector3(0.0, 0.0, (FLOOR_FRONT + FLOOR_BACK) * 0.5)}


static func spawn_position(slot: int) -> Vector3:
	return checkpoint(Yard.WARMUP, slot)


static func checkpoint(yard: int, slot: int) -> Vector3:
	var at: Vector3 = CHECKPOINTS[clampi(yard, 0, CHECKPOINTS.size() - 1)]
	return at + Vector3(SPAWN_OFFSETS[slot % SPAWN_OFFSETS.size()],
		MayoPlayer.CAPSULE_HEIGHT * 0.5, 0.0)


## 그 자리가 속한 마당. 무대 밖이면 가까운 쪽 끝의 마당.
static func yard_at(at: Vector3) -> int:
	for index in YARDS.size():
		if at.z > float(YARDS[index][1]):
			return index
	return YARDS.size() - 1


## 몸이 설 수 있는 열린 바닥인가. 소품은 벽에 붙어 있으므로 벽과 막아 둔 곳만 본다.
static func can_stand(at: Vector3) -> bool:
	var yard: Array = YARDS[yard_at(at)]
	if at.z > float(YARDS[0][0]) - 1.0 or at.z < float(YARDS.back()[1]) + 1.0:
		return false
	if at.z < BLOCK_FRONT + 0.8 and at.z > BLOCK_BACK - 0.8:
		return absf(at.x) <= HALF_GAP
	if at.z < STEP_FRONT + 0.8 and at.z > DECK_BACK - 0.8:
		return false
	return absf(at.x) <= float(yard[2]) - 1.0


## 몸이 발판 높이에 올라섰는가. `at`은 몸의 가운데다.
static func on_deck(at: Vector3) -> bool:
	return at.z < DECK_FRONT and at.y - MayoPlayer.CAPSULE_HEIGHT * 0.5 > DECK_HIGH - 0.1


## 틈 건너편에 닿았는가. 발판이 마당을 다 막고 있어서 이보다 뒤에는 건너온 사람만 있다.
static func is_across(at: Vector3) -> bool:
	return at.z < GAP_FAR


## 발판 사이 틈의 위나 안.
static func is_over_gap(at: Vector3) -> bool:
	return at.z < GAP_NEAR and at.z > GAP_FAR


## 틈에 떨어져 있는가. 되돌아 올라가는 상자를 딛고 선 것도 아직 떨어져 있는 것이다.
static func in_gap(at: Vector3) -> bool:
	return is_over_gap(at) and at.y - MayoPlayer.CAPSULE_HEIGHT * 0.5 < DECK_HIGH - 0.5


## 햄버거는 팔다리마다 따로 된 충돌체라서 비스듬히 미끄러지면 좁은 틈에 들어가 버린다. 상자가
## 부서지기 전까지는 몸 중심을 틈 앞에 붙잡아 둔다. 사람과 토스트는 평소 충돌 그대로다.
static func constrain_bruiser(at: Vector3, _previous: Vector3, radius: float) -> Vector3:
	at.z = maxf(at.z, BLOCK_FRONT + radius)
	return at


## 벽에 등을 댄 매대 하나. `_create_stall`과 `_add_refill_station`이 읽는 모양이다.
static func stall_box(yard: int, side: float, z: float) -> Dictionary:
	return {"position": Vector3(side * (float(YARDS[yard][2]) - BAY * 0.5 - 0.02), 2.8, z),
		"size": Vector3(BAY, 5.6, BAY), "facing": Vector3(-side, 0.0, 0.0), "bays": 1}


static func station_box(index: int) -> Dictionary:
	var entry: Array = STATIONS[index]
	return stall_box(entry[1], entry[2], entry[3])


static func station_yard(index: int) -> int:
	return STATIONS[index][1]


static func station_sauce(index: int) -> int:
	return STATIONS[index][4]


static func ring_position(index: int) -> Vector3:
	var angle := deg_to_rad(float(RING_DEGREES[index % RING_DEGREES.size()]))
	return TARGET_KETCHUP + Vector3(sin(angle), 0.0, cos(angle)) * RING_RADIUS


## 토스터의 몇 번째 구멍에서 나오는가. 높이는 토스터 윗면이다.
static func toaster_slot(toaster: int, slot: int) -> Vector3:
	var at: Vector3 = TOASTERS[toaster][0]
	var across := _toaster_basis(toaster).x
	return at + across * (-0.85 if slot % 2 == 0 else 0.85) + Vector3.UP * (TOASTER_SIZE.y + 0.1)


static func _toaster_basis(toaster: int) -> Basis:
	var at: Vector3 = TOASTERS[toaster][0]
	var toward: Vector3 = TOASTERS[toaster][1] - at
	return Basis(Vector3.UP, atan2(toward.x, toward.z))


# ---------------------------------------------------------------------------
# 짓기. 모든 화면이 같은 순서로 부르므로 `_walls` 번호도 같다.
# ---------------------------------------------------------------------------

func _init() -> void:
	name = "TutorialCourse"


func build(new_world: Node3D) -> void:
	world = new_world
	_build_walls()
	_build_passages()
	_build_stalls()
	_build_decks()
	_build_toasters()
	_build_container()
	_build_barricade()
	_build_farewell()
	_build_guards()
	_build_doctor()
	_dress()
	_finish_garlands()


func _wall(part: String, at: Vector3, size: Vector3, color: Color,
		drawn := true, paint_only := false) -> ContaminableObject:
	world._create_wall(part, at, size, color, drawn, paint_only)
	return world._walls.back()


func _build_walls() -> void:
	for index in YARDS.size():
		var yard: Array = YARDS[index]
		var front: float = yard[0]
		var back: float = yard[1]
		var x: float = float(yard[2]) + WALL_THICK * 0.5
		for side in [-1.0, 1.0]:
			if index == Yard.SHAKE and side < 0.0:
				_build_window(-x, yard)
				continue
			var at := Vector3(side * x, WALL_HEIGHT * 0.5, (front + back) * 0.5)
			var wall := _wall("YardWall%d%s" % [index, "L" if side < 0.0 else "R"], at,
				Vector3(WALL_THICK, WALL_HEIGHT, front - back), yard[3])
			_trim(wall, yard[4])
	var first: Array = YARDS[0]
	var last: Array = YARDS.back()
	_trim(_wall("StartWall", Vector3(0.0, WALL_HEIGHT * 0.5, float(first[0])),
		Vector3(float(first[2]) * 2.0 + WALL_THICK * 2.0, WALL_HEIGHT, WALL_THICK), first[3]), first[4])
	_trim(_wall("EndWall", Vector3(0.0, WALL_HEIGHT * 0.5, float(last[1])),
		Vector3(float(last[2]) * 2.0 + WALL_THICK * 2.0, WALL_HEIGHT, WALL_THICK), last[3]), last[4])


## 흔들어 쏘기 마당의 왼쪽 벽: 창을 낸 벽과, 그 너머 허수아비가 선 칸.
func _build_window(x: float, yard: Array) -> void:
	var front: float = yard[0]
	var back: float = yard[1]
	var color: Color = yard[3]
	var near := WINDOW_Z + WINDOW_WIDTH * 0.5
	var far := WINDOW_Z - WINDOW_WIDTH * 0.5
	_trim(_wall("WindowWallNear", Vector3(x, WALL_HEIGHT * 0.5, (front + near) * 0.5),
		Vector3(WALL_THICK, WALL_HEIGHT, front - near), color), yard[4])
	_trim(_wall("WindowWallFar", Vector3(x, WALL_HEIGHT * 0.5, (far + back) * 0.5),
		Vector3(WALL_THICK, WALL_HEIGHT, far - back), color), yard[4])
	_trim(_wall("WindowSill", Vector3(x, WINDOW_LOW * 0.5, WINDOW_Z),
		Vector3(WALL_THICK, WINDOW_LOW, WINDOW_WIDTH), color), yard[4], false, true)
	_trim(_wall("WindowHead", Vector3(x, (WINDOW_HIGH + WALL_HEIGHT) * 0.5, WINDOW_Z),
		Vector3(WALL_THICK, WALL_HEIGHT - WINDOW_HIGH, WINDOW_WIDTH), color), yard[4], true, false)
	var alcove := Color("3d3a5c")
	var depth := x - ALCOVE_BACK
	var middle := (x + ALCOVE_BACK) * 0.5
	_wall("AlcoveBack", Vector3(ALCOVE_BACK - WALL_THICK * 0.5, WALL_HEIGHT * 0.5, WINDOW_Z),
		Vector3(WALL_THICK, WALL_HEIGHT, ALCOVE_HALF * 2.0 + WALL_THICK * 2.0), alcove)
	for side in [-1.0, 1.0]:
		_wall("AlcoveSide%s" % ("N" if side < 0.0 else "S"), Vector3(middle, WALL_HEIGHT * 0.5,
			WINDOW_Z + side * (ALCOVE_HALF + WALL_THICK * 0.5)),
			Vector3(depth, WALL_HEIGHT, WALL_THICK), alcove)
	# 창틀과 차양.
	var frame := _toon(WOOD)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(x, (WINDOW_LOW + WINDOW_HIGH) * 0.5, WINDOW_Z + side * WINDOW_WIDTH * 0.5),
			Vector3(WALL_THICK + 0.16, WINDOW_HIGH - WINDOW_LOW + 0.3, 0.18), frame)
	for y in [WINDOW_LOW, WINDOW_HIGH]:
		_box(self, Vector3(x, y, WINDOW_Z), Vector3(WALL_THICK + 0.2, 0.16, WINDOW_WIDTH + 0.3), frame)
	for stripe in 7:
		var awning := _box(self, Vector3(x + 0.85, WINDOW_HIGH + 0.52,
			WINDOW_Z + (float(stripe) - 3.0) * WINDOW_WIDTH / 7.0),
			Vector3(1.25, 0.07, WINDOW_WIDTH / 7.0), _toon(Color("ff9fb2") if stripe % 2 == 0 else CREAM))
		awning.rotation.z = deg_to_rad(-24.0)


func _build_passages() -> void:
	for index in PASSAGES.size():
		var passage: Array = PASSAGES[index]
		var z: float = passage[0]
		var open: float = passage[1]
		var before: Array = YARDS[index if index < Yard.EXAM - 1 else Yard.EXAM]
		var after: Array = YARDS[index + 1 if index < Yard.EXAM - 1 else Yard.FAREWELL]
		var half := maxf(float(before[2]), float(after[2])) + WALL_THICK
		var color: Color = before[3]
		for side in [-1.0, 1.0]:
			var width := half - open * 0.5
			_trim(_wall("Passage%d%s" % [index, "L" if side < 0.0 else "R"],
				Vector3(side * (open * 0.5 + width * 0.5), WALL_HEIGHT * 0.5, z),
				Vector3(width, WALL_HEIGHT, WALL_THICK), color), before[4])
		_wall("PassageHead%d" % index, Vector3(0.0, (GATE_HEIGHT + WALL_HEIGHT) * 0.5, z),
			Vector3(open, WALL_HEIGHT - GATE_HEIGHT, WALL_THICK), color)
		var face := z + WALL_THICK * 0.5
		_sign(str(passage[3]), Vector3(0.0, 4.5 if index == Yard.ALLEY else 4.62, face + 0.16), 0.0,
			Vector2(open - 0.3 if index == Yard.ALLEY else open + 1.4, 0.95), after[4], INK, 0.0105)
		if bool(passage[2]):
			_build_gate(z, open, after[4])


## 벽 앞을 미끄러지는 두 짝 헛간문.
func _build_gate(z: float, open: float, color: Color) -> void:
	var index := _gates.size()
	var leaf_size := Vector3(open * 0.5 + 0.2, GATE_HEIGHT + 0.05, 0.2)
	var at_z := z + WALL_THICK * 0.5 + 0.18
	var leaves: Array[ContaminableObject] = []
	var closed: Array[Vector3] = []
	var opened: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		var at := Vector3(side * leaf_size.x * 0.5, leaf_size.y * 0.5, at_z)
		var leaf := _wall("Gate%d%s" % [index, "L" if side < 0.0 else "R"], at, leaf_size, WOOD)
		_frame(leaf, leaf_size, WOOD_DARK, 0.16)
		# 헛간문의 빗살과 손잡이.
		var brace := _box(leaf, Vector3(0.0, 0.0, 0.12),
			Vector3(0.16, Vector2(leaf_size.x, leaf_size.y).length() - 0.3, 0.05), _toon(WOOD_DARK))
		brace.rotation.z = atan2(leaf_size.x, leaf_size.y) * side
		_box(leaf, Vector3(-side * (leaf_size.x * 0.5 - 0.32), -0.2, 0.17), Vector3(0.1, 0.6, 0.12), _toon(METAL))
		for hook in [-0.3, 0.3]:
			_box(leaf, Vector3(hook * leaf_size.x, leaf_size.y * 0.5 + 0.05, 0.02), Vector3(0.1, 0.34, 0.1), _toon(METAL))
		leaves.append(leaf)
		closed.append(at)
		opened.append(at + Vector3(side * (leaf_size.x - 0.05), 0.0, 0.0))
	_box(self, Vector3(0.0, GATE_HEIGHT + 0.2, at_z), Vector3(open * 2.0 + 1.0, 0.12, 0.14), _toon(METAL))
	var lamp_material := _toon_own(LAMP_RED, 0.9)
	for side in [-1.0, 1.0]:
		var lamp := _ball(self, Vector3(side * (open * 0.5 + 1.05), 4.62, z + WALL_THICK * 0.5 + 0.22), 0.2, lamp_material)
		lamp.name = "GateLamp%d%s" % [index, "L" if side < 0.0 else "R"]
	_gates.append({"leaves": leaves, "closed": closed, "opened": opened, "lamp": lamp_material,
		"amount": 0.0, "wanted": 0.0, "color": color})


func _build_stalls() -> void:
	for index in STATIONS.size():
		var box := station_box(index)
		world._create_stall(STATIONS[index][0], box, STATIONS[index][5], false)
		world._add_refill_station(box, station_sauce(index))
		_dress_station(box, station_sauce(index))


## 매대가 어떤 소스를 주는지 멀리서도 알아보게 큰 병과 간판을 올린다.
func _dress_station(box: Dictionary, sauce: int) -> void:
	var facing: Vector3 = box["facing"]
	var tint: Color = world.SAUCE_TINTS[world.STATION_SAUCES[sauce]]
	var across := Vector3(facing.z, 0.0, -facing.x)
	var yaw := atan2(facing.x, facing.z)
	var ground: Vector3 = box["position"] * Vector3(1.0, 0.0, 1.0)
	_big_bottle(ground + facing * (BAY - COUNTER_DEEP) * 0.5 + across * BAY * 0.31 + Vector3.UP * COUNTER_HIGH,
		1.7, yaw, tint)
	_sign(world.SAUCE_NAMES[sauce], ground + facing * (BAY * 0.5 + 0.2) + Vector3.UP * (STALL_EAVES - 0.5), yaw,
		Vector2(3.6, 0.95), tint, CREAM if sauce == 2 else INK, 0.0125)


func _big_bottle(at: Vector3, height: float, yaw: float, tint: Color) -> Node3D:
	var tube := world.SAUCE_TUBE_SCENE.instantiate() as Node3D
	tube.name = "BigBottle"
	tube.position = at
	tube.scale = Vector3.ONE * (height / 1.2)
	tube.rotation.y = yaw
	add_child(tube)
	var contents := tube.find_child("*SauceFill*", true, false) as MeshInstance3D
	if contents != null:
		contents.material_override = _toon(tint)
	return tube


## 딛고 오르는 상자 줄, 앞 발판, 틈, 건너편 발판. 모두 마당 너비를 다 채워서 돌아갈 길이 없다.
func _build_decks() -> void:
	var half: float = YARDS[Yard.WARMUP][2]
	var count := 9
	var width := half * 2.0 / float(count)
	for column in count:
		_crate("JumpStep%d" % column, Vector3(-half + width * (float(column) + 0.5), STEP_HIGH * 0.5, (STEP_FRONT + DECK_FRONT) * 0.5),
			Vector3(width, STEP_HIGH, STEP_FRONT - DECK_FRONT), WOOD if column % 2 == 0 else Color("c9935c"))
	_sign("1교시 · 몸풀기", Vector3(0.0, (STEP_HIGH + DECK_HIGH) * 0.5, DECK_FRONT + 0.1), 0.0, Vector2(4.6, 0.8), YARDS[Yard.WARMUP][4], INK, 0.0105)
	_build_deck("DeckNear", DECK_FRONT, GAP_NEAR)
	_build_deck("DeckFar", GAP_FAR, DECK_BACK)
	for side in [-1.0, 1.0]:
		_crate("PitStep%s" % ("L" if side < 0.0 else "R"), Vector3(side * PIT_STEP.x, STEP_HIGH * 0.5, PIT_STEP.z),
			PIT_STEP_SIZE, Color("c9935c"))
	# 바닥에 하늘을 그려 놓았다. 흰 구름은 마요네즈로 보이므로 파란색으로만 그린다.
	var middle := (GAP_NEAR + GAP_FAR) * 0.5
	var wide := GAP_NEAR - GAP_FAR
	_box(self, Vector3(0.0, 0.012, middle), Vector3(half * 2.0, 0.02, wide), _toon(Color("3f6f9c")))
	for cloud in [Vector3(-6.4, 0.0, 1.1), Vector3(-1.2, 0.0, -1.3), Vector3(3.6, 0.0, 1.3), Vector3(7.2, 0.0, -1.2)]:
		for puff in [Vector3(-0.85, 0.0, 0.1), Vector3(0.0, 0.0, -0.2), Vector3(0.9, 0.0, 0.12)]:
			_rod(self, Vector3(0.0, 0.026, middle) + cloud + puff, 0.62 if puff.x != 0.0 else 0.85, 0.016, _toon(Color("6f9fc6")))
	_sign("천 길 낭떠러지\n(예산 부족으로 2m)", Vector3(-2.6, 1.12, GAP_FAR + 0.1), 0.0, Vector2(4.6, 1.5), CREAM, Color("b3261e"), 0.0088)
	_plank = _crate("GapPlank", Vector3(0.0, DECK_HIGH - 0.1, middle), Vector3(PLANK_WIDE, 0.2, wide), Color("c9935c"))
	_place_plank(false)


## 발판 하나. 널빤지 금은 달리는 쪽으로 긋고, 틈을 보는 끝에는 노랗고 검은 띠를 두른다.
func _build_deck(part: String, front: float, back: float) -> void:
	var half: float = YARDS[Yard.WARMUP][2]
	_crate(part, Vector3(0.0, DECK_HIGH * 0.5, (front + back) * 0.5), Vector3(half * 2.0, DECK_HIGH, front - back), Color("a9764a"))
	var seam := BoxMesh.new()
	seam.material = _toon(WOOD_DARK)
	var seams: Array = []
	var x := -half + 1.1
	while x < half - 0.5:
		seams.append([Transform3D(Basis.from_scale(Vector3(0.05, 0.012, front - back - 0.2)),
			Vector3(x, DECK_HIGH + 0.018, (front + back) * 0.5)), Color.WHITE])
		x += 1.1
	_scatter(part + "Seams", seam, seams, false)
	var edge := back + 0.28 if is_equal_approx(back, GAP_NEAR) else front - 0.28
	for color in 2:
		var stripe := BoxMesh.new()
		stripe.material = _toon(Color("f2c14e") if color == 0 else INK)
		var stripes: Array = []
		for step in 20:
			if step % 2 == color:
				stripes.append([Transform3D(Basis.from_scale(Vector3(1.1, 0.016, 0.5)),
					Vector3(-half + 1.1 * (float(step) + 0.5), DECK_HIGH + 0.024, edge)), Color.WHITE])
		_scatter("%sStripes%d" % [part, color], stripe, stripes, false)


func _build_toasters() -> void:
	for index in TOASTERS.size():
		var at: Vector3 = TOASTERS[index][0]
		var turn := _toaster_basis(index)
		# 소스는 토스터를 감싼 상자에 묻고, 보이는 모양은 아래에서 따로 만든다.
		var body := _wall("Toaster%d" % index, at + Vector3.UP * TOASTER_SIZE.y * 0.5,
			TOASTER_SIZE, Color("7fcdbb"), true, true)
		body.basis = turn
		var root := Node3D.new()
		root.name = "ToasterVisual%d" % index
		root.transform = Transform3D(turn, at)
		add_child(root)
		var shell := _toon(Color("7fcdbb"))
		var chrome := _toon(CHROME)
		var dark := _toon(Color("26323a"))
		var size := TOASTER_SIZE
		_box(root, Vector3(0.0, 0.95, 0.0), Vector3(size.x - 0.02, 1.5, size.z - 0.02), shell)
		_box(root, Vector3(0.0, 1.87, 0.0), Vector3(size.x - 0.02, 0.44, size.z - 0.88), shell)
		for side in [-1.0, 1.0]:
			var edge := _rod(root, Vector3(0.0, 1.66, side * (size.z * 0.5 - 0.44)), 0.43, size.x - 0.03, shell)
			edge.rotation.z = PI * 0.5
		for end in [-1.0, 1.0]:
			_box(root, Vector3(end * (size.x * 0.5 + 0.01), 0.98, 0.0), Vector3(0.05, 1.3, size.z * 0.66), chrome)
		_box(root, Vector3(0.0, 0.14, 0.0), Vector3(size.x - 0.3, 0.24, size.z - 0.3), dark)
		_box(root, Vector3(0.0, 0.5, size.z * 0.5 + 0.01), Vector3(size.x - 0.5, 0.1, 0.04), chrome)
		# 빵 구멍. 구워지는 동안 안쪽이 달아오른다.
		var heat := _toon_own(Color("3a2420"), 0.0)
		for hole in [-1.0, 1.0]:
			_box(root, Vector3(hole * 0.85, 2.095, 0.0), Vector3(1.5, 0.03, 0.5), heat)
		# 레버: 구울 때 내려간다.
		_box(root, Vector3(size.x * 0.5 + 0.05, 1.15, 0.0), Vector3(0.04, 1.1, 0.14), dark)
		var lever := _box(root, Vector3(size.x * 0.5 + 0.2, 1.6, 0.0), Vector3(0.3, 0.16, 0.5), _toon(Color("e8604c")))
		var dial := _rod(root, Vector3(1.35, 0.95, size.z * 0.5 + 0.06), 0.2, 0.12, _toon(CREAM))
		dial.rotation.x = PI * 0.5
		_box(root, Vector3(1.35, 1.03, size.z * 0.5 + 0.13), Vector3(0.05, 0.16, 0.03), dark)
		_label("박사 특제\n대왕 토스터", Transform3D(Basis.IDENTITY,
			Vector3(-0.35, 1.0, size.z * 0.5 + 0.03)), 0.0062, INK, CREAM, root)
		var slices: Array[MeshInstance3D] = []
		for hole in [-1.0, 1.0]:
			var slice := _box(root, Vector3(hole * 0.85, 2.2, 0.0), Vector3(1.15, 0.9, 0.24), _toon(Color("a8642f")))
			slice.hide()
			slices.append(slice)
		_toasters.append({"root": root, "heat": heat, "lever": lever, "slices": slices,
			"cooking": false, "cook": 0.0, "pop": 0.0})


func _build_container() -> void:
	var at := CONTAINER_AT
	var size := CONTAINER_SIZE
	var color := Color("b5523f")
	var front := at.x - size.x * 0.5
	var thick := 0.22
	_container_shell.append(_wall("ContainerBack", at + Vector3(size.x * 0.5 - thick * 0.5, size.y * 0.5, 0.0),
		Vector3(thick, size.y, size.z), color))
	for side in [-1.0, 1.0]:
		_container_shell.append(_wall("ContainerSide%s" % ("N" if side < 0.0 else "S"),
			at + Vector3(0.0, size.y * 0.5, side * (size.z - thick) * 0.5), Vector3(size.x - thick * 2.0, size.y, thick), color))
	_container_shell.append(_wall("ContainerRoof", at + Vector3(0.0, size.y + thick * 0.5, 0.0),
		Vector3(size.x, thick, size.z), color.darkened(0.12)))
	var cheek := (size.z - CONTAINER_DOOR.x) * 0.5
	for side in [-1.0, 1.0]:
		_container_shell.append(_wall("ContainerCheek%s" % ("N" if side < 0.0 else "S"),
			Vector3(front + thick * 0.5, size.y * 0.5, at.z + side * (size.z - cheek) * 0.5), Vector3(thick, size.y, cheek), color))
	_container_shell.append(_wall("ContainerHead", Vector3(front + thick * 0.5, (CONTAINER_DOOR.y + size.y) * 0.5, at.z),
		Vector3(thick, size.y - CONTAINER_DOOR.y, CONTAINER_DOOR.x), color))
	# 주름진 철판. 문이 없는 면에만 붙인다.
	var rib := _toon(color.darkened(0.22))
	for shell in _container_shell:
		if shell.name.begins_with("ContainerCheek"):
			for step in [-0.35, 0.0, 0.35]:
				_box(shell, Vector3(-thick * 0.5 - 0.03, 0.0, step), Vector3(0.06, size.y, 0.12), rib)
		elif shell.name.begins_with("ContainerSide"):
			var out := -1.0 if shell.name.ends_with("N") else 1.0
			for step in 9:
				_box(shell, Vector3((float(step) - 4.0) * 0.5, 0.0, out * (thick * 0.5 + 0.03)), Vector3(0.14, size.y, 0.06), rib)
		_container_homes.append(shell.position)
	_container_door = _wall("ContainerDoor", Vector3(front + thick * 0.5 - 0.02, CONTAINER_DOOR.y * 0.5, at.z),
		Vector3(0.18, CONTAINER_DOOR.y, CONTAINER_DOOR.x), color.lightened(0.08))
	_container_homes.append(_container_door.position)
	var bar := _toon(Color("d7dde0"))
	for z in [-2.1, -0.5, 0.5, 2.1]:
		_box(_container_door, Vector3(-0.14, 0.0, z), Vector3(0.07, CONTAINER_DOOR.y - 0.2, 0.07), bar)
	_box(_container_door, Vector3(-0.1, 0.0, 0.0), Vector3(0.03, CONTAINER_DOOR.y, 0.06), rib)
	_sign("작년 재고\n열지 마시오", Vector3(-0.17, 0.35, 0.0), -PI * 0.5, Vector2(3.0, 1.35), Color("ffe08a"), Color("b3261e"), 0.0088, _container_door)
	for stripe in 10:
		_box(_container_door, Vector3(-0.1, -CONTAINER_DOOR.y * 0.5 + 0.18, (float(stripe) - 4.5) * CONTAINER_DOOR.x / 10.0),
			Vector3(0.04, 0.3, CONTAINER_DOOR.x / 10.0), _toon(Color("f2c14e") if stripe % 2 == 0 else INK))
	_label("냉동식품 · 유통기한: 작년", Transform3D(Basis(Vector3.UP, -PI * 0.5),
		Vector3(front - 0.03, size.y - 0.2, at.z)), 0.0068, CREAM, INK)


## 가운데 틈만 남기고 막은 곳: 왼쪽은 고장 난 푸드트럭, 오른쪽은 햄버거가 부수고 나오는 상자.
func _build_barricade() -> void:
	var depth := BLOCK_FRONT - BLOCK_BACK
	var z := (BLOCK_FRONT + BLOCK_BACK) * 0.5
	var half: float = YARDS[Yard.EXAM][2]
	var truck_wide := 9.28
	var truck_left := -HALF_GAP - truck_wide
	_wall("BarricadeTruck", Vector3(-HALF_GAP - truck_wide * 0.5, 2.6, z),
		Vector3(truck_wide, 5.2, depth), Color("3f7f86"), true, true)
	var truck := world.FOOD_TRUCK_SCENE.instantiate() as Node3D
	truck.name = "BrokenTruck"
	truck.position = Vector3(-HALF_GAP - truck_wide * 0.5, 0.0, z)
	truck.scale = Vector3(1.45, 1.45, depth / 4.267)
	world._apply_festival_prop_materials(truck)
	add_child(truck)
	_sign("고장 · 견인 예정(작년부터)", Vector3(-HALF_GAP - truck_wide * 0.5, 1.15, BLOCK_FRONT + 0.14),
		0.0, Vector2(4.4, 0.7), CREAM, Color("b3261e"), 0.0076)
	var filler := half + truck_left
	_crate("BlockFillerA", Vector3(-half + filler * 0.5, 1.5, z), Vector3(filler - 0.05, 3.0, depth), WOOD)
	_crate("BlockFillerB", Vector3(-half + filler * 0.5 - 0.3, 3.7, z - 0.3), Vector3(filler - 1.1, 1.4, depth - 1.0), Color("c9935c"))
	# 부서지는 상자 셋. 부서지면 트럭과 파란 창고 사이로 몸통이 지나갈 길이 난다.
	for entry in [
		["BreakCrateA", Vector3(HALF_GAP + 1.25, 1.25, z), Vector3(2.46, 2.5, depth)],
		["BreakCrateB", Vector3(HALF_GAP + 3.75, 1.25, z), Vector3(2.46, 2.5, depth)],
		["BreakCrateC", Vector3(HALF_GAP + 2.3, 3.35, z), Vector3(2.5, 1.7, depth - 0.9)],
	]:
		var crate := _crate(entry[0], entry[1], entry[2], WOOD if entry[0] != "BreakCrateB" else Color("c9935c"))
		_breakables.append(crate)
	var shed_left := HALF_GAP + 5.0
	var shed := _wall("StorageShed", Vector3((shed_left + half) * 0.5, 1.8, z), Vector3(half - shed_left, 3.6, depth), Color("3b6ea5"))
	for step in 15:
		_box(shed, Vector3((float(step) - 7.0) * 0.52, 0.0, depth * 0.5 + 0.03), Vector3(0.14, 3.6, 0.06), _toon(Color("2f5a88")))
	_sign("야시장 창고", Vector3((shed_left + half) * 0.5, 2.6, BLOCK_FRONT + 0.12), 0.0, Vector2(3.6, 0.8), CREAM, Color("2f5a88"), 0.0098)
	# 틈 위의 간판. 양쪽 소품에 걸쳐 있다.
	_sign("기말고사", Vector3(0.0, 4.9, BLOCK_FRONT + 0.5), 0.0, Vector2(4.2, 1.0), Color("ff6b57"), CREAM, 0.0125)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(side * 1.7, 5.7, BLOCK_FRONT + 0.4), Vector3(0.07, 0.9, 0.07), _toon(METAL))


func _build_farewell() -> void:
	var table := PART_RACK + Vector3(0.0, -0.72, 0.0)
	var wide := PART_RACK_SPACING * 7.0 + 0.5
	var top := _wall("PartTable", table, Vector3(wide, 0.8, 0.9), Color("8a5f3d"))
	_frame(top, Vector3(wide, 0.8, 0.9), WOOD_DARK, 0.1)
	_sign("노즐 체험대 · 하나씩 끼워 보기", PART_RACK + Vector3(0.0, 1.95, -0.9), 0.0, Vector2(6.4, 0.75), Color("85dac0"), INK, 0.0092)
	for side in [-1.0, 1.0]:
		_box(self, PART_RACK + Vector3(side * 2.9, 0.4, -0.95), Vector3(0.1, 3.0, 0.1), _toon(WOOD_DARK))
	# 나가는 문. 걸어가면 수료증을 받는다.
	var face := float(YARDS.back()[1]) + WALL_THICK * 0.5
	var door := Vector3(EXIT_DOOR.x, 0.0, face)
	_box(self, door + Vector3(0.0, 1.6, 0.03), Vector3(2.5, 3.2, 0.08), _toon(Color("ffe9a8"), 0.75))
	for side in [-1.0, 1.0]:
		_box(self, door + Vector3(side * 1.36, 1.65, 0.1), Vector3(0.24, 3.4, 0.26), _toon(WOOD))
	_box(self, door + Vector3(0.0, 3.38, 0.1), Vector3(2.96, 0.24, 0.26), _toon(WOOD))
	_sign("퇴근하는 문", door + Vector3(0.0, 4.0, 0.14), 0.0, Vector2(3.0, 0.78), Color("85dac0"), INK, 0.0105)


## 벽 위로는 아무도 넘어가지 못하고 소스는 지나간다.
func _build_guards() -> void:
	var body := StaticBody3D.new()
	body.name = "SkyGuard"
	body.set_meta(&"sauce_pass_through", true)
	add_child(body)
	var high := GUARD_TOP - WALL_HEIGHT
	var y := WALL_HEIGHT + high * 0.5
	var blocks: Array[Array] = []
	for yard: Array in YARDS:
		for side in [-1.0, 1.0]:
			blocks.append([Vector3(side * (float(yard[2]) + WALL_THICK * 0.5), y, (float(yard[0]) + float(yard[1])) * 0.5),
				Vector3(WALL_THICK, high, float(yard[0]) - float(yard[1]))])
	for z in [float(YARDS[0][0]), float(YARDS.back()[1])] + PASSAGES.map(func(passage: Array) -> float: return passage[0]):
		blocks.append([Vector3(0.0, y, z), Vector3(30.0, high, WALL_THICK)])
	for block in blocks:
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = block[1]
		collision.shape = shape
		collision.position = block[0]
		body.add_child(collision)


## 골목의 마요네즈. 바닥 칸은 이름이 아니라 좌표로 칠하므로 모든 화면에서 같다.
func seed_floor(floor_body: FloorContamination) -> void:
	var half: float = YARDS[Yard.ALLEY][2]
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xA0A0
	var step := 0.2
	for row in int(ceil((SPILL_FRONT - SPILL_BACK) / step)) + 1:
		for column in int(ceil(half * 2.0 / step)) + 1:
			var at := Vector3(-half + float(column) * step, 0.0, SPILL_BACK + float(row) * step)
			for layer in floor_body.slip_thickness:
				floor_body.paint_mayo(at, 910000 + layer)
	# 흘러넘친 가장자리. 얇아서 미끄럽지는 않다.
	for drop in 70:
		var front := drop % 2 == 0
		var reach := rng.randf_range(0.0, 1.5)
		var at := Vector3(rng.randf_range(-half, half) * (1.0 - reach * 0.3), 0.0,
			SPILL_FRONT + reach if front else SPILL_BACK - reach * 0.5)
		floor_body.paint_mayo(at, 910000)
	for layer in floor_body.slip_thickness:
		floor_body.grid._coats.erase(910000 + layer)


# ---------------------------------------------------------------------------
# 움직이는 것들. 전부 단계에서 나오므로 화면마다 따로 돌려도 같은 모습이 된다.
# ---------------------------------------------------------------------------

func set_gate(index: int, open: bool, instant := false) -> void:
	if index < 0 or index >= _gates.size():
		return
	var gate := _gates[index]
	var wanted := 1.0 if open else 0.0
	if gate.wanted == wanted and not instant:
		return
	gate.wanted = wanted
	(gate.lamp as ShaderMaterial).set_shader_parameter("albedo", LAMP_GREEN if open else LAMP_RED)
	if instant:
		gate.amount = wanted
		_place_gate(gate)


func gate_is_open(index: int) -> bool:
	return index >= 0 and index < _gates.size() and float(_gates[index].amount) > 0.95


func _place_gate(gate: Dictionary) -> void:
	var eased := smoothstep(0.0, 1.0, float(gate.amount))
	for side in gate.leaves.size():
		(gate.leaves[side] as Node3D).position = (gate.closed[side] as Vector3).lerp(gate.opened[side], eased)


func cook_toast(toaster: int, cooking: bool) -> void:
	if toaster < 0 or toaster >= _toasters.size():
		return
	var entry := _toasters[toaster]
	if entry.cooking == cooking:
		return
	entry.cooking = cooking
	entry.cook = 0.0


## 토스트 하나가 이 자리에서 튀어나왔다. 가장 가까운 토스터가 덜컹인다.
func pop_toast(at: Vector3) -> void:
	var nearest := -1
	for index in TOASTERS.size():
		if nearest < 0 or at.distance_squared_to(TOASTERS[index][0]) < at.distance_squared_to(TOASTERS[nearest][0]):
			nearest = index
	_toasters[nearest].pop = 0.45
	cook_toast(nearest, false)


func rumble() -> void:
	_rumble_left = 0.55


func set_container_open(open: bool, instant := false) -> void:
	if _container_open == open and not instant:
		return
	_container_open = open
	_container_fall = (1.0 if open else 0.0) if instant or not open else 0.0
	_container_door.collision_layer = 0 if open else 1
	_place_container_door()


func _place_container_door() -> void:
	var home: Vector3 = _container_homes.back()
	# 쿵 하고 넘어간다: 처음에는 천천히, 끝에서 빠르게.
	var angle := PI * 0.5 * _container_fall * _container_fall
	var half := CONTAINER_DOOR.y * 0.5
	var hinge := Vector3(home.x, 0.1, home.z)
	_container_door.rotation.z = angle
	_container_door.position = hinge + Vector3(-sin(angle) * half, cos(angle) * half, 0.0)
	if _container_fall <= 0.0:
		_container_door.position = home


func set_barricade_broken(broken: bool, instant := false) -> void:
	if _barricade_broken == broken:
		return
	_barricade_broken = broken
	for crate in _breakables:
		crate.visible = not broken
		crate.collision_layer = 0 if broken else 1
		for shape in crate.find_children("*", "CollisionShape3D", true, false):
			(shape as CollisionShape3D).disabled = broken
	if broken and not instant:
		_throw_debris()


func barricade_is_broken() -> bool:
	return _barricade_broken


## 틈에 널빤지를 놓거나 치운다. 널빤지는 사람 키보다 낮게 걸리므로, 그 아래에 사람이 있으면 비켜날
## 때까지 기다렸다가 놓는다.
func set_plank(down: bool) -> void:
	_plank_wanted = down
	_settle_plank()


func plank_is_down() -> bool:
	return _plank_down


func _settle_plank() -> void:
	if _plank_down == _plank_wanted or _plank_wanted and _someone_under_plank():
		return
	_place_plank(_plank_wanted)
	if _plank_down:
		plank_laid.emit()


func _someone_under_plank() -> bool:
	for shooter in world._shooters.values():
		var at: Vector3 = shooter.player.global_position
		if is_over_gap(at) and absf(at.x) < PLANK_WIDE * 0.5 + MayoPlayer.CAPSULE_RADIUS + 0.1 \
				and at.y - MayoPlayer.CAPSULE_HEIGHT * 0.5 < DECK_HIGH:
			return true
	return false


func _place_plank(down: bool) -> void:
	_plank_down = down
	_plank.visible = down
	_plank.collision_layer = 1 if down else 0
	for shape in _plank.find_children("*", "CollisionShape3D", true, false):
		(shape as CollisionShape3D).disabled = not down


## 햄버거가 틈에 박혔다.
func play_impact() -> void:
	_impact_left = 0.7


func _throw_debris() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB0B
	for crate in _breakables:
		for piece in 13:
			var size := Vector3(rng.randf_range(0.5, 1.5), 0.09, rng.randf_range(0.16, 0.34))
			var plank := _box(self, crate.position + Vector3(rng.randf_range(-1.0, 1.0),
				rng.randf_range(-0.9, 0.9), rng.randf_range(-1.3, 1.3)), size, _toon(WOOD if piece % 2 == 0 else WOOD_DARK))
			plank.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
			_debris.append({"node": plank, "age": 0.0,
				"velocity": Vector3(rng.randf_range(-4.0, 5.0), rng.randf_range(3.0, 8.5), rng.randf_range(-9.0, -2.0)),
				"spin": Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0))})


func move_doctor(spot: int, instant := false) -> void:
	_doctor_wanted = spot
	if instant:
		_doctor_spot = spot
		_doctor_scale = 1.0 if spot >= 0 else 0.0
		if spot >= 0:
			_doctor.position = SPOTS[spot]


## 놀랐을 때 홀로그램이 계속 지지직거린다.
func set_doctor_alarmed(alarmed: bool) -> void:
	for material in _doctor_materials:
		material.set_shader_parameter("glitch_period", 0.9 if alarmed else 5.0)


## 수업 없이 무대만 쓰는 경우(검사용 월드): 문은 모두 열어 둔다.
func open_everything() -> void:
	for index in _gates.size():
		set_gate(index, true, true)
	set_plank(true)


func _physics_process(delta: float) -> void:
	_settle_plank()
	for gate in _gates:
		if gate.amount != gate.wanted:
			gate.amount = move_toward(float(gate.amount), float(gate.wanted), delta / 1.1)
			_place_gate(gate)


func _process(delta: float) -> void:
	_clock += delta
	_animate_toasters(delta)
	_animate_container(delta)
	_animate_debris(delta)
	_animate_doctor(delta)
	if _wheel != null:
		_wheel.rotation.z += delta * 0.05
	if _impact_left > 0.0:
		_impact_left = maxf(_impact_left - delta, 0.0)
		for crate in _breakables:
			crate.rotation.z = sin(_impact_left * 38.0) * _impact_left * 0.07


func _animate_toasters(delta: float) -> void:
	for entry in _toasters:
		var active: bool = entry.cooking or float(entry.pop) > 0.0 or float(entry.cook) > 0.0
		if not active:
			continue
		entry.pop = maxf(float(entry.pop) - delta, 0.0)
		entry.cook = minf(float(entry.cook) + delta / 1.3, 1.0) if entry.cooking \
			else maxf(float(entry.cook) - delta * 3.0, 0.0)
		var cook: float = entry.cook
		var heat := entry.heat as ShaderMaterial
		heat.set_shader_parameter("albedo", Color("3a2420").lerp(Color("ff6a2a"), cook))
		heat.set_shader_parameter("glow", cook * 1.6)
		(entry.lever as Node3D).position.y = lerpf(1.6, 0.75, smoothstep(0.0, 0.35, cook))
		for slice: MeshInstance3D in entry.slices:
			slice.visible = entry.cooking
			slice.position.y = lerpf(2.25, 1.75, smoothstep(0.0, 0.3, cook))
		var root := entry.root as Node3D
		var shake := (0.02 * cook if entry.cooking else 0.0) + float(entry.pop) * 0.16
		root.rotation.z = sin(_clock * 43.0) * shake
		root.scale.y = 1.0 + sin(float(entry.pop) * 26.0) * float(entry.pop) * 0.25


func _animate_container(delta: float) -> void:
	if _container_open and _container_fall < 1.0:
		_container_fall = minf(_container_fall + delta / 0.42, 1.0)
		_place_container_door()
	if _rumble_left <= 0.0:
		return
	_rumble_left = maxf(_rumble_left - delta, 0.0)
	var shove := Vector3(sin(_clock * 71.0), absf(sin(_clock * 53.0)) * 0.6, cos(_clock * 64.0)) * _rumble_left * 0.13
	for index in _container_shell.size():
		_container_shell[index].position = _container_homes[index] + shove
	if not _container_open:
		_container_door.position = _container_homes.back() + shove * 1.7


func _animate_debris(delta: float) -> void:
	for piece in _debris:
		piece.age += delta
		var node := piece.node as MeshInstance3D
		if piece.age > 6.0:
			node.queue_free()
			continue
		if node.position.y <= 0.06 and piece.velocity.y < 0.0:
			piece.velocity = piece.velocity * Vector3(0.35, -0.25, 0.35)
			piece.spin *= 0.3
			node.position.y = 0.06
			if piece.velocity.length() < 0.6:
				piece.velocity = Vector3.ZERO
				node.rotation = Vector3(0.0, node.rotation.y, 0.0)
				continue
		piece.velocity.y -= 18.0 * delta
		node.position += piece.velocity * delta
		node.rotation += piece.spin * delta
	_debris = _debris.filter(func(piece: Dictionary) -> bool: return piece.age <= 6.0)


func _animate_doctor(delta: float) -> void:
	if _doctor_spot != _doctor_wanted:
		_doctor_scale = maxf(_doctor_scale - delta * 5.0, 0.0)
		if _doctor_scale <= 0.0:
			_doctor_spot = _doctor_wanted
			if _doctor_spot >= 0:
				_doctor.position = SPOTS[_doctor_spot]
	elif _doctor_spot >= 0:
		_doctor_scale = minf(_doctor_scale + delta * 3.2, 1.0)
	_doctor.visible = _doctor_scale > 0.01
	if not _doctor.visible:
		return
	# 브라운관이 켜지듯 가로로 먼저 벌어지고 위로 선다.
	var tall := smoothstep(0.35, 1.0, _doctor_scale)
	_doctor.scale = Vector3(lerpf(0.2, 1.0, smoothstep(0.0, 0.5, _doctor_scale)), maxf(tall, 0.03), 1.0)
	_doctor_light.light_energy = 1.5 * _doctor_scale
	_doctor.position.y = (SPOTS[_doctor_spot] as Vector3).y + 0.04 * sin(_clock * 1.9)
	if world != null and world._local != null:
		var toward: Vector3 = world._local.player.global_position - _doctor.position
		_doctor.rotation.y = lerp_angle(_doctor.rotation.y, atan2(toward.x, toward.z), minf(delta * 4.0, 1.0))


# ---------------------------------------------------------------------------
# 홀로그램 박사. 치수는 사무실(maps/command.tscn)의 홀로그램과 같다.
# ---------------------------------------------------------------------------

func _build_doctor() -> void:
	for spot: Vector3 in SPOTS:
		_build_projector(spot)
	_doctor = Node3D.new()
	_doctor.name = "DoctorHologram"
	add_child(_doctor)
	var body := ShaderMaterial.new()
	body.shader = HOLOGRAM
	var bright := ShaderMaterial.new()
	bright.shader = HOLOGRAM
	bright.set_shader_parameter("tint", Color(0.75, 1.0, 1.0))
	bright.set_shader_parameter("opacity", 0.85)
	_doctor_materials = [body, bright]
	_rod(_doctor, Vector3(0.0, 1.2, 0.0), 0.34, 1.0, body)
	_box(_doctor, Vector3(0.0, 1.62, 0.0), Vector3(0.8, 0.2, 0.34), body)
	for side in [-1.0, 1.0]:
		_box(_doctor, Vector3(side * 0.47, 1.3, 0.0), Vector3(0.14, 0.7, 0.14), body)
		_ball(_doctor, Vector3(side * 0.27, 2.14, 0.0), 0.13, body)
	_ball(_doctor, Vector3(0.0, 2.02, 0.0), 0.27, body)
	_box(_doctor, Vector3(0.0, 2.04, 0.26), Vector3(0.42, 0.09, 0.05), bright)
	var beam := StandardMaterial3D.new()
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.albedo_color = Color(0.3, 0.9, 1.0, 0.16)
	var cone := CylinderMesh.new()
	cone.bottom_radius = 0.22
	cone.top_radius = 0.6
	cone.height = 0.5
	cone.radial_segments = 20
	var beam_view := MeshInstance3D.new()
	beam_view.mesh = cone
	beam_view.material_override = beam
	beam_view.position = Vector3(0.0, 0.62, 0.0)
	_doctor.add_child(beam_view)
	for view in _doctor.find_children("*", "MeshInstance3D", true, false):
		(view as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_doctor_light = OmniLight3D.new()
	_doctor_light.position = Vector3(0.0, 1.4, 0.0)
	_doctor_light.light_color = Color(0.3, 0.9, 1.0)
	_doctor_light.omni_range = 5.0
	_doctor.add_child(_doctor_light)
	_doctor.hide()


func _build_projector(at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Projector"
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.0
	shape.height = 0.36
	collision.shape = shape
	collision.position.y = 0.18
	body.add_child(collision)
	add_child(body)
	_rod(body, Vector3(0.0, 0.1, 0.0), 1.0, 0.2, _toon(METAL))
	_rod(body, Vector3(0.0, 0.26, 0.0), 0.75, 0.12, _toon(Color("566570")))
	_rod(body, Vector3(0.0, 0.345, 0.0), 0.55, 0.05, _toon(Color(0.372549, 0.901961, 1.0), 1.0))
	for x in [-0.615, 0.615]:
		for z in [-0.615, 0.615]:
			_box(body, Vector3(x, 0.3, z), Vector3(0.14, 0.24, 0.14), _toon(CHROME))


# ---------------------------------------------------------------------------
# 장식. 충돌이 없고, 아무것도 정하지 않는다.
# ---------------------------------------------------------------------------

func _dress() -> void:
	_sign("소세지 박사의 신입 요원 속성 학원", Vector3(0.0, 6.35, 34.42), 0.0, Vector2(12.4, 1.5), Color("ffcf6b"), Color("7a2f24"), 0.0165)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(side * 5.2, 5.4, 34.3), Vector3(0.18, 0.9, 0.18), _toon(METAL))
	_timetable()
	_closed_stall("ClosedStallA", stall_box(Yard.WARMUP, 1.0, 61.2), 0, "금일 휴업")
	_closed_stall("ClosedStallB", stall_box(Yard.MAYO, 1.0, 21.6), 2, "재료 도망감")
	_closed_stall("ClosedStallC", stall_box(Yard.KETCHUP, -1.0, -49.0), 0, "주인장 휴가 중")
	# 3교시에 박사가 뛰라고 할 때 속지 않을 실마리.
	_poster(Vector3(-7.9, 3.3, 34.4), 0.0, "뛰지 마시오\n(마요네즈 위에서)", Color("fff2dd"), Color("b3261e"))
	_poster(Vector3(-10.97, 2.6, 28.6), PI * 0.5, "먹는 걸로\n장난치지 맙시다\n…취소", Color("cfe8e0"), INK)
	_poster(Vector3(-10.97, 2.6, 13.0), PI * 0.5, "한 번 구운 토스트는\n두 번 물지 않는다", Color("ffe08a"), INK)
	_poster(Vector3(10.97, 2.6, -22.0), -PI * 0.5, "느리게\n더 느리게\n머스타드", Color("ffe08a"), Color("7a4f10"))
	_poster(Vector3(-10.97, 2.6, -18.0), PI * 0.5, "이번 주 급식\n월 토스트\n화 탄 토스트\n수 안 탄 토스트", CREAM, INK)
	_poster(Vector3(10.97, 2.6, -44.5), -PI * 0.5, "옷에 튀어도\n책임 안 짐", Color("ffc9b8"), Color("7a2f24"))
	_poster(Vector3(7.97, 2.6, -66.5), -PI * 0.5, "흔들수록\n세게!", Color("ffd5e0"), Color("5b3d8a"))
	_poster(Vector3(-13.97, 2.6, -98.0), PI * 0.5, "소스 아끼다\n사람 잡는다", CREAM, INK)
	_poster(Vector3(-13.97, 2.6, -118.0), PI * 0.5, "커닝 금지\n(옆에 햄버거뿐임)", Color("ffe08a"), INK)
	_poster(Vector3(-7.97, 2.6, -138.0), PI * 0.5, "축 졸업\n…아마도", Color("cfe8e0"), INK)
	for entry in [
		[Vector3(-9.9, 0.0, 63.8), 0], [Vector3(9.9, 0.0, 30.2), 1], [Vector3(-10.0, 0.0, 10.2), 2],
		[Vector3(9.9, 0.0, -28.2), 1], [Vector3(-9.9, 0.0, -8.0), 0], [Vector3(9.8, 0.0, -51.8), 2],
		[Vector3(7.0, 0.0, -70.4), 0], [Vector3(12.7, 0.0, -74.2), 1], [Vector3(12.8, 0.0, -97.6), 2],
		[Vector3(12.7, 0.0, -132.4), 0], [Vector3(6.9, 0.0, -135.8), 1],
	]:
		_clutter(entry[0], entry[1])
	_floor_marks()
	_garlands()
	_skyline()


## 교시와 과목을 줄마다 따로, 왼쪽에 맞춰 적는다. 한 덩어리로 가운데에 맞추면 긴 과목이 옆 칸을
## 덮는다. 칸 너비는 가장 긴 과목(글자 크기 56에서 295)에 맞춘 것이다.
func _timetable() -> void:
	var board := Node3D.new()
	board.name = "Timetable"
	board.position = Vector3(-10.86, 2.75, 57.1)
	board.rotation.y = PI * 0.5
	add_child(board)
	_box(board, Vector3.ZERO, Vector3(TIMETABLE_SIZE.x + 0.3, TIMETABLE_SIZE.y + 0.3, 0.12), _toon(WOOD_DARK))
	_box(board, Vector3(0.0, 0.0, 0.05), Vector3(TIMETABLE_SIZE.x, TIMETABLE_SIZE.y, 0.08), _toon(Color("2f4a42")))
	var chalk := Color("22352f")
	const PIXEL := 0.006
	const ROW := 0.5
	const FIRST_ROW := 0.33
	_label("오늘의 시간표", Transform3D(Basis.IDENTITY, Vector3(0.0, 1.08, 0.11)), 0.0088, Color("ffe08a"), chalk, board)
	_box(board, Vector3(0.0, FIRST_ROW - ROW * 1.5, 0.1), Vector3(0.03, ROW * 3.7, 0.02), _toon(Color("8fa89c")))
	for entry in [
		[-2.98, 0, "1교시", "몸풀기"], [-2.98, 1, "2교시", "마요네즈"], [-2.98, 2, "3교시", "미끄럼 골목"], [-2.98, 3, "4교시", "머스타드"],
		[0.24, 0, "5교시", "케찹"], [0.24, 1, "6교시", "흔들어 쏘기"], [0.24, 2, "7교시", "보충"], [0.24, 3, "기말고사 (비밀)", ""],
	]:
		var at := Vector3(entry[0], FIRST_ROW - ROW * float(entry[1]), 0.11)
		_label(entry[2], Transform3D(Basis.IDENTITY, at), PIXEL, Color("9fd8c4") if entry[3] != "" else Color("ff9c86"), chalk,
			board, HORIZONTAL_ALIGNMENT_LEFT)
		if entry[3] != "":
			_label(entry[3], Transform3D(Basis.IDENTITY, at + Vector3(1.04, 0.0, 0.0)), PIXEL, CREAM, chalk, board,
				HORIZONTAL_ALIGNMENT_LEFT)


func _closed_stall(stall: String, box: Dictionary, variant: int, text: String) -> void:
	var facing: Vector3 = box["facing"]
	world._create_stall(stall, box, variant, false)
	_sign(text, (box["position"] as Vector3) * Vector3(1.0, 0.0, 1.0) + facing * (BAY * 0.5 + 0.06) + Vector3.UP * 2.7,
		atan2(facing.x, facing.z), Vector2(2.9, 0.82), CREAM, Color("7a2f24"), 0.0098)


func _poster(at: Vector3, yaw: float, text: String, paper: Color, ink: Color) -> void:
	var lines := text.count("\n") + 1
	_sign(text, at, yaw, Vector2(2.5, 0.62 + 0.42 * float(lines)), paper, ink, 0.0062)


## 벽 구석에 놓는 작은 짐. 걸리지 않는 자리에만 둔다.
func _clutter(at: Vector3, kind: int) -> void:
	match kind:
		0:
			_crate("ClutterCrate", at + Vector3(0.0, 0.55, 0.0), Vector3(1.1, 1.1, 1.1), WOOD)
			_rod(self, at + Vector3(0.0, 1.36, 0.0), 0.32, 0.5, _toon(Color("e8604c")))
		1:
			for spot in [Vector3(-0.5, 0.0, 0.0), Vector3(0.45, 0.0, 0.35)]:
				_rod(self, at + spot + Vector3(0.0, 0.55, 0.0), 0.42, 1.1, _toon(Color("5b86a5")))
				for y in [0.25, 0.85]:
					_rod(self, at + spot + Vector3(0.0, y, 0.0), 0.44, 0.06, _toon(METAL))
		_:
			_crate("ClutterCrate", at + Vector3(0.0, 0.45, 0.0), Vector3(1.3, 0.9, 0.9), Color("c9935c"))
			_big_bottle(at + Vector3(0.1, 0.9, 0.0), 0.75, 0.4, Color("e8c53a"))


func _floor_marks() -> void:
	var line := _toon(Color("f4efe2"))
	# 앞 발판에서 달려 나갈 쪽.
	for z in [51.0, 49.6, 48.2]:
		_floor_arrow(Vector3(0.0, DECK_HIGH + 0.03, z), 0.0)
	# 창 앞 사선과, 케찹 허수아비 둘레의 원. 소스를 가리지 않게 가는 선으로만 그린다.
	for z in [-WINDOW_WIDTH * 0.5, WINDOW_WIDTH * 0.5]:
		_box(self, Vector3(-6.9, 0.012, WINDOW_Z + z), Vector3(1.9, 0.02, 0.09), line)
	_box(self, Vector3(-5.95, 0.012, WINDOW_Z), Vector3(0.09, 0.02, WINDOW_WIDTH), line)
	var ring := TorusMesh.new()
	ring.inner_radius = RING_RADIUS + 0.85
	ring.outer_radius = RING_RADIUS + 0.95
	ring.rings = 48
	ring.ring_segments = 4
	var circle := MeshInstance3D.new()
	circle.mesh = ring
	circle.material_override = line
	circle.scale.y = 0.2
	circle.position = TARGET_KETCHUP + Vector3.UP * 0.01
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(circle)
	for z in [32.6, 30.9, 29.2]:
		_floor_arrow(Vector3(0.0, 0.012, z), 0.0)
	for z in [-97.4, -94.6, -91.8]:
		_floor_arrow(Vector3(0.0, 0.012, z), 0.0)


func _floor_arrow(at: Vector3, yaw: float) -> void:
	for side in [-1.0, 1.0]:
		var bar := _box(self, at + Vector3(side * 0.28, 0.0, 0.0), Vector3(0.14, 0.02, 0.9), _toon(Color("f4efe2")))
		bar.rotation.y = yaw + side * deg_to_rad(38.0)


func _garlands() -> void:
	for index in YARDS.size():
		if index == Yard.ALLEY:
			continue
		var yard: Array = YARDS[index]
		# 먼 벽의 간판을 가리지 않게 마당 앞쪽에만, 벽보다 높이 건다.
		var half: float = yard[2]
		var front := BLOCK_BACK - 1.0 if index == Yard.EXAM else float(yard[0])
		# 발판 위에서 뛰는 사람의 얼굴에 걸리지 않게, 1교시 마당은 발판 앞까지만 건다.
		var length := front - DECK_FRONT if index == Yard.WARMUP else (front - float(yard[1])) * 0.78
		var count := maxi(2, int(length / 6.0))
		for step in count:
			var z := front - length * (float(step) + 0.3) / float(count)
			var lean := 1.4 if step % 2 == 0 else -1.4
			var from := Vector3(-half - 0.2, 5.75, z + lean)
			var to := Vector3(half + 0.2, 5.75, z - lean)
			for end: Vector3 in [from, to]:
				_box(self, end - Vector3.UP * 0.3, Vector3(0.12, 0.75, 0.12), _toon(METAL))
			_garland(from, to, 0.7, step % 2 == 0)


func _garland(from: Vector3, to: Vector3, sag: float, lights: bool) -> void:
	var pieces := maxi(8, int(from.distance_to(to) / 0.85))
	var last := from
	for step in range(1, pieces + 1):
		var along := float(step) / float(pieces)
		var at := from.lerp(to, along) - Vector3.UP * sag * 4.0 * along * (1.0 - along)
		var span := at - last
		_wires.append(Transform3D(Basis.looking_at(span.normalized(), Vector3.UP).scaled_local(Vector3(0.025, 0.025, span.length())),
			(at + last) * 0.5))
		if step < pieces:
			var pick := (step * 7 + int(absf(from.z))) % (BULBS.size() if lights else FLAGS.size())
			if lights:
				_bulbs.append([Transform3D(Basis.from_scale(Vector3.ONE * 0.2), at - Vector3.UP * 0.13), BULBS[pick]])
			else:
				var turn := Basis(Vector3.UP, atan2(-(to - from).z, (to - from).x))
				_flags.append([Transform3D(turn, at), FLAGS[pick]])
		last = at


func _finish_garlands() -> void:
	var rope := BoxMesh.new()
	rope.material = _toon(METAL)
	_scatter("GarlandWires", rope, _wires.map(func(placed: Transform3D) -> Array: return [placed, Color.WHITE]), false)
	var bulb := SphereMesh.new()
	bulb.radius = 0.5
	bulb.height = 1.0
	bulb.radial_segments = 8
	bulb.rings = 5
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.vertex_color_use_as_albedo = true
	bulb.material = shine
	_scatter("GarlandBulbs", bulb, _bulbs, true)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in [Vector3(-0.26, 0.0, 0.0), Vector3(0.26, 0.0, 0.0), Vector3(0.0, -0.55, 0.0)]:
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(point)
	var flag := tool.commit()
	var cloth := StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo = true
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flag.surface_set_material(0, cloth)
	_scatter("GarlandFlags", flag, _flags, true)


func _scatter(node_name: String, mesh: Mesh, entries: Array, colored: bool) -> void:
	if entries.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = colored
	many.mesh = mesh
	many.instance_count = entries.size()
	for index in entries.size():
		many.set_instance_transform(index, entries[index][0])
		if colored:
			many.set_instance_color(index, entries[index][1])
	var view := MultiMeshInstance3D.new()
	view.name = node_name
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


## 벽 너머로 보이는 문 닫은 놀이기구.
func _skyline() -> void:
	_wheel = Node3D.new()
	_wheel.name = "FerrisWheel"
	_wheel.position = Vector3(44.0, 17.0, -12.0)
	add_child(_wheel)
	var rim := TorusMesh.new()
	rim.inner_radius = 13.4
	rim.outer_radius = 14.0
	rim.rings = 40
	rim.ring_segments = 6
	var hoop := MeshInstance3D.new()
	hoop.mesh = rim
	hoop.rotation.x = PI * 0.5
	hoop.material_override = _toon(Color("e8dfcf"))
	_wheel.add_child(hoop)
	for index in 8:
		var angle := TAU * float(index) / 8.0
		if index < 4:
			var spoke := _box(_wheel, Vector3.ZERO, Vector3(0.3, 27.4, 0.3), _toon(Color("cbbfa8")))
			spoke.rotation.z = angle
		_box(_wheel, Vector3(cos(angle), sin(angle), 0.0) * 13.7, Vector3(2.4, 2.6, 2.0), _toon(FLAGS[index % FLAGS.size()]))
	for side in [-1.0, 1.0]:
		var leg := _box(self, Vector3(44.0 + side * 4.4, 8.2, -12.0), Vector3(0.6, 18.4, 0.6), _toon(METAL))
		leg.rotation.z = side * deg_to_rad(27.0)
	for entry in [[Vector3(-34.0, 0.0, 14.0), Color("e8604c"), 9.0], [Vector3(-40.0, 0.0, -40.0), Color("5fb7a5"), 11.0],
			[Vector3(33.0, 0.0, -70.0), Color("f2c14e"), 10.0], [Vector3(-36.0, 0.0, -112.0), Color("6f8fd0"), 10.0]]:
		var tent := CylinderMesh.new()
		tent.top_radius = 0.0
		tent.bottom_radius = float(entry[2]) * 0.8
		tent.height = float(entry[2]) * 0.62
		tent.radial_segments = 10
		var roof := MeshInstance3D.new()
		roof.mesh = tent
		roof.position = entry[0] + Vector3.UP * (float(entry[2]) * 0.31 + 5.2)
		roof.material_override = _toon(entry[1])
		add_child(roof)
		_rod(self, entry[0] + Vector3.UP * 2.7, float(entry[2]) * 0.7, 5.4, _toon(CREAM))
		_ball(self, entry[0] + Vector3.UP * (float(entry[2]) * 0.62 + 5.4), 0.4, _toon(Color("ffe08a"), 0.5))


# ---------------------------------------------------------------------------
# 작은 도구
# ---------------------------------------------------------------------------

func _toon(color: Color, glow := 0.0) -> ShaderMaterial:
	var key := "%s/%.2f" % [color.to_html(), glow]
	if not _materials.has(key):
		_materials[key] = _toon_own(color, glow)
	return _materials[key]


## 나중에 색을 바꿀 재질은 함께 쓰지 않는다.
func _toon_own(color: Color, glow := 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TOON
	material.set_shader_parameter("albedo", color)
	material.set_shader_parameter("glow", glow)
	if color == METAL or color == CHROME:
		material.set_shader_parameter("metal_finish", true)
	return material


func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	view.material_override = material
	parent.add_child(view)
	return view


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, material)


func _rod(parent: Node3D, at: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 18
	mesh.rings = 1
	return _part(parent, mesh, at, material)


func _ball(parent: Node3D, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 14
	mesh.rings = 8
	return _part(parent, mesh, at, material)


func _crate(part: String, at: Vector3, size: Vector3, color: Color) -> ContaminableObject:
	var crate := _wall(part, at, size, color)
	_frame(crate, size, WOOD_DARK, 0.11)
	return crate


## 상자의 열두 모서리에 두른 각목. 상자가 아무리 길어도 각목의 굵기는 같다.
func _frame(parent: Node3D, size: Vector3, color: Color, thick: float) -> void:
	var outer := size + Vector3.ONE * 0.03
	var key := "%.2v/%.2f" % [outer, thick]
	if not _frame_meshes.has(key):
		_frame_meshes[key] = _make_frame_mesh(outer, thick)
	_part(parent, _frame_meshes[key], Vector3.ZERO, _toon(color))


static func _make_frame_mesh(outer: Vector3, thick: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		var across := (axis + 1) % 3
		var beside := (axis + 2) % 3
		for a in [-1.0, 1.0]:
			for b in [-1.0, 1.0]:
				var bar := BoxMesh.new()
				var size := Vector3.ZERO
				size[axis] = outer[axis]
				size[across] = minf(thick, outer[across])
				size[beside] = minf(thick, outer[beside])
				bar.size = size
				var at := Vector3.ZERO
				at[across] = a * (outer[across] - size[across]) * 0.5
				at[beside] = b * (outer[beside] - size[beside]) * 0.5
				tool.append_from(bar, 0, Transform3D(Basis.IDENTITY, at))
	return tool.commit()


## 벽의 걸레받이와 윗단. 벽 색과 다른 띠가 마당을 구분한다.
func _trim(wall: ContaminableObject, color: Color, top := true, bottom := true) -> void:
	var size := wall.size
	if bottom:
		_box(wall, Vector3(0.0, -size.y * 0.5 + 0.16, 0.0), Vector3(size.x + 0.07, 0.32, size.z + 0.07), _toon(color.darkened(0.35)))
	if top:
		_box(wall, Vector3(0.0, size.y * 0.5 + 0.06, 0.0), Vector3(size.x + 0.16, 0.2, size.z + 0.16), _toon(color))


func _sign(text: String, at: Vector3, yaw: float, size: Vector2, board: Color, ink: Color,
		pixel: float, parent: Node3D = null) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	(parent if parent != null else self as Node3D).add_child(holder)
	_box(holder, Vector3(0.0, 0.0, -0.05), Vector3(size.x + 0.14, size.y + 0.14, 0.06), _toon(WOOD_DARK))
	_box(holder, Vector3.ZERO, Vector3(size.x, size.y, 0.06), _toon(board, 0.12))
	_label(text, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.045)), pixel, ink, Color(board, 0.0), holder,
		HORIZONTAL_ALIGNMENT_CENTER, size - Vector2(0.3, 0.1))


func _label(text: String, placed: Transform3D, pixel: float, ink: Color, outline: Color,
		parent: Node3D = null, align := HORIZONTAL_ALIGNMENT_CENTER, area := Vector2.ZERO) -> void:
	var label := preload("res://scripts/i18n/fitted_label_3d.gd").new()
	# The timetable and equipment decals already have a print area in Korean.
	label.area = area if area != Vector2.ZERO else pixel * ThemeDB.fallback_font.get_multiline_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 56)
	label.text = text
	label.horizontal_alignment = align
	label.font_size = 56
	label.pixel_size = pixel
	label.modulate = ink
	label.outline_modulate = outline
	label.outline_size = 8 if outline.a > 0.0 else 0
	label.line_spacing = 4.0
	label.double_sided = false
	label.transform = placed
	(parent if parent != null else self as Node3D).add_child(label)
