extends SceneTree

const Rig := preload("res://scripts/tomatina_enemy_rig.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _spawn(x: float) -> MayoEnemy:
	var enemy := MayoEnemy.new()
	enemy.position.x = x
	root.add_child(enemy)
	return enemy


func _run() -> void:
	var grunt := _spawn(0.0)
	grunt.build_tomato_grunt(0.04, 0.10)
	var ripe := _spawn(4.0)
	ripe.build_tomato_grunt(0.04, 0.10, 2)
	var brute := _spawn(8.0)
	brute.build_tomato_brute(0.04, 0.10)
	var bowler := _spawn(14.0)
	bowler.build_bowling_tomato(0.04, 0.10)
	var ball := _spawn(90.0)
	ball.build_tomato_ball(0.04, 0.10, bowler)
	bowler.ball_pool.append(ball)
	for actor: MayoEnemy in [grunt, ripe, brute, bowler]:
		actor.position.y = actor.stand_height()
	await physics_frame
	for actor: MayoEnemy in [grunt, ripe, brute, bowler]:
		await _check_surface(actor)

	_check_clip(grunt, &"Crawl", &"Body")
	for i in range(1, Rig.GRUNTS.size()):
		var alternate := _spawn(30.0 + i * 4.0)
		alternate.build_tomato_grunt(0.04, 0.10, i % 2, i)
		alternate.position.y = alternate.stand_height()
		# Mid-run spawns need a completed physics step before direct space queries.
		await physics_frame
		await physics_frame
		_check(alternate._tomatina_rig.get_child(0).scene_file_path == Rig.GRUNTS[i].resource_path,
			"Wrong grunt appearance %d" % i)
		await _check_surface(alternate)
		_check_clip(alternate, &"Crawl", &"Body")
	_check_clip(ripe, &"Crawl", &"Tail")
	_check_clip(brute, &"Lumber", &"Upper.L")
	_check_clip(brute, &"Charge", &"Upper.R")
	_check_clip(brute, &"Windup", &"Head", false)
	_check_clip(bowler, &"Roll", &"Payload", false)
	_check_clip(bowler, &"Regrow", &"Payload", false)
	_check_clip(ripe, &"Fuse", &"Body", false)

	var guest := _spawn(20.0)
	guest.authority = false
	guest.build_bowling_tomato(0.04, 0.10)
	var guest_ripe := _spawn(24.0)
	guest_ripe.authority = false
	guest_ripe.build_tomato_grunt(0.04, 0.10, 2)
	_check_bowling(bowler, ball, guest)
	_check_ball_paint(ball)
	ripe.take_sauce_hit(Vector3.INF, ripe.health)
	ripe.vanish()
	ripe.show_tomatina_fuse(0.55)
	guest_ripe.apply_network_state(ripe.position, 0.0, ripe.health, ripe.network_pose())
	guest_ripe.vanish()
	_check(guest_ripe._visual_root.visible and guest_ripe._tomatina_rig._clip == &"Fuse",
		"replica lost the skinned overripe fuse")
	ripe.show_tomatina_fuse(-1.0)
	guest_ripe.apply_network_state(ripe.position, 0.0, ripe.health, ripe.network_pose())
	_check(not guest_ripe._visual_root.visible, "replica kept the overripe body after the burst")

	for variant in 3:
		var actor: MayoEnemy = [grunt, ripe, brute][variant]
		for tick in 61:
			var rig = actor._tomatina_rig
			rig.finish_motion(variant, 1.0 if variant == 1 else -1.0, 1.0, actor.stand_height(), tick / 60.0)
			_check(rig.transform.is_finite() and rig.basis.determinant() > 0.0, "invalid exit pose")

	for failure in failures:
		push_error(failure)
	print("Tomatina rigs, collision/paint and two bowling cycles: ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)


func _check_surface(enemy: MayoEnemy) -> void:
	var name_hint := str(enemy.kind) + "/" + str(enemy.burst_tier)
	var rig := enemy._tomatina_rig
	var mesh := rig._skin
	_check(mesh.mesh.get_surface_count() == 1 and mesh.skin != null, name_hint + " lacks one skinned skin surface")
	var material := mesh.get_active_material(0) as ShaderMaterial
	_check(material != null and material.get_shader_parameter(&"vertex_pigment"),
		name_hint + " lost its authored vertex palette")
	_check(mesh.material_overlay == null, name_hint + " draws an empty sauce pass")
	var data := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var max_uv_error := 0.0
	for i in vertices.size():
		var bind := Vector3(uv[i].x * 4.0 - 2.0, uv2[i].x * 4.0, (1.0 - uv[i].y) * 6.0 - 3.0)
		max_uv_error = maxf(max_uv_error, bind.distance_to(vertices[i]))
	_check(max_uv_error < 0.007, name_hint + " bind paint coordinates shifted: " + str(max_uv_error))
	var space := enemy.get_world_3d().direct_space_state
	var front := enemy.position + Vector3.FORWARD * 3.0
	var back := enemy.position + Vector3.BACK * 3.0
	var query := PhysicsRayQueryParameters3D.create(front, back, enemy.collision_layer)
	var hit := space.intersect_ray(query)
	_check(hit.get("collider") == enemy, name_hint + " missed by a sauce ray at mid-body")
	query.from.x += enemy.radius * 0.77
	query.to.x = query.from.x
	_check(space.intersect_ray(query).get("collider") == enemy,
		name_hint + " missed by a sauce ray at the visible flank")
	query.from.y += enemy.height * 0.5 + 0.16
	query.to.y = query.from.y
	_check(space.intersect_ray(query).is_empty(), name_hint + " catches sauce above the body")
	if hit.is_empty():
		return
	var cell := enemy.paint_mayo(hit.position, hit.normal, ContaminationGrid.KIND_KETCHUP)
	await process_frame
	await process_frame
	_check(cell.x >= 0 and mesh.material_overlay != null, name_hint + " did not display the hit")
	enemy.contamination.wash_at(hit.position, hit.normal, 0.8)
	await process_frame
	await process_frame
	_check(enemy.contamination.painted_cell_count() == 0 and mesh.material_overlay == null,
		name_hint + " did not remove washed sauce")


func _check_clip(enemy: MayoEnemy, clip: StringName, bone: StringName, loop := true) -> void:
	var rig := enemy._tomatina_rig
	_check(rig.has_clip(clip), "missing imported " + clip)
	rig.sample(clip, 0.0)
	var id := rig._skeleton.find_bone(bone)
	var first := rig._skeleton.get_bone_pose(id)
	rig.sample(clip, 0.23)
	var early := rig._skeleton.get_bone_pose(id)
	rig.sample(clip, 0.55)
	var middle := rig._skeleton.get_bone_pose(id)
	rig.sample(clip, 1.0)
	var last := rig._skeleton.get_bone_pose(id)
	_check(not first.is_equal_approx(early) or not first.is_equal_approx(middle),
		clip + " did not drive " + bone)
	_check(not loop or first.is_equal_approx(last), clip + " has a loop seam")


func _check_bowling(bowler: MayoEnemy, ball: MayoEnemy, guest: MayoEnemy) -> void:
	var rig := bowler._tomatina_rig
	var payload_bone := rig._skeleton.find_bone(&"Payload")
	for cycle in 2:
		bowler._start_warning(Vector3.FORWARD, 0.55 if cycle == 0 else 0.85)
		bowler._advance_bowler(bowler._windup * 0.65, null)
		guest.apply_network_state(bowler.position, 0.0, bowler.health, bowler.network_pose())
		_check(guest._tomatina_rig._clip == &"Roll", "replica missed the wind-up")
		rig.sample(&"Roll", 1.0)
		var release := rig._skeleton.to_global(rig._skeleton.get_bone_global_pose(payload_bone).origin)
		bowler._advance_bowler(bowler._windup, null)
		_check(ball.is_ball_live() and release.distance_to(ball.position) < 0.015,
			"held tomato did not hand off continuously to its rolling actor: " + str(release - ball.position))
		guest.apply_network_state(bowler.position, 0.0, bowler.health, bowler.network_pose())
		_check(not rig._payload.visible and not guest._tomatina_rig._payload.visible,
			"release drew the head fruit and the projectile together")
		bowler._advance_bowler(MayoEnemy.BOWLING_INTERVAL, null)
		guest.apply_network_state(bowler.position, 0.0, bowler.health, bowler.network_pose())
		_check(rig._payload.visible and guest._tomatina_rig._payload.visible,
			"ball failed to grow back on both peers")
		if cycle == 0:
			ball.paint_mayo(ball.position + Vector3.FORWARD * ball.radius, Vector3.FORWARD)
			_check(ball.contamination.painted_cell_count() > 0, "moving projectile took no sauce")
			ball._retire_ball()
			_check(ball.contamination.painted_cell_count() == 0, "the pool reused an old stain")


func _check_ball_paint(ball: MayoEnemy) -> void:
	var patch := Vector3(0.30, 0.54, -0.62)
	var first := ball.contamination.debug_to_grid(ball._visual_root.to_global(patch), Vector3.ZERO)
	ball._roll_ball_visual(0.81)
	var after := ball.contamination.debug_to_grid(ball._visual_root.to_global(patch), Vector3.ZERO)
	_check(first.is_equal_approx(after), "the rolling ball no longer hits its existing sauce patch")
