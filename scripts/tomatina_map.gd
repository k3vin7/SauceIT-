class_name TomatinaMap
extends RefCounted

## Stage 2: La Tomatina in Buñol, as a greybox.
##
## The same lattice as `StreetMap` -- the same `CELL`, the same `ORIGIN_CELL`,
## the same conversions -- and only the **design** is different. `StreetMap`
## hands its `floor_cells`, `bounds` and `blocked_cells` over to an instance of
## this while the stage is up (see `StreetMap.layout_override`), so the wall
## merger, the router and the floor plane all keep working without a line
## changed in any of them.
##
## Trace the village from the reference: an irregular south-to-north spine
## with the refuge courts staggered east, west and east.
const SEED := 0x70A7A70
const STREET_PROFILE := preload("res://scripts/tomatina_street_profile.gd")
const BOUNDARY_HEIGHT := 6.8
const START_PLAZA := Rect2i(26, 224, 8, 6)
const FESTIVAL_ENTRANCE := Rect2i(26, 230, 8, 6)
const ENTRANCE_CELL := Vector2(29.8, 230.75)
const ENTRANCE_REFILL_CRATE_CELL := Vector2(28.0, 227.8)
const ENTRANCE_LOOK_PITCH := deg_to_rad(-3.5)
const FINISH_APPROACH := Rect2i(28, 36, 4, 9)
const PLAZA := Rect2i(20, 22, 20, 15)
const FIRE_BAY := Rect2i(27, 16, 6, 7)
const PLAZA_CORNERS := [
	Vector2i(20, 22), Vector2i(21, 22), Vector2i(20, 23),
	Vector2i(38, 22), Vector2i(39, 22), Vector2i(39, 23),
	Vector2i(20, 35), Vector2i(20, 36), Vector2i(21, 36),
	Vector2i(39, 35), Vector2i(39, 36), Vector2i(38, 36),
]
const SAFE_ROOMS: Array[Rect2i] = [
	Rect2i(34, 190, 5, 5),
	Rect2i(14, 120, 5, 5),
	Rect2i(37, 64, 7, 5),
]
const SAFE_ROOM_NAMES := ["급수 마당", "시장 피난처", "축제 본부"]


const ROUTE_POINTS := [
	[
		Vector2(29.2, 225.1), Vector2(29.2, 221.1), Vector2(26, 214.7), Vector2(29.2, 206.8),
		Vector2(28.4, 199.6), Vector2(35.2, 199.1), Vector2(36.4, 192.5),
	],
	[
		Vector2(36.4, 192.5), Vector2(30, 190.9), Vector2(17.3, 190.9), Vector2(8.5, 186.9),
		Vector2(4.6, 178.9), Vector2(3.8, 171), Vector2(10.1, 166.2), Vector2(20.5, 163),
		Vector2(25.2, 157.5), Vector2(28.4, 149.5), Vector2(35.0, 144.0),
		Vector2(37.0, 137.0), Vector2(36.5, 130.0), Vector2(32.4, 122.5),
		Vector2(16.5, 122.5),
	],
	[
		Vector2(16.5, 122.5), Vector2(10.9, 114.6), Vector2(6.9, 108.2), Vector2(10.9, 102.6),
		Vector2(15.7, 97.1), Vector2(17.3, 89.9), Vector2(21.3, 84.3), Vector2(28.4, 82),
		Vector2(33.2, 77.2), Vector2(33.2, 70.8), Vector2(29.2, 66.1), Vector2(41.1, 66.1),
	],
	[
		Vector2(41.1, 66.1), Vector2(38, 60.5), Vector2(31.6, 58.1), Vector2(21.3, 56.5),
		Vector2(16.5, 52.5), Vector2(18.9, 47), Vector2(25.2, 44.6), Vector2(29.8, 43),
		Vector2(30, 39),
	],
]
## Distance along each leg and its half-width in cells. The profiles alternate
## short pinches with wider markets so the bends reveal distinct spaces.
const ROAD_WIDTHS := [
	[Vector2(0, 2.45), Vector2(0.13, 1.75), Vector2(0.23, 1.63), Vector2(0.32, 2.48),
		Vector2(0.40, 2.88), Vector2(0.54, 3.88), Vector2(0.65, 3.28), Vector2(0.76, 2.32),
		Vector2(0.87, 1.72), Vector2(0.94, 2.28), Vector2(1, 2.45)],
	[Vector2(0, 2.45), Vector2(0.12, 1.76), Vector2(0.21, 2.53), Vector2(0.30, 3.70),
		Vector2(0.37, 3.48), Vector2(0.44, 1.82), Vector2(0.53, 3.10), Vector2(0.63, 3.44),
		Vector2(0.73, 1.72), Vector2(0.81, 2.20), Vector2(0.91, 3.28), Vector2(1, 2.45)],
	[Vector2(0, 2.45), Vector2(0.12, 2.10), Vector2(0.23, 1.68), Vector2(0.30, 2.83),
		Vector2(0.37, 3.65), Vector2(0.47, 2.40), Vector2(0.55, 1.68), Vector2(0.63, 2.66),
		Vector2(0.69, 3.33), Vector2(0.76, 3.77), Vector2(0.85, 1.76), Vector2(1, 2.45)],
	[Vector2(0, 2.45), Vector2(0.14, 1.85), Vector2(0.24, 2.45), Vector2(0.36, 3.43),
		Vector2(0.43, 3.35), Vector2(0.51, 2.72), Vector2(0.60, 1.75), Vector2(0.71, 2.90),
		Vector2(0.78, 2.75), Vector2(0.87, 1.78), Vector2(0.96, 2.23), Vector2(1, 2.45)],
]
const CAPRESE_RESCUE_BAY := Rect2i(26, 68, 6, 5)
const CAPRESE_AMBUSH_CELL := Vector2(31.5, 68.5)
const ROAD_POCKETS := [
	[1, Rect2i(0, 168, 5, 4)],
	[1, Rect2i(37, 137, 5, 4)],
	[2, Rect2i(11, 95, 5, 4)],
	[2, CAPRESE_RESCUE_BAY],
]
# Former side passages. Only a shallow recess remains at each mouth; the rest
# is sealed by collapsed festival masonry so neither players nor enemies can
# disappear into decorative dead ends.
const SIDE_ALLEYS := [
	[0, [Vector2(29.2, 206.8), Vector2(24, 203.9), Vector2(20, 199.4), Vector2(17, 196.2)]],
	[1, [Vector2(10.1, 166.2), Vector2(10, 159), Vector2(6.8, 155.2), Vector2(7.8, 149.4)]],
	[1, [Vector2(35.4, 128.0), Vector2(41.0, 124.5), Vector2(41.5, 119.2)]],
	[2, [Vector2(16.1, 95.4), Vector2(21.7, 96.3), Vector2(27.1, 97.8), Vector2(31.1, 95.1)]],
	[3, [Vector2(32.2, 58.4), Vector2(36.2, 54.3), Vector2(40.7, 53), Vector2(43.5, 48.6)]],
]
const MARKET_SHORTCUT := [Vector2(10.1, 166.2), Vector2(13.5, 156.5), Vector2(15.5, 143.5), Vector2(22.5, 132.0), Vector2(28.0, 122.5)]
const MARKET_REFUGE_APPROACH := Rect2i(19, 119, 11, 7)
const PLAZA_SWEEP_CELL := Vector2(27.5, 28.5)
## 1구간 끝, 급수 마당 바로 앞에서 길을 막는 잔해(`TomatinaRubbleGate`). 동쪽으로 뻗은
## 짧은 직선 구간(셀 x=33, y=197~200)을 끝까지 막는다. 소스로는 부서지지 않고 브루트가
## 돌진으로 `RUBBLE_GATE_HITS`번 들이받아야 무너진다. 다가오는 길은 서쪽이다.
const RUBBLE_GATE_CELL := Vector2(33.5, 199.0)
const RUBBLE_GATE_SIZE := Vector3(3.0, 3.4, 4.0 * StreetMap.CELL - 0.03)
const RUBBLE_GATE_HITS := 3
const RUBBLE_GATE_NAME := "RubbleGate"
const CLOSED_PASSAGE_STUB := 0.56
const CLOSED_PASSAGE_BARRIER := 0.43
const TRUCK_ROW := 44.0
const SIREN_CELL := Vector2(25.5, 27.5)
## 사이렌이 없는 맵(토마티나 맵이 아닌 `AuthoredMap`, 곧 사무실 연습장)에서 월드가 그래도 세우는
## 발전기를 치워 두는 칸: 그 맵의 바닥에서 300 m 넘게 떨어져 있다. 2026-12-14 전에는 연습장 맵이
## 이 값을 제 사이렌 자리로 적어 두었다.
const NO_SIREN_CELL := Vector2(29.0, 20.0)
const PRESS_KING_CELL := Vector2(35.5, 23.5)
const PRESS_KING_YAW := 2.55
const JUICE_ZONES: Array[Rect2i] = [
	Rect2i(1, 168, 16, 21),
	Rect2i(10, 144, 11, 19),
	Rect2i(8, 90, 13, 20),
	Rect2i(15, 47, 15, 12),
	Rect2i(28, 42, 4, 6),
]

static var _floor_legs: Dictionary
static var _floor_bounds := Rect2i()
static var _routes: Array[PackedVector2Array] = []
static var _layout_ready := false
static var _parked_trucks: Array[Dictionary] = []
static var _debris: Array[Dictionary] = []
static var _blocked_cells: Dictionary[int, Dictionary] = {}

## 노드로 편집한 맵, 또는 null이면 이 파일의 원래 코드 설계. 토마티나 맵이면
## `TomatinaAuthoredMap`이고, 다른 맵(사무실 연습장)이면 토마티나만의 것이 없는 `AuthoredMap`이다:
## 그때 피난처와 쓰러진 사람은 없고, 사이렌과 소방차는 바닥에서 먼 곳에 치워 둔다.
## 월드가 빌드 직전에 `use_authored`로 정한다. null일 때의 동작은 전과 같다.
static var authored = null


## 맵 설계를 바꾸고 캐시를 비운다. null이면 원래 코드 맵으로 돌아간다.
static func use_authored(data) -> void:
	authored = data
	_floor_legs = {}
	_floor_bounds = Rect2i()
	_routes = []
	_layout_ready = false
	_parked_trucks.clear()
	_debris.clear()
	_blocked_cells.clear()


static func safe_rooms() -> Array[Rect2i]:
	if authored is TomatinaAuthoredMap:
		return authored.safe_rooms
	var none: Array[Rect2i] = []
	return SAFE_ROOMS if authored == null else none


static func safe_room_names() -> Array:
	if authored is TomatinaAuthoredMap:
		return authored.safe_room_names
	return SAFE_ROOM_NAMES if authored == null else []


static func siren_cell() -> Vector2:
	if authored is TomatinaAuthoredMap:
		return authored.siren_cell
	return SIREN_CELL if authored == null else NO_SIREN_CELL


static func route_points() -> Array:
	return authored.route_points if authored != null else ROUTE_POINTS


## 벽 충돌 상자들(바닥부터 BOUNDARY_HEIGHT). 노드 맵에 Walls가 있으면 그 노드들 그대로.
static func boundary_boxes() -> Array[Dictionary]:
	if authored != null and authored.has_walls:
		return authored.walls.duplicate(true)
	var out: Array[Dictionary] = []
	for box in StreetMap.wall_boxes():
		var position: Vector3 = box["position"]
		var size: Vector3 = box["size"]
		var low := ground_height(position)
		var high := low
		var half_run := Vector3(size.x, 0.0, size.z) * 0.5
		for fraction in [-1.0, -0.5, 0.5, 1.0]:
			var at_height := ground_height(position + half_run * float(fraction))
			low = minf(low, at_height)
			high = maxf(high, at_height)
		size.y = BOUNDARY_HEIGHT + high - low
		position.y = low + size.y * 0.5
		out.push_back({"position": position, "size": size})
	return out


## A vertical, movement-only perimeter. Building roofs and rubble can be
## climbed without leaving a route over the low facade or through a corner.
static func boundary_guard_faces() -> PackedVector3Array:
	var floor := floor_cells()
	var faces := PackedVector3Array()
	for cell: Vector2i in floor:
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			if floor.has(cell + step):
				continue
			var corner := cell + Vector2i(maxi(0, step.x), maxi(0, step.y))
			var along := Vector2i(absi(step.y), absi(step.x))
			var a := StreetMap.cell_corner(corner) + Vector3.DOWN * 16.0
			var b := StreetMap.cell_corner(corner + along) + Vector3.DOWN * 16.0
			var c := b + Vector3.UP * 48.0
			var d := a + Vector3.UP * 48.0
			faces.append_array(PackedVector3Array([a, b, c, a, c, d]))
	return faces


## The first player gets the centered arrival shot; teammates start beside the truck.
const SPAWNS := [
	Vector3(0.0, 1.28, 15.0),
	Vector3(1.8, 1.28, 8.4),
	Vector3(-1.9, 1.28, 11.6),
	Vector3(1.8, 1.28, 11.6),
]


static func start_arrow() -> Vector3:
	if authored != null:
		var at: Vector3 = authored.start_arrow
		return at + Vector3.UP * authored.ground_delta(at)
	return entrance_position() + Vector3.FORWARD * 1.7


static func spawn_position(slot: int) -> Vector3:
	if authored != null and not authored.spawns.is_empty():
		var at: Vector3 = authored.spawns[slot % authored.spawns.size()]
		return at + Vector3.UP * authored.ground_delta(at)
	return SPAWNS[slot % SPAWNS.size()] + entrance_position()


static func entrance_position() -> Vector3:
	return at_cell(ENTRANCE_CELL)


static func party_truck_position() -> Vector3:
	return entrance_position() + Vector3(7.1, 0.0, 7.4)


static func uses_festival_entrance() -> bool:
	return authored == null or is_production_map()


## 실제 게임의 토마티나 맵(구운 맵 씬)인가. 시험용 노드 맵이나 토마티나 맵이 아닌 맵은 아니다.
static func is_production_map() -> bool:
	return authored is TomatinaAuthoredMap and authored.production_map


static func entrance_obstacles() -> Array[Dictionary]:
	# 노드 맵에는 축제 입구(문·봉고)가 없다: 그 자리는 맵 씬이 정한다.
	if not uses_festival_entrance():
		return []
	var gate := entrance_position()
	var truck := party_truck_position()
	return [
		{"name": "EntrancePierLeft", "position": gate + Vector3(-5.95, 2.05, 0.0),
			"size": Vector3(1.82, 4.1, 1.96)},
		{"name": "EntrancePierRight", "position": gate + Vector3(5.95, 2.05, 0.0),
			"size": Vector3(1.82, 4.1, 1.96)},
		{"name": "PartyBongo", "position": truck + Vector3.UP * 1.45,
			"size": Vector3(2.48, 2.9, 6.22)},
	]


const PLAZA_ELITES := [
	["TOMATO_BRUTE", Vector2(30.5, 37.5)],
	["CAPRESE_CRAWLER", Vector2(23.5, 33.5)],
	["TOMATO_BRUTE", Vector2(30.0, 29.5)],
	["TOMATO_BRUTE", Vector2(34.0, 30.0)],
	["KETCHUP_SPITTER", Vector2(24.5, 28.5)],
	["KETCHUP_SPITTER", Vector2(36.0, 26.5)],
]
const ALLEY_ELITES := [
	["CAPRESE_CRAWLER", 2, 0.36],
]
const STREET_ELITES := [
	["KETCHUP_SPITTER", STREET_PROFILE.TERRACE_SPITTER, &"terrace_spitter"],
	["BOWLING_TOMATO", STREET_PROFILE.MARKET_CREST, &"market_bowler"],
	["BOWLING_TOMATO", STREET_PROFILE.CROSS_STREET_BOWLER, &"cross_street_bowler"],
	["TOMATO_BRUTE", STREET_PROFILE.MARKET_AMBUSH, &"market_ambush"],
	["TOMATO_BRUTE", STREET_PROFILE.TRUCK_AMBUSH, &"truck_ambush"],
	["KETCHUP_SPITTER", Vector2(29.42, 218.5), &"terrace_spitter"],
	["KETCHUP_SPITTER", Vector2(13.5, 166.42), &"terrace_spitter"],
	["KETCHUP_SPITTER", Vector2(35.42, 71.5), &"terrace_spitter"],
	["KETCHUP_SPITTER", Vector2(33.42, 38.5), &"terrace_spitter"],
	["BOWLING_TOMATO", STREET_PROFILE.TERRACE_BOWLER, &"terrace_bowler"],
	["BOWLING_TOMATO", STREET_PROFILE.RESCUE_CLIMB_BOWLER, &"rescue_climb_bowler"],
]
# Every truck that matters is on the third leg, between the market refuge and
# the festival office: two stranded vans, the two brute trucks, two more
# stranded vans (`TomatinaTruckRescue.SITES`). The brute truck that stood on
# the first leg is gone, and the one from the last leg stands here.
const STREET_REINFORCEMENTS := [
	["TOMATO_BRUTE", Vector2(26.5, 83.5), &"truck_ambush_rescue"],
	["BOWLING_TOMATO", Vector2(18.42, 162.64), &"market_bowler_north"],
	["BOWLING_TOMATO", Vector2(19.09, 163.95), &"market_bowler_south"],
	["BOWLING_TOMATO", Vector2(27.35, 209.58), &"terrace_bowler_west"],
	["BOWLING_TOMATO", Vector2(16.26, 91.86), &"rescue_climb_bowler_west"],
	["BOWLING_TOMATO", Vector2(31.85, 42.2), &"cross_street_bowler_south"],
]
const BOWLER_TARGETS := {
	&"market_bowler": STREET_PROFILE.MARKET_APPROACH,
	&"market_bowler_north": Vector2(14.09, 164.2),
	&"market_bowler_south": Vector2(14.41, 165.24),
	&"cross_street_bowler": STREET_PROFILE.CROSS_STREET_BOWLER + Vector2.LEFT,
	&"cross_street_bowler_south": Vector2(31.1, 42.04),
	&"terrace_bowler": Vector2(26.4, 215.8),
	&"terrace_bowler_west": Vector2(26.04, 215.24),
	&"rescue_climb_bowler": Vector2(15.5, 97.25),
	&"rescue_climb_bowler_west": Vector2(15.15, 96.69),
}

const ARCADES := [
	[Vector2i(29, 218), Vector2i.RIGHT], [Vector2i(28, 217), Vector2i.RIGHT],
	[Vector2i(25, 211), Vector2i.LEFT], [Vector2i(25, 210), Vector2i.LEFT],
	[Vector2i(13, 166), Vector2i.DOWN], [Vector2i(14, 166), Vector2i.DOWN],
	[Vector2i(15, 166), Vector2i.DOWN], [Vector2i(16, 165), Vector2i.DOWN],
	[Vector2i(19, 165), Vector2i.DOWN], [Vector2i(20, 165), Vector2i.DOWN],
	[Vector2i(21, 164), Vector2i.DOWN], [Vector2i(22, 164), Vector2i.DOWN],
	[Vector2i(35, 71), Vector2i.RIGHT], [Vector2i(36, 72), Vector2i.RIGHT],
	[Vector2i(33, 37), Vector2i.RIGHT], [Vector2i(33, 38), Vector2i.RIGHT],
	[Vector2i(33, 39), Vector2i.RIGHT], [Vector2i(33, 40), Vector2i.RIGHT],
]
const ARCADE_CLEARANCE := 3.45
# The market road drops up to 0.72 m between the curb and the outer foot.
# Extend the shaft below the road without moving the deck or widening the pier.
const ARCADE_FOOTING := 0.80
const ARCADE_PIER_HEIGHT := ARCADE_CLEARANCE + ARCADE_FOOTING
const ARCADE_PIER_CENTRE_Y := (ARCADE_CLEARANCE - ARCADE_FOOTING) * 0.5
const ARCADE_DECK_TOP := 3.91
const ARCADE_DEPTH := 3.45
const ARCADE_PIER_X := -1.62
const ARCADE_PIER_Z := 3.03


static func arcade_fronts() -> Array[Transform3D]:
	var fronts: Array[Transform3D] = []
	if not street_profile_enabled():
		return fronts
	_ensure_layout()
	for entry in ARCADES:
		var cell: Vector2i = entry[0]
		var edge: Vector2i = entry[1]
		if not _floor_legs.has(cell) or _floor_legs.has(cell + edge):
			continue
		var curb := Vector2(cell) + Vector2.ONE * 0.5 + Vector2(edge) * 0.5
		var facing := Vector3(-edge.x, 0.0, -edge.y)
		fronts.push_back(Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.z)), at_cell(curb)))
	return fronts


static func market_corner_box() -> Dictionary:
	return metre_box(Vector2(21.75, 164.39), Vector3(1.35, 6.1, 5.8), "MarketCornerPier", Color("bda187"))


static func balcony_deck_height(at: Vector3) -> float:
	for front in arcade_fronts():
		var local := front.affine_inverse() * at
		if absf(local.x) < StreetMap.CELL * 0.5 and local.z > 0.0 and local.z < ARCADE_DEPTH:
			return front.origin.y + ARCADE_DECK_TOP
	return INF


static func is_truck_ambush(tag: Variant) -> bool:
	return (tag is StringName or tag is String) and String(tag).begins_with("truck_ambush")


static func breakout_truck_boxes(tag := &"") -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	if not street_profile_enabled():
		return boxes
	var actors: Array = authored.roster if authored != null else STREET_ELITES + STREET_REINFORCEMENTS
	for actor: Array in actors:
		if actor.size() < 3 or not is_truck_ambush(actor[2]) or (tag != &"" and actor[2] != tag):
			continue
		var cargo: Vector2 = actor[1]
		var suffix := String(actor[2]).trim_prefix("truck_ambush")
		boxes.append(metre_box(cargo, Vector3(3.5, 3.25, 3.85), "AmbushTruckCargo" + suffix, Color("375b57")))
		boxes.append(metre_box(cargo + Vector2.DOWN * (3.10 / StreetMap.CELL),
			Vector3(3.15, 3.05, 2.45), "AmbushTruckCab" + suffix, Color("bdd2ad")))
	return boxes


# Each group is centred on a distance along its leg.
const GRUNT_PACKS := [
	[0, 0.19, 16], [0, 0.46, 20], [0, 0.77, 24],
	[1, 0.13, 14], [1, 0.30, 13], [1, 0.48, 12], [1, 0.68, 19], [1, 0.89, 14],
	[2, 0.21, 16], [2, 0.51, 17], [2, 0.76, 14],
	[3, 0.36, 16], [3, 0.66, 14],
]
# Leg, trip point past the mouth of a side alley, then the forward and rear threats.
const ALLEY_AMBUSHES := []
const ALLEY_REINFORCEMENT := &"alley_reinforcement"
# The closed passages deliberately contain no ambush or reinforcement roster.
const ALLEY_REINFORCEMENTS := []
const REINFORCEMENT_GRUNTS := 8


static func refuge_shower_at(room: int) -> Vector3:
	var courtyard := safe_rooms()[room]
	return at_cell(Vector2(courtyard.end.x - 1.0, courtyard.position.y + 1.15))


## The white cross on the shower post's blue plate, which the wash prompt is
## pinned beside. From the RefugeShower model: 1.83 m up, 0.964 m behind the
## nozzle (Blender +Y is Godot -Z), placed unturned.
static func refuge_shower_marker_at(room: int) -> Vector3:
	return refuge_shower_at(room) + Vector3(0.0, 1.83, -0.964)


static func refuge_shop_at(room: int) -> Vector3:
	return refuge_counter_at(room) + Vector3.BACK * 1.65


static func refuge_counter_at(room: int) -> Vector3:
	return at_cell(Vector2(safe_rooms()[room].position) + Vector2(1.7, 0.53))


static func safe_room_at(cell: Vector2i) -> int:
	var rooms := safe_rooms()
	for index in rooms.size():
		if rooms[index].has_point(cell):
			return index
	return -1


## Pursuit stays within the curved leg where an enemy spawned.
static func encounter_at(cell: Vector2i) -> int:
	_ensure_layout()
	return int(_floor_legs.get(cell, -1))


static func sector_at(at: Vector3) -> int:
	var cell := StreetMap.cell_at(at)
	var sector := encounter_at(cell)
	if sector >= 0:
		return sector
	# Buildings outside the road lattice follow the south-to-north route.
	var rooms := safe_rooms()
	for index in rooms.size():
		if cell.y >= rooms[index].get_center().y:
			return index
	return rooms.size()


static func roster(changes: Array = []) -> Array:
	# 노드 맵의 적은 사람이 직접 놓은 자리 그대로다. 경로 정렬로 옮기지 않는다.
	if authored != null:
		return authored.roster.duplicate(true)
	var props := debris_boxes()
	props.append_array(parked_trucks())
	props.push_back(fire_truck_box())
	props.append_array(breakout_truck_boxes())
	var taken := _box_cells(props)
	taken.merge(market_gate_cells())
	taken[Vector2i(PRESS_KING_CELL)] = true
	var out := PLAZA_ELITES.duplicate()
	for elite in PLAZA_ELITES:
		taken[Vector2i((elite[1] as Vector2).floor())] = true
	var ambush := Vector2i(CAPRESE_AMBUSH_CELL.floor())
	if not taken.has(ambush):
		taken[ambush] = true
		out.append(["CAPRESE_CRAWLER", CAPRESE_AMBUSH_CELL])
	else:
		var cells := _nearby_open_cells(2, CAPRESE_AMBUSH_CELL, taken, 14.0)
		if not cells.is_empty():
			taken[cells[0]] = true
			out.append(["CAPRESE_CRAWLER", Vector2(cells[0]) + Vector2(0.5, 0.5)])
	for entry in ALLEY_ELITES:
		var pose := _route_pose(int(entry[1]), float(entry[2]))
		var cells := _nearby_open_cells(int(entry[1]), pose[0], taken, 14.0)
		if not cells.is_empty():
			var cell: Vector2i = cells[0]
			taken[cell] = true
			out.push_back([entry[0], Vector2(cell) + Vector2(0.5, 0.5)])
	for entry in STREET_ELITES:
		var at: Vector2 = entry[1]
		taken[Vector2i(at.floor())] = true
		out.push_back(entry.duplicate())
	for entry in STREET_REINFORCEMENTS:
		taken[Vector2i((entry[1] as Vector2).floor())] = true
	for cell in _grunt_cells(taken):
		out.push_back(["TOMATO_GRUNT", cell])
	# Keep the plaza guard order, including the grunt burst tiers keyed by index.
	for group in ALLEY_AMBUSHES.size():
		var ambush_plan: Array = ALLEY_AMBUSHES[group]
		for entry in ambush_plan[2]:
			var cell: Vector2i = entry[1]
			taken[cell] = true
			out.push_back([entry[0], Vector2(cell) + Vector2.ONE * 0.5, group])
	_add_alley_reinforcements(out, taken)
	# Keep the existing enemy indices and grunt burst tiers stable.
	out.append_array(STREET_REINFORCEMENTS)
	return _align_roster_to_route(out, props, changes)


## Do not scatter combatants into the dead ends carved for scenery. Keep
## encounter/ambush tags and ordering identical on every network peer.
const ROSTER_ROUTE_REACH := 3.25

static func route_distance(at: Vector2, leg: int) -> float:
	_ensure_layout()
	if leg < 0 or leg >= _routes.size():
		return INF
	var closest := INF
	var curve := _routes[leg]
	for index in range(1, curve.size()):
		closest = minf(closest, at.distance_to(Geometry2D.get_closest_point_to_segment(
			at, curve[index - 1], curve[index])))
	return closest


static func _align_roster_to_route(entries: Array, props: Array,
		changes: Array = []) -> Array:
	_ensure_layout()
	var blocked := _box_cells(props)
	blocked.merge(market_gate_cells())
	blocked[Vector2i(PRESS_KING_CELL)] = true
	var candidates := {}
	for cell: Vector2i in _floor_legs:
		var at := Vector2(cell) + Vector2.ONE * 0.5
		var leg: int = _floor_legs[cell]
		if blocked.has(cell) or safe_room_at(cell) >= 0:
			continue
		if PLAZA.has_point(cell) or route_distance(at, leg) <= ROSTER_ROUTE_REACH:
			candidates[cell] = true
	# Restrict cells to connected road space, using the same cardinal movement
	# as StreetNav. Near-centre road cells seed the flood; props remain solid.
	var reachable := {}
	var queue: Array[Vector2i] = []
	for cell: Vector2i in candidates:
		if route_distance(Vector2(cell) + Vector2.ONE * 0.5, _floor_legs[cell]) <= 1.0:
			reachable[cell] = true
			queue.append(cell)
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if candidates.has(next) and not reachable.has(next) and _floor_legs[next] == _floor_legs[cell]:
				reachable[next] = true
				queue.append(next)
	# Reserve valid existing positions first, so moving one stray cannot
	# displace another correctly placed pack. Duplicate cells are relocated too.
	var used := {}
	var keep := {}
	for index in entries.size():
		var cell := Vector2i((entries[index][1] as Vector2).floor())
		var entry: Array = entries[index]
		# Balcony guards stand on a deck above the street. The truck brute owns
		# the cargo cell while concealed, until its first charge opens it.
		var fixed: bool = entry.size() > 2 and (entry[2] == &"terrace_spitter" or is_truck_ambush(entry[2]))
		if (reachable.has(cell) or fixed) and not used.has(cell):
			used[cell] = true
			keep[index] = true
	var out: Array = []
	for index in entries.size():
		var entry: Array = entries[index].duplicate()
		if keep.has(index):
			out.append(entry)
			continue
		var original: Vector2 = entry[1]
		var leg := encounter_at(Vector2i(original.floor()))
		var best := Vector2i.ZERO
		var best_distance := INF
		for cell: Vector2i in reachable:
			if used.has(cell) or _floor_legs[cell] != leg:
				continue
			var distance := original.distance_squared_to(Vector2(cell) + Vector2.ONE * 0.5)
			if distance < best_distance:
				best_distance = distance
				best = cell
		# Avoid moving a stray into a different fight far along the same leg.
		if best_distance <= 8.0 * 8.0:
			entry[1] = Vector2(best) + Vector2.ONE * 0.5
			used[best] = true
			out.append(entry)
			changes.append({"kind": entry[0], "from": str(original), "to": str(entry[1])})
		else:
			changes.append({"kind": entry[0], "from": str(original), "removed": true})
	return out


static func _add_alley_reinforcements(out: Array, taken: Dictionary) -> void:
	for pack in ALLEY_REINFORCEMENTS:
		var leg: int = pack[0]
		var pose := _route_pose(leg, float(pack[1]))
		var nearby := _nearby_open_cells(leg, pose[0], taken, 3.25)
		if leg == 3:
			nearby = nearby.filter(func(cell: Vector2i) -> bool:
				return cell.y >= PLAZA.end.y)
		if nearby.is_empty():
			continue
		var lead: Vector2i = nearby.pop_front()
		taken[lead] = true
		out.push_back([pack[2], Vector2(lead) + Vector2.ONE * 0.5, ALLEY_REINFORCEMENT])
		var grunts: Array[Vector2] = []
		_add_grunt_pack(grunts, nearby, REINFORCEMENT_GRUNTS, taken)
		for cell in grunts:
			out.push_back(["TOMATO_GRUNT", cell, ALLEY_REINFORCEMENT])


static func grunt_cells() -> Array[Vector2]:
	var cells: Array[Vector2] = []
	for entry in roster():
		if entry[0] == "TOMATO_GRUNT":
			cells.push_back(entry[1])
	return cells


static func _grunt_cells(taken: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for pack in GRUNT_PACKS:
		var leg: int = pack[0]
		var pose := _route_pose(leg, float(pack[1]))
		var nearby := _nearby_open_cells(leg, pose[0], taken, 13.0)
		_add_grunt_pack(out, nearby, int(pack[2]), taken)
	var plaza := _nearby_open_cells(3, Vector2(30, 29), taken, 11.0)
	plaza = plaza.filter(func(cell: Vector2i) -> bool:
		return PLAZA.has_point(cell) and cell.y >= 24 and cell.y < 34)
	_add_grunt_pack(out, plaza, 36, taken)
	return out


static func _add_grunt_pack(out: Array[Vector2], cells: Array[Vector2i],
		count: int, taken: Dictionary) -> void:
	var span := mini(cells.size(), count * 3)
	count = mini(count, span)
	for index in count:
		var pick := int((float(index) + 0.5) * span / count)
		var cell := cells[pick]
		taken[cell] = true
		out.push_back(Vector2(cell) + Vector2(0.5, 0.5))


static func _nearby_open_cells(leg: int, at: Vector2, taken: Dictionary,
		reach: float) -> Array[Vector2i]:
	_ensure_layout()
	var out: Array[Vector2i] = []
	for cell: Vector2i in _floor_legs:
		if _floor_legs[cell] == leg and not taken.has(cell) \
				and (Vector2(cell) + Vector2(0.5, 0.5)).distance_squared_to(at) < reach * reach:
			out.push_back(cell)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(at) \
			< (Vector2(b) + Vector2(0.5, 0.5)).distance_squared_to(at))
	return out


## Where the horde comes in from once the party is on the plaza: its edges,
## cycled through in this order so every peer agrees on body N's position.
const HORDE_EDGES := [
	[Vector2(21.5, 25.5), Vector2(22.5, 24.5), Vector2(21.5, 26.5),
		Vector2(22.5, 28.5), Vector2(21.5, 30.5), Vector2(22.5, 30.5)],
	[Vector2(38.5, 23.5), Vector2(37.5, 24.5), Vector2(38.5, 26.5),
		Vector2(37.5, 27.5), Vector2(38.5, 29.5), Vector2(37.5, 30.5)],
	[Vector2(23.5, 23.5), Vector2(26.5, 23.5), Vector2(26.5, 24.5),
		Vector2(33.5, 23.5), Vector2(34.5, 23.5), Vector2(35.5, 24.5)],
]


# --- the three calls StreetMap forwards ---------------------------------------

static func floor_cells() -> Dictionary:
	_ensure_layout()
	return _floor_legs.duplicate()


static func bounds() -> Rect2i:
	_ensure_layout()
	return _floor_bounds


static func _ensure_layout() -> void:
	if _layout_ready:
		return
	_layout_ready = true
	if authored != null:
		_ensure_authored_layout()
		return
	for leg in ROUTE_POINTS.size():
		var points: Array = ROUTE_POINTS[leg]
		var curve := PackedVector2Array([points[0]])
		for index in range(1, points.size()):
			var a: Vector2 = points[index - 1]
			var b: Vector2 = points[index]
			curve.push_back(a.lerp(b, 0.22))
			curve.push_back(a.lerp(b, 0.78))
		curve.push_back(points.back())
		_routes.push_back(curve)
		var total := _curve_length(curve)
		var traveled := 0.0
		for index in range(1, curve.size()):
			var a := curve[index - 1]
			var b := curve[index]
			var next := traveled + a.distance_to(b)
			_raster_segment(a, b, leg, 4.0, Vector2(traveled / total, next / total))
			traveled = next
	# Keep just enough of each old entrance to show the rubble closure. There is
	# no floor behind it, so the lattice and nav graph cannot retain a hidden
	# bypass or an isolated enemy pocket.
	for alley in SIDE_ALLEYS:
		var points: Array = alley[1]
		_raster_closed_stub(points[0], points[1], int(alley[0]), 1.23)
	_raster_closed_stub(MARKET_SHORTCUT[0], MARKET_SHORTCUT[1], 1, 1.65)
	_raster_closed_stub(MARKET_SHORTCUT[-1], MARKET_SHORTCUT[-2], 1, 1.65)
	for pocket in ROAD_POCKETS:
		_add_floor_rect(pocket[1], pocket[0])
	_add_floor_rect(START_PLAZA, 0)
	_add_floor_rect(FESTIVAL_ENTRANCE, 0)
	for rect in [FINISH_APPROACH, Rect2i(26, 44, 7, 3), Rect2i(26, 36, 8, 6), PLAZA, FIRE_BAY]:
		_add_floor_rect(rect, 3)
	for corner in PLAZA_CORNERS:
		_floor_legs.erase(corner)
	# This corner is cut off by the stalls on the first market bend.
	_floor_legs.erase(Vector2i(5, 186))
	for room in SAFE_ROOMS:
		_add_floor_rect(room, -1)
	_prune_closed_passage_pockets()
	for cell: Vector2i in _floor_legs:
		var pixel := Rect2i(cell, Vector2i.ONE)
		_floor_bounds = pixel if not _floor_bounds.has_area() else _floor_bounds.merge(pixel)


## 노드 맵: 바닥은 GridMap에 칠한 칸 그대로, 경로는 Path3D 점을 원래와 같은 방식으로 다듬는다.
## 막힌 골목 가지치기는 하지 않는다 -- 칠한 칸은 칠한 그대로 둔다.
static func _ensure_authored_layout() -> void:
	_floor_legs = authored.floor_legs.duplicate()
	for points: Array in authored.route_points:
		if points.is_empty():
			_routes.push_back(PackedVector2Array())
			continue
		var curve := PackedVector2Array([points[0]])
		for index in range(1, points.size()):
			var a: Vector2 = points[index - 1]
			var b: Vector2 = points[index]
			curve.push_back(a.lerp(b, 0.22))
			curve.push_back(a.lerp(b, 0.78))
		curve.push_back(points.back())
		_routes.push_back(curve)
	for cell: Vector2i in _floor_legs:
		var pixel := Rect2i(cell, Vector2i.ONE)
		_floor_bounds = pixel if not _floor_bounds.has_area() else _floor_bounds.merge(pixel)


static func _raster_segment(a: Vector2, b: Vector2, leg: int,
		radius: float, progress := Vector2(-1.0, -1.0)) -> void:
	var span := b - a
	var span_squared := span.length_squared()
	if span_squared <= 0.0:
		return
	var low := Vector2i((a.min(b) - Vector2.ONE * radius).floor())
	var high := Vector2i((a.max(b) + Vector2.ONE * radius).ceil())
	for y in range(low.y, high.y):
		for x in range(low.x, high.x):
			var point := Vector2(x + 0.5, y + 0.5)
			var fraction := clampf((point - a).dot(span) / span_squared, 0.0, 1.0)
			var width := _road_radius(leg, lerpf(progress.x, progress.y, fraction)) \
				if progress.x >= 0.0 else radius
			if point.distance_squared_to(a + span * fraction) <= width * width:
				_floor_legs[Vector2i(x, y)] = leg


static func _raster_closed_stub(mouth: Vector2, inward: Vector2, leg: int, radius: float) -> void:
	_raster_segment(mouth, mouth.lerp(inward, CLOSED_PASSAGE_STUB), leg, radius)


static func _prune_closed_passage_pockets() -> void:
	var blocked := _box_cells(closed_passage_boxes())
	var start := Vector2i(START_PLAZA.get_center())
	var reached := {start: true}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if _floor_legs.has(next) and not blocked.has(next) and not reached.has(next):
				reached[next] = true
				frontier.push_back(next)
	for cell: Vector2i in _floor_legs.keys():
		if not blocked.has(cell) and not reached.has(cell):
			_floor_legs.erase(cell)


static func _add_floor_rect(rect: Rect2i, leg: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_floor_legs[Vector2i(x, y)] = leg


static func _road_radius(leg: int, fraction: float) -> float:
	var profile: Array = ROAD_WIDTHS[leg]
	for index in range(1, profile.size()):
		var next: Vector2 = profile[index]
		if fraction <= next.x:
			var previous: Vector2 = profile[index - 1]
			var blend := inverse_lerp(previous.x, next.x, fraction)
			return lerpf(previous.y, next.y, smoothstep(0.0, 1.0, blend))
	return (profile.back() as Vector2).y


static func _curve_length(curve: PackedVector2Array) -> float:
	var length := 0.0
	for index in range(1, curve.size()):
		length += curve[index - 1].distance_to(curve[index])
	return length


static func _route_pose(leg: int, fraction: float) -> Array[Vector2]:
	_ensure_layout()
	if leg < 0 or leg >= _routes.size() or _routes[leg].size() < 2:
		var only := _routes[leg][0] if leg >= 0 and leg < _routes.size() and _routes[leg].size() == 1 \
			else Vector2.ZERO
		return [only, Vector2.UP]
	var curve := _routes[leg]
	var remaining := fraction * _curve_length(curve)
	for index in range(1, curve.size()):
		var segment := curve[index] - curve[index - 1]
		var span := segment.length()
		if remaining <= span and span > 0.0:
			return [curve[index - 1] + segment * (remaining / span), segment / span]
		remaining -= span
	return [curve[-1], (curve[-1] - curve[-2]).normalized()]


## Street cells something is standing on. Every box a body cannot walk through
## -- debris, the sauce trucks, the fire truck -- except the tomato heap in the
## truck's gap, which is jumped and is left out so a route through the
## chokepoint still exists.
static func market_gate_cells() -> Dictionary:
	return _box_cells(closed_passage_boxes().filter(func(box: Dictionary) -> bool:
		return String(box["name"]).begins_with("ClosedShortcut")))


static func blocked_cells(include_breakout_truck := true, include_charge_props := true) -> Dictionary:
	var key := int(include_breakout_truck) | (int(include_charge_props) << 1)
	if _blocked_cells.has(key):
		return _blocked_cells[key].duplicate()
	var props: Array[Dictionary] = []
	for box in debris_boxes() + parked_trucks():
		if box.get("jumpable", false) or (not include_charge_props and is_charge_prop(box)):
			continue
		props.push_back(box)
	props.append_array(entrance_obstacles())
	if include_breakout_truck:
		props.append_array(breakout_truck_boxes())
	_blocked_cells[key] = _box_cells(props)
	return _blocked_cells[key].duplicate()


## The lattice cells the boxes' footprints cover.
static func _box_cells(props: Array[Dictionary]) -> Dictionary:
	var covered := {}
	for box in props:
		var position: Vector3 = box["position"]
		var size: Vector3 = box["size"]
		var first := Vector2i(
			int(floor((position.x - size.x * 0.5) / StreetMap.CELL)) + StreetMap.ORIGIN_CELL.x,
			int(floor((position.z - size.z * 0.5) / StreetMap.CELL)) + StreetMap.ORIGIN_CELL.y)
		var last := Vector2i(
			int(floor((position.x + size.x * 0.5 - 0.001) / StreetMap.CELL)) + StreetMap.ORIGIN_CELL.x,
			int(floor((position.z + size.z * 0.5 - 0.001) / StreetMap.CELL)) + StreetMap.ORIGIN_CELL.y)
		for j in range(first.y, last.y + 1):
			for i in range(first.x, last.x + 1):
				covered[Vector2i(i, j)] = true
	return covered


# --- positions ----------------------------------------------------------------

## A fractional cell as a point on the ground.
static func at_cell(cell: Vector2) -> Vector3:
	var at := Vector3(
		(cell.x - float(StreetMap.ORIGIN_CELL.x)) * StreetMap.CELL,
		0.0,
		(cell.y - float(StreetMap.ORIGIN_CELL.y)) * StreetMap.CELL)
	at.y = ground_height(at)
	return at


static func ground_height(at: Vector3) -> float:
	if authored != null:
		return authored.ground_height(at)
	return STREET_PROFILE.height_at(at, SAFE_ROOMS)


static func ground_mesh_spacing() -> float:
	return 1.0 if authored != null and not authored.ground_edits.is_empty() else 2.0


static func ground_relief_bounds() -> Array[Rect2]:
	return authored.relief_bounds() if authored != null else STREET_PROFILE.relief_bounds()


static func street_profile_enabled() -> bool:
	return authored == null or (authored is TomatinaAuthoredMap and authored.street_profile_enabled)


## A box given in metres, placed by cell. For props that are a fixed real size
## -- the trucks -- rather than a share of the road.
static func metre_box(centre: Vector2, size: Vector3, name := "",
		color := Color("6d5a4e")) -> Dictionary:
	return {
		"name": name,
		"position": at_cell(centre) + Vector3(0.0, size.y * 0.5, 0.0),
		"size": size,
		"color": color,
	}


static func rect_world(rect: Rect2i) -> Rect2:
	var corner := at_cell(Vector2(rect.position))
	return Rect2(Vector2(corner.x, corner.z),
		Vector2(float(rect.size.x), float(rect.size.y)) * StreetMap.CELL)


static func plaza_rect() -> Rect2:
	return rect_world(PLAZA)


static func fire_truck_zone() -> Rect2:
	var truck := fire_truck_box()
	return Rect2(Vector2(truck.position.x-truck.size.x*.5-2.8,truck.position.z-truck.size.z*.5-2.8),Vector2(truck.size.x+5.6,truck.size.z+5.6))


static func in_rect(rect: Rect2, at: Vector3) -> bool:
	return rect.has_point(Vector2(at.x, at.z))


# --- props --------------------------------------------------------------------

const AFTERMATH_MODELS := [
	["CollapsedStall", Vector3(4.6, 1.85, 3.05)],
	["OverturnedHandcart", Vector3(2.7, 1.6, 3.55)],
	["CollapsedStoneWall", Vector3(4.1, 1.45, 1.9)],
	["BrokenFestivalBarrier", Vector3(3.8, 1.6, 1.6)],
]
const AFTERMATH_STOPS := [
	[0.12, 0.23, 0.38, 0.50, 0.56, 0.63, 0.72, 0.86],
	[0.08, 0.18, 0.27, 0.36, 0.48, 0.59, 0.68, 0.80, 0.88, 0.96],
	[0.10, 0.24, 0.35, 0.44, 0.55, 0.63, 0.73, 0.83, 0.94],
	[0.12, 0.22, 0.34, 0.43, 0.54, 0.65, 0.76, 0.88],
]


static func is_aftermath_prop(box: Dictionary) -> bool:
	return box.has("aftermath")


static func debris_boxes() -> Array[Dictionary]:
	if authored != null:
		return authored.debris.duplicate(true)
	if _debris.is_empty():
		_debris = _fixed_debris_boxes()
		_add_festival_aftermath(_debris)
		_add_route_supplies_and_cover(_debris)
		# 맨 끝에: 앞의 소품 번호(아트·벽 순서)가 그대로 남는다.
		_debris.push_back(rubble_gate_box())
	return _debris.duplicate(true)


## 1구간 끝의 잔해. 브루트가 세 번 들이받아야 무너지는 돌진 소품이다.
static func rubble_gate_box() -> Dictionary:
	var box := metre_box(RUBBLE_GATE_CELL, RUBBLE_GATE_SIZE, RUBBLE_GATE_NAME, RUBBLE)
	box["hits"] = RUBBLE_GATE_HITS
	return box


static func is_rubble_gate(box: Dictionary) -> bool:
	return box["name"] == RUBBLE_GATE_NAME


static func _fixed_debris_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	_add_closed_passage_debris(boxes)
	for leg in ROUTE_POINTS.size():
		var count: int = [5, 8, 8, 6][leg]
		for i in count:
			var fraction := lerpf(0.13, 0.88, float(i) / (count - 1))
			if leg == 3 and i == 1:
				fraction = 0.36
			elif leg == 3 and i == 2:
				fraction = 0.45
			var side := 1.0 if (i + leg) % 2 == 0 else -1.0
			if (leg == 1 and i == 4) or (leg == 2 and i == 5) or (leg == 3 and i == 2):
				side = 1.0
			var at := _alley_side(leg, fraction, side * 1.66)
			var stacked := i % 3 != 0
			var label := "TomatoCrateStack" if stacked else "TomatoCrates"
			var size := Vector3(2.7, 1.55, 1.45) if stacked else Vector3(2.6, 1.2, 1.1)
			boxes.push_back(metre_box(at, size, "%s%02d" % [label, boxes.size()], Color("8c7a4a")))
		for fraction in [0.25, 0.72]:
			var offset := 1.84 if fraction < 0.5 else -1.84
			if leg == 3 and fraction < 0.5:
				fraction = 0.21
			var at := _alley_side(leg, fraction, offset)
			boxes.push_back(metre_box(at, Vector3(2.1, 1.25, 1.4), "MarketBarrels", Color("8c7a4a")))
	# Smaller caches fill gaps between the larger trucks, beside the street.
	for leg in ROUTE_POINTS.size():
		var caches: Array = [
			[Vector2(0.27, -1.76), Vector2(0.55, 1.72), Vector2(0.69, -1.77)],
			[Vector2(0.37, 1.70), Vector2(0.93, 1.70)],
			[Vector2(0.18, -1.72), Vector2(0.41, 1.76), Vector2(0.90, 1.70)],
			[Vector2(0.26, 1.69), Vector2(0.46, -1.76), Vector2(0.73, -1.74)],
		][leg]
		for cache: Vector2 in caches:
			_add_supply_crate(boxes, _alley_side(leg, cache.x, cache.y))
	_add_side_street_cover(boxes)
	_add_supply_crate(boxes, ENTRANCE_REFILL_CRATE_CELL)
	_add_supply_crate(boxes, Vector2(33.5, 30.5))
	_add_supply_crate(boxes, Vector2(27.0, 34.2))
	for leg in ROUTE_POINTS.size():
		var fraction: float = [0.40, 0.53, 0.30, 0.51][leg]
		var pose := _route_pose(leg, fraction)
		var shoulder: float = [1.49, -1.60, 1.49, -1.49][leg]
		var at := _alley_side(leg, fraction, shoulder)
		boxes.push_back(_cargo_truck(at, pose[1], false))
	for entry in [[0, 0.54, -1.68], [1, 0.32, 1.76], [2, 0.75, 1.66]]:
		var at := _alley_side(int(entry[0]), float(entry[1]), float(entry[2]))
		boxes.push_back(metre_box(at, Vector3(4.4, 1.7, 3.0), "PlazaStallAlley"))
	for entry in [[1, 0.61, -1.73], [2, 0.37, 1.74], [3, 0.41, -1.77]]:
		var at := _alley_side(int(entry[0]), float(entry[1]), float(entry[2]))
		boxes.push_back(metre_box(at, Vector3(2.5, 1.0, 2.5), "PlazaTreeAlley"))
	var wreck_pose := _route_pose(2, 0.67)
	var wreck_at := _alley_side(2, 0.67, -1.28)
	boxes.push_back(_cargo_truck(wreck_at, wreck_pose[1], true))
	boxes.push_back(_cargo_truck(Vector2(28.9, TRUCK_ROW), Vector2.RIGHT, true))
	for at in [
		wreck_at + Vector2(0.58, -0.60), wreck_at + Vector2(0.37, 0.59),
		wreck_at + Vector2(-0.51, -0.43),
		Vector2(30.45, TRUCK_ROW + 0.46), Vector2(30.95, TRUCK_ROW - 0.04),
		Vector2(30.4, TRUCK_ROW - 0.7), Vector2(29.4, TRUCK_ROW + 0.72),
	]:
		var spill := metre_box(at, Vector3(2.1, 0.09, 1.15), "CrushedTomatoes", Color("c54d2d"))
		spill["jumpable"] = true
		boxes.push_back(spill)
	for room in SAFE_ROOMS:
		for side in [-1.0, 1.0]:
			var x: float = room.get_center().x + 0.5 + 1.7 * side
			_add_supply_crate(boxes, Vector2(x, room.end.y - 0.74))
		var centre := Vector2(room.position) + Vector2(room.size) * 0.5
		boxes.push_back(metre_box(centre, Vector3(1.8, 0.6, 1.8), "RefugeBrazier", Color("b85b28")))
	boxes.push_back(metre_box(Vector2(25.5, 26.5), Vector3(3.5, 1.9, 2.5), "SirenColumn"))
	boxes.push_back(metre_box(Vector2(23.0, 34.5), Vector3(3, 1.1, 3), "PlazaTreeWest"))
	boxes.push_back(metre_box(Vector2(37.0, 34.5), Vector3(3, 1.1, 3), "PlazaTreeEast"))
	# A row of vendor pitches on the south side, away from the delivery bays.
	for cell: Vector2 in [Vector2(23.75, 23.4), Vector2(25.3, 23.4), Vector2(26.65, 23.4)]:
		boxes.push_back(metre_box(cell, Vector3(4.4, 1.7, 2.8), "PlazaStallVendor"))
	_rubble(boxes, "Entry", Vector2(31.4, 223.8), Vector2(31.2, 224.5))
	boxes.push_back(metre_box(Vector2(22.5, 32.0), Vector3(2.6, 1.2, 1.1), "TomatoCrateStackPlazaWest"))
	boxes.push_back(metre_box(Vector2(36.0, 33.0), Vector3(2.6, 1.2, 1.1), "TomatoCratesPlazaEast"))
	boxes.push_back(metre_box(Vector2(24.5, 33.0), Vector3(2.6, 1.2, 1.1), "TomatoCratesPlazaWestFlank"))
	_wrecked_truck(boxes, "Plaza", Vector2(34.5, 34.5), Vector2(35.38, 34.5),
		Vector2(34.5, 33.5), Vector2(33.2, 33.9))
	return boxes


static func _add_route_supplies_and_cover(boxes: Array[Dictionary]) -> void:
	var taken := _box_cells(boxes + parked_trucks() + breakout_truck_boxes() + entrance_obstacles())
	_ensure_layout()
	for leg in ROUTE_POINTS.size():
		for fraction: float in [0.19, 0.45, 0.78, 0.89]:
			for side: float in [-1.0, 1.0]:
				var cell := _alley_side(leg, fraction, side * 1.87)
				var supply := metre_box(cell, Vector3(2.2, 1.2, 1.15),
					"TomatoCratesSupplyRoute%d_%02d" % [leg + 1, roundi(fraction * 100)])
				if _try_add_route_prop(boxes, taken, supply, leg):
					break
		for fraction: float in [0.29, 0.69]:
			var tank := fraction > 0.5
			for side: float in [1.0, -1.0]:
				var cell := _alley_side(leg, fraction, side * 1.76)
				if _try_add_route_prop(boxes, taken, _festival_cover(cell, tank), leg):
					break
	# Pockets beside the bowling lane give players distinct places to dodge into.
	for positions in [
			[Vector2(11.6, 164.6), Vector2(11.6, 167.1)],
			[Vector2(15.5, 162.5), Vector2(16.5, 161.5), Vector2(16.5, 166.5),
				Vector2(14.5, 162.5), Vector2(14.5, 167.5)],
			[Vector2(19.8, 162.05), Vector2(17.6, 165.55)]]:
		for cell: Vector2 in positions:
			if _try_add_route_prop(boxes, taken, _festival_cover(cell, false), 1):
				break
	for cell: Vector2 in [Vector2(26.5, 124.0), Vector2(24.5, 124.0), Vector2(22.5, 124.0)]:
		var stall := metre_box(cell, Vector3(4.4, 1.7, 2.8), "PlazaStallMarketLoading")
		if _try_add_route_prop(boxes, taken, stall, 1):
			break
	# Separate caches along both flanks, with a clear line from the approach to the rescue bay.
	for cell: Vector2 in [Vector2(23.4, 23.55), Vector2(21.65, 27.2), Vector2(23.6, 30.2),
			Vector2(25.35, 35.3), Vector2(33.9, 24.55), Vector2(36.25, 28.05),
			Vector2(38.45, 31.4), Vector2(34.05, 36.1)]:
		var supply := metre_box(cell, Vector3(2.2, 1.2, 1.15), "TomatoCratesSupplyPlaza%02d" % boxes.size())
		_try_add_route_prop(boxes, taken, supply, 3)
	for cell: Vector2 in [Vector2(22.45, 23.7), Vector2(24.35, 29.4), Vector2(36.35, 25.35),
			Vector2(37.1, 30.3), Vector2(32.15, 34.7), Vector2(26.6, 32.75)]:
		_try_add_route_prop(boxes, taken, _festival_cover(cell, cell.x > 30.0), 3)


static func _festival_cover(cell: Vector2, tank: bool) -> Dictionary:
	if tank:
		return metre_box(cell, Vector3(1.65, 1.43, 1.48), "FestivalWaterTank", Color("8b9a83"))
	return metre_box(cell, Vector3(2.75, 1.28, 1.36), "FestivalTimberBarricade", Color("94644b"))


static func _try_add_route_prop(boxes: Array[Dictionary], taken: Dictionary,
		box: Dictionary, leg: int) -> bool:
	var footprint := _box_cells([box] as Array[Dictionary])
	for cell: Vector2i in footprint:
		if taken.has(cell) or _floor_legs.get(cell, -1) != leg or CAPRESE_RESCUE_BAY.has_point(cell):
			return false
		for arcade: Array in ARCADES:
			if cell == arcade[0] and not _floor_legs.has(cell + Vector2i(arcade[1])):
				return false
		for refuge: Rect2i in SAFE_ROOMS:
			if refuge.grow(1).has_point(cell):
				return false
	if not _leaves_aftermath_passage(footprint, taken):
		return false
	taken.merge(footprint)
	boxes.push_back(box)
	return true


static func _add_side_street_cover(boxes: Array[Dictionary]) -> void:
	# Loading pocket on the outside of the bend before the market climb.
	var cart := metre_box(Vector2(2.5, 168.5), Vector3(2.7, 1.6, 3.55), "OverturnedHandcart", RUBBLE)
	cart["aftermath"] = true
	cart["facing"] = Vector3.BACK
	boxes.push_back(cart)
	_add_supply_crate(boxes, Vector2(1.4, 169.35))

	# The van divides the wide bend beyond the market into two lanes with a
	# connection at each end. The outside lane also reaches the tomato cache.
	var van := metre_box(Vector2(38.5, 139.0), Vector3(3.0, 3.2, 6.4), "ParkedVan", STEEL)
	van["facing"] = Vector3.BACK
	boxes.push_back(van)
	_add_supply_crate(boxes, Vector2(40.55, 138.7))

	# The low wall shelters the back of the rescue bay. Its street-side edge
	# stays open for a teammate to see the crawler and cut a cheese line.
	var wall := metre_box(Vector2(27.65, 70.5), Vector3(1.9, 1.45, 4.1), "CollapsedStoneWall", RUBBLE)
	wall["aftermath"] = true
	wall["facing"] = Vector3.RIGHT
	boxes.push_back(wall)
	_add_supply_crate(boxes, Vector2(26.65, 69.55))


static func closed_passage_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	if authored != null:
		boxes.assign(authored.debris.filter(func(box: Dictionary) -> bool:
			return box.get("closed_passage", false)))
		return boxes
	_add_closed_passage_debris(boxes)
	return boxes


static func _add_closed_passage_debris(boxes: Array[Dictionary]) -> void:
	var passages: Array = []
	for index in SIDE_ALLEYS.size():
		var points: Array = SIDE_ALLEYS[index][1]
		passages.append(["ClosedAlley%02d" % index, points[0], points[1]])
	passages.append(["ClosedShortcutSouth", MARKET_SHORTCUT[0], MARKET_SHORTCUT[1]])
	passages.append(["ClosedShortcutNorth", MARKET_SHORTCUT[-1], MARKET_SHORTCUT[-2]])
	for passage_index in passages.size():
		var passage: Array = passages[passage_index]
		var mouth: Vector2 = passage[1]
		var inward: Vector2 = passage[2]
		var forward := mouth.direction_to(inward)
		var across := forward.orthogonal()
		var centre := mouth.lerp(inward, CLOSED_PASSAGE_BARRIER)
		# Five overlapping chunks close diagonal gaps while still reading as an
		# irregular pile instead of a single invisible rectangular gate.
		for index in 5:
			var lateral := (float(index) - 2.0) * 2.75
			var depth := (0.42 if index % 2 == 0 else -0.34) * forward
			var at := centre + across * (lateral / StreetMap.CELL) + depth
			var height := 2.4 + 0.42 * float((index * 3 + passage_index) % 4)
			var box := metre_box(at, Vector3(3.55, height, 3.55),
				"%s_Rubble%02d" % [passage[0], index], RUBBLE)
			box["closed_passage"] = true
			boxes.push_back(box)
		# A taller broken barricade behind the heap makes the closure readable
		# from the main street and prevents the pile looking accidentally climbable.
		var rear := centre + forward * 0.62
		var barrier := metre_box(rear, Vector3(7.2, 3.7, 2.2),
			"%s_BrokenBarrier" % passage[0], RUBBLE)
		barrier["closed_passage"] = true
		boxes.push_back(barrier)


static func _add_festival_aftermath(boxes: Array[Dictionary]) -> void:
	var occupied := boxes.duplicate()
	occupied.append_array(parked_trucks())
	occupied.push_back(fire_truck_box())
	occupied.append_array(breakout_truck_boxes())
	var taken := _box_cells(occupied)
	_ensure_layout()
	for leg in AFTERMATH_STOPS.size():
		var stops: Array = AFTERMATH_STOPS[leg]
		for index in stops.size():
			var fraction: float = stops[index]
			var pose := _route_pose(leg, fraction)
			var kind := (index + leg * 3) % AFTERMATH_MODELS.size()
			var side := 1.0 if (index + leg) % 2 == 0 else -1.0
			var tangent := pose[1]
			var shoulder := 1.55 if _road_radius(leg, fraction) >= 2.4 else 1.32
			for offset: float in [side * shoulder, -side * shoulder, side * 0.96, -side * 0.96]:
				var centre := pose[0] + tangent.orthogonal() * offset * (_road_radius(leg, fraction) / 2.45)
				var facing := _aftermath_facing(tangent, kind)
				if _try_add_aftermath(boxes, taken, centre, facing, leg, kind):
					break
	for entry in [[Vector2(24.3, 35.0), 0], [Vector2(37.1, 31.0), 1], [Vector2(34.7, 25.9), 2]]:
		_try_add_aftermath(boxes, taken, entry[0], Vector3.BACK, 3, int(entry[1]))


static func _aftermath_facing(tangent: Vector2, kind: int) -> Vector3:
	# Carts run lengthwise with the street. The other meshes are wider along X.
	var heading := tangent if kind == 1 else tangent.orthogonal()
	if absf(heading.x) > absf(heading.y):
		return Vector3.RIGHT * signf(heading.x)
	return Vector3.BACK * signf(heading.y)


static func _try_add_aftermath(boxes: Array[Dictionary], taken: Dictionary,
		centre: Vector2, facing: Vector3, leg: int, kind: int) -> bool:
	var model: Array = AFTERMATH_MODELS[kind]
	var size: Vector3 = model[1]
	if absf(facing.x) > 0.5:
		size = Vector3(size.z, size.y, size.x)
	var box := metre_box(centre, size, model[0], RUBBLE)
	var footprint := _box_cells([box] as Array[Dictionary])
	for cell: Vector2i in footprint:
		if taken.has(cell) or _floor_legs.get(cell, -1) != leg or START_PLAZA.has_point(cell) \
				or CAPRESE_RESCUE_BAY.has_point(cell):
			return false
	if not _leaves_aftermath_passage(footprint, taken):
		return false
	for cell: Vector2i in footprint:
		taken[cell] = true
	box["aftermath"] = true
	box["facing"] = facing
	boxes.push_back(box)
	return true


## Reject a piece if it isolates even a pocket behind it. A short walk
## around its footprint must connect every neighbouring street tile.
static func _leaves_aftermath_passage(footprint: Dictionary, taken: Dictionary) -> bool:
	const STEPS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	var neighbours := {}
	var area := Rect2i()
	for cell: Vector2i in footprint:
		var tile := Rect2i(cell, Vector2i.ONE)
		area = area.merge(tile) if area.has_area() else tile
		for step: Vector2i in STEPS:
			var next := cell + step
			if _floor_legs.has(next) and not footprint.has(next) and not taken.has(next):
				neighbours[next] = true
	if neighbours.is_empty():
		return false
	area = area.grow(4)
	var first: Vector2i = neighbours.keys()[0]
	var frontier: Array[Vector2i] = [first]
	var visited := {first: true}
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_back()
		neighbours.erase(cell)
		if neighbours.is_empty():
			return true
		for step: Vector2i in STEPS:
			var next := cell + step
			if area.has_point(next) and _floor_legs.has(next) and not footprint.has(next) \
					and not taken.has(next) and not visited.has(next):
				visited[next] = true
				frontier.push_back(next)
	return false


static func is_refill_crate(box: Dictionary) -> bool:
	var name: String = box["name"]
	return name.begins_with("TomatoCrate") or name.ends_with("WreckCrate")


static func is_supply_prop(box: Dictionary) -> bool:
	var name: String = box["name"]
	return name == "LoadedTomatoTruck" or name == "OverturnedTomatoTruck" or is_refill_crate(box)


static func is_charge_prop(box: Dictionary) -> bool:
	var name: String = box["name"]
	return is_supply_prop(box) or is_charge_truck(box) or name.begins_with("PlazaStall") \
		or name.ends_with("WreckCanopy") or name in ["MarketBarrels", "CollapsedStall", "OverturnedHandcart", RUBBLE_GATE_NAME]


static func is_charge_truck(box: Dictionary) -> bool:
	var name: String = box["name"]
	return name in ["LoadedTomatoTruck", "OverturnedTomatoTruck", "ParkedVan"] \
		or name.ends_with("WreckBody") or name.ends_with("WreckCab")


static func _add_supply_crate(boxes: Array[Dictionary], at: Vector2) -> void:
	boxes.push_back(metre_box(at, Vector3(2.2, 1.2, 1.15),
		"TomatoCratesSupply%02d" % boxes.size(), Color("8c7a4a")))


static func _alley_side(leg: int, fraction: float, offset: float) -> Vector2:
	var pose := _route_pose(leg, fraction)
	return pose[0] + pose[1].orthogonal() * offset * (_road_radius(leg, fraction) / 2.45)


static func _cargo_truck(at: Vector2, direction: Vector2, overturned: bool) -> Dictionary:
	var along_x := absf(direction.x) > absf(direction.y)
	var length := 7.7 if overturned else 7.3
	var width := 3.5 if overturned else 3.0
	var size := Vector3(length, 2.9, width) if along_x else Vector3(width, 2.9, length)
	var name := "OverturnedTomatoTruck" if overturned else "LoadedTomatoTruck"
	var box := metre_box(at, size, name, STEEL)
	box["facing"] = Vector3.RIGHT * signf(direction.x) if along_x else Vector3.BACK * signf(direction.y)
	return box


const RUBBLE := Color("7d7368")
const STEEL := Color("5c6470")
const CANOPY := Color("c8b08a")


## Fallen masonry on the road: a heap, a small chunk, and a low slab.
static func _rubble(boxes: Array[Dictionary], label: String, heap: Vector2,
		slab: Vector2) -> void:
	boxes.push_back(metre_box(heap, Vector3(3.0, 2.0, 2.4), label + "RubbleHeap", RUBBLE))
	boxes.push_back(metre_box(heap + Vector2(0.45, 0.35), Vector3(1.4, 0.9, 1.2),
		label + "RubbleChunk", RUBBLE))
	var low := metre_box(slab, Vector3(3.4, 0.4, 2.0), label + "Slab", RUBBLE)
	low["jumpable"] = true
	boxes.push_back(low)


## A food truck that will not be serving again: the body, the cab, the
## canopy lying flat beside it (jumped), and a crate that fell out. The body
## runs north-south unless the cab is beside it rather than ahead of it.
static func _wrecked_truck(boxes: Array[Dictionary], label: String, body: Vector2,
		cab: Vector2, canopy: Vector2, crate: Vector2) -> void:
	var along_x := absf(cab.x - body.x) > absf(cab.y - body.y)
	var body_size := Vector3(5.6, 2.4, 2.6) if along_x else Vector3(2.6, 2.4, 5.6)
	var cab_size := Vector3(2.75, 2.7, 2.85) if along_x else Vector3(2.85, 2.7, 2.75)
	var facing := Vector3(signf(cab.x - body.x), 0.0, 0.0) if along_x \
		else Vector3(0.0, 0.0, signf(cab.y - body.y))
	var rear := metre_box(body, body_size, label + "WreckBody", STEEL)
	rear["facing"] = facing
	boxes.push_back(rear)
	var nose := metre_box(cab, cab_size, label + "WreckCab", STEEL)
	nose["facing"] = facing
	boxes.push_back(nose)
	var cloth := metre_box(canopy, Vector3(3.0, 0.35, 2.4), label + "WreckCanopy", CANOPY)
	cloth["jumpable"] = true
	boxes.push_back(cloth)
	boxes.push_back(metre_box(crate, Vector3(1.0, 0.9, 1.0), label + "WreckCrate", Color("8c7a4a")))


static func parked_trucks() -> Array[Dictionary]:
	if authored != null:
		return authored.parked.duplicate(true)
	if _parked_trucks.is_empty():
		_parked_trucks = _build_parked_trucks()
	return _parked_trucks.duplicate(true)


static func _build_parked_trucks() -> Array[Dictionary]:
	var side := Vector3(3.0, 3.2, 6.4)
	var end := Vector3(6.4, 3.2, 3.0)
	var boxes: Array[Dictionary] = []
	var start_row := float(START_PLAZA.position.y) + 2.5
	boxes.push_back(_truck_against_wall(Vector2(34.0, start_row + 1.0), Vector3.LEFT, side, true))
	boxes.push_back(_truck_against_wall(Vector2(26.0, start_row), Vector3.RIGHT, side))
	var stops := [
		[Vector2(0.32, 1), Vector2(0.54, 1), Vector2(0.65, -1)],
		[Vector2(0.23, -1), Vector2(0.32, 1), Vector2(0.56, 1), Vector2(0.65, -1), Vector2(0.91, -1)],
		[Vector2(0.32, 1), Vector2(0.42, -1), Vector2(0.65, -1), Vector2(0.77, -1)],
		[Vector2(0.32, 1), Vector2(0.41, 1), Vector2(0.63, -1), Vector2(0.78, 1)],
	]
	for leg in stops.size():
		for stop: Vector2 in stops[leg]:
			var pose := _route_pose(leg, stop.x)
			var normal := pose[1].orthogonal() * stop.y
			var edge := pose[0] + normal * (_road_radius(leg, stop.x) - 0.37)
			if absf(normal.x) > absf(normal.y):
				boxes.push_back(_truck_against_wall(edge, Vector3.LEFT * signf(normal.x), side))
			else:
				boxes.push_back(_truck_against_wall(edge, Vector3.FORWARD * signf(normal.y), end))
	boxes.push_back(_truck_against_wall(Vector2(26.0, 39.5), Vector3.RIGHT, side))
	# Park a loaded truck at the plaza's eastern edge.
	boxes.push_back(_truck_against_wall(Vector2(20.0, 24.5), Vector3.RIGHT, side))
	boxes.push_back(_truck_against_wall(Vector2(20.0, 29.0), Vector3.RIGHT, side))
	boxes.push_back(_truck_against_wall(Vector2(20.0, 31.5), Vector3.RIGHT, side))
	boxes.push_back(_truck_against_wall(Vector2(40.0, 27.15), Vector3.LEFT, side))
	boxes.push_back(_truck_against_wall(Vector2(40.0, 29.0), Vector3.LEFT, side, true))
	boxes.push_back(_truck_against_wall(Vector2(40.0, 34.0), Vector3.LEFT, side))
	boxes.push_back(_truck_against_wall(Vector2(36.0, 22.0), Vector3.BACK, end))
	var obstacles: Array[Rect2] = []
	for prop in _fixed_debris_boxes() + entrance_obstacles() + breakout_truck_boxes():
		if not prop.get("jumpable", false):
			obstacles.push_back(_prop_footprint(prop))
	var fitted: Array[Dictionary] = []
	for index in boxes.size():
		var box := boxes[index]
		if not _fit_parked_truck(box, obstacles):
			continue
		if box.name == "ParkedVan":
			box["model"] = ["SauceVan", "FestivalMinibus", "FestivalServicePickup"][index % 3]
		obstacles.push_back(_prop_footprint(box))
		fitted.push_back(box)
	return fitted


## A truck parked with its back on the wall face at `wall_cell` (a whole cell
## coordinate along the axis it backs onto) and its front out into the street.
static func _truck_against_wall(wall_cell: Vector2, facing: Vector3, size: Vector3,
		loaded := false) -> Dictionary:
	var face := at_cell(wall_cell)
	var depth: float = size.x if absf(facing.x) > 0.5 else size.z
	var position := face + facing * (depth * 0.5)
	position.y = ground_height(position) + size.y * 0.5
	# Park parallel to the curb so the vehicle's width, rather than its length,
	# determines how far it extends into the street.
	var direction := facing.cross(Vector3.UP)
	return {"position": position, "size": size, "facing": direction,
		"name": "LoadedTomatoTruck" if loaded else "ParkedVan", "color": STEEL}


static func _fit_parked_truck(box: Dictionary, obstacles: Array[Rect2]) -> bool:
	_ensure_layout()
	var position: Vector3 = box.position
	var size: Vector3 = box.size
	var direction: Vector3 = box.facing
	var inward_axis := Vector3.UP.cross(direction)
	# Slide along the curb first, then inward to clear street corners and props.
	for inward: float in [0.25, 0.75, 1.25, 1.75, 2.25, 2.75, 3.25]:
		for along: float in [0.0, -0.85, 0.85, -1.7, 1.7, -2.55, 2.55, -3.4, 3.4, -4.25, 4.25, -5.1, 5.1]:
			var candidate := position + inward_axis * inward + direction * along
			box["position"] = candidate
			var clearance := _prop_footprint(box).grow(0.18)
			if obstacles.any(func(prop: Rect2) -> bool: return clearance.intersects(prop)):
				continue
			var checked := {"position": candidate, "size": size + Vector3(0.12, 0.0, 0.12)}
			var floor := _box_cells([checked] as Array[Dictionary])
			if floor.keys().all(func(cell: Vector2i) -> bool: return _floor_legs.get(cell, -1) >= 0):
				candidate.y = ground_height(candidate) + size.y * 0.5
				box["position"] = candidate
				return true
	return false


static func _prop_footprint(box: Dictionary) -> Rect2:
	var size := Vector2(box.size.x, box.size.z)
	return Rect2(Vector2(box.position.x, box.position.z) - size * 0.5, size)


## Fit a rigid orientation to the support points on the road. The vertical
## correction seats the highest contact without distorting the vehicle.
static func vehicle_support(at: Vector3, facing: Vector3, half_track: float, half_wheelbase: float) -> Transform3D:
	var side := Vector3.UP.cross(facing)
	var heights := PackedFloat32Array()
	for z: float in [-1.0, 1.0]:
		for x: float in [-1.0, 1.0]:
			heights.push_back(ground_height(at + side * x * half_track + facing * z * half_wheelbase))
	var lateral := (heights[1] + heights[3] - heights[0] - heights[2]) / (4.0 * half_track)
	var longitudinal := (heights[2] + heights[3] - heights[0] - heights[1]) / (4.0 * half_wheelbase)
	var right := (side + Vector3.UP * lateral).normalized()
	var forward := facing + Vector3.UP * longitudinal
	var up := forward.cross(right).normalized()
	var basis := Basis(right, up, right.cross(up))
	at.y = (heights[0] + heights[1] + heights[2] + heights[3]) * 0.25
	at.y += absf(heights[0] + heights[3] - heights[1] - heights[2]) * 0.25
	return Transform3D(basis, at)


## The fire truck itself, parked at the back of its bay. A map without one --
## a Tomatina node map with no fire truck prop, or a map that is not Tomatina's
## (the office's practice range) -- gets this default, which for the office is
## out past 300 m from its floor.
static func fire_truck_box() -> Dictionary:
	if authored is TomatinaAuthoredMap and not authored.fire_truck.is_empty():
		return authored.fire_truck.duplicate(true)
	return metre_box(Vector2(30.0, 24.0), Vector3(5.5, 4.2, 14.0), "FireTruck", Color("c4231d"))


# --- the floor ----------------------------------------------------------------

## Seed overlapping spills along the streets and in the plaza.
static func seed_floor(floor_body: FloorContamination) -> void:
	_ensure_layout()
	var grid := floor_body.grid
	var floor_position := floor_body.global_position
	var grid_origin := Vector2(StreetMap.ORIGIN_CELL) \
		+ (Vector2(floor_position.x, floor_position.z) - grid.extent * 0.5) / StreetMap.CELL
	var rng := RandomNumberGenerator.new()
	for cell: Vector2i in _floor_legs:
		if _floor_legs[cell] < 0:
			continue
		var point := Vector2(cell) + Vector2(0.5, 0.5)
		var dirt := posmod((cell.x * 31) ^ (cell.y * 73), 17)
		var oval := (point - Vector2(30.0, 29.5)) / Vector2(5.9, 4.7)
		var juicy := oval.length_squared() < 0.84 + float(dirt) * 0.018
		for zone in JUICE_ZONES:
			if zone.has_point(cell) and (dirt > 2):
				juicy = true
				break
		if not juicy:
			continue
		rng.seed = SEED ^ (cell.x * 73856093) ^ (cell.y * 19349663)
		var centre := point + Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22))
		var spread := Vector2(rng.randf_range(0.44, 0.66), rng.randf_range(0.34, 0.56))
		var direction := Vector2.from_angle(rng.randf_range(0.0, TAU))
		var shear := rng.randf_range(-0.45, 0.45)
		var phase := rng.randf_range(0.0, TAU)
		_seed_ketchup_blot(grid, grid_origin, centre, spread, shear, phase)
		var trail := direction * spread
		_seed_ketchup_blot(grid, grid_origin, centre + trail * 0.88,
			spread * Vector2(0.45, 0.37), -shear, phase + 1.5)
		_seed_ketchup_blot(grid, grid_origin, centre + trail * 1.45 + direction.orthogonal() * 0.13,
			spread * Vector2(0.17, 0.14), shear, phase)


## Rasterise a rounded spill at contamination-cell resolution. It can cross a
## layout-cell boundary anywhere the street continues.
static func _seed_ketchup_blot(grid: ContaminationGrid, origin: Vector2, centre: Vector2,
		spread: Vector2, shear: float, phase: float) -> void:
	var spacing := grid.cell_size / StreetMap.CELL
	var first_row := ceili((centre.y - spread.y - origin.y) / spacing - 0.5)
	var last_row := floori((centre.y + spread.y - origin.y) / spacing - 0.5)
	for row in range(first_row, last_row + 1):
		var y := origin.y + (float(row) + 0.5) * spacing
		var t := clampf((y - centre.y) / spread.y, -1.0, 1.0)
		var radius := spread.x * sqrt(1.0 - t * t)
		var middle := centre.x + spread.y * (shear * t + 0.12 * sin(t * 5.0 + phase))
		var left := middle - radius * (0.98 + 0.16 * sin(t * 8.0 + phase))
		var right := middle + radius * (0.98 + 0.13 * sin(t * 6.0 - phase))
		var map_row := floori(y)
		for column in range(floori(left), floori(right) + 1):
			if int(_floor_legs.get(Vector2i(column, map_row), -1)) < 0:
				continue
			var start := ceili((maxf(left, float(column)) - origin.x) / spacing - 0.5)
			var end := ceili((minf(right, float(column + 1)) - origin.x) / spacing - 0.5) - 1
			grid.fill_rect(Vector2i(start, row), Vector2i(end, row), 1, ContaminationGrid.KIND_KETCHUP)
