extends SceneTree
## Run against the shipped level, including the art, sauce surfaces and colliders.
const WorldSign := preload("res://scripts/world_sign.gd")
const Prompt := preload("res://scripts/hud_action_prompt.gd")
var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(why)


func _check_ink(label: Label3D, area: Vector2, caption: String) -> void:
	var printed := label.font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) * label.pixel_size
	_check(printed.x <= area.x + 0.001 and printed.y <= area.y + 0.001, "Clipped lettering: " + caption)
	_check(not label.double_sided and not label.no_depth_test and label.billboard == BaseMaterial3D.BILLBOARD_DISABLED,
		"Unattached lettering: " + caption)


func _check_wall(plaque: MeshInstance3D, space: PhysicsDirectSpaceState3D) -> void:
	var label: Label3D = plaque.get_node("Lettering")
	_check(label.get_script() == WorldSign and not label.text.contains("◆"), "Missing route caption")
	_check_ink(label, label.face_size, label.text)
	var paint: ContaminableObject = plaque.get_node("WaymarkSauce")
	_check(paint.paint_only and paint.collision_layer == 2, "Solid waymark in walking path")
	# Trace all four corners from the street. A window in front of the sign
	# gives a negative offset. A sign floating off the wall exceeds half depth.
	for x in [-0.69, 0.69]:
		for y in [-0.23, 0.23]:
			var face := plaque.to_global(Vector3(x, y, 0))
			var front := plaque.global_basis.z
			var ray := PhysicsRayQueryParameters3D.create(face + front, face - front * 0.2, 3, [paint.get_rid()])
			var hit := space.intersect_ray(ray)
			var gap := (face - Vector3(hit.position)).dot(front) if not hit.is_empty() else INF
			_check(gap > 0.0 and gap <= plaque.get_aabb().size.z * 0.5, "%s wall offset %s" % [plaque.name, gap])


func _run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var plaques := world.get_node("PlazaWaymarks") as Node3D
	_check(plaques.get_child_count() == 7, "Expected seven supported waymarks")
	for plaque in plaques.get_children():
		_check_wall(plaque, space)
	var canopy := world.get_node("TomatinaRouteLandmarks/MarketAwning") as MeshInstance3D
	_check_ink(canopy.get_node("Lettering"), Vector2(3.4, 0.50), "토마토 시장")
	for side in ["LeftBack", "RightBack"]:
		var support := canopy.get_node(side) as MeshInstance3D
		var at := support.global_position
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + canopy.global_basis.z,
			at - canopy.global_basis.z * support.get_aabb().size.z * 0.5, 1))
		_check(not hit.is_empty() and at.distance_to(hit.position) <= 0.066, "Awning mounting rail off wall: " + side)
	for door in world._refuge_doors:
		for side in ["StreetSign", "RefugeSign"]:
			var panel: Node3D = door.get_node(side)
			for child in panel.get_children():
				if child is Label3D:
					var board: MeshInstance3D = panel.get_node("DoorBadge" if child.position.x < 0.0 else "DirectionPlate")
					var size := board.get_aabb().size
					_check_ink(child, Vector2(size.x, size.y), child.text)
					_check(absf(child.position.z - board.position.z - size.z * 0.5) < 0.005, "Unseated door lettering")
	for caption in ["발전기", "발전기 · 가동 중"]:
		_check_ink(world._siren_label, Vector2(1.20, 0.21), caption)
	for slot in world.hose_count():
		for caption in ["발전기를 켜세요", "급수 준비 · 99초", "호스 사용 가능"]:
			_check_ink(world._hose_stands[slot].label, Vector2(0.91, 0.16), caption)
	for frame in [Rect2(0, 0, 1280, 720), Rect2(240, 0, 1440, 1080), Rect2(0, 0, 1920, 1080)]:
		var box := Prompt.bounds(frame, Prompt.LIFT, 362.0)
		_check(frame.encloses(box) and box.end.y < frame.end.y - HealthHud.NOTICE_LIFT, "Action overlaps inventory")
	world.queue_free()
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_SIGNS_OK")
	quit(0 if failures.is_empty() else 1)
