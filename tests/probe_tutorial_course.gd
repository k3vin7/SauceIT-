extends SceneTree

## 튜토리얼 무대의 모양을 잰다: 새는 벽이 없는지, 문이 막고 여는지, 상자 줄과 장벽의 틈이 맞는지,
## 다시 서는 자리와 매대 앞이 비어 있는지, 미끄러운 구간이 골목뿐인지. 수업 진행은 보지 않는다.

const Course := preload("res://scripts/tutorial_course.gd")

var failures: Array[String] = []
var world
var course: Course


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.push_back(message)


func settle(frames := 3) -> void:
	for frame in frames:
		await physics_frame
		await process_frame


## 두 점 사이를 막는 것. 없으면 null.
func blocker(from: Vector3, to: Vector3) -> Node:
	var query := PhysicsRayQueryParameters3D.create(from, to, world._player.collision_mask, [world._player.get_rid()])
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	return null if hit.is_empty() else hit.collider


## 사람 몸이 이 자리에 설 때 겹치는 것들.
func overlaps(at: Vector3) -> PackedStringArray:
	var body := CapsuleShape3D.new()
	body.radius = MayoPlayer.CAPSULE_RADIUS
	body.height = MayoPlayer.CAPSULE_HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.transform.origin = Vector3(at.x, MayoPlayer.CAPSULE_HEIGHT * 0.5 + 0.06, at.z)
	query.collision_mask = world._player.collision_mask
	query.exclude = [world._player.get_rid()]
	var names := PackedStringArray()
	for hit: Dictionary in world.get_world_3d().direct_space_state.intersect_shape(query, 8):
		names.push_back((hit.collider as Node).name)
	return names


func _run() -> void:
	world = load("res://tutorial_world.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await settle()
	world.set_process_unhandled_input(false)
	world.debug_set_input(Vector2.ZERO, false, false)
	course = world.get_node_or_null("TutorialCourse")
	check(course != null, "tutorial has no course")
	if course != null:
		# 문을 열기 전에 견준다.
		await check_same_everywhere()
		check_walls()
		check_hurdles()
		check_window()
		check_spill()
		await check_gates()
		check_places()
		await check_barricade()
		await check_container()
	world.free()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("MAYO_TUTORIAL_COURSE_OK")
	quit(0 if failures.is_empty() else 1)


## 마당 어디에서 옆을 봐도 벽이 있고, 벽 위는 사람만 막는다.
func check_walls() -> void:
	for index in Course.YARDS.size():
		var yard: Array = Course.YARDS[index]
		var half: float = yard[2]
		check(Course.yard_at(Vector3(0.0, 0.0, (float(yard[0]) + float(yard[1])) * 0.5)) == index, "yard %d does not contain its own middle" % index)
		var z := float(yard[0]) - 0.6
		while z > float(yard[1]) + 0.4:
			for side in [-1.0, 1.0]:
				var edge := Vector3(side * (half - 0.4), 0.0, z)
				var out := Vector3(side * (half + 1.6), 0.0, z)
				for y in [0.5, 4.6, 5.4, 9.0, 13.5]:
					check(blocker(edge + Vector3.UP * y, out + Vector3.UP * y) != null or blocker(Vector3(0.0, y, z), edge + Vector3.UP * y) != null,
						"yard %d leaks at (%.1f, %.1f, %.1f)" % [index, edge.x, y, z])
			z -= 0.5
	var guard := course.get_node("SkyGuard")
	check(guard.get_meta(&"sauce_pass_through", false), "the sky guard stops sauce")


## 상자 줄에는 옆으로 빠져나갈 틈이 없고, 뛰면 넘을 수 있다.
func check_hurdles() -> void:
	var half: float = Course.YARDS[Course.Yard.WARMUP][2]
	for line: float in Course.HURDLE_Z:
		var x := -half + 0.05
		while x < half:
			# 상자 사이의 손가락만 한 틈은 길이 아니다.
			check([x, x + 0.06].any(func(at: float) -> bool: return blocker(Vector3(at, 0.5, line + 1.6), Vector3(at, 0.5, line - 1.6)) != null),
				"gap in the crates at (%.2f, %.1f)" % [x, line])
			check(blocker(Vector3(x, 1.2, line + 1.6), Vector3(x, 1.2, line - 1.6)) == null, "crates too high to jump at (%.2f, %.1f)" % [x, line])
			x += 0.1


## 창 너머는 보이고 쏠 수 있지만 들어갈 수는 없다.
func check_window() -> void:
	check(Course.WINDOW_HIGH - Course.WINDOW_LOW < MayoPlayer.CAPSULE_HEIGHT - 0.2, "a player fits through the window")
	for z in [-1.8, 0.0, 1.8]:
		var eye := Vector3(-6.4, 2.3, Course.WINDOW_Z + z)
		check(blocker(eye, Course.TARGET_WINDOW + Vector3.UP * 1.2) == null, "the window does not show the scarecrow from z%+.1f" % z)
	check(blocker(Vector3(-6.4, 0.6, Course.WINDOW_Z), Vector3(-12.0, 0.6, Course.WINDOW_Z)) != null, "nothing below the window")


## 골목은 너비 전체가 미끄럽고, 다른 곳은 하나도 미끄럽지 않다.
func check_spill() -> void:
	var floor_body: FloorContamination = world._floor
	var half: float = Course.YARDS[Course.Yard.ALLEY][2]
	var z := Course.SPILL_FRONT
	while z >= Course.SPILL_BACK:
		var x := -half
		while x <= half:
			check(floor_body.is_slippery_at(Vector3(x, 0.0, z)), "dry lane in the alley at (%.1f, %.1f)" % [x, z])
			x += 0.2
		z -= 0.2
	for yard in Course.CHECKPOINTS.size():
		for slot in 4:
			check(not floor_body.is_slippery_at(Course.checkpoint(yard, slot)), "checkpoint %d stands in mayo" % yard)
	check(not floor_body.is_slippery_at(Vector3(0.0, 0.0, Course.ALLEY_PASSED_Z - 1.4)), "the spill reaches the next yard")
	# 방장과 손님이 따로 깔아도 같은 바닥이 된다.
	var replica := FloorContamination.new()
	replica.floor_size = floor_body.floor_size
	replica.position = floor_body.position
	replica.cell_size = floor_body.cell_size
	replica.brush_radius = floor_body.brush_radius
	root.add_child(replica)
	course.seed_floor(replica)
	check(replica.cells_md5() == floor_body.cells_md5(), "the spill differs between worlds")
	replica.free()


func check_gates() -> void:
	for index in Course.Gate.size():
		var z: float = Course.PASSAGES.filter(func(passage: Array) -> bool: return passage[2])[index][0]
		var before := Vector3(0.9, 1.2, z + 1.6)
		var after := Vector3(0.9, 1.2, z - 1.4)
		check(not course.gate_is_open(index) and blocker(before, after) != null, "gate %d is open from the start" % index)
		course.set_gate(index, true, true)
	await settle()
	for passage: Array in Course.PASSAGES:
		var z: float = passage[0]
		var reach := float(passage[1]) * 0.5 - MayoPlayer.CAPSULE_RADIUS - 0.1
		for x in [-reach, 0.0, reach]:
			for step in [1.2, 0.4, 0.0, -0.6, -1.2]:
				check(overlaps(Vector3(x, 0.0, z + step)).is_empty(), "the doorway at z=%.0f is narrower than its floor at x=%.1f: %s" % [z, x, overlaps(Vector3(x, 0.0, z + step))])


## 출발점, 다시 서는 자리, 매대 앞, 박사 앞은 비어 있어야 한다.
func check_places() -> void:
	for yard in Course.CHECKPOINTS.size():
		for slot in 4:
			var at := Course.checkpoint(yard, slot)
			check(overlaps(at).is_empty(), "checkpoint %d/%d is blocked by %s" % [yard, slot, overlaps(at)])
			check(Course.can_stand(at), "checkpoint %d/%d is outside the yard" % [yard, slot])
	var stations: Array = world.refill_stations()
	check(stations.size() == Course.STATIONS.size(), "%d stations instead of %d" % [stations.size(), Course.STATIONS.size()])
	for index in stations.size():
		var front: Dictionary = stations[index]
		var at: Vector3 = front.position + front.facing * 1.5
		check(Course.can_stand(at) and overlaps(at).is_empty(), "station %d cannot be reached: %s" % [index, overlaps(at)])
		check(Course.yard_at(at) == Course.station_yard(index), "station %d faces another yard" % index)
	for toaster in Course.TOASTERS.size():
		for slot in 2:
			check(Course.toaster_slot(toaster, slot).y > Course.TOASTER_SIZE.y, "toaster %d opens inside itself" % toaster)
	for ring in Course.RING_DEGREES.size():
		check(overlaps(Course.ring_position(ring)).is_empty(), "burnt toast %d has no room" % ring)


## 장벽은 가운데 틈만 뚫려 있고, 상자가 부서지면 햄버거가 지나갈 폭이 난다.
func check_barricade() -> void:
	var middle := (Course.BLOCK_FRONT + Course.BLOCK_BACK) * 0.5
	for broken in [false, true]:
		course.set_barricade_broken(broken, true)
		await settle()
		var half: float = Course.YARDS[Course.Yard.EXAM][2]
		var x := -half + 0.05
		while x < half:
			for y in [0.4, 1.4, 2.4]:
				var open := blocker(Vector3(x, y, Course.BLOCK_FRONT + 1.5), Vector3(x, y, Course.BLOCK_BACK - 1.5)) == null
				var passage: bool = absf(x) < Course.HALF_GAP or broken and x > 0.0 and x < Course.BREACH_X * 2.0 + Course.HALF_GAP
				if absf(absf(x) - Course.HALF_GAP) > 0.12 and absf(x - Course.BREACH_X * 2.0 - Course.HALF_GAP) > 0.12:
					check(open == passage, "the barricade is %s at x=%.1f y=%.1f (crates %s)" % ["open" if open else "shut", x, y, "broken" if broken else "whole"])
			x += 0.1
	course.set_barricade_broken(false, true)
	await settle()
	check(overlaps(Vector3(0.0, 0.0, middle)).is_empty(), "the gap does not fit a player: %s" % overlaps(Vector3(0.0, 0.0, middle)))
	check(Course.can_stand(Vector3(0.0, 0.0, middle)) and not Course.can_stand(Vector3(5.0, 0.0, middle)), "can_stand disagrees with the barricade")
	check(Course.HALF_GAP < MayoEnemy.MODEL_BODY_RADIUS, "the burger fits through the gap")


func check_container() -> void:
	var inside := Course.CONTAINER_AT + Vector3.UP * 1.2
	var outside := Course.CONTAINER_EXIT + Vector3.UP * 1.2
	check(blocker(outside, inside) != null, "the container stands open")
	course.set_container_open(true, true)
	await settle()
	check(blocker(outside, inside) == null, "the container door still blocks the way out")


## 벽은 번호로 주고받으므로 어느 화면에서나 같은 순서여야 한다.
func check_same_everywhere() -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	root.add_child(viewport)
	var other = load("res://tutorial_world.tscn").instantiate()
	viewport.add_child(other)
	await settle(1)
	check(other._walls.size() == world._walls.size(), "two worlds built different numbers of walls")
	for index in mini(other._walls.size(), world._walls.size()):
		check(other._walls[index].position.is_equal_approx(world._walls[index].position), "wall %d (%s) stands somewhere else in another world" % [index, world._walls[index].name])
	viewport.free()
