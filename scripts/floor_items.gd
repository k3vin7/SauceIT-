class_name FloorItems
extends Node3D

## 바닥에 놓인 명품과 이네스 물건(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 시체에서 찾았는데 칸이 꽉 찼을 때(시체 옆), 물건 칸을 고르고 좌클릭으로 내려놓을 때(발밑),
## 쓰러져 2~5번 칸을 쏟을 때(쓰러진 자리) 여기에 놓인다. 다가가 E로 줍는다(토마티나는
## `TomatinaPlaySupport`의 "floor_item", 텍사스 축제는 `_fair_floor_item_target`). 방장이 놓고 치우며, 팀원은 `state`/`apply_state`로
## 같은 목록을 받는다(`MayoNet._apply_floor_item_state`). 축제를 마칠 때 바닥에 남은 것은 못 가져간다.

const REACH := 2.6
## 바닥을 찾는 광선이 물건 자리보다 이만큼 위에서 시작한다. 천장이나 차양에 걸리지 않을 만큼 낮게.
const RAY_LIFT := 0.6

var world: Node3D
## id -> {"kind": int, "at": Vector3, "view": Node3D, "glint": MeshInstance3D}
var items: Dictionary = {}
var _next_id := 1
var _clock := 0.0


## 방장: `at` 아래 바닥에 하나를 놓는다. 놓은 id, 물건이 아니면 -1.
func drop(kind: int, at: Vector3, exclude: Array[RID] = []) -> int:
	if not LuxuryItems.is_item(kind):
		return -1
	var id := _next_id
	_next_id += 1
	_add(id, kind, ground_under(at, exclude))
	return id


## 방장: 바닥에서 하나를 집어 든다. 그 물건 번호, 이미 없으면 0.
func take(id: int) -> int:
	if not items.has(id):
		return 0
	var kind := int(items[id].kind)
	_remove(id)
	return kind


func kind_of(id: int) -> int:
	return int(items[id].kind) if items.has(id) else 0


func position_of(id: int) -> Vector3:
	return items[id].at if items.has(id) else Vector3.INF


## `at`에서 손이 닿는 것, 가까운 것부터.
func in_reach(at: Vector3) -> Array[int]:
	var found: Array[int] = []
	for id: int in items:
		var offset: Vector3 = at - items[id].at
		if Vector2(offset.x, offset.z).length_squared() < REACH * REACH and absf(offset.y) < 3.0:
			found.push_back(id)
	found.sort_custom(func(a: int, b: int) -> bool:
		return at.distance_squared_to(items[a].at) < at.distance_squared_to(items[b].at))
	return found


## 팀원에게 보내는 목록: 물건마다 [id, 번호, x, y, z].
func state() -> PackedFloat64Array:
	var data := PackedFloat64Array()
	for id: int in items:
		var at: Vector3 = items[id].at
		data.append_array(PackedFloat64Array([id, items[id].kind, at.x, at.y, at.z]))
	return data


## 팀원: 방장의 목록에 맞춘다. 없는 것은 치우고 새 것은 놓는다.
func apply_state(data: PackedFloat64Array) -> void:
	if data.size() % 5 != 0:
		return
	var seen := {}
	for offset in range(0, data.size(), 5):
		var id := int(data[offset])
		var kind := int(data[offset + 1])
		var at := Vector3(data[offset + 2], data[offset + 3], data[offset + 4])
		if not LuxuryItems.is_item(kind):
			continue
		seen[id] = true
		if items.has(id) and int(items[id].kind) != kind:
			_remove(id)
		if items.has(id):
			items[id].at = at
			(items[id].view as Node3D).global_position = at
		else:
			_add(id, kind, at)
		# 이 화면이 방장이 되면(방장이 나감) 같은 id를 다시 쓰지 않는다.
		_next_id = maxi(_next_id, id + 1)
	for id: int in items.keys():
		if not seen.has(id):
			_remove(id)


func clear() -> void:
	for id: int in items.keys():
		_remove(id)


## `at` 아래의 바닥. 광선이 아무것도 못 만나면 `at` 그대로.
func ground_under(at: Vector3, exclude: Array[RID] = []) -> Vector3:
	if world == null or not world.is_inside_tree():
		return at
	return world.pickup_ground(at, RAY_LIFT, exclude)


func _add(id: int, kind: int, at: Vector3) -> void:
	var view := LuxuryItemViews.build(kind)
	view.name = "FloorItem%d" % id
	LuxuryItemViews.scale_for_floor(view)
	var glint: MeshInstance3D
	var grounded: bool = world != null and world.grounded_tomatina_pickups()
	if grounded:
		LuxuryItemViews.highlight_floor_item(view)
	else:
		glint = LuxuryItemViews.add_glint(view)
	add_child(view)
	view.global_position = at
	# 놓일 때마다 조금씩 다른 방향으로 눕는다. 모든 화면에서 같게 id로 정한다.
	view.rotation.y = fposmod(float(id) * 2.39996, TAU)
	if grounded:
		view.basis = world.tomatina_pickup_tilt(at) * view.basis
	items[id] = {"kind": kind, "at": at, "view": view, "glint": glint}


func _remove(id: int) -> void:
	var view: Node3D = items[id].view
	if is_instance_valid(view):
		view.queue_free()
	items.erase(id)


func _process(delta: float) -> void:
	_clock += delta
	for id: int in items:
		var glint: MeshInstance3D = items[id].glint
		if is_instance_valid(glint):
			LuxuryItemViews.pulse_glint(glint, _clock, float(id))
