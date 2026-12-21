class_name PracticeRange
extends RefCounted

## 사무실의 사격 연습장. 사무실 안의 방 하나이고, 그 방 안에서 바로 쏜다 -- 어디로도
## 옮겨 가지 않는다.
##
## 쏘는 것은 스테이지 2의 코드 그대로다(소스 막힘·압력·파츠·반동까지). 사무실은
## `MayoPrototype` 월드를 하나 품고 있고(`OfficeLobby`), 문을 지나 방에 들어서면 그 월드의
## 플레이어로 바뀌어 걷는다. 그 월드의 맵이 이 파일이다: 씬이 아니라 값으로 만들어
## `AuthoredMap`에 채워 넘기면 바닥·벽·길찾기가 전부 그 값을 따른다
## (`MayoPrototype._build_world`). 토마티나만의 것(피난처, 쓰러진 사람, 사이렌, 소방차)이 없는
## 공통 맵 데이터다(2026-12-14 전에는 `TomatinaAuthoredMap`이라 사무실에 시신 수색 지점이 생겼다). 좌표는 전부 사무실 방 씬(`maps/command.tscn`)의 것이고,
## 방의 벽·진열대·선택대는 그 씬에 놓여 있다 -- 여기 숫자와 맞춰 고친다.
##
## 병은 방 밖으로 들고 나갈 수 있다(2026-11-28). 한번 집어 든 사람은 사무실 어디에서나 그
## 몸으로 걷고 쏜다. 그래서 소스가 묻는 바닥과 벽은 방 하나가 아니라 건물 전체다(`BUILDING`,
## `walls`): 사무실의 바닥과 벽 위에 묻은 자국만 얹어 그린다. 닦는 것은 중앙 홀의 물 호스다
## (`HOSES`).
##
## 여기서는
##   * 앞벽의 진열대에서 소스 세 가지를, 뒷벽의 선택대에서 파츠 전부를 값 없이 집는다(E)
##   * 표적은 허수아비다(2026-11-28): 거리마다 하나씩 서 있고, 아무리 맞아도 쓰러지지 않으며
##     깎인 체력은 잠깐 뒤에 다시 찬다
##   * 플레이어는 다치지 않는다
##   * 물 호스(E)는 줄이 끝없이 풀린다: 들고 건물 어디든 가서 바닥과 벽의 소스를 씻어 낸다
## 연습은 각자의 화면에서만 돈다: 팀원은 서로 걷는 모습만 보고, 줄기와 표적과 소스 자국은
## 저마다 자기 것을 본다.

## 방의 안쪽(벽면에서 벽면). 사무실 씬의 `Annex/ShootingRange`와 같다.
const ROOM := Rect2(5.175, 10.175, 31.65, 9.65)
## Inside the hub walls. The reel sits within pickup range of the sauce rack
## on the other side of the range wall.
const HUB := Rect2(-4.825, 10.175, 9.65, 9.65)
## 건물 전체(바깥 벽면에서 바깥 벽면): 사무실, 중앙 홀, 샤워실, 연습장, 트럭 탑승장. 소스가
## 묻는 바닥이 덮는 곳이고, 연습장의 몸으로 걸어 다닐 수 있는 곳이다.
const BUILDING := Rect2(-16.775, -10.175, 53.95, 46.35)
## Annex/ShowerRoom/FloorPools. The height transition sits under the tiled sides.
const BATH_FLOOR := Rect2(-16.6, 10.0, 6.94, 6.65)
const BATH_DROP := 0.4
## 소스가 묻는 바닥은 사무실 바닥(y = 0)보다 이만큼 위에 자국만 그린다(겹쳐 떨리지 않게).
const FLOOR_LIFT := 0.006
## 소스가 묻는 벽면이 사무실 벽면보다 나와 있는 두께.
const WALL_SKIN := 0.01
const MIRROR_PATH := "Annex/ShowerRoom/Mirror"
## 거리 표지를 벽면에서 띄우는 거리.
const LINER := 0.12
## 쏘는 줄. 표적은 여기서 +x 쪽으로 늘어선다.
const FIRING_X := 12.0
## 표적(허수아비): [종류, z, 사선에서의 거리(m)]. 거리 표지마다 하나씩, 그리고 방 끝에 하나.
## 한 줄로 세우면 앞의 것이 뒤의 것을 가리므로 뒤로 갈수록 옆으로 비켜 세운다. 종류는 그 몸이
## 받는 피해의 기준일 뿐이다(겉모습은 전부 허수아비다 -- `MayoEnemy.become_scarecrow`).
const TARGET_ROWS := [
	["TOMATO_GRUNT", 12.4, 5.0],
	["TOMATO_GRUNT", 13.7, 10.0],
	["TOMATO_GRUNT", 15.0, 15.0],
	["TOMATO_GRUNT", 16.3, 20.0],
	["TOMATO_GRUNT", 17.6, 24.0],
]
## 허수아비가 마지막으로 맞은 뒤 체력이 다시 차기까지. 혹시 쓰러진 것이 있으면 그것이 다시
## 서기까지도 같다.
const RESPAWN_SECONDS := 3.0
## 거리 표지를 붙이는 줄: 사선에서 이만큼(m).
const DISTANCE_MARKS := [5, 10, 15, 20]
## 진열대의 병: 소스 번호(`MayoPrototype.STATION_SAUCES`)마다 하나. 앞벽에 놓인다.
const SAUCE_SPOTS := [
	Vector3(6.2, 1.3, 10.6),
	Vector3(7.2, 1.3, 10.6),
	Vector3(8.2, 1.3, 10.6),
]
## 선택대의 파츠: 뒷벽을 따라 `PART_SPACING`씩. 번호는 `SauceParts.Part`.
const PART_FIRST := Vector3(5.95, 1.12, 19.4)
const PART_SPACING := 0.85
## 토마토 상자: 진열대 옆 바닥에 놓인다. 여기서 던질 토마토를 얼마든지 집는다(2026-11-28).
## `TOMATO_SPOT`은 상자 위에 쌓인 토마토의 자리다.
const TOMATO_CRATE := Vector3(9.7, 0.0, 10.85)
const TOMATO_CRATE_SIZE := Vector3(0.8, 0.55, 0.55)
const TOMATO_SPOT := Vector3(9.7, 0.75, 10.85)
## 병이나 파츠에서 이만큼(바닥 거리) 안에 서야 집을 수 있다.
const PICK_REACH := 2.4
## 연습장의 몸이 서는 곳(바닥). 방에 들어서기 전에는 숨겨져 여기 서 있다.
const SPAWN := Vector3(7.5, 0.0, 15.0)
## 중앙 홀에서 사격 연습장 입구를 바라볼 때 왼쪽 벽 앞이다.
const HOSES := [Vector3(3.9, 0.0, 11.75)]
## 구운 사무실 씬. 소스가 묻는 상자들의 목록을 품고 있다(`tools/bake_office_room.gd`).
const OFFICE_SCENE := "res://maps/command_runtime.scn"
const SAUCE_BOXES := "sauce_boxes"
## 창고에 든 꾸미기의 소스 면이 기다리는 곳: 건물 바닥 아래. 사무실이 놓인 꾸미기에만 붙인다.
const DECOR_PARKED := Vector3(0.0, -40.0, 0.0)


static func part_spot(part: int) -> Vector3:
	return PART_FIRST + Vector3(PART_SPACING * float(part), 0.0, 0.0)


## 표적마다 [종류, 바닥 자리]. 순서가 곧 만들어지는 순서다.
static func targets() -> Array:
	var out: Array = []
	for row in TARGET_ROWS:
		out.append([row[0], Vector3(FIRING_X + float(row[2]), 0.0, float(row[1]))])
	return out


## 소스가 묻는 바닥이 덮는 곳: 건물 전체. 사무실 바닥 바로 위에 자국만 그린다.
static func floor_plane() -> Dictionary:
	var centre := BUILDING.get_center()
	return {"centre": Vector3(centre.x, FLOOR_LIFT, centre.y), "size": BUILDING.size}


static func paint_height(at: Vector3) -> float:
	return FLOOR_LIFT - BATH_DROP if BATH_FLOOR.has_point(Vector2(at.x, at.z)) else FLOOR_LIFT


## Split the existing paint tile only where it crosses the rectangular recess.
## The vertical step is enclosed by the bath's tiled walls and stair ramps.
static func paint_tile(region: Rect2, origin: Vector3) -> ArrayMesh:
	var offset := Vector2(origin.x, origin.z)
	var xs := PackedFloat32Array([region.position.x, region.end.x])
	var zs := PackedFloat32Array([region.position.y, region.end.y])
	if BATH_FLOOR.intersects(Rect2(region.position + offset, region.size)):
		for point in [BATH_FLOOR.position - offset, BATH_FLOOR.end - offset]:
			if point.x > region.position.x and point.x < region.end.x:
				xs.append(point.x)
			if point.y > region.position.y and point.y < region.end.y:
				zs.append(point.y)
		xs.sort()
		zs.sort()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for row in zs.size() - 1:
		for col in xs.size() - 1:
			var patch := Rect2(xs[col], zs[row], xs[col + 1] - xs[col], zs[row + 1] - zs[row])
			var h := -BATH_DROP if BATH_FLOOR.has_point(patch.get_center() + offset) else 0.0
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN,
					Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				var p := patch.position + patch.size * corner
				surface.set_uv((p - region.position) / region.size)
				surface.add_vertex(Vector3(p.x, h, p.y))
	return surface.commit()


## 소스가 묻는 것: 사무실의 벽과 천장, 가구와 소품, 트럭. 곡면은 원본 삼각형을 쓴다. 씬을 구울 때
## 뽑아 둔 목록 그대로이고(`tools/bake_office_room.gd`), 그 면 위에 자국만 그린다. 상자마다
## 사방으로 `WALL_SKIN`만큼 키운다: 면이 사무실의 것과 똑같은 자리에 있으면 줄기가 어느 쪽에
## 닿았는지가 그때그때 달라져, 소스가 묻지 않는 사무실 쪽에 닿은 것으로 끝나기도 한다.
## `solid`가 아닌 것(몸이 그냥 지나다니는 소품)은 줄기와 물만 맞고 몸은 막지 않는다.
## `follow`가 있는 것은 구운 뒤에도 움직이는 물건이다(커튼, 사물함 문, 옮길 수 있는 가구): 그 이름의
## 노드를 사무실이 매번 따라가게 해서(`OfficeLobby`), 묻은 소스가 물건과 같이 움직인다. 가구에 얹힌
## 상자는 그 가구 노드에서 `offset`만큼 떨어져 있다(`OfficeDecor`, 2026-12-06).
##
## 꾸미기 창고에서 꺼내 놓는 꾸미기(`OfficeDecor.ITEMS`)의 면은 맨 뒤에 붙는다(2026-12-13). 열네 가지
## 전부를 처음부터 세워 둔다: 면의 번호가 화면마다 같아야 늦게 온 사람이 받는 자국(`painted_grid_snapshot`)이
## 제 면에 앉는다. 처음에는 `DECOR_PARKED`에 있고, 사무실이 놓인 꾸미기의 면만 그 꾸미기에 붙인다.
## 면 수가 많아 묻기 전에는 그리지 않는다(`lazy`).
static func walls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var scene := load(OFFICE_SCENE) as PackedScene
	if scene == null:
		return out
	var state := scene.get_state()
	for box in _office_boxes(state):
		var place: Transform3D = box[0]
		out.append({"position": place.origin, "size": (box[1] as Vector3) + Vector3.ONE * WALL_SKIN * 2.0,
			"basis": place.basis, "solid": bool(box[2]), "follow": str(box[3]) if box.size() > 3 else "",
			"offset": box[4] if box.size() > 4 else Transform3D.IDENTITY})
		if box.size() > 5:
			out[-1]["paint_triangles"] = box[5]
	var mirror := _mirror_paint_box(state)
	if not mirror.is_empty():
		out.append(mirror)
	for id: String in OfficeDecor.ITEMS:
		for box: Array in OfficeDecor.sauce_boxes(id):
			var offset: Transform3D = box[0]
			out.append({"position": DECOR_PARKED + offset.origin,
				"size": (box[1] as Vector3) + Vector3.ONE * WALL_SKIN * 2.0, "basis": offset.basis, "solid": false,
				"follow": OfficeDecor.PIECES_NODE + "/" + id, "offset": offset, "lazy": true})
			if box.size() > 2:
				out[-1]["paint_triangles"] = box[2]
	return out


## The mirror is a mesh, so the baked CSG paint boxes do not include its glass.
static func _mirror_paint_box(state: SceneState) -> Dictionary:
	var place := Transform3D.IDENTITY
	var glass: QuadMesh
	for node in state.get_node_count():
		var path := String(state.get_node_path(node)).trim_prefix("./")
		if path != MIRROR_PATH and not MIRROR_PATH.begins_with(path + "/"):
			continue
		for property in state.get_node_property_count(node):
			match state.get_node_property_name(node, property):
				&"transform":
					place *= state.get_node_property_value(node, property) as Transform3D
				&"mesh":
					if path == MIRROR_PATH:
						glass = state.get_node_property_value(node, property) as QuadMesh
	if glass == null:
		return {}
	# Centre the collider on the glass so its painted face stays in front of
	# the reflection without interfering with the reflection camera's clip.
	return {"position": place.origin, "size": Vector3(glass.size.x, glass.size.y, 0.008),
		"basis": place.basis.orthonormalized(), "solid": false}


## 구운 씬의 뿌리에 적혀 있는 상자 목록. 씬을 세우지 않고 읽는다.
static func _office_boxes(state: SceneState) -> Array:
	for index in state.get_node_property_count(0):
		if state.get_node_property_name(0, index) == &"metadata/" + SAUCE_BOXES:
			return state.get_node_property_value(0, index)
	push_warning("The baked office has no sauce boxes: bake it again (tools/bake_office_room.gd).")
	return []


static func map_data() -> AuthoredMap:
	var data := AuthoredMap.new()
	# 걸을 수 있는 칸: 건물을 덮는 칸 전부. 길찾기와 범위 계산에만 쓰인다(표적은 걷지 않는다).
	var low := AuthoredMap.world_to_cell(Vector3(BUILDING.position.x, 0.0, BUILDING.position.y))
	var high := AuthoredMap.world_to_cell(Vector3(BUILDING.end.x, 0.0, BUILDING.end.y))
	for y in range(floori(low.y), ceili(high.y)):
		for x in range(floori(low.x), ceili(high.x)):
			data.floor_legs[Vector2i(x, y)] = 0
	data.has_walls = true
	data.walls = walls()
	for entry in targets():
		data.roster.append([entry[0], AuthoredMap.world_to_cell(entry[1])])
	for slot in 4:
		data.spawns.append(SPAWN + Vector3(0.0, 1.28, 0.0))
	data.start_arrow = SPAWN
	# 발전기(사이렌)는 적지 않는다: 여기에는 최종전이 없고, 월드가 그래도 세우는 발전기는
	# `TomatinaMap.NO_SIREN_CELL`(아주 먼 곳)에 선다.
	return data


## 사선에서 `metres` 떨어진 줄의 한가운데(바닥).
static func line_at(metres: float) -> Vector3:
	return Vector3(FIRING_X + metres, 0.0, ROOM.get_center().y)


## 이 자리(사무실 좌표)가 건물 안인가. 연습장의 몸이 걸어 다닐 수 있는 곳이다.
static func is_in_building(at: Vector3) -> bool:
	return BUILDING.grow(0.6).has_point(Vector2(at.x, at.z)) and at.y > -1.0 and at.y < 6.0
