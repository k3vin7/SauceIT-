extends SceneTree

## Static captures: ketchup sprayed (through the real sauce ray and splat path)
## onto surfaces that used to take no visible stain. Writes reports/paint_*.png.

var scene


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("run")


func run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	scene = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(scene)
	for index in 4:
		await process_frame
	scene.debug_clear_enemies()
	if not root.unfocusable:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var only = OS.get_cmdline_user_args()
	var targets := [
		["frontage_upper", Vector3(-9.0, 5.3, 592.6)],
		["charge_prop", scene._charge_props[0].global_position + Vector3.UP * 0.8],
		["generator", scene._pump_generator.global_position + Vector3.UP * 0.7],
		["refuge_counter", TomatinaMap.refuge_counter_at(0) + Vector3.UP * 1.0],
		["hose_stand", scene._hose_stands[0].anchor.global_position],
	]
	for entry in targets:
		if only.is_empty() or only.has(entry[0]):
			await _shoot(entry[0], entry[1])
	print("PAINT_CAPTURE_OK")
	quit()


func _shoot(title: String, target: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = scene.get_world_3d().direct_space_state
	var eye := Vector3.INF
	var best := INF
	for cell: Vector2i in TomatinaMap.floor_cells():
		var at: Vector3 = TomatinaMap.at_cell(Vector2(cell) + Vector2(0.5, 0.5))
		var flat := Vector2(at.x - target.x, at.z - target.z).length()
		if flat < 3.5 or flat > 9.0:
			continue
		var from := at + Vector3.UP * 1.6
		var query := PhysicsRayQueryParameters3D.create(from, target, scene.GAMEPLAY_RAY_MASK)
		var hit: Dictionary = scene.cast_sauce_ray(space, query)
		var miss: float = 9.0 if hit.is_empty() else (hit.position as Vector3).distance_to(target)
		if miss < best:
			best = miss
			eye = from
	if not eye.is_finite():
		print("NO_VIEW ", title)
		return
	scene._local.player.finish_respawn(eye - Vector3.UP * 1.6 + Vector3.UP * 1.28)
	scene.debug_aim_at(target)
	await process_frame
	var forward := (target - eye).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	var painted := 0
	for row in range(-8, 9):
		for column in range(-8, 9):
			var direction := (forward + right * column * 0.035 + up * row * 0.035).normalized()
			var query := PhysicsRayQueryParameters3D.create(eye, eye + direction * 12.0, scene.GAMEPLAY_RAY_MASK)
			query.collide_with_areas = true
			query.exclude = scene.sauce_self_exclusions(scene._local)
			var hit: Dictionary = scene.cast_sauce_ray(space, query)
			if hit.is_empty() or not (hit.collider as Node).is_in_group("mayo_contaminable"):
				continue
			scene._record_splat(hit.collider, hit.position, hit.normal, scene._local, false,
				ContaminationGrid.KIND_KETCHUP, -1.0, direction)
			painted += 1
	print("%s: eye=%s miss=%.2f painted=%d" % [title, eye, best, painted])
	for index in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://reports/paint_%s.png" % title)
