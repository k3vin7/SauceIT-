class_name OfficeDecor
extends RefCounted

## 사무실 꾸미기(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md` 8단계).
##
## 바닥은 0.5 m 격자다. 놓는 것은 두 가지다.
##   * 기본 가구: 락커·작업대·진열장·물질전송기·금고·박사 홀로그램·러그·화분 둘. 옮기고 돌리기만
##     하고 창고에 넣지는 못한다. 배치에 없으면 처음 자리다. 처음 자리와 덮는 바닥은 방을 구울 때
##     적어 둔 것을 읽는다(`tools/bake_office_room.gd`의 `furniture`).
##   * 꾸미기(`ITEMS`): 도전과제 보상과 꾸미기 창고에서 산 것. 가진 것은 창고에 있다가 꺼내 놓는다.
## 팀 진행의 `layout`은 [{id, x, z, rot}]이다: 노드 원점의 바닥 자리와 90도씩 돌린 횟수(기본 가구는
## 처음 방향에서 센다). 방장만 바꾸고(`place`, `store`, `reset`), 화면마다 그대로 세운다(`OfficeLobby`).
## 둘 다 소스가 묻는다(2026-12-13): 기본 가구는 방을 구울 때 뽑은 상자로, 꾸미기는 `sauce_boxes`로.

const GRID := 0.5
## 사무실 바닥(벽 안쪽).
const ROOM := Rect2(-12.82, -9.82, 25.64, 19.64)
## 문 앞: 홀에서 들어오는 길.
const DOOR_CLEAR := Rect2(-3.6, 8.3, 7.2, 1.52)
## 사람 몸의 반지름(연습장 몸의 캡슐). 누가 서 있는 곳에는 놓지 않고, 길은 이 몸이 지나갈 폭으로 본다.
const BODY_RADIUS := MayoPlayer.CAPSULE_RADIUS
## 시작 자리마다 이만큼(반 폭)은 비워 둔다: 거기서 나타난 몸이 꾸미기에 끼지 않는다.
const SPAWN_CLEAR := 0.75
## 꾸미기 창고(찬장) 앞은 이만큼 비워 둔다: 몸이 그 앞에 서서 단말을 쓸 수 있어야 한다.
const TERMINAL_CLEAR := 1.5
## 길을 보는 바닥 격자의 칸. 0.5 m 칸에 맞춰 놓인 것 사이의 1.5 m 틈(몸이 지나가는 가장 좁은 틈)에도
## 몸 가운데가 설 칸이 하나는 든다.
const PATH_CELL := 0.2
## 길을 막아 놓을 수 없을 때의 까닭.
const PATH_REASON := "문이나 꾸미기 창고로 가는 길을 막아요"
## 이만큼은 맞닿아도 겹친 것이 아니다.
const EDGE := 0.02
## 납작한 것(러그): 이보다 낮으면 다른 납작한 것과만 겹침을 본다.
const FLAT_HEIGHT := 0.1
## 놓인 꾸미기가 서는 노드(방 씬 아래). 꾸미기에 얹힌 소스 면이 따라갈 노드의 경로가 이 아래다.
const PIECES_NODE := "DecorPieces"
## 가장 긴 변도 이보다 짧은 부품(꼭지, 핀, 하트)에는 소스 면을 두지 않는다. 방을 구울 때의 값과 같지만
## (`tools/bake_office_room.gd`의 `SAUCE_MIN_SIDE`) 거기서는 가운데 변으로 재서 가는 막대도 뺀다. 꾸미기는
## 스탠드 조명의 기둥, 감사 카드의 받침 다리처럼 가는 막대가 보이는 것의 큰 몫이라 남긴다.
const SAUCE_MIN_SIDE := 0.06

## id -> [이름, 값(0이면 도전과제 보상), 폭, 깊이(m, 돌리기 전), 높이(m)].
## 소품 $200~800, 큰 가구 $1,000~3,000(계획서의 경제 값).
const ITEMS := {
	"decor_tomato_crate": ["토마토 상자", 0, 1.0, 0.5, 0.75],
	"decor_tomato_chair": ["토마토 의자", 0, 1.0, 1.0, 1.15],
	"decor_tomato_lantern": ["토마토 잭오랜턴", 0, 1.0, 1.0, 1.5],
	"decor_ines_card": ["이네스 감사 카드", 0, 0.5, 0.5, 1.35],
	"decor_ines_poster": ["이네스 수배 전단", 0, 1.0, 0.5, 1.95],
	"decor_potted_tree": ["큰 화분", 200, 0.5, 0.5, 1.8],
	"decor_floor_lamp": ["스탠드 조명", 400, 0.5, 0.5, 1.75],
	"decor_beanbag": ["빈백", 600, 1.0, 1.0, 0.7],
	"decor_aquarium": ["어항", 800, 1.0, 0.5, 1.4],
	"decor_round_table": ["원탁", 1000, 1.5, 1.5, 0.85],
	"decor_bookshelf": ["책장", 1200, 1.5, 0.5, 2.0],
	"decor_sofa": ["소파", 1500, 2.0, 1.0, 0.95],
	"decor_vending": ["소스 자판기", 2000, 1.0, 1.0, 2.0],
	"decor_doctor_statue": ["박사 황금 동상", 3000, 1.0, 1.0, 2.3],
}
## 옮길 수 있는 기본 가구(방 씬의 경로)와 이름. 이 순서로 창고 화면에 나온다.
const FURNITURE_NAMES := {
	"Locker": "락커", "PartsWorkbench": "작업대", "TrophyShelf": "진열장", "Transmitter": "물질전송기",
	"Safe": "금고", "DoctorHologram": "박사 홀로그램", "Rug": "러그", "Decor/PlantCorner": "구석 화분",
	"Decor/PlantDoor": "문 옆 화분",
}
const ROOM_SCENE := "res://maps/command_runtime.scn"

## 구운 방에서 읽은 것: furniture {경로: [처음 자리, 제 공간의 바닥 사각형, 높이]},
## fixed [사각형](놓을 수 없는 바닥), spawns [Vector2]. 한 번만 읽는다.
static var _baked := {}
## 꾸미기마다 소스 면을 그릴 상자(`sauce_boxes`). 한 번만 잰다.
static var _sauce_boxes := {}


static func _room() -> Dictionary:
	if not _baked.is_empty():
		return _baked
	_baked = {"furniture": {}, "fixed": [], "spawns": []}
	var scene := load(ROOM_SCENE) as PackedScene
	if scene == null:
		return _baked
	var state := scene.get_state()
	for index in state.get_node_property_count(0):
		match state.get_node_property_name(0, index):
			&"metadata/furniture":
				for entry: Array in state.get_node_property_value(0, index):
					_baked.furniture[str(entry[0])] = [entry[1] as Transform3D, entry[2] as Rect2, float(entry[3])]
			&"metadata/fixed_floor":
				for rect: Rect2 in state.get_node_property_value(0, index):
					_baked.fixed.push_back(rect)
	for node in state.get_node_count():
		if not String(state.get_node_path(node)).trim_prefix("./").begins_with("Spawns/"):
			continue
		for property in state.get_node_property_count(node):
			if state.get_node_property_name(node, property) == &"transform":
				var at: Transform3D = state.get_node_property_value(node, property)
				_baked.spawns.push_back(Vector2(at.origin.x, at.origin.z))
	if (_baked.furniture as Dictionary).is_empty():
		push_warning("The baked office lists no furniture: bake it again (tools/bake_office_room.gd).")
	return _baked


# -- 목록 ------------------------------------------------------------------------

static func is_item(id: String) -> bool:
	return ITEMS.has(id)


static func is_furniture(id: String) -> bool:
	return FURNITURE_NAMES.has(id) and (_room().furniture as Dictionary).has(id)


static func name_of(id: String) -> String:
	if ITEMS.has(id):
		return str(ITEMS[id][0])
	return str(FURNITURE_NAMES.get(id, "물건"))


static func price_of(id: String) -> int:
	return int(ITEMS[id][1]) if ITEMS.has(id) else 0


## 꾸미기 창고에서 파는 것, 값 순서.
static func shop_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in ITEMS:
		if price_of(id) > 0:
			out.push_back(id)
	out.sort_custom(func(a: String, b: String) -> bool: return price_of(a) < price_of(b))
	return out


## 도전과제로만 받는 것.
static func reward_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in ITEMS:
		if price_of(id) <= 0:
			out.push_back(id)
	return out


static func furniture_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in FURNITURE_NAMES:
		if is_furniture(id):
			out.push_back(id)
	return out


static func owns(state: Dictionary, id: String) -> bool:
	return is_furniture(id) or (is_item(id) and PackedStringArray(state.get("owned", PackedStringArray())).has(id))


# -- 자리와 바닥 -------------------------------------------------------------------

## 그 물건이 돌리기 전 제 공간에서 덮는 바닥. 꾸미기는 원점이 가운데다.
static func local_rect(id: String) -> Rect2:
	if ITEMS.has(id):
		var width := float(ITEMS[id][2])
		var depth := float(ITEMS[id][3])
		return Rect2(-width * 0.5, -depth * 0.5, width, depth)
	var entry: Array = (_room().furniture as Dictionary).get(id, [])
	return entry[1] if not entry.is_empty() else Rect2()


static func height_of(id: String) -> float:
	if ITEMS.has(id):
		return float(ITEMS[id][4])
	var entry: Array = (_room().furniture as Dictionary).get(id, [])
	return float(entry[2]) if not entry.is_empty() else 0.0


static func is_flat(id: String) -> bool:
	return height_of(id) < FLAT_HEIGHT


## 처음 자리. 꾸미기는 원점(방향 0).
static func home_of(id: String) -> Transform3D:
	var entry: Array = (_room().furniture as Dictionary).get(id, [])
	return entry[0] if not entry.is_empty() else Transform3D.IDENTITY


static func _yaw_of(basis: Basis) -> float:
	return atan2(basis.z.x, basis.z.z)


## 놓인 자리의 변환: 원점이 (x, 처음 높이, z)이고 처음 방향에서 `rot`번 90도 돈다.
static func transform_of(id: String, x: float, z: float, rot: int) -> Transform3D:
	var home := home_of(id)
	var yaw := _yaw_of(home.basis) + float(posmod(rot, 4)) * PI * 0.5
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, home.origin.y, z))


## 그 자리에서 덮는 바닥(방 좌표의 x, z).
static func rect_at(id: String, x: float, z: float, rot: int) -> Rect2:
	var place := transform_of(id, x, z, rot)
	var local := local_rect(id)
	var out := Rect2()
	var first := true
	for corner: Vector2 in [local.position, Vector2(local.end.x, local.position.y), local.end,
			Vector2(local.position.x, local.end.y)]:
		var at: Vector3 = place * Vector3(corner.x, 0.0, corner.y)
		var flat := Vector2(at.x, at.z)
		out = Rect2(flat, Vector2.ZERO) if first else out.expand(flat)
		first = false
	return out


## 바라보는 바닥 `aim`에 그 물건을 놓을 때의 원점(x, z). 덮는 사각형의 모서리를 0.5 m 격자에
## 맞추고, 사무실 바닥 안으로 민다: 벽 쪽으로 밀면 벽에 딱 붙는다.
static func snap(id: String, aim: Vector2, rot: int) -> Vector2:
	var at_zero := rect_at(id, 0.0, 0.0, rot)
	var corner := ((aim - at_zero.size * 0.5) / GRID).round() * GRID
	corner.x = clampf(corner.x, ROOM.position.x, ROOM.end.x - at_zero.size.x)
	corner.y = clampf(corner.y, ROOM.position.y, ROOM.end.y - at_zero.size.y)
	var origin := corner - at_zero.position
	return Vector2(snappedf(origin.x, 0.01), snappedf(origin.y, 0.01))


## 지금 놓인 모든 것: id -> [x, z, rot]. 배치에 없는 기본 가구는 처음 자리에 있다.
static func placements(state: Dictionary) -> Dictionary:
	var out := {}
	for id in furniture_ids():
		var home := home_of(id)
		out[id] = [home.origin.x, home.origin.z, 0]
	for entry in state.get("layout", []):
		out[str(entry.id)] = [float(entry.x), float(entry.z), int(entry.rot)]
	return out


## 창고에 있는 꾸미기: 가졌지만 놓지 않은 것.
static func stored_ids(state: Dictionary) -> Array[String]:
	var placed := placements(state)
	var out: Array[String] = []
	for id: String in ITEMS:
		if owns(state, id) and not placed.has(id):
			out.push_back(id)
	return out


## 놓인 꾸미기.
static func placed_items(state: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for entry in state.get("layout", []):
		if is_item(str(entry.id)):
			out.push_back(str(entry.id))
	return out


## 아무것도 놓을 수 없는 바닥: 문 앞, 시작 자리, 지도 화면과 꾸미기 창고, 창고 앞.
static func keep_clear() -> Array[Rect2]:
	var out: Array[Rect2] = [DOOR_CLEAR]
	for spot: Vector2 in _room().spawns:
		out.push_back(Rect2(spot - Vector2.ONE * SPAWN_CLEAR, Vector2.ONE * SPAWN_CLEAR * 2.0))
	for rect: Rect2 in _room().fixed:
		out.push_back(rect)
		# 앞벽(z+)에 붙은 것은 방 쪽(z-)을 비워 둔다: 꾸미기 창고.
		if rect.end.y > ROOM.end.y - 1.0:
			out.push_back(rect.grow_individual(0.0, TERMINAL_CLEAR, 0.0, 0.0))
	return out


## 그 자리에 놓을 수 없는 까닭. 놓을 수 있으면 "". `bodies`는 사람들이 선 바닥(x, z).
## `paths`가 false면 길을 막는지(`cuts_path`, 바닥을 다 훑는다)는 보지 않는다: 드는 동안 매 프레임 볼 때.
static func blocked(state: Dictionary, id: String, x: float, z: float, rot: int, bodies: Array = [],
		paths := true) -> String:
	if not owns(state, id):
		return "가지고 있지 않은 물건이에요"
	if not (is_finite(x) and is_finite(z)):
		return "놓을 수 없는 자리예요"
	var rect := rect_at(id, x, z, rot)
	if not ROOM.grow(0.05).encloses(rect):
		return "사무실 바닥 안에만 놓을 수 있어요"
	var inner := rect.grow(-EDGE)
	var flat := is_flat(id)
	var spots := placements(state)
	for other: String in spots:
		if other == id or is_flat(other) != flat:
			continue
		var at: Array = spots[other]
		if inner.intersects(rect_at(other, at[0], at[1], at[2])):
			const Language := preload("res://scripts/i18n/language.gd")
			var other_name := name_of(other)
			if Language.current == Language.DEFAULT:
				return "%s 겹쳐요" % with_particle(other_name)
			return Language.t("%s 겹쳐요") % Language.t(other_name)
	if flat:
		return ""
	for clear in keep_clear():
		if inner.intersects(clear):
			return "문 앞과 시작 자리, 꾸미기 창고 앞은 비워 둬야 해요"
	for body in bodies:
		if rect.grow(BODY_RADIUS).has_point(body as Vector2):
			return "누가 서 있는 자리예요"
	if paths and cuts_path(state, id, x, z, rot, bodies):
		return PATH_REASON
	return ""


# -- 길 ------------------------------------------------------------------------------
# 기본 가구는 꾸미기 창고에서만 옮긴다. 가구와 꾸미기로 창고나 문 가는 길을 막거나 누군가를 가두면
# 되돌릴 길이 없으므로, 놓기 전에 바닥을 몸이 설 수 있는 칸으로 나눠 문에서 걸어 닿는 곳을 본다.

## 몸을 막는 바닥: 놓인 가구와 꾸미기(납작한 러그는 빼고), 붙박이(지도 화면, 찬장).
## `spots`는 `placements`가 주는 id -> [x, z, rot].
static func solid_rects(spots: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for id: String in spots:
		if not is_flat(id):
			var at: Array = spots[id]
			out.push_back(rect_at(id, float(at[0]), float(at[1]), int(at[2])))
	for rect: Rect2 in _room().fixed:
		out.push_back(rect)
	return out


## 이 자리에 놓으면, 지금 문에서 걸어 닿는 곳(꾸미기 창고 앞, 시작 자리, 사람들이 선 곳) 가운데
## 닿지 않게 되는 곳이 생기는가. 이미 닿지 않던 곳은 따지지 않는다.
static func cuts_path(state: Dictionary, id: String, x: float, z: float, rot: int, bodies: Array = []) -> bool:
	if is_flat(id):
		return false
	var spots := placements(state)
	var now := _now(spots)
	if _ring_free(now[0], rect_at(id, x, z, rot).grow(BODY_RADIUS)):
		return false
	spots[id] = [x, z, rot]
	var after := _reach(_walkable(solid_rects(spots)), _door_spot())
	for spot in _path_spots(bodies):
		if _near_seen(now[1], spot) and not _near_seen(after, spot):
			return true
	return false


## 지금 배치의 [설 수 있는 칸, 문에서 닿는 칸]. 드는 동안 같은 배치를 여러 번 묻는다: 마지막 하나를
## 기억한다.
static var _now_memo := []


static func _now(spots: Dictionary) -> Array:
	var key := str(spots)
	if _now_memo.size() == 2 and _now_memo[0] == key:
		return _now_memo[1]
	var cells := _walkable(solid_rects(spots))
	var pair := [cells, _reach(cells, _door_spot())]
	_now_memo = [key, pair]
	return pair


## 놓을 것(몸 반지름만큼 키운 `grown`)을 둘러싼 한 칸 테두리가 모두 설 수 있는 칸인가. 그러면 놓아도
## 길이 끊기지 않는다: 그 자리를 지나던 길은 테두리를 따라 돌아간다. 바닥을 다 훑지 않아도 된다.
static func _ring_free(cells: PackedByteArray, grown: Rect2) -> bool:
	var size := _grid_size()
	var from := (grown.position - ROOM.position) / PATH_CELL - Vector2(0.5, 0.5)
	var to := (grown.end - ROOM.position) / PATH_CELL - Vector2(0.5, 0.5)
	var x0 := ceili(from.x) - 1
	var x1 := floori(to.x) + 1
	var y0 := ceili(from.y) - 1
	var y1 := floori(to.y) + 1
	if x0 < 0 or y0 < 0 or x1 >= size.x or y1 >= size.y:
		return false
	for x in range(x0, x1 + 1):
		if cells[y0 * size.x + x] == 0 or cells[y1 * size.x + x] == 0:
			return false
	for y in range(y0 + 1, y1):
		if cells[y * size.x + x0] == 0 or cells[y * size.x + x1] == 0:
			return false
	return true


static func _door_spot() -> Vector2:
	return DOOR_CLEAR.get_center()


## 닿아야 하는 곳: 꾸미기 창고 앞(몸이 설 수 있는 띠), 시작 자리, 사람들이 선 곳.
static func _path_spots(bodies: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for rect: Rect2 in _room().fixed:
		if rect.end.y > ROOM.end.y - 1.0:
			out.push_back(Vector2(rect.get_center().x, rect.position.y - BODY_RADIUS - 0.1))
	for spot: Vector2 in _room().spawns:
		out.push_back(spot)
	for body in bodies:
		out.push_back(body as Vector2)
	return out


static func _grid_size() -> Vector2i:
	return Vector2i(ceili(ROOM.size.x / PATH_CELL), ceili(ROOM.size.y / PATH_CELL))


## 몸 가운데가 설 수 있는 칸은 1: 벽과 막는 것에서 몸 반지름만큼 떨어진 곳.
static func _walkable(rects: Array[Rect2]) -> PackedByteArray:
	var size := _grid_size()
	var cells := PackedByteArray()
	cells.resize(size.x * size.y)
	cells.fill(0)
	_mark(cells, size, ROOM.grow(-BODY_RADIUS), 1)
	for rect in rects:
		_mark(cells, size, rect.grow(BODY_RADIUS), 0)
	return cells


## 가운데가 `rect` 안에 드는 칸을 `value`로 칠한다.
static func _mark(cells: PackedByteArray, size: Vector2i, rect: Rect2, value: int) -> void:
	var from := (rect.position - ROOM.position) / PATH_CELL - Vector2(0.5, 0.5)
	var to := (rect.end - ROOM.position) / PATH_CELL - Vector2(0.5, 0.5)
	var x0 := maxi(ceili(from.x), 0)
	var x1 := mini(floori(to.x), size.x - 1)
	for y in range(maxi(ceili(from.y), 0), mini(floori(to.y), size.y - 1) + 1):
		var row := y * size.x
		for x in range(x0, x1 + 1):
			cells[row + x] = value


## `from` 가까이의 설 수 있는 칸에서 걸어 닿는 칸은 1.
static func _reach(cells: PackedByteArray, from: Vector2) -> PackedByteArray:
	var size := _grid_size()
	var seen := PackedByteArray()
	seen.resize(cells.size())
	seen.fill(0)
	var start := -1
	for cell in _cells_near(size, from):
		if cells[cell] == 1:
			start = cell
			break
	if start < 0:
		return seen
	var queue := PackedInt32Array([start])
	seen[start] = 1
	var head := 0
	var width := size.x
	var count := cells.size()
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var column := cell % width
		if column > 0 and cells[cell - 1] == 1 and seen[cell - 1] == 0:
			seen[cell - 1] = 1
			queue.push_back(cell - 1)
		if column < width - 1 and cells[cell + 1] == 1 and seen[cell + 1] == 0:
			seen[cell + 1] = 1
			queue.push_back(cell + 1)
		if cell >= width and cells[cell - width] == 1 and seen[cell - width] == 0:
			seen[cell - width] = 1
			queue.push_back(cell - width)
		if cell + width < count and cells[cell + width] == 1 and seen[cell + width] == 0:
			seen[cell + width] = 1
			queue.push_back(cell + width)
	return seen


## 그곳에서 0.5 m 안의 칸 가운데 닿는 것이 있는가(벽이나 가구에 붙어 선 몸도 닿은 것으로 본다).
static func _near_seen(seen: PackedByteArray, spot: Vector2) -> bool:
	if seen.is_empty():
		return false
	for cell in _cells_near(_grid_size(), spot):
		if seen[cell] == 1:
			return true
	return false


## `spot`에서 0.5 m 안의 칸 번호, 가까운 것부터.
static func _cells_near(size: Vector2i, spot: Vector2) -> PackedInt32Array:
	var centre := (spot - ROOM.position) / PATH_CELL - Vector2(0.5, 0.5)
	var reach := ceili(0.5 / PATH_CELL)
	var found := []
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var x := roundi(centre.x) + dx
			var y := roundi(centre.y) + dy
			if x < 0 or y < 0 or x >= size.x or y >= size.y:
				continue
			var gap := (Vector2(x, y) - centre).length() * PATH_CELL
			if gap <= 0.5:
				found.push_back([gap, y * size.x + x])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var out := PackedInt32Array()
	for entry in found:
		out.push_back(entry[1])
	return out


## "락커와", "진열장과": 받침이 있으면 "과".
static func with_particle(word: String) -> String:
	if word.is_empty():
		return word
	var last := word.unicode_at(word.length() - 1)
	var closed := last >= 0xAC00 and last <= 0xD7A3 and (last - 0xAC00) % 28 != 0
	return word + ("과" if closed else "와")


# -- 바꾸기(방장) ---------------------------------------------------------------------

## 놓거나 옮긴다. 놓을 수 없으면 아무것도 바꾸지 않고 false.
static func place(state: Dictionary, id: String, x: float, z: float, rot: int, bodies: Array = []) -> bool:
	if blocked(state, id, x, z, rot, bodies) != "":
		return false
	var layout: Array = state.layout
	_remove(layout, id)
	layout.push_back({"id": id, "x": snappedf(x, 0.01), "z": snappedf(z, 0.01), "rot": posmod(rot, 4)})
	return true


## 놓인 꾸미기를 창고에 넣는다. 기본 가구는 넣지 못한다.
static func store(state: Dictionary, id: String) -> bool:
	return is_item(id) and _remove(state.layout, id)


## 기본 배치로 되돌린다: 가구는 처음 자리로, 놓은 꾸미기는 창고로.
static func reset(state: Dictionary) -> bool:
	if (state.layout as Array).is_empty():
		return false
	state.layout = []
	return true


static func _remove(layout: Array, id: String) -> bool:
	for index in layout.size():
		if str(layout[index].id) == id:
			layout.remove_at(index)
			return true
	return false


## 저장 파일이나 네트워크에서 온 배치를 믿기 전에 거친다: 아는 물건, 가진 꾸미기, 하나씩만.
static func clean_layout(source, owned: PackedStringArray) -> Array:
	var out: Array = []
	if not source is Array:
		return out
	var seen := {}
	for entry in source:
		if not entry is Dictionary:
			continue
		var id := str(entry.get("id", ""))
		if seen.has(id) or not (is_furniture(id) or (is_item(id) and owned.has(id))):
			continue
		var x := float(entry.get("x", NAN))
		var z := float(entry.get("z", NAN))
		if not (is_finite(x) and is_finite(z)) or not ROOM.grow(1.0).has_point(Vector2(x, z)):
			continue
		seen[id] = true
		out.push_back({"id": id, "x": snappedf(x, 0.01), "z": snappedf(z, 0.01),
			"rot": posmod(int(entry.get("rot", 0)), 4)})
	return out


# -- 그림 --------------------------------------------------------------------------

## 꾸미기 하나. 원점은 덮는 바닥의 가운데(바닥 높이), 앞은 +Z. `solid`면 몸을 막는 상자가 붙는다
## (방의 실물 충돌과 같은 1번 층). 그 상자는 몸만 막는다: 소스 줄기와 물은 지나가서 안쪽 부품에 얹힌
## 소스 면(`sauce_boxes`)에 닿는다. 그 상자에 막히면 부품 사이 빈 곳에서 멈추고 자국도 남지 않았다.
static func build(id: String, solid := true) -> Node3D:
	var root := Node3D.new()
	root.name = id
	match id:
		"decor_tomato_crate":
			_crate(root)
		"decor_tomato_chair":
			_tomato_chair(root)
		"decor_tomato_lantern":
			_lantern(root)
		"decor_ines_card":
			_ines_card(root)
		"decor_ines_poster":
			_ines_poster(root)
		"decor_potted_tree":
			_potted_tree(root)
		"decor_floor_lamp":
			_floor_lamp(root)
		"decor_beanbag":
			_beanbag(root)
		"decor_aquarium":
			_aquarium(root)
		"decor_round_table":
			_round_table(root)
		"decor_bookshelf":
			_bookshelf(root)
		"decor_sofa":
			_sofa(root)
		"decor_vending":
			_vending(root)
		"decor_doctor_statue":
			_statue(root)
	if solid and ITEMS.has(id):
		var body := StaticBody3D.new()
		body.name = "Solid"
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta(&"sauce_pass_through", true)
		var shape := BoxShape3D.new()
		var size := Vector3(float(ITEMS[id][2]) - 0.04, float(ITEMS[id][4]), float(ITEMS[id][3]) - 0.04)
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = Vector3.UP * size.y * 0.5
		body.add_child(collider)
		root.add_child(body)
	return root


## 부품별 소스 면 [중심 변환, 크기, 선택 사항인 곡면 삼각형]. 길쭉한 잎 등의 배율도 반영한다.
## 아주 작은 부품(`SAUCE_MIN_SIDE`)과, 다른 상자 안에 통째로 들어 줄기가 닿을 수 없는 부품(어항 속의
## 물고기)은 뺀다. 글자는 부품이 아니다.
static func sauce_boxes(id: String) -> Array:
	if _sauce_boxes.has(id):
		return _sauce_boxes[id]
	var boxes: Array = []
	if ITEMS.has(id):
		var model := build(id, false)
		for child in model.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			if part.mesh == null or not part.visible:
				continue
			var place := _relative(model, part)
			var bounds := part.mesh.get_aabb()
			var size := bounds.size * place.basis.get_scale().abs()
			# 메시 크기는 32비트라 6 cm가 6 cm보다 조금 작게 읽힌다.
			if maxf(size.x, maxf(size.y, size.z)) < SAUCE_MIN_SIDE - 0.001:
				continue
			var frame := Transform3D(place.basis.orthonormalized(), place * bounds.get_center())
			var entry := [frame, size]
			if not part.mesh is BoxMesh:
				entry.append((frame.affine_inverse() * place) * part.mesh.get_faces())
			boxes.push_back(entry)
		model.free()
		var kept: Array = []
		for index in boxes.size():
			var hidden := false
			for other in boxes.size():
				# 똑같은 둘은 앞의 것을 남긴다.
				if other != index and boxes[other].size() == 2 and _box_holds(boxes[other], boxes[index]) \
						and (other < index or not _box_holds(boxes[index], boxes[other])):
					hidden = true
					break
			if not hidden:
				kept.push_back(boxes[index])
		boxes = kept
	_sauce_boxes[id] = boxes
	return boxes


## 상자 `outer`가 상자 `inner`를 통째로 담는가. 둘 다 [자리, 크기]이고 같은 공간에 있다.
static func _box_holds(outer: Array, inner: Array) -> bool:
	var into := (outer[0] as Transform3D).affine_inverse() * (inner[0] as Transform3D)
	var reach := (outer[1] as Vector3) * 0.5 + Vector3.ONE * 0.005
	var half := (inner[1] as Vector3) * 0.5
	for corner in 8:
		var at := into * Vector3(half.x * (1.0 if corner & 1 else -1.0), half.y * (1.0 if corner & 2 else -1.0),
			half.z * (1.0 if corner & 4 else -1.0))
		if absf(at.x) > reach.x or absf(at.y) > reach.y or absf(at.z) > reach.z:
			return false
	return true


## 놓을 자리를 보여 주는 반투명 모형: `source` 아래의 보이는 메시를 그대로 본떠 한 색으로 칠한다.
## 글자, 빛, 충돌은 뺀다.
static func ghost_of(source: Node3D) -> Node3D:
	var ghost := Node3D.new()
	ghost.name = "DecorGhost"
	var to_local := source.global_transform.affine_inverse() if source.is_inside_tree() else Transform3D.IDENTITY
	for child in source.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null or (source.is_inside_tree() and not mesh.is_visible_in_tree()):
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mesh.mesh
		copy.transform = to_local * mesh.global_transform if source.is_inside_tree() \
			else _relative(source, mesh)
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(copy)
	return ghost


static func _relative(root: Node3D, node: Node3D) -> Transform3D:
	var place := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		if at is Node3D:
			place = (at as Node3D).transform * place
		at = at.get_parent()
	return place


static func tint_ghost(ghost: Node3D, material: Material) -> void:
	for child in ghost.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).material_override = material


static func ghost_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## 놓는 동안 발밑에 깔리는 0.5 m 격자. 가운데에서 멀어질수록 흐려진다.
static func grid_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 0.55);
uniform float cell = 0.5;
uniform float radius = 2.6;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 at = world.xz / cell;
	vec2 width = max(fwidth(at), vec2(0.0001));
	vec2 near = abs(fract(at - 0.5) - 0.5) / width;
	float line = 1.0 - min(min(near.x, near.y), 1.0);
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float fade = 1.0 - smoothstep(radius * 0.45, radius, distance(world.xz, centre.xz));
	ALBEDO = line_color.rgb;
	ALPHA = line * line_color.a * fade;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func _mat(color: Color, roughness := 0.75) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


static func _glow(color: Color, energy := 1.2) -> StandardMaterial3D:
	var material := _mat(color, 0.5)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


static func _see_through(color: Color) -> StandardMaterial3D:
	var material := _mat(color, 0.1)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func _add(parent: Node3D, mesh: Mesh, at: Vector3, material: Material,
		turn := Vector3.ZERO, stretch := Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.rotation = turn
	part.scale = stretch
	part.material_override = material
	parent.add_child(part)
	return part


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _cyl(top: float, bottom: float, height: float, sides := 20) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


static func _ball(radius: float, height := -1.0) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0 if height < 0.0 else height
	mesh.radial_segments = 20
	mesh.rings = 10
	return mesh


static func _text(parent: Node3D, text: String, at: Vector3, font_size: int, pixel: float, color: Color,
		turn := Vector3.ZERO) -> Label3D:
	var label := preload("res://scripts/i18n/fitted_label_3d.gd").new()
	label.area = pixel * ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	label.text = text
	label.position = at
	label.rotation = turn
	label.font_size = font_size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 0
	label.double_sided = false
	parent.add_child(label)
	return label


static func _tomato(parent: Node3D, at: Vector3, radius: float) -> void:
	_add(parent, _ball(radius, radius * 1.7), at, _mat(Color("d8322b"), 0.45))
	_add(parent, _cyl(radius * 0.12, radius * 0.16, radius * 0.4), at + Vector3.UP * radius * 0.9,
		_mat(Color("3f7d2c")))


static func _crate(root: Node3D) -> void:
	var wood := _mat(Color("b07a45"))
	var dark := _mat(Color("7a4f2a"))
	_add(root, _box(Vector3(0.96, 0.04, 0.46)), Vector3(0, 0.04, 0), dark)
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.96, 0.4, 0.04)), Vector3(0, 0.24, side * 0.21), wood)
		_add(root, _box(Vector3(0.04, 0.4, 0.46)), Vector3(side * 0.46, 0.24, 0), wood)
		_add(root, _box(Vector3(0.97, 0.05, 0.05)), Vector3(0, 0.4, side * 0.215), dark)
	_text(root, "토마토", Vector3(0, 0.22, 0.235), 48, 0.004, Color("7c1f17"))
	var spots := [Vector3(-0.32, 0, -0.08), Vector3(-0.1, 0, 0.08), Vector3(0.12, 0, -0.06),
		Vector3(0.33, 0, 0.07), Vector3(-0.22, 0.08, 0.06), Vector3(0.02, 0.09, -0.02), Vector3(0.24, 0.08, 0.0)]
	for spot: Vector3 in spots:
		_tomato(root, Vector3(spot.x, 0.43 + spot.y, spot.z), 0.11)


static func _tomato_chair(root: Node3D) -> void:
	var red := _mat(Color("d8322b"), 0.5)
	_add(root, _ball(0.47, 0.52), Vector3(0, 0.27, 0.04), red)
	_add(root, _ball(0.36, 0.2), Vector3(0, 0.5, 0.08), _mat(Color("ef5a48"), 0.6))
	_add(root, _ball(0.44, 0.9), Vector3(0, 0.66, -0.28), red, Vector3.ZERO, Vector3(1.0, 1.0, 0.5))
	var leaf := _mat(Color("3f7d2c"))
	for index in 5:
		var angle := TAU * index / 5.0
		_add(root, _box(Vector3(0.07, 0.03, 0.28)), Vector3(sin(angle) * 0.12, 1.08, -0.28 + cos(angle) * 0.06),
			leaf, Vector3(0.25, angle, 0))
	_add(root, _cyl(0.03, 0.04, 0.14), Vector3(0, 1.12, -0.28), leaf)
	for side: float in [-1.0, 1.0]:
		_add(root, _ball(0.16, 0.34), Vector3(side * 0.4, 0.5, 0.02), red)


static func _lantern(parent: Node3D) -> void:
	# 처음 만든 크기의 두 배(2026-12-18): 부품은 처음 치수로 두고 통째로 키운다.
	var root := Node3D.new()
	root.name = "Lantern"
	root.scale = Vector3.ONE * 2.0
	parent.add_child(root)
	_add(root, _ball(0.26, 0.46), Vector3(0, 0.24, 0), _mat(Color("e0522a"), 0.45))
	var light := _glow(Color("ffc24a"), 2.2)
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.07, 0.07, 0.03)), Vector3(side * 0.09, 0.3, 0.245), light, Vector3(0, 0, PI * 0.25))
	_add(root, _box(Vector3(0.2, 0.05, 0.03)), Vector3(0, 0.17, 0.25), light)
	for tooth: float in [-0.05, 0.05]:
		_add(root, _box(Vector3(0.03, 0.03, 0.035)), Vector3(tooth, 0.19, 0.255), _mat(Color("e0522a"), 0.45))
	var leaf := _mat(Color("3f7d2c"))
	_add(root, _cyl(0.025, 0.035, 0.16), Vector3(0, 0.52, 0), leaf)
	for index in 4:
		var angle := TAU * index / 4.0 + 0.4
		_add(root, _box(Vector3(0.05, 0.02, 0.18)), Vector3(sin(angle) * 0.07, 0.47, cos(angle) * 0.07), leaf,
			Vector3(0.2, angle, 0))


static func _ines_card(root: Node3D) -> void:
	var wood := _mat(Color("8a5a35"))
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.035, 1.3, 0.035)), Vector3(side * 0.15, 0.64, 0.04), wood, Vector3(-0.12, 0, side * -0.08))
	_add(root, _box(Vector3(0.035, 1.25, 0.035)), Vector3(0, 0.6, -0.15), wood, Vector3(0.3, 0, 0))
	_add(root, _box(Vector3(0.42, 0.03, 0.06)), Vector3(0, 0.63, 0.1), wood)
	var card := Node3D.new()
	card.position = Vector3(0, 0.95, 0.07)
	card.rotation = Vector3(-0.12, 0, 0)
	root.add_child(card)
	_add(card, _box(Vector3(0.42, 0.56, 0.012)), Vector3.ZERO, _mat(Color("fff6e3")))
	_add(card, _box(Vector3(0.36, 0.5, 0.004)), Vector3(0, 0, 0.007), _mat(Color("ffd8d2")))
	_text(card, "고마워요!", Vector3(0, 0.13, 0.012), 40, 0.0032, Color("b23a4e"))
	_text(card, "물건 찾아 줘서\n정말 고마워요\n- 이네스 -", Vector3(0, -0.07, 0.012), 28, 0.0024, Color("4a3530"))
	var heart := _mat(Color("e0435c"), 0.4)
	for side: float in [-1.0, 1.0]:
		_add(card, _ball(0.025), Vector3(side * 0.02, -0.21, 0.012), heart)
	_add(card, _box(Vector3(0.036, 0.036, 0.02)), Vector3(0, -0.232, 0.012), heart, Vector3(0, 0, PI * 0.25))


static func _ines_poster(root: Node3D) -> void:
	var wood := _mat(Color("6d4a2f"))
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.06, 1.9, 0.06)), Vector3(side * 0.44, 0.95, 0), wood)
		_add(root, _box(Vector3(0.1, 0.05, 0.42)), Vector3(side * 0.44, 0.025, 0), wood)
	_add(root, _box(Vector3(0.94, 1.15, 0.04)), Vector3(0, 1.3, 0), _mat(Color("4d3a2a")))
	_add(root, _box(Vector3(0.78, 1.02, 0.01)), Vector3(0, 1.3, 0.026), _mat(Color("f1e2b8")))
	_text(root, "수 배", Vector3(0, 1.66, 0.034), 64, 0.005, Color("9b2318"))
	_add(root, _box(Vector3(0.42, 0.34, 0.006)), Vector3(0, 1.36, 0.033), _mat(Color("c7b28a")))
	_text(root, "?", Vector3(0, 1.36, 0.038), 96, 0.004, Color("5a4630"))
	_text(root, "내 지갑·가방·열쇠목걸이를\n팔아 버린 사람들\n신고하면 사례함\n- 이네스 -", Vector3(0, 1.0, 0.034), 28, 0.0021,
		Color("3a2a1e"))
	for corner: Vector2 in [Vector2(-0.35, 1.77), Vector2(0.35, 1.77)]:
		_add(root, _ball(0.018), Vector3(corner.x, corner.y, 0.035), _mat(Color("c0392b"), 0.3))


static func _potted_tree(root: Node3D) -> void:
	_add(root, _cyl(0.22, 0.16, 0.42), Vector3(0, 0.21, 0), _mat(Color("b8613c")))
	_add(root, _cyl(0.2, 0.2, 0.03), Vector3(0, 0.41, 0), _mat(Color("4a3426")))
	_add(root, _cyl(0.035, 0.05, 0.9), Vector3(0, 0.85, 0), _mat(Color("6b4a30")))
	var green := _mat(Color("4f9a3a"), 0.8)
	_add(root, _ball(0.3, 0.5), Vector3(0, 1.32, 0), green)
	_add(root, _ball(0.24, 0.42), Vector3(0.12, 1.56, 0.05), _mat(Color("5fae45"), 0.8))
	_add(root, _ball(0.2, 0.34), Vector3(-0.12, 1.5, -0.06), green)


static func _floor_lamp(root: Node3D) -> void:
	var metal := preload("res://scripts/prop_metal.gd").solid(Color("3b3f45"))
	_add(root, _cyl(0.17, 0.19, 0.04), Vector3(0, 0.02, 0), metal)
	_add(root, _cyl(0.018, 0.018, 1.42), Vector3(0, 0.75, 0), metal)
	_add(root, _cyl(0.12, 0.22, 0.3), Vector3(0, 1.58, 0), _glow(Color("f6e3b4"), 0.6))
	_add(root, _ball(0.06), Vector3(0, 1.5, 0), _glow(Color("fff1c2"), 2.0))


static func _beanbag(root: Node3D) -> void:
	_add(root, _ball(0.48, 0.6), Vector3(0, 0.3, 0.03), _mat(Color("7d4fb3"), 0.9))
	_add(root, _ball(0.36, 0.5), Vector3(0, 0.44, -0.2), _mat(Color("8c5fc4"), 0.9), Vector3.ZERO, Vector3(1.0, 1.0, 0.7))


static func _aquarium(root: Node3D) -> void:
	_add(root, _box(Vector3(0.96, 0.7, 0.46)), Vector3(0, 0.35, 0), _mat(Color("4a3426")))
	_add(root, _box(Vector3(0.9, 0.06, 0.4)), Vector3(0, 0.73, 0), _mat(Color("d8c49a")))
	_add(root, _box(Vector3(0.9, 0.5, 0.4)), Vector3(0, 0.98, 0), _see_through(Color(0.3, 0.6, 0.95, 0.3)))
	_add(root, _box(Vector3(0.96, 0.62, 0.46)), Vector3(0, 1.02, 0), _see_through(Color(0.85, 0.95, 1.0, 0.16)))
	_add(root, _box(Vector3(0.96, 0.04, 0.46)), Vector3(0, 1.35, 0), _mat(Color("2b2f33"), 0.5))
	var weed := _mat(Color("3f9a55"))
	for spot: float in [-0.32, -0.25, 0.3]:
		_add(root, _box(Vector3(0.03, 0.34, 0.03)), Vector3(spot, 0.92, -0.08), weed, Vector3(0, 0, spot * 0.4))
	var fish := [[Vector3(-0.15, 1.02, 0.04), Color("ff8a2a")], [Vector3(0.18, 1.1, -0.06), Color("ffd23a")],
		[Vector3(0.02, 0.9, 0.08), Color("ff5a7a")]]
	for entry: Array in fish:
		var at: Vector3 = entry[0]
		var colour := _mat(entry[1] as Color, 0.4)
		_add(root, _ball(0.05, 0.07), at, colour, Vector3.ZERO, Vector3(1.6, 1.0, 0.7))
		_add(root, _box(Vector3(0.04, 0.05, 0.01)), at + Vector3(-0.09, 0, 0), colour, Vector3(0, 0, PI * 0.25))


static func _round_table(root: Node3D) -> void:
	var wood := _mat(Color("a8743f"), 0.6)
	_add(root, _cyl(0.36, 0.38, 0.04), Vector3(0, 0.02, 0), wood)
	_add(root, _cyl(0.06, 0.07, 0.68), Vector3(0, 0.38, 0), wood)
	_add(root, _cyl(0.7, 0.7, 0.05), Vector3(0, 0.735, 0), wood)
	_add(root, _cyl(0.05, 0.045, 0.1), Vector3(0.22, 0.81, 0.1), _mat(Color("f2efe6"), 0.4))
	_add(root, _cyl(0.045, 0.05, 0.18), Vector3(-0.18, 0.85, -0.12), _mat(Color("f3d34a"), 0.4))
	_add(root, _cyl(0.02, 0.03, 0.05), Vector3(-0.18, 0.965, -0.12), _mat(Color("d93b2f"), 0.4))


static func _bookshelf(root: Node3D) -> void:
	var wood := _mat(Color("7a5232"))
	_add(root, _box(Vector3(1.5, 2.0, 0.03)), Vector3(0, 1.0, -0.225), _mat(Color("5e3f27")))
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.04, 2.0, 0.46)), Vector3(side * 0.73, 1.0, 0), wood)
	for height: float in [0.03, 0.52, 1.01, 1.5, 1.98]:
		_add(root, _box(Vector3(1.46, 0.04, 0.46)), Vector3(0, height, 0), wood)
	var colours := [Color("c0392b"), Color("2e86c1"), Color("f1c40f"), Color("27ae60"), Color("8e44ad"),
		Color("e67e22"), Color("ecf0f1"), Color("16a085")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1206
	for shelf: float in [0.05, 0.54, 1.03, 1.52]:
		var x := -0.68
		while x < 0.62:
			var width := rng.randf_range(0.05, 0.1)
			var tall := rng.randf_range(0.28, 0.42)
			_add(root, _box(Vector3(width - 0.008, tall, 0.32)), Vector3(x + width * 0.5, shelf + tall * 0.5, 0.02),
				_mat(colours[rng.randi() % colours.size()]))
			x += width
			if rng.randf() < 0.12:
				x += 0.08


static func _sofa(root: Node3D) -> void:
	var cloth := _mat(Color("2f8f83"), 0.95)
	var light := _mat(Color("3aa898"), 0.95)
	_add(root, _box(Vector3(1.94, 0.36, 0.94)), Vector3(0, 0.26, 0), cloth)
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.84, 0.16, 0.72)), Vector3(side * 0.43, 0.52, 0.08), light)
		_add(root, _box(Vector3(0.2, 0.56, 0.94)), Vector3(side * 0.87, 0.36, 0), cloth)
		for end: float in [-1.0, 1.0]:
			_add(root, _box(Vector3(0.06, 0.08, 0.06)), Vector3(side * 0.88, 0.04, end * 0.4), _mat(Color("3b2a1d")))
	_add(root, _box(Vector3(1.94, 0.5, 0.22)), Vector3(0, 0.68, -0.36), cloth)


static func _vending(root: Node3D) -> void:
	_add(root, _box(Vector3(0.94, 1.96, 0.86)), Vector3(0, 0.98, 0), _mat(Color("d23b2f"), 0.5))
	# 창: 몸 앞에 어두운 안쪽 판, 그 앞에 병, 맨 앞에 유리.
	_add(root, _box(Vector3(0.64, 1.18, 0.01)), Vector3(-0.12, 1.12, 0.436), _glow(Color("2a2f3a"), 0.25))
	var bottles := [Color("f3d34a"), Color("e8e1cf"), Color("d93b2f")]
	for row in 4:
		for column in 4:
			_add(root, _cyl(0.03, 0.035, 0.17), Vector3(-0.33 + column * 0.14, 0.7 + row * 0.28, 0.462),
				_mat(bottles[(row + column) % bottles.size()], 0.4))
	_add(root, _box(Vector3(0.66, 1.2, 0.012)), Vector3(-0.12, 1.12, 0.494), _see_through(Color(0.8, 0.92, 1.0, 0.18)))
	for side: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.03, 1.24, 0.07)), Vector3(-0.12 + side * 0.345, 1.12, 0.465), _mat(Color("b02a20"), 0.5))
	for edge: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(0.72, 0.03, 0.07)), Vector3(-0.12, 1.12 + edge * 0.615, 0.465), _mat(Color("b02a20"), 0.5))
	_add(root, _box(Vector3(0.2, 0.5, 0.02)), Vector3(0.3, 1.25, 0.431), _mat(Color("2b2f33"), 0.5))
	for row in 3:
		_add(root, _box(Vector3(0.12, 0.05, 0.02)), Vector3(0.3, 1.38 - row * 0.1, 0.44), _glow(Color("7cf0a0"), 1.2))
	_add(root, _box(Vector3(0.6, 0.18, 0.04)), Vector3(-0.12, 0.3, 0.43), _mat(Color("1a1c20"), 0.6))
	_add(root, _box(Vector3(0.9, 0.18, 0.02)), Vector3(0, 1.85, 0.431), _glow(Color("fff1c2"), 0.8))
	_text(root, "소스 자판기", Vector3(0, 1.85, 0.444), 44, 0.0036, Color("8a1f17"))


static func _statue(root: Node3D) -> void:
	var stone := _mat(Color("8d8a84"), 0.9)
	_add(root, _box(Vector3(0.9, 0.62, 0.9)), Vector3(0, 0.31, 0), stone)
	_add(root, _box(Vector3(0.96, 0.06, 0.96)), Vector3(0, 0.64, 0), stone)
	_add(root, _box(Vector3(0.6, 0.16, 0.01)), Vector3(0, 0.34, 0.456), preload("res://scripts/prop_metal.gd").solid(Color("c9a447")))
	_text(root, "위대한 소세지 박사", Vector3(0, 0.34, 0.463), 28, 0.0024, Color("3a2a10"))
	var gold := preload("res://scripts/prop_metal.gd").solid(Color("ffc93c"))
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 1.3
	_add(root, body, Vector3(0, 1.33, 0), gold)
	for side: float in [-1.0, 1.0]:
		var arm := CapsuleMesh.new()
		arm.radius = 0.06
		arm.height = 0.5
		_add(root, arm, Vector3(side * 0.3, 1.55, 0.02), gold, Vector3(0, 0, side * -0.9))
		_add(root, _cyl(0.06, 0.06, 0.02), Vector3(side * 0.09, 1.72, 0.22), gold, Vector3(PI * 0.5, 0, 0))
	_add(root, _box(Vector3(0.08, 0.02, 0.02)), Vector3(0, 1.72, 0.235), gold)
	_add(root, _box(Vector3(0.26, 0.04, 0.05)), Vector3(0, 1.58, 0.22), gold)
