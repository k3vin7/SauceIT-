extends SceneTree

const OfficeMirror := preload("res://scripts/office_mirror.gd")
const Parts := preload("res://scripts/sauce_parts.gd")

var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _run() -> void:
	var app := preload("res://app.tscn").instantiate() as SauceApp
	app.save_path_override = "res://tmp/sauce_it_part_visibility_%d.cfg" % Time.get_ticks_usec()
	root.add_child(app)
	await process_frame
	app._start_solo()
	await process_frame
	app._on_character_chosen(0)
	var office := app.current_space as OfficeLobby
	for frame in 600:
		if office.in_range():
			break
		await process_frame
	if office.in_range():
		var mirror := office._room.get_node(PracticeRange.MIRROR_PATH) as OfficeMirror
		_check(mirror.drawing_reflection.is_connected(office.range_world().draw_sauce_reflection),
			"the office mirror does not request the range's body-space stream")
		await _check_parts(office.range_world())
	else:
		failures.append("the office did not hand over the armed player")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("OFFICE_PART_VISIBILITY_OK")
	var save_path := app.save_path_override
	app.queue_free()
	await process_frame
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	quit(0 if failures.is_empty() else 1)


func _check_parts(world) -> void:
	var shooter = world._local
	var mirror_mask := 1 << (OfficeMirror.AVATAR_LAYER - 1)
	var camera: Camera3D = world._camera
	world.set_first_person(true)
	_check((camera.cull_mask & mirror_mask) == 0, "office camera renders the mirror-only layer")
	var tube: Node3D = shooter.weapon_sway.get_node("ProductionSauceTube")
	for mesh in tube.find_children("*", "GeometryInstance3D", true, false):
		_check(mesh.layers == OfficeMirror.VIEWMODEL_MASK, "the camera bottle is reflected a second time")
	for part in range(1, Parts.CATALOG.size()):
		_check(world.buy_or_equip_sauce_part(shooter.peer_id, part), "could not equip part %d" % part)
		await process_frame
		_check(is_instance_valid(shooter.character_part_tip) and is_instance_valid(shooter.part_tip),
			"part %d did not build both bottle fittings" % part)
		if not is_instance_valid(shooter.character_part_tip) or not is_instance_valid(shooter.part_tip):
			continue
		for mesh: GeometryInstance3D in shooter.character_part_tip.find_children("*", "GeometryInstance3D", true, false):
			_check(mesh.layers == mirror_mask and (mesh.layers & camera.cull_mask) == 0,
				"body fitting for part %d leaks into the first-person view" % part)
		for mesh: GeometryInstance3D in shooter.part_tip.find_children("*", "GeometryInstance3D", true, false):
			_check(mesh.is_visible_in_tree() and (mesh.layers & camera.cull_mask) != 0
				and mesh.layers == OfficeMirror.VIEWMODEL_MASK,
				"first-person fitting for part %d is hidden or leaks into the mirror" % part)

	world.set_first_person(false)
	await process_frame
	_check(not shooter.part_tip.is_visible_in_tree() and shooter.character_part_tip.is_visible_in_tree()
		and (shooter.character_part_tip.get_child(0).layers & camera.cull_mask) != 0,
		"third person did not show only the body fitting")
	world.set_first_person(true)
	world.set_local_character(1)
	await process_frame
	_check(shooter.character_part_tip.get_parent() == shooter.character_muzzle
		and shooter.character_part_tip.get_child(0).layers == mirror_mask,
		"changing character did not restore the fitting on the mirror layer")
