extends SceneTree

## 사무실에서 보이지 않는 것을 그리지 않는다(2026-12-07).
## - 거울(`OfficeMirror`)은 유리까지 트인 길이 있을 때만 비친다: 벽 너머(중앙 홀, 사무실의 홀 쪽
##   벽 앞)에서는 그쪽을 봐도 건물을 한 번 더 그리지 않는다. 샤워실 안에서는 그대로 비친다.
## - 연습장의 눈은 건물 안만 그린다(`OfficeLobby.RANGE_VIEW_FAR`): 그 월드에 서 있는 스테이지의
##   것(소방차, 압착왕 입구, 발전기)은 그보다 멀다.
##     godot --headless --path . --script tests/probe_office_view_cost.gd

var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func _run() -> void:
	var office: Node3D = load("res://office_lobby.tscn").instantiate()
	root.add_child(office)
	for _frame in 1800:
		await process_frame
		var loading = office.get("_range_world")
		if is_instance_valid(loading) and loading.load_complete and office.in_range():
			break
	var world: Node3D = office.get("_range_world")
	_check(is_instance_valid(world) and world.load_complete and office.in_range(), "The office never entered the range world")
	if failures.is_empty():
		for _frame in 10:
			await physics_frame
		_mirror(office)
		_far(office, world)
	office.queue_free()
	await process_frame
	if failures.is_empty():
		print("OFFICE_VIEW_COST_OK")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)


func _mirror(office: Node3D) -> void:
	var mirror = (office.get("_room") as Node3D).get_node_or_null(PracticeRange.MIRROR_PATH)
	_check(mirror != null and mirror.has_method("sees_glass_from"), "The shower room has no mirror with a sight test")
	if mirror == null or not mirror.has_method("sees_glass_from"):
		return
	var glass: Vector3 = mirror.global_position
	var out: Vector3 = mirror.global_basis.z.normalized()
	var side: Vector3 = mirror.global_basis.x.normalized()
	# 샤워실 안: 정면과 비스듬한 자리.
	_check(mirror.sees_glass_from(glass + out * 3.0), "The mirror is not seen from 3 m in front of it")
	_check(mirror.sees_glass_from(glass + out * 2.0 + side * 2.0 + Vector3.DOWN * 0.4), "The mirror is not seen from an angle inside the shower room")
	# 벽 너머: 중앙 홀 한가운데와 사무실의 홀 쪽 벽 앞. 둘 다 거울에서 13 m 안이고 유리의 앞쪽이다.
	for hidden: Vector3 in [Vector3(0.3, 1.6, 15.3), Vector3(3.3, 1.6, 12.3), Vector3(-8.7, 1.6, 8.3)]:
		_check(hidden.distance_to(glass) < mirror.MAX_DISTANCE and (hidden - glass).dot(out) > 0.05,
			"The probe spot %s is not one where the mirror used to render" % hidden)
		_check(not mirror.sees_glass_from(hidden), "The mirror still renders for an eye at %s, behind walls" % hidden)
	# 유리 뒤와 너무 먼 곳.
	_check(not mirror.sees_glass_from(glass - out * 1.0), "The mirror is seen from behind the glass")
	_check(not mirror.sees_glass_from(glass + out * (mirror.MAX_DISTANCE + 1.0)), "The mirror is seen from beyond its range")


func _far(office: Node3D, world: Node3D) -> void:
	var eye := world.get("_camera") as Camera3D
	var far: float = office.RANGE_VIEW_FAR
	_check(eye != null and is_equal_approx(eye.far, far), "The range eye draws %.0f m, not %.0f m" % [eye.far if eye != null else -1.0, far])
	var building := PracticeRange.BUILDING
	_check(far > building.size.length() + 5.0, "The range eye (%.0f m) cannot see across the building (%.1f m)" % [far, building.size.length()])
	# 스테이지의 것은 건물 어디에 서서 봐도 그 거리 밖이다.
	for prop_name in ["FireTruckArrival", "PressKingEntrance", "PumpGenerator"]:
		var prop := world.get_node_or_null(prop_name) as Node3D
		if prop == null:
			continue
		var nearest := INF
		for mesh in prop.find_children("*", "MeshInstance3D", true, false):
			var at: Vector3 = (mesh as MeshInstance3D).global_position
			var inside := Vector2(clampf(at.x, building.position.x, building.end.x), clampf(at.z, building.position.y, building.end.y))
			nearest = minf(nearest, inside.distance_to(Vector2(at.x, at.z)))
		_check(nearest > far, "%s is %.0f m from the building, inside the range eye's %.0f m" % [prop_name, nearest, far])
