extends SceneTree
# 안경을 닦는 손과 손에 든 것(2026-12-13). 네 캐릭터 모두:
#   * 3인칭: 토마토를 든 채 닦으면 빈 왼손이 닦고 토마토는 오른손에 그대로 있다. 닦는 손은 얼굴 바로 앞에
#     가고, 팔꿈치·팔·손끝은 몸 밖에 있으며, 팔은 소스통을 들 때보다 더 늘어나지 않는다. 소스통을 든 채
#     닦는 오른팔도 같다
#   * 1인칭: 토마토를 든 채 닦는 왼손이 화면 안, 카메라의 가까운 면 너머에 있고 손가락이 위를 향한다.
#     토마토를 쥔 오른손은 닦기 전과 같은 자리다. 소스통을 든 채 닦는 오른손도 화면 안이다
#   * 걷는 동안 손에 든 토마토가 그려진 손을 따라간다(몸은 물리 틱 사이를 보간해서 그린다)
#     godot --headless --path . --script tests/probe_wipe_pose.gd

const Grasp = preload("res://assets/players/SquadRig/grasp.gd")
## 닦는 팔이 소스통을 든 팔보다 더 늘어나도 되는 몫.
const STRETCH_ALLOWANCE := 0.05
const SWEEP_SAMPLES := 9

var failures: Array[String] = []
var scene
var shooter
var peer := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.push_back(message)


func _run() -> void:
	scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	for _frame in 3:
		await process_frame
	shooter = scene._local
	peer = shooter.peer_id
	for variant in 4:
		scene.set_character_variant(peer, variant)
		for _frame in 3:
			await process_frame
		await _third_person(variant)
		await _first_person(variant)
		_drop_tomato()
	await _walking()
	if failures.is_empty():
		print("WIPE_POSE_OK")
	else:
		for failure in failures:
			push_error(failure)
	scene.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


# -- 3인칭 ---------------------------------------------------------------------------

func _third_person(variant: int) -> void:
	scene.set_first_person(false)
	_drop_tomato()
	shooter.player.wipe_timer = 0.0
	for _frame in 3:
		await process_frame
	var motion = shooter.procedural_motion
	var sk: Skeleton3D = motion.get_skeleton()
	var solid := _solid_faces(sk)
	var rest := [_bone_rest(sk, "Arm", "ForeArm"), _bone_rest(sk, "ForeArm", "Hand")]
	# 소스통을 든 두 팔이 늘어난 만큼이 기준이다.
	motion._process_modification()
	var holding := maxf(_stretch(sk, "Left", rest), _stretch(sk, "Right", rest))
	# 소스통을 든 채 닦는다: 오른손.
	var worst_bottle := await _wipe_samples(motion, sk, "Right", rest, solid)
	# 토마토를 든다(닦기는 끝낸 채로).
	shooter.player.wipe_timer = 0.0
	_give_tomato()
	for _frame in 3:
		await process_frame
	motion._process_modification()
	var tomato: Node3D = scene._held_tomatoes[peer]
	var grip := _bone_world(sk, "RightHand").distance_to(tomato.global_position)
	var worst_tomato := await _wipe_samples(motion, sk, "Left", rest, solid)
	var grip_wiping := _bone_world(sk, "RightHand").distance_to(tomato.global_position)
	print("third person %d: holding the bottle stretches the arm %.2fx; wiping with the bottle %s; with a tomato %s; tomato %.3f m from the right hand (%.3f while wiping)" % [
		variant + 1, holding, worst_bottle, worst_tomato, grip, grip_wiping])
	for worst: Dictionary in [worst_bottle, worst_tomato]:
		var side: String = worst.side
		_check(worst.stretch <= holding + STRETCH_ALLOWANCE,
			"character %d: the wiping %s arm stretches %.2fx, more than the %.2fx of holding the bottle" % [variant + 1, side, worst.stretch, holding])
		_check(worst.inside.is_empty(), "character %d: the wiping %s arm goes into the body at %s" % [variant + 1, side, worst.inside])
		_check(worst.off_face < 0.12, "character %d: the wiping %s hand stays %.2f m off the face" % [variant + 1, side, worst.off_face])
		_check(worst.fingers_up > 0.5, "character %d: the wiping %s hand's fingers do not point up (%.2f)" % [variant + 1, side, worst.fingers_up])
	_check(absf(grip_wiping - grip) < 0.02,
		"character %d: the right hand let go of the tomato while the left wiped (%.3f -> %.3f m)" % [variant + 1, grip, grip_wiping])
	shooter.player.wipe_timer = 0.0


## 닦는 동안의 여러 순간(손이 좌우로 쓰는 동안)에서 가장 나쁜 값.
func _wipe_samples(motion, sk: Skeleton3D, side: String, rest: Array, solid: PackedVector3Array) -> Dictionary:
	var worst := {"side": side, "stretch": 0.0, "inside": "", "off_face": 0.0, "fingers_up": 1.0}
	for sample in SWEEP_SAMPLES:
		shooter.player.wipe_timer = 0.5
		motion.clock = sample * 0.039
		motion._process_modification()
		worst.stretch = maxf(worst.stretch, _stretch(sk, side, rest))
		var shoulder := _bone(sk, side + "Arm")
		var elbow := _bone(sk, side + "ForeArm")
		var wrist := _bone(sk, side + "Hand")
		var tip := _bone(sk, side + "MittenTip")
		# 어깨는 몸에 박혀 있으니 위팔은 바깥쪽 절반만 본다.
		var points := {"elbow": elbow, "upper arm": shoulder.lerp(elbow, 0.75), "forearm": elbow.lerp(wrist, 0.5),
			"wrist": wrist, "fingertip": tip}
		for label: String in points:
			if worst.inside.is_empty() and _inside(points[label], solid):
				worst.inside = "%s %s" % [label, (points[label] as Vector3).snappedf(0.01)]
		var face: Vector3
		if motion.has_method("_wipe_point"):
			face = motion._wipe_point(sk)
		else:
			var eye := sk.get_bone_global_pose(sk.find_bone("Eye1")).origin
			face = Vector3(.16 * sin(motion.clock * 18), eye.y + .08, eye.z + .19)
		worst.off_face = maxf(worst.off_face, wrist.distance_to(face))
		worst.fingers_up = minf(worst.fingers_up, (tip - wrist).normalized().dot(Vector3.UP))
	return worst


# -- 1인칭 ---------------------------------------------------------------------------

func _first_person(variant: int) -> void:
	scene.set_first_person(true)
	_drop_tomato()
	shooter.player.wipe_timer = 0.0
	for _frame in 3:
		await process_frame
	var arms = shooter.first_person_arms
	var camera: Camera3D = scene._camera
	# 소스통을 든 채 닦는 오른손.
	var bottle := await _view_samples(arms, camera, "Right")
	_give_tomato()
	shooter.player.wipe_timer = 0.0
	for _frame in 3:
		await process_frame
	arms.refresh_pose(null)
	var tomato: Node3D = scene._held_tomatoes[peer]
	var grip := _view_bone(arms, camera, "RightHand").distance_to(camera.to_local(tomato.global_position))
	var left := await _view_samples(arms, camera, "Left")
	var grip_wiping := _view_bone(arms, camera, "RightHand").distance_to(camera.to_local(tomato.global_position))
	print("first person %d: wiping with the bottle %s; with a tomato %s; right hand %.3f from the tomato (%.3f while wiping)" % [
		variant + 1, bottle, left, grip, grip_wiping])
	for result: Dictionary in [bottle, left]:
		_check(result.on_screen >= SWEEP_SAMPLES / 2, "character %d: the wiping %s hand is on screen in only %d of %d moments" % [
			variant + 1, result.side, result.on_screen, SWEEP_SAMPLES])
		_check(result.clipped.is_empty(), "character %d: wiping with the %s hand, the camera cuts the %s" % [variant + 1, result.side, result.clipped])
	_check(left.fingers_up > 0.5, "character %d: the wiping left hand's fingers do not point up (%.2f)" % [variant + 1, left.fingers_up])
	_check(absf(grip_wiping - grip) < 0.02,
		"character %d: in first person the right hand let go of the tomato while the left wiped (%.3f -> %.3f)" % [variant + 1, grip, grip_wiping])
	shooter.player.wipe_timer = 0.0


## 화면에 보이는 팔이 카메라에 이보다 가까우면 화면을 덮거나 가까운 면에 잘려 보인다.
const VIEW_CLOSEST := 0.12


func _view_samples(arms, camera: Camera3D, side: String) -> Dictionary:
	var result := {"side": side, "on_screen": 0, "clipped": "", "fingers_up": 1.0}
	for sample in SWEEP_SAMPLES:
		shooter.player.wipe_timer = 0.5
		arms.refresh_pose(null)
		var wrist := _view_bone(arms, camera, side + "Hand")
		var tip := _view_bone(arms, camera, side + "MittenTip")
		if _on_screen(camera, wrist) and -wrist.z > 0.2:
			result.on_screen += 1
		# 두 팔을 따라가며, 화면 안에 드는 곳이 카메라 코앞이면 잘려 보인다.
		for arm in ["Left", "Right"]:
			var shoulder := _view_bone(arms, camera, arm + "Arm")
			var elbow := _view_bone(arms, camera, arm + "ForeArm")
			var hand := _view_bone(arms, camera, arm + "Hand")
			for step in 17:
				var at := shoulder.lerp(elbow, step / 8.0) if step <= 8 else elbow.lerp(hand, (step - 8) / 8.0)
				if result.clipped.is_empty() and -at.z < VIEW_CLOSEST and _on_screen(camera, at):
					result.clipped = "%s %s %s" % [arm, "upper arm" if step <= 8 else "forearm", at.snappedf(0.01)]
		result.fingers_up = minf(result.fingers_up, (tip - wrist).normalized().dot(Vector3.UP))
		await process_frame
	return result


func _on_screen(camera: Camera3D, at: Vector3) -> bool:
	var depth := -at.z
	if depth <= 0.0001:
		return false
	var half_height := tan(deg_to_rad(camera.fov) * 0.5)
	var size := camera.get_viewport().get_visible_rect().size
	var half_width := half_height * size.x / maxf(size.y, 1.0)
	return absf(at.x) / depth < half_width and absf(at.y) / depth < half_height


## 1인칭 팔의 뼈 하나가 카메라의 공간에서 어디 있는가.
func _view_bone(arms, camera: Camera3D, bone: String) -> Vector3:
	var rig: Skeleton3D = arms._rig
	var index := rig.find_bone("mixamorig_" + bone)
	return camera.to_local(rig.global_transform * rig.get_bone_global_pose(index).origin)


# -- 걷기 ----------------------------------------------------------------------------

## 물리를 초당 20틱으로 늦춰 보간의 몫을 키운다. 걷는 동안 프레임마다, 그려진 토마토와 그려진 오른손
## 사이가 서 있을 때와 같아야 한다.
func _walking() -> void:
	scene.set_character_variant(peer, 0)
	scene.set_first_person(false)
	for _frame in 3:
		await process_frame
	_give_tomato()
	for _frame in 5:
		await process_frame
	var watcher := Watcher.new()
	watcher.scene = scene
	watcher.shooter = shooter
	root.add_child(watcher)
	var sk: Skeleton3D = shooter.procedural_motion.get_skeleton()
	sk.skeleton_updated.connect(watcher.measure)
	var ticks := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 20
	for _frame in 20:
		await process_frame
	var standing := watcher.gaps.duplicate()
	watcher.gaps.clear()
	watcher.lags.clear()
	for _frame in 90:
		scene.debug_set_input(Vector2(0.0, -1.0), false, false)
		await process_frame
	scene.debug_set_input(Vector2.ZERO, false, false)
	Engine.physics_ticks_per_second = ticks
	var lag := 0.0
	for value: float in watcher.lags:
		lag = maxf(lag, value)
	var still := _median(standing)
	var spread := 0.0
	for value: float in watcher.gaps:
		spread = maxf(spread, absf(value - still))
	print("walking: the body is drawn up to %.3f m behind its physics place; the tomato stays within %.3f m of where it sits in the hand standing still (%.3f m)" % [
		lag, spread, still])
	if lag < 0.02:
		print("  (the drawn body never trailed its physics place here, so this run cannot tell)")
	else:
		_check(spread < 0.03, "walking, the tomato drifts %.3f m from the drawn hand" % spread)
	sk.skeleton_updated.disconnect(watcher.measure)
	watcher.queue_free()
	_drop_tomato()


## 뼈대가 이 프레임의 자세를 다 푼 때(손을 푸는 것까지 끝난 뒤) 잰다.
class Watcher extends Node:
	var scene
	var shooter
	var gaps: Array[float] = []
	var lags: Array[float] = []

	func measure() -> void:
		var tomato: Node3D = scene._held_tomatoes.get(shooter.peer_id)
		var motion = shooter.procedural_motion
		if tomato == null or not tomato.visible or motion == null:
			return
		var sk: Skeleton3D = motion.get_skeleton()
		var hand := sk.find_bone("mixamorig_RightHand")
		var drawn := sk.get_global_transform_interpolated() * sk.get_bone_global_pose(hand).origin
		gaps.push_back(drawn.distance_to(tomato.global_position))
		lags.push_back(shooter.player.get_global_transform_interpolated().origin.distance_to(shooter.player.global_position))


# -- 도움 ----------------------------------------------------------------------------

func _give_tomato() -> void:
	var slots: Array = scene.item_slots(peer)
	slots[1] = 1
	scene._item_selected[peer] = 1
	if not scene._held_tomatoes.has(peer) or not is_instance_valid(scene._held_tomatoes[peer]):
		scene._held_tomatoes[peer] = scene._make_healing_tomato(shooter.player.global_position)


func _drop_tomato() -> void:
	var slots: Array = scene.item_slots(peer)
	slots[1] = 0
	scene._item_selected[peer] = 0
	if scene._held_tomatoes.has(peer):
		if is_instance_valid(scene._held_tomatoes[peer]):
			scene._held_tomatoes[peer].queue_free()
		scene._held_tomatoes.erase(peer)


func _bone(sk: Skeleton3D, name: String) -> Vector3:
	return sk.get_bone_global_pose(sk.find_bone("mixamorig_" + name)).origin


func _bone_world(sk: Skeleton3D, name: String) -> Vector3:
	return sk.global_transform * _bone(sk, name)


func _bone_rest(sk: Skeleton3D, from: String, to: String) -> float:
	var a := sk.get_bone_global_rest(sk.find_bone("mixamorig_Left" + from)).origin
	var b := sk.get_bone_global_rest(sk.find_bone("mixamorig_Left" + to)).origin
	return a.distance_to(b)


## 위팔과 아래팔 가운데 더 늘어난 쪽이 쉴 때의 몇 배인가.
func _stretch(sk: Skeleton3D, side: String, rest: Array) -> float:
	var upper := _bone(sk, side + "Arm").distance_to(_bone(sk, side + "ForeArm")) / float(rest[0])
	var fore := _bone(sk, side + "ForeArm").distance_to(_bone(sk, side + "Hand")) / float(rest[1])
	return maxf(upper, fore)


## 몸통과 머리털 메시의 삼각형들(뼈대의 공간, 쉬는 자세).
func _solid_faces(sk: Skeleton3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if mesh.name in ["Body", "HairCap"]:
			var into := sk.global_transform.affine_inverse() * mesh.global_transform
			for point in mesh.mesh.get_faces():
				faces.push_back(into * point)
	return faces


## 세 방향으로 쏜 줄이 면을 홀수 번 지나면 안이다. 셋 가운데 둘이 같아야 한다.
func _inside(point: Vector3, faces: PackedVector3Array) -> bool:
	var votes := 0
	for direction in [Vector3(0.31, 0.83, 0.47), Vector3(-0.62, 0.11, 0.78), Vector3(0.09, -0.74, -0.67)]:
		var crossings := 0
		for index in range(0, faces.size(), 3):
			if Geometry3D.ray_intersects_triangle(point, direction, faces[index], faces[index + 1], faces[index + 2]) != null:
				crossings += 1
		if crossings % 2 == 1:
			votes += 1
	return votes >= 2


func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2])
