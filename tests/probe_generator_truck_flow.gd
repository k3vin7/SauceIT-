extends SceneTree
const Spray := preload("res://scripts/water_spray.gd")
var failures: Array[String] = []
func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("run")
func check(ok: bool, text: String) -> void:
	if not ok: failures.append(text)

## The current viewmodel binds each hand bone to its hose grip.
func _drawn_hand(arms, side: int) -> Vector3:
	var rig: Skeleton3D = arms._rig
	var bone := rig.find_bone("mixamorig_RightHand" if side == 1 else "mixamorig_LeftHand")
	return rig.transform * rig.get_bone_global_pose(bone).origin


func _check_first_person_hose(scene, player: MayoPlayer) -> void:
	var shooter = scene._local
	var at := player.global_position
	scene.set_first_person(true)
	scene.debug_set_aim(180.0, 0.0)
	scene._advance_hose_presentation(1.0 / 60.0)
	shooter.hose_kick_pending = 0.0
	shooter.hose_kick_pitch = 0.0
	scene._advance_fire_hoses(0.30)
	scene._update_camera()
	scene._update_hose_visuals(0.0)
	scene._sync_camera_viewmodel()
	var nozzle: Node3D = scene._hose_nozzles[shooter.peer_id]
	var arms: Node3D = shooter.first_person_arms
	var grip: Node3D = scene._hose_nozzle_marker(nozzle, "RightGrip")
	var tip: Node3D = scene._hose_nozzle_marker(nozzle, "Tip")
	var held := _drawn_hand(arms, 1)
	var jet: GeometryInstance3D = scene._hose_visuals[0].jet
	var jet_pose := jet.global_transform
	var jet_bounds := jet.custom_aabb
	var camera_pose: Basis = scene._camera.global_basis
	var previous_rumble: float = scene._hose_rumble(shooter)
	check(jet.visible, "the held hose pose test could not see the jet")
	check(jet.material_override.shader == Spray.STREAM, "handheld hose lost its water shader")
	check(not shooter.camera_viewmodel.visible, "the bottle model was drawn over the hose")
	check(nozzle.get_parent() == scene._camera and arms.to_global(held).distance_to(grip.global_position) < 0.001,
		"first-person hand and nozzle did not share the rendered camera pose")
	player.finish_respawn(at + Vector3.BACK * 0.3)
	scene._advance_hose_presentation(1.0 / 75.0)
	scene._update_camera()
	scene._update_hose_visuals(0.0)
	scene._sync_camera_viewmodel()
	check(not is_equal_approx(previous_rumble, scene._hose_rumble(shooter))
		and not camera_pose.is_equal_approx(scene._camera.global_basis), "the hose lost its continuous camera vibration")
	var now := _drawn_hand(arms, 1)
	check(now.distance_to(held) < 0.001 and arms.to_global(now).distance_to(grip.global_position) < 0.001,
		"camera vibration or player motion shifted the palm off the nozzle")
	var mouth: Vector3 = jet.global_transform * jet.material_override.get_shader_parameter("flow_tip_offset")
	check(jet.global_transform == jet_pose and jet.custom_aabb == jet_bounds
		and mouth.distance_to(tip.global_position) < 0.008, "camera-only movement rebuilt or detached the water jet")
	player.finish_respawn(at)
	shooter.hose_flow_age = 0.0
	shooter.hose_path_frame = -1
	shooter.hose_path = {}

func _check_hose_release(scene, player: MayoPlayer) -> void:
	var shooter = scene._local
	scene.debug_set_aim(180.0, 24.0)
	scene._advance_fire_hoses(0.20)
	var initial: Dictionary = shooter.hose_path
	check(initial.hit.is_empty() and initial.velocity.y > 0.0, "the short upward shot did not stay in the air")
	scene.tomato_action(player.peer_id, 0)
	check(scene._hose_slot_of(player.peer_id) < 0 and player.external_drift.is_zero_approx(),
		"opening pressure kept pushing the player after release")
	if scene._released_hose_streams.is_empty():
		check(false, "release removed the water already in the air")
		return
	var released = scene._released_hose_streams.back()
	check(released.path.duration > initial.duration and not released.path.hit.is_empty(),
		"the airborne stream did not continue to its first surface")
	scene._advance_released_hoses(0.10, true)
	var airborne: Dictionary = scene._released_hose_path(released)
	scene._update_hose_visuals(0.0)
	check(airborne.points[0].distance_to(initial.origin) > 1.0 and airborne.points[-1].y > initial.points[-1].y
		and released.visual.jet.visible, "the remaining stream did not travel away from the nozzle")
	var landing: Vector3 = released.path.points[-1]
	var floor_hit: bool = scene._hose_hits_floor(released.path.hit)
	check(floor_hit, "the upward shot fixture missed the plaza floor")
	if floor_hit:
		scene._floor.paint_mayo(landing)
		scene._floor.paint_mayo(landing)
	var travel: float = released.path.duration - released.emitted_age * 0.5 - released.elapsed
	scene._advance_released_hoses(travel, true)
	check(not scene._released_hose_path(released).hit.is_empty(), "the water did not reach the surface after release")
	check(not floor_hit or scene._floor.thickness_at(landing) == 0,
		"the released stream reached the ground but did not wash it")
	scene._advance_released_hoses(released.emitted_age + scene.HOSE_RELEASE_SPLASH_TIME, true)
	check(scene._released_hose_streams.is_empty(), "the released stream stayed after landing")
	var at := player.global_position
	scene.tomato_action(player.peer_id, 0)
	scene._advance_fire_hoses(0.15)
	player.finish_respawn(at + Vector3.RIGHT * (scene.HOSE_TETHER + 1.0))
	scene._advance_fire_hoses(1.0 / 60.0)
	check(scene._hose_slot_of(player.peer_id) < 0 and scene._released_hose_streams.size() == 1,
		"running out of hose line deleted the stream in flight")
	player.finish_respawn(at)

func run() -> void:
	var scene = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	assert(is_instance_valid(scene._truck_arrival),"arrival script failed")
	scene.set_physics_process(false)
	var arrival = scene._truck_arrival
	var painted_rubble: ContaminableObject
	var space := (scene as Node3D).get_world_3d().direct_space_state
	for offset in range(-8, 9):
		var at: Vector3 = arrival.wall_at + Vector3(offset, 2.4, 0)
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.BACK * 8,
			at + Vector3.FORWARD * 7, scene.GAMEPLAY_RAY_MASK)
		var hit: Dictionary = scene.cast_sauce_ray(space, query)
		var surface := hit.get("collider") as ContaminableObject
		if is_instance_valid(surface) and surface.name == &"MeshSauce" and arrival.facade.is_ancestor_of(surface):
			var mark := surface.paint_mayo(hit.position, hit.normal, ContaminationGrid.KIND_KETCHUP)
			if mark.x >= 0 and surface.painted_cell_count() > 0:
				painted_rubble = surface
				break
	check(is_instance_valid(painted_rubble), "Sauce did not stain the truck barricade's visible mesh")
	check(not arrival.arrived and not is_instance_valid(arrival.actor),"fire truck exists before boss death")
	check(arrival.barrier.collision_layer == 1,"bay is not physically blocked")
	var barrier_collider := arrival.barrier.get_child(0) as CollisionShape3D
	var barrier_shape := barrier_collider.shape as BoxShape3D
	check(arrival.wall_span > arrival.bay.size.x
		and is_equal_approx(barrier_shape.size.x, arrival.sealed_wall_span),
		"extraction wall does not overlap and seal both side walls")
	var wall_returns: Array[Node] = arrival.facade.find_children(
		"ExtractionWallReturn*", "MeshInstance3D", false, false)
	check(wall_returns.size() == 2, "extraction wall is open behind an end post")
	var player_probe := CapsuleShape3D.new()
	player_probe.radius = 0.64
	player_probe.height = 2.56
	for side in [-1,1]:
		var seam_query := PhysicsShapeQueryParameters3D.new()
		seam_query.shape = player_probe
		seam_query.collision_mask = 1
		seam_query.transform = Transform3D(Basis.IDENTITY, Vector3(
			arrival.wall_at.x + float(side) * arrival.wall_span * 0.5,
			1.28, arrival.wall_at.z - arrival.WALL_RETURN_DEPTH * 0.5))
		var seam_hits: Array[Dictionary] = scene.get_world_3d().direct_space_state.intersect_shape(
			seam_query, 8)
		var hit_lock := false
		for hit in seam_hits:
			if hit.get("collider") == arrival.barrier:
				hit_lock = true
				break
		check(hit_lock, "player can enter behind the %s extraction-wall post"
			% ("left" if side < 0 else "right"))
	var wreck_meshes := {}
	for body: RigidBody3D in arrival.wall_bodies:
		var visual := body.find_child("Wreckage", true, false) as MeshInstance3D
		if visual != null:
			wreck_meshes[visual.mesh] = true
	check(wreck_meshes.size() == 54, "Missing pieces of the collapsed houses")
	_check_sightlines(arrival, space)
	for cell in arrival.nav_backup:
		check(not scene._nav.is_walkable(cell),"bay barricade missing from navigation")
	check(scene._siren_label.text == "발전기","generator name incorrect")
	check(is_instance_valid(scene._pump_generator),"generator model missing")
	if "--capture" in OS.get_cmdline_user_args():
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		scene._hud_layer.hide()
		scene._camera.global_position = scene._pump_generator.global_position+Vector3(4.8,3.1,4.5)
		scene._camera.look_at(scene._pump_generator.global_position+Vector3.UP*.9)
		scene._sync_camera_viewmodel()
		if is_instance_valid(scene._local.camera_viewmodel): scene._local.camera_viewmodel.hide()
		if is_instance_valid(scene._local.first_person_arms): scene._local.first_person_arms.hide()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://reports/pump_generator.png")
		var seam_target: Vector3 = arrival.wall_at + Vector3.UP * 2.4
		for side in [-1, 1]:
			var edge_x: float = arrival.wall_at.x + float(side) * arrival.wall_span * 0.5
			scene._camera.global_position = Vector3(
				edge_x - float(side) * 3.0, 1.62, arrival.wall_at.z - 7.0)
			scene._camera.look_at(seam_target + Vector3(
				float(side) * arrival.wall_span * 0.5, 0.0, -1.2))
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(
				"res://reports/truck_wall_inside_%s.png" % ("left" if side < 0 else "right"))
		scene._hud_layer.show()
		scene.process_mode = Node.PROCESS_MODE_INHERIT
	var player = scene._local.player
	player.global_position = TomatinaMap.at_cell(TomatinaMap.SIREN_CELL)+Vector3.UP*1.28
	scene.tomato_action(player.peer_id,0)
	check(scene._horde_spawned and scene._finale_elapsed == 0.0,"generator did not start")
	player.global_position = TomatinaMap.at_cell(scene.TOMATINA_HOSES[0])+Vector3.UP*1.28
	scene.tomato_action(player.peer_id,0)
	check(scene._hose_slot_of(player.peer_id) < 0, "water hose unlocked immediately")
	scene._advance_horde_spawn(scene.WATER_READY_AT - 0.01)
	scene._update_hose_visuals(0.0)
	check(scene._hose_stands[0].label.text == "급수 준비 · 1초", "hose stand lost its countdown")
	scene.perform_context_action(player.peer_id, "hose", 0)
	check(scene._hose_slot_of(player.peer_id) < 0, "water hose unlocked before pump pressure was ready")
	scene._advance_horde_spawn(0.01)
	var before_hose: int = scene._horde_pending
	scene.perform_context_action(player.peer_id, "hose", 0)
	check(scene._horde_pending == before_hose and scene._hose_wave_pending == 0, "hose added an extra wave")
	check(scene._hose_slot_of(player.peer_id) == 0, "water hose did not unlock when the defense ended")
	_check_first_person_hose(scene, player)
	_check_hose_release(scene, player)
	# Isolate the entry choice from the active grunt cap and the player clearance.
	scene.debug_clear_enemies()
	player.global_position = TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL) + Vector3.UP * 1.28
	var blocked_north: Array[Vector2i] = []
	for edge in TomatinaMap.HORDE_EDGES[2]:
		var cell := StreetMap.cell_at(TomatinaMap.at_cell(edge))
		if scene._nav.is_walkable(cell):
			blocked_north.append(cell)
			scene._nav.grid.set_point_solid(cell, true)
	# No hose opens a flank now that the water waits for the end: set one up.
	scene._hose_wave_pending = 5
	scene._flank = 2
	var pending: int = scene._hose_wave_pending
	scene._advance_hose_wave(1.3)
	if scene._announced_edge.is_finite():
		check(scene._entry_wait > 0 and scene._hose_wave_pending == pending, "visible entry did not wait")
		scene._advance_horde_spawn(0.9)
		scene._advance_hose_wave(1.3)
	check(scene._hose_wave_pending < pending, "the counterattack stalled with only north blocked")
	for cell in blocked_north:
		scene._nav.grid.set_point_solid(cell, false)
	var index: int = scene.tutorial_spawn_enemy(MayoTutorial.KIND_PRESS_KING,TomatinaMap.at_cell(Vector2(23.5,29.5)))
	var boss = scene._enemies[index]
	boss.health = 0.0
	boss.act = scene.PressKing.Act.DEATH
	boss.act_time = 2.0
	var cleared := [false]
	var results := [0]
	scene.stage_cleared.connect(func():
		cleared[0] = true
		results[0] += 1)
	scene._check_stage_clear()
	check(arrival.active and not cleared[0],"boss death did not start arrival cinematic")
	arrival.set_process(false)
	var capture := "--capture" in OS.get_cmdline_user_args()
	if capture: scene.process_mode = Node.PROCESS_MODE_DISABLED
	var frame := 0
	for time in [1.5,2.5,4.3]:
		scene._update_camera()
		arrival.present(time)
		if capture:
			await process_frame
			scene._update_camera()
			arrival.present(time)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://reports/truck_arrival_%d.png" % frame)
		frame += 1
	# finish() waits for the bumper to physically meet the wall, which only the
	# physics step detects; this probe drives the cinematic by hand, so it breaks
	# the wall the way that contact does. probe_generator_truck_network covers
	# the real contact.
	check(not arrival.breached, "wall broke without the truck reaching it")
	arrival._break_wall(Vector3(0, 0, 10), false)
	if is_instance_valid(painted_rubble):
		var chunk := painted_rubble.get_parent().get_parent() as RigidBody3D
		check(not chunk.freeze and painted_rubble.painted_cell_count() > 0,
			"The stain did not stay on the released rubble")
	arrival.finish()
	check(arrival.arrived and arrival.barrier.collision_layer == 0,"barricade was not opened")
	check(arrival.truck_body.collision_layer == 1 and is_instance_valid(arrival.actor),"truck did not remain after cinematic")
	check(scene._input_enabled and not player.frozen,"controls did not return")
	scene._check_stage_clear()
	check(not cleared[0],"arrival automatically ended stage")
	player.global_position = arrival.final_at+Vector3(4.0,1.28,0)
	player.state = MayoPlayer.State.NORMAL
	scene.tomato_action(player.peer_id,0)
	check(arrival.escape_active and not cleared[0],"truck interaction skipped the escape film")
	check(is_instance_valid(arrival.escape_truck) and arrival.escape_root.get_child_count() > 100,
		"escape film did not build the party truck and endless road")
	arrival._update_escape_title_card()
	check(is_instance_valid(arrival._farewell) and arrival.subtitle.text.contains("주민 구조"), "escape omitted the rescue debrief")
	check(arrival.escape_truck.name == "PartyBongo" and not arrival.escape_truck.visible,"wrong departure vehicle or timing")
	arrival._process(3.25)
	check(arrival.rescue.jet.visible and arrival.rescue.attackers[0].position.y>0,"water did not launch tomatoes")
	check(arrival.rescue.jet.material_override.shader == Spray.STREAM
		and arrival.rescue.foam.multimesh.mesh.material == Spray.DROPLET_MESH.material,
		"the rescue film and the handheld hose use different water")
	check(not cleared[0], "results obscured the rescue")
	arrival._process(arrival.RESULTS_AT - arrival.escape_elapsed + 0.01)
	check(cleared[0] and not arrival.escape_finished, "results missing alongside the truck")
	var departure: Vector3 = arrival.escape_truck.position
	arrival._process(10.25 - arrival.escape_elapsed)
	check(arrival.escape_truck.position != departure, "truck stopped behind results")
	check(arrival.rescue == null and arrival.escape_truck.visible and not arrival.rigs.is_empty(),"dance shot missing")
	for step in 3:
		check(not arrival.layer.has_node("HighwayCredits"), "credits covered the escape film")
		check(results[0] == 1, "results opened more than once")
		arrival._process(4.)
	arrival._process(3.)
	check(arrival._farewell == null, "doctor radio covered results")
	check(arrival.escape_finished and results[0] == 1, "film completion repeated the result")
	arrival.reset_intro()
	check(not arrival.arrived and arrival.barrier.collision_layer == 1,"checkpoint failed to reset barricade")
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("GENERATOR_TRUCK_FLOW_OK")
	scene.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


# The blocker is deliberately excluded. Only triangles belonging to the
# visible breakable assembly should cover these lines into the approach lane.
func _check_sightlines(arrival, space: PhysicsDirectSpaceState3D) -> void:
	var misses := 0
	var rays := 0
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 2
	var half: float = arrival.bay.size.x * 0.5
	for eye: Vector3 in [Vector3(10.5, 5.3, 20.5), Vector3(-12, 1.62, 10), Vector3(12, 1.62, 10)]:
		for col in 113:
			for row in 28:
				var target := Vector3(lerpf(-half, half, col / 112.0), 0.05 + row * 0.25, -1.45)
				var direction := (target - eye).normalized()
				query.from = arrival.wall_at + eye.lerp(target, (eye.z - 4.5) / (eye.z - target.z))
				query.to = arrival.wall_at + target + direction * 1.5
				var hit := space.intersect_ray(query)
				# A hose stand can occlude this ray in front of the rubble.
				var excluded: Array[RID] = []
				while not hit.is_empty() and not arrival.facade.is_ancestor_of(hit.collider):
					excluded.append(hit.rid)
					query.exclude = excluded
					hit = space.intersect_ray(query)
				query.exclude = []
				rays += 1
				if hit.is_empty():
					misses += 1
	print("Extraction sight lines: %d, misses: %d" % [rays, misses])
	check(misses == 0, "Gaps in the truck approach from the cutscene or street")
