class_name AuthoredMap
extends RefCounted

## 맵 설계 데이터 가운데 어느 맵이나 가지는 부분: 걸을 수 있는 바닥 칸과 도로 구간, 땅 높이,
## 벽, 소품(잔해·주차된 차), 적 명단, 플레이어 시작 자리와 출발 화살표, 길(봇 경로).
##
## `TomatinaMap.use_authored`에 넘기면 `TomatinaMap`의 정적 함수들이 원래 코드 대신 이 값을
## 돌려준다. 사무실 연습장(`PracticeRange.map_data`)은 이것을 값으로 채운다. 토마티나 맵은
## 여기에 토마티나만의 것(피난처, 쓰러진 사람, 사이렌, 소방차, 거리 높낮이)을 더한
## `TomatinaAuthoredMap`이다. 이 맵에는 그것들이 없다: 받은 `TomatinaMap`은 피난처도 쓰러진
## 사람도 돌려주지 않는다(2026-12-14 `TomatinaAuthoredMap`에서 나눔).

var floor_legs := {}
# X/Z centre, height delta, radius.
var ground_edits: Array[Vector4] = []
var route_points: Array = []
var debris: Array[Dictionary] = []
var parked: Array[Dictionary] = []
var roster: Array = []
var spawns: Array[Vector3] = []
var start_arrow := Vector3.ZERO
var has_walls := false
var walls: Array[Dictionary] = []


## `ground_edits`를 더하기 전의 땅 높이. 평평하다(토마티나는 거리 높낮이를 쓴다).
func base_ground_height(_at: Vector3) -> float:
	return 0.0


func ground_height(at: Vector3) -> float:
	return base_ground_height(at) + ground_delta(at)


func ground_delta(at: Vector3) -> float:
	var weighted_delta := 0.0
	var total_weight := 0.0
	for edit in ground_edits:
		var distance := Vector2(at.x - edit.x, at.z - edit.y).length()
		if distance < edit.w:
			var weight := 1.0 - smoothstep(edit.w * 0.15, edit.w, distance)
			weighted_delta += weight * edit.z
			total_weight += weight
	return weighted_delta / maxf(1.0, total_weight)


func relief_bounds() -> Array[Rect2]:
	var regions: Array[Rect2] = []
	for edit in ground_edits:
		var radius := Vector2.ONE * edit.w
		regions.append(Rect2(Vector2(edit.x, edit.y) - radius, radius * 2.0))
	return regions


func floor_bounds() -> Rect2i:
	var bounds := Rect2i()
	for cell: Vector2i in floor_legs:
		var tile := Rect2i(cell, Vector2i.ONE)
		bounds = bounds.merge(tile) if bounds.has_area() else tile
	return bounds


## 루트 기준 변환. 씬을 트리에 넣지 않고 읽으므로 global_transform 대신 직접 곱한다.
static func relative_transform(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var walk := node
	while walk != null and walk != root:
		if walk is Node3D:
			xf = (walk as Node3D).transform * xf
		walk = walk.get_parent()
	return xf


static func world_to_cell(at: Vector3) -> Vector2:
	return Vector2(at.x / StreetMap.CELL + float(StreetMap.ORIGIN_CELL.x),
		at.z / StreetMap.CELL + float(StreetMap.ORIGIN_CELL.y))
