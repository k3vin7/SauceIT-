extends SceneTree
var failures: Array[String] = []
func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("run")
func check(ok: bool, text: String) -> void:
	if not ok: failures.append(text)
func run() -> void:
	var scene = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var intro = scene._boss_entrance
	check(intro != null, "entrance was not built")
	# Exercise the handoff with an endpoint different from the breach default.
	var spawn: Vector3 = intro.spawn_point() + Vector3.BACK * StreetMap.CELL
	scene._player.position = TomatinaMap.at_cell(Vector2(29,35)) + Vector3.UP * 1.28
	scene._update_camera()
	intro.start(spawn)
	intro.set_process(false)
	check(intro.active and scene._player.frozen and not scene._input_enabled, "cutscene did not freeze input")
	var replaced_facades: Array = intro.removed_instances.filter(func(entry: Dictionary) -> bool:
		return String(entry.batch.name).begins_with("UrbanUpper"))
	# The headless render server does not retain the live MultiMesh transforms.
	if DisplayServer.get_name() != "headless":
		check(not replaced_facades.is_empty(), "the new upper-storey frontage was not replaced for the breach")
	var health: float = scene._player.health
	scene._damage_player(scene._player,30.0)
	check(scene._player.health == health, "player took cutscene damage")
	var capture := "--capture" in OS.get_cmdline_user_args()
	var prior_mode: Node.ProcessMode = scene.process_mode
	if capture:
		scene.process_mode = Node.PROCESS_MODE_DISABLED
	var index := 0
	for time in [0.1,0.35,0.7,1.6,2.4,3.8,4.4,4.7,5.6]:
		scene._update_camera()
		var gameplay_view: Transform3D = scene._camera.global_transform
		intro.present(time)
		check(scene._camera.global_transform.is_finite(), "invalid cutscene camera")
		if is_equal_approx(time,0.35):
			check(intro.blackout.modulate.a > 0.99, "camera cut was not covered by blackout")
			var shot_to_wall: Vector3 = (intro.wall_at + Vector3(0,3.5,0) - scene._camera.global_position).normalized()
			check((-scene._camera.global_basis.z).dot(shot_to_wall) > 0.999,
				"entrance camera was not square to the wall")
			check(absf(scene._camera.global_position.z-intro.wall_at.z) < 0.001,
				"entrance camera still viewed the boss from the side")
		if is_equal_approx(time,0.7):
			check(intro.blackout.modulate.a < 0.5, "blackout did not reveal the frontal wall shot")
		if is_equal_approx(time,3.8):
			check(intro.rig.current_animation == &"Rise" and not intro.roar_played, "missing roar windup")
		if is_equal_approx(time,4.4):
			check(intro.roar_played, "missing entrance roar")
			var motion: float = scene.camera_motion_scale
			scene.camera_motion_scale = 0.0
			intro.present(time)
			check(is_zero_approx(scene._camera.global_basis.x.y), "roar ignored reduced motion")
			scene.camera_motion_scale = motion
			intro.present(time)
			check(absf(scene._camera.global_basis.x.y) > 0.001, "missing roar shake")
		if is_equal_approx(time,3.8) or is_equal_approx(time,4.7):
			var to_camera: Vector3 = scene._camera.global_position - intro.actor.global_position
			to_camera.y = 0.0
			check(to_camera.normalized().dot(intro.actor.global_basis.z.normalized()) > 0.999,
				"camera left the boss's facing axis during the entrance")
			var center: Vector3 = intro.actor.global_position + Vector3.UP * 3.0
			check(absf(scene._camera.to_local(center).x) < 0.01, "boss was off center")
		if is_equal_approx(time, 5.6):
			check(intro.blackout.modulate.a > 0.99 and scene._camera.global_transform.is_equal_approx(gameplay_view),
				"the camera returned through the town instead of cutting under blackout")
		if capture:
			await process_frame
			scene._update_camera()
			intro.present(time)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://reports/boss_intro_%d.png" % index)
		index += 1
	check(intro.actor.visible and intro.title.modulate.a < 0.01, "intro phases failed")
	check(not intro.wall_skins[0].visible and not intro.wall_skins[1].visible,
		"seam-hiding wall skin remained after the breach")
	check(not intro.house_details[0].visible,
		"house facade details remained floating after the breach")
	scene._horde_spawned = true
	scene._finale_elapsed = scene.FINALE_DURATION
	for enemy: MayoEnemy in scene._enemies:
		if enemy.has_meta("finale_guard") or enemy.has_meta("horde"):
			enemy.health = 0.0
	scene._press_king_rise_at = spawn
	scene._press_king_rise_left = 0.0
	scene._advance_press_king_spawn(0.0)
	var boss: MayoEnemy = scene._press_king
	check(is_instance_valid(boss), "combat boss was not created for the handoff")
	if is_instance_valid(boss):
		var combat_feet := boss.global_position - Vector3.UP * boss.stand_height()
		check(combat_feet.is_equal_approx(intro.actor.global_position), "boss jumped at the handoff")
		check(is_equal_approx(boss.rotation.y, intro.actor.rotation.y), "boss turned at the handoff")
		check(not boss.visible, "combat boss was visible alongside the cutscene actor")
	intro.finish()
	if is_instance_valid(boss):
		check(boss.visible, "combat boss was hidden after the cutscene")
	check(not intro.active and scene._input_enabled and not scene._player.frozen, "cutscene did not restore input")
	check(not intro.layer.visible, "name card remained after cutscene")
	intro.start(spawn)
	check(not intro.active, "duplicate event restarted cutscene")
	intro.reset_intro()
	check(not intro.played, "checkpoint did not reset intro")
	for entry: Dictionary in replaced_facades:
		var restored: Transform3D = entry.batch.multimesh.get_instance_transform(entry.index)
		check(restored.is_equal_approx(entry.pose), "checkpoint did not restore an upper-storey detail")
	scene.process_mode = prior_mode
	if is_instance_valid(boss):
		await _probe_hose(scene, boss)
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("BOSS_ENTRANCE_OK")
	scene.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func _probe_hose(scene, boss: MayoEnemy) -> void:
	scene.set_physics_process(false)
	boss.global_position = Vector3(0, 40, 0)
	boss.rotation.y = 0.0
	boss._update_sauce_surfaces()
	await physics_frame
	await physics_frame
	var origin := boss.global_position + Vector3(0, 0.2, 6.0)
	var velocity: Vector3 = Vector3.FORWARD * scene.HOSE_EXIT_SPEED
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = scene.HOSE_RAY_MASK
	var path: Dictionary = scene._trace_hose_water(origin, velocity, 0.5, query, {})
	var hit: Dictionary = path.hit
	check(hit.get("collider") == boss, "hose did not hit the Press King's visible surface")
	if hit.get("collider") == boss:
		var points: PackedVector3Array = path.points
		check(points[-1].is_equal_approx(hit.position) and points[-1].z > boss.global_position.z,
			"water did not stop at the near surface")
		scene._apply_hose_water(scene._local, path, Vector3.FORWARD, boss.WASH_SECONDS)
		check(boss.exposed_left > 0.0, "the surface hit did not open the boss armor")
