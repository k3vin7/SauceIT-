extends SceneTree

## Sample the actual vertices sent to each camera, not just the simulated origin.
const Mirror := preload("res://scripts/office_mirror.gd")
const Parts := preload("res://scripts/sauce_parts.gd")
var world
var viewer := Camera3D.new()
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures.append(reason)
		push_error(reason)


func run() -> void:
	world = preload("res://office_range.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	world.embedded_enter(PracticeRange.SPAWN, 0., 0.)
	world.set_first_person(true)
	check(RenderingServer.frame_pre_draw.is_connected(world._finish_sauce_draw), "missing final pose pass")
	world.add_child(viewer)
	viewer.position = Vector3(5, 12, -4)
	viewer.look_at(Vector3.UP * 12.)
	viewer.cull_mask &= ~Mirror.VIEWMODEL_MASK
	# Isolate a short, deterministic shot from targets, obstacles and input.
	world.set_physics_process(false)
	world.set_process(false)
	var me = world._local
	var other = world.create_avatar(32, 1, false)
	for shooter in [me, other]:
		shooter.player.set_physics_process(false)
		shooter.player.global_position = Vector3(0 if shooter == me else 2, 12, 0)
		shooter.player.reset_physics_interpolation()
	for index in world.PLAYER_CHARACTERS.size():
		world.set_local_character(index)
		world.set_character_variant(other.peer_id, index)
		check(me.player_animation != null and other.player_animation != null,
			"missing character rig %d" % (index + 1))
		check_squeeze(me)
		check_squeeze(other)
		for pitch in [-38., 0., 31.]:
			world.debug_set_aim(17., pitch)
			other.aim_pitch = deg_to_rad(pitch)
			world._update_aim(other)
			await physics_frame
			await process_frame
			await process_frame
			for part in Parts.CATALOG.size():
				var tag := "character %d, pitch %.0f, part %d" % [index + 1, pitch, part]
				me.sauce_part = part
				other.sauce_part = part
				world._update_item_views()
				world._sync_camera_viewmodel()
				var body := mouth(me, false)
				var fp := mouth(me, true)
				check(body.distance_to(world.part_launch_origin(me, part)) < .001, "body socket " + tag)
				check(fp.distance_to(world._first_person_tip(me, part)) < .001, "viewmodel socket " + tag)
				if Parts.PROJECTILES.has(part):
					check_projectile(me, other, body, fp, tag)
				else:
					check_stream(me, body, fp, tag)
					check_stream(other, mouth(other, false), Vector3.ZERO, "teammate " + tag)
	if DisplayServer.get_name() != "headless":
		world.remove_avatar(other.peer_id)
		await check_motion(me)
	world.queue_free()
	await process_frame
	print("NOZZLE_ALIGNMENT ", checks, " checks, ", failures.size(), " failures")
	quit(int(not failures.is_empty() or checks == 0))


## Holding the squeeze must not freeze the studio spray on the live nozzle,
## or produce another drop after the real stream has been released.
func check_squeeze(shooter) -> void:
	var actor = shooter.player_visual
	var drops := actor.rig.get_node_or_null(actor.performance.actor + "_accent") as MeshInstance3D
	var tube: Node3D = shooter.weapon_sway.get_node("ProductionSauceTube")
	var label := "character %d, peer %d" % [shooter.character_index + 1, shooter.peer_id]
	for held in [true, false]:
		var clean := true
		for tick in (30 if held else 86):
			shooter.spray.advance(1.0 / 60.0, true, held)
			var bead := tube.get_node_or_null("LastDrop") as MeshInstance3D
			if (drops != null and drops.visible) or (bead != null and bead.visible):
				clean = false
		check(clean, "decorative drops on %s, trigger held %s" % [label, held])
		if held:
			check(shooter.spray.pressure > 0.01, "missing squeeze on " + label)


## With -Render -FixedFps 120, sample both a simulation tick and the pose
## halfway to the next one. The same assertion also works at other intervals.
func check_motion(me) -> void:
	world.set_process(true)
	world.set_physics_process(true)
	me.player.set_physics_process(true)
	world.catch_chance = 0.
	world.embedded_enter(PracticeRange.SPAWN, -PI / 2., .05)
	world.request_range_part(Parts.Part.STANDARD)
	for index in world.PLAYER_CHARACTERS.size():
		world.set_local_character(index)
		for fp in [true, false]:
			world.set_first_person(fp)
			world.debug_set_input(Vector2.ZERO, false, false)
			for tick in 22:
				await physics_frame
			me.sauce = 1.
			me.fire_cooldown = 0.
			world.debug_set_input(Vector2(.25 if index % 2 == 0 else -.25, 0.), false, true)
			for tick in 6:
				await physics_frame
			for step in 20:
				world.debug_set_aim(-90. - step * .5, 3. + step * .44)
				await process_frame
				await RenderingServer.frame_post_draw
				var tip := mouth(me, fp)
				if not fp:
					tip = world._display_shift(me) * tip
				check(me.was_firing and joins(me.air_visual if fp else me.nozzle_visual, tip) > 0,
					"moving character %d first-person %s frame %d" % [index + 1, fp, step])
	world.debug_set_input(Vector2.ZERO, false, false)


## Measure the opening from the fitted mesh, independently of the muzzle code.
func mouth(shooter, first_person: bool) -> Vector3:
	if shooter.sauce_part == Parts.Part.STANDARD:
		var tube: Node3D = shooter.weapon_sway.get_node("ProductionSauceTube") if first_person \
			else shooter.character_bottle_origin.get_node("EquippedTube")
		var shell := tube.find_child("*SauceTube_Bottle*", true, false) as MeshInstance3D
		var bounds := shell.get_aabb()
		return shell.to_global(Vector3(0, bounds.end.y, 0))
	var part: Node3D = shooter.part_tip if first_person else shooter.character_part_tip
	var mesh := part.get_child(0) as MeshInstance3D
	var bounds := mesh.get_aabb()
	return mesh.to_global(Vector3.FORWARD * -bounds.position.z if mesh.mesh is BoxMesh \
		else Vector3.UP * bounds.end.y)


func joins(ribbon: StreamVisual, tip: Vector3) -> int:
	if not is_instance_valid(ribbon) or not ribbon.visible:
		return 0
	# Each section is a pair of triangles. Its final two outer vertices
	# straddle the centreline; count each lane closing on this mouth.
	var count := 0
	var verts := ribbon._vertex_cache
	for i in range(0, ribbon._used_vertices - 5, 3):
		if verts[i + 1] != verts[i + 4] or verts[i + 2] != verts[i + 3]:
			continue  # Skip rounded caps and pairs spanning separate sections.
		var middle := (verts[i + 4] + verts[i + 5]) * .5
		if middle.distance_to(tip) < .001:
			count += 1
	return count


func check_stream(shooter, body: Vector3, fp: Vector3, tag: String) -> void:
	var lanes := 3 if shooter.sauce_part == Parts.Part.FAN else 1
	shooter.points.clear()
	shooter.side_points.clear()
	shooter.was_firing = true
	shooter.nozzle = world.Nozzle.STREAM
	shooter.burst_index += 1
	shooter.stream_target = shooter.aim_pivot.global_position + shooter.attack_direction * 10.
	for gap in [.25, .055]:
		world._emit_lanes(shooter)
		for strand in [shooter.points] + shooter.side_points:
			var point = strand.back()
			point.position += point.velocity.normalized() * gap
			point.distance_travelled = gap
			point.age = gap / point.velocity.length()
	var tail: Vector3 = shooter.points.back().position
	shooter.last_ribbon_tick = -1
	world._update_visuals(shooter)
	var tip: Vector3 = world._display_shift(shooter) * body
	if shooter == world._local:
		world.draw_sauce_reflection(viewer)
		var reflected: StreamVisual = world._reflected_air
		check(shooter.air_visual.layers == Mirror.VIEWMODEL_MASK and shooter.air_visual.visible,
			"first-person ribbon leaks or vanishes " + tag)
		check(reflected != null and reflected.layers == Mirror.AVATAR_MASK and reflected.visible
			and reflected.ribbon_material == shooter.air_visual.ribbon_material, "mirror layer/material " + tag)
		check(joins(reflected, tip) >= lanes, "reflected mouth " + tag)
		check(joins(shooter.air_visual, fp) >= lanes, "camera mouth " + tag)
		world.set_first_person(false)
		world._update_visuals(shooter)
		check(not reflected.visible, "double stream in third person " + tag)
	world._update_nozzle_visual(shooter)
	check(shooter.air_visual.layers == 1 and joins(shooter.nozzle_visual, tip) >= lanes,
		"world mouth " + tag)
	check(shooter.points.back().position == tail, "drawing moved a simulated sample " + tag)
	shooter.was_firing = false
	shooter.nozzle = world.Nozzle.IDLE
	shooter.points.clear()
	shooter.side_points.clear()
	world._update_visuals(shooter)
	if shooter == world._local:
		world.set_first_person(true)
		world.draw_sauce_reflection(viewer)
		check(not world._reflected_air.visible and not shooter.air_visual.visible, "stale reflection " + tag)


func check_projectile(me, other, body: Vector3, fp: Vector3, tag: String) -> void:
	var system = world._sauce_parts
	var part: int = me.sauce_part
	world.show_part_volley(me.peer_id, part, me.sauce_kind, body, me.attack_direction)
	system.advance_projectiles(.005, false)
	world.draw_sauce_reflection(viewer)
	var shot: Dictionary = system._projectiles.back()
	check(shot.node.layers == Mirror.VIEWMODEL_MASK and shot.node.custom_aabb.has_point(fp),
		"first-person projectile " + tag)
	check(shot.has("reflection") and shot.reflection.layers == Mirror.AVATAR_MASK
		and shot.reflection.custom_aabb.has_point(body), "reflected projectile " + tag)
	# Animation can lift the hands after simulation, before either camera draws.
	var body_pose: Transform3D = me.character_part_tip.transform
	var hand_pose: Transform3D = me.weapon_sway.transform
	me.character_part_tip.position.y += .07
	me.weapon_sway.position.x += .05
	system.draw_projectiles()
	world.draw_sauce_reflection(viewer)
	check(joins(shot.reflection, world._display_shift(me) * mouth(me, false)) > 0
		and joins(shot.node, mouth(me, true)) > 0 and shot.origin == body, "late pose " + tag)
	me.character_part_tip.transform = body_pose
	me.weapon_sway.transform = hand_pose
	system._projectiles.pop_back()
	var contact: Vector3 = body + me.attack_direction * .23
	check(system._hold_close_impact(shot, contact, Vector3.UP), "near contact " + tag)
	system.draw_projectiles()
	world.draw_sauce_reflection(viewer)
	var trace: Dictionary = system._close_impact_ribbons.back()
	check(joins(trace.node, fp) > 0 and joins(trace.reflection, body) > 0, "close shot roots " + tag)
	check(trace.reflection.custom_aabb.has_point(trace.contact) and trace.node.custom_aabb.has_point(trace.contact),
		"close shot impacts " + tag)
	system.advance_projectiles(.1, false)
	check(not trace.node.visible and not trace.reflection.visible, "stale close shot " + tag)
	world.show_part_volley(other.peer_id, part, other.sauce_kind, mouth(other, false), other.attack_direction)
	system.advance_projectiles(.005, false)
	world.draw_sauce_reflection(viewer)
	var remote: Dictionary = system._projectiles.back()
	check(remote.node.layers == 1 and not remote.has("reflection"), "pooled teammate shot " + tag)
	check(joins(remote.node, world._display_shift(other) * mouth(other, false)) > 0,
		"teammate projectile " + tag)
	system.reset()
