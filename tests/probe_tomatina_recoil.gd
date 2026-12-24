extends SceneTree

const Parts := preload("res://scripts/sauce_parts.gd")
const Stage := preload("res://stage_2_tomatina.tscn")
const StageOne := preload("res://stage_1_festival.tscn")
const Tutorial := preload("res://tutorial_world.tscn")
const STEP := 1.0 / 60.0

var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = not OS.get_cmdline_user_args().has("--tutorial")
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _run() -> void:
	if OS.get_cmdline_user_args().has("--network"):
		await _probe_network()
	else:
		await _probe_offline()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_RECOIL_OK")
	quit(0 if failures.is_empty() else 1)


func _probe_offline() -> void:
	var world = Stage.instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world._truck_rescue.vans.clear()
	world.debug_clear_enemies()
	world.catch_chance = 0.0
	world.lateral_position_jitter = 0.0
	world.yaw_angle_jitter = 0.0
	world.set_gameplay_input_enabled(true)
	var shooter = world._local
	shooter.player.set_physics_process(false)
	shooter.player.global_position = Vector3(0.0, 100.0, 0.0)
	await physics_frame

	for part in Parts.STREAM_AIM_RECOIL:
		_prepare(world, shooter, part)
		var view_before: Vector3 = -world._camera.global_basis.z
		var arms = shooter.first_person_arms
		world._apply_nozzle_sway(shooter)
		arms.refresh_pose(null)
		var palm_before := _drawn_hand(arms, 0)
		shooter.firing = true
		var launch_min := INF
		var launch_max := -INF
		var side := 0.0
		var reversals := 0
		var grip_travel := 0.0
		var palm_travel := 0.0
		var previous_pitch := view_before.y
		var peak: float = Parts.STREAM_AIM_RECOIL[part].lift
		var pitches := PackedFloat32Array()
		var fastest_lift := 0.0
		var flight_lift := 0.0
		var smooth_climb := true
		var reticle_aligned := true
		var early_pitch := 0.0
		var quarter_second_pitch := 0.0
		var sustained_pitch := 0.0
		var leftmost := 0.0
		var rightmost := 0.0
		for tick in 60:
			_step(world, shooter)
			world._update_camera()
			var view := _reticle_direction(world)
			var pitch := asin(view.y)
			if tick > 0:
				fastest_lift = maxf(fastest_lift, (pitch - pitches[tick - 1]) / STEP)
			# At the range wall the leading drops spend about 0.30 s in flight.
			# Check how far the reticle gets ahead while they travel.
			if tick >= 18:
				flight_lift = maxf(flight_lift, pitch - pitches[tick - 18])
			pitches.append(pitch)
			reticle_aligned = reticle_aligned and view.is_equal_approx(shooter.attack_direction)
			leftmost = minf(leftmost, view.x)
			rightmost = maxf(rightmost, view.x)
			smooth_climb = smooth_climb and view.y >= previous_pitch - 0.00001
			previous_pitch = view.y
			if tick < 10:
				early_pitch += view.y / 10.0
			elif tick == 15:
				quarter_second_pitch = view.y
			elif tick >= 50:
				sustained_pitch += view.y / 10.0
			world._apply_nozzle_sway(shooter)
			var grip: Vector3 = shooter.weapon_sway.position
			grip_travel = maxf(grip_travel, absf(grip.x))
			if absf(grip.x) > 0.00025:
				var next_side := signf(grip.x)
				if side != 0.0 and next_side != side:
					reversals += 1
				side = next_side
			arms.refresh_pose(null)
			var hand_shift := _drawn_hand(arms, 0) - palm_before
			palm_travel = maxf(palm_travel, absf(hand_shift.x))
			if not shooter.points.is_empty():
				var direction: Vector3 = shooter.points.back().launch_direction
				launch_min = minf(launch_min, direction.y)
				launch_max = maxf(launch_max, direction.y)
		_check(is_equal_approx(pitches[6], peak * smoothstep(0.06, 0.64, 0.10)),
			"stream %s changed the first tap" % part)
		_check(fastest_lift < 1.65 * peak and flight_lift < 0.50 * peak,
			"stream %s lifted too fast (%.2f deg/s, %.2f degrees in flight)" % [
				part, rad_to_deg(fastest_lift), rad_to_deg(flight_lift)])
		_check(is_equal_approx(pitches[48], peak), "stream %s missed the full lift by 0.8 seconds" % part)
		_check(smooth_climb and quarter_second_pitch > deg_to_rad(1.3)
			and sustained_pitch - early_pitch > deg_to_rad(6.5) and is_equal_approx(asin(previous_pitch), peak),
			"stream %s did not lift the camera smoothly" % part)
		_check(leftmost < -0.0035 and rightmost > 0.0035 and maxf(-leftmost, rightmost) < deg_to_rad(1.03),
			"stream %s side recoil was missing or too strong" % part)
		_check(grip_travel > 0.001 and grip_travel < 0.009 and reversals >= 7,
			"stream %s did not keep fine vibration in the grip (%d reversals)" % [part, reversals])
		_check(palm_travel > 0.001 and palm_travel < 0.0125,
			"stream %s first-person hand moved %.1f mm" % [part, palm_travel * 1000.0])
		_check(reticle_aligned, "stream %s no longer aimed through the screen centre" % part)
		_check(launch_max - launch_min > deg_to_rad(6.5), "stream %s did not lift the emitted sauce" % part)
		_check(is_zero_approx(shooter.player.rotation.y), "stream recoil turned the movement body")
		shooter.firing = false
		for tick in 75:
			_step(world, shooter)
		world._update_camera()
		_check(is_zero_approx(shooter.stream_recoil_pitch) and is_zero_approx(shooter.stream_recoil_yaw)
			and _reticle_direction(world).is_equal_approx(view_before),
			"stream %s camera did not settle after release" % part)

	await _probe_rising_stream(world, shooter)
	_probe_stream_turns(world, shooter)

	# A short squeeze should not snap the camera down under the flying stream.
	_prepare(world, shooter, Parts.Part.STANDARD)
	shooter.nozzle = world.Nozzle.STREAM
	shooter.was_firing = true
	for tick in 16:
		world._advance_stream_aim_recoil(shooter, STEP)
	shooter.was_firing = false
	var kick: float = shooter.stream_recoil_pitch
	var previous := kick
	var worst_drop := 0.0
	for tick in 30:
		world._advance_stream_aim_recoil(shooter, STEP)
		worst_drop = maxf(worst_drop, previous - shooter.stream_recoil_pitch)
		previous = shooter.stream_recoil_pitch
	_check(kick > deg_to_rad(2.0) and worst_drop < deg_to_rad(0.2) and is_zero_approx(previous),
		"short squeeze did not settle smoothly (largest step %.3f degrees)" % rad_to_deg(worst_drop))

	# At 60% a held squeeze ends before the full bottle's slower rise would.
	_prepare(world, shooter, Parts.Part.STANDARD)
	shooter.sauce = 0.60
	shooter.firing = true
	for tick in 48:
		_step(world, shooter)
		if not shooter.was_firing:
			break
	_check(not shooter.was_firing and is_equal_approx(shooter.stream_recoil_pitch,
		Parts.STREAM_AIM_RECOIL[Parts.Part.STANDARD].lift),
		"a shorter squeeze lost the final reticle height")

	_prepare(world, shooter, Parts.Part.STANDARD)
	world.set_first_person(false)
	var shoulder_before: Vector3 = -world._camera.global_basis.z
	shooter.stream_recoil_pitch = deg_to_rad(2.2)
	shooter.stream_recoil_yaw = deg_to_rad(0.32)
	world._update_aim()
	world._update_camera()
	_check(_reticle_direction(world).y > shoulder_before.y + 0.03, "stream did not raise the shoulder camera")
	_check(_reticle_direction(world).is_equal_approx(shooter.attack_direction), "shoulder reticle missed the nozzle direction")
	world.set_first_person(true)

	# Keep the launch pose still and place a small target on the centre of the sight.
	shooter.procedural_motion.active = false
	await process_frame
	_prepare(world, shooter, Parts.Part.BURST)
	var target := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.10
	collision.shape = sphere
	target.position = shooter.aim_pivot.global_position + shooter.attack_direction * 10.0
	target.add_child(collision)
	world.add_child(target)
	await physics_frame

	_fire_burst(world, shooter, false)
	var shots: Array[Dictionary] = world._sauce_parts._projectiles
	_check(shots.size() == 3, "expected three projectiles for the recoil target test")
	if shots.size() == 3:
		for i in 25:
			world._sauce_parts.advance_projectiles(STEP, true)
		_check(shots.size() == 2, "only the first shot should hit the reticle target without mouse correction")

		_fire_burst(world, shooter, true)
		for i in 25:
			world._sauce_parts.advance_projectiles(STEP, true)
		_check(shots.is_empty(), "pulling the mouse down did not land all three shots")
	target.free()
	shooter.procedural_motion.active = true

	var expected_lift := {Parts.Part.ARC: 14.0, Parts.Part.CANNON: 19.0, Parts.Part.SNIPER: 6.0}
	for part in expected_lift:
		_prepare(world, shooter, part)
		shooter.firing = true
		_step(world, shooter)
		_check(is_zero_approx(shooter.attack_direction.y), "projectile part %s kicked before launch" % part)
		for tick in 8:
			_step(world, shooter)
		_check(is_equal_approx(rad_to_deg(asin(shooter.attack_direction.y)), expected_lift[part]),
			"projectile part %s did not reach its full aim lift" % part)
		world._update_camera()
		_check(_reticle_direction(world).is_equal_approx(shooter.attack_direction),
			"projectile part %s lost its camera recoil" % part)
		_prepare(world, shooter, part)
		shooter.sauce = 0.0
		shooter.firing = true
		_step(world, shooter)
		_step(world, shooter)
		_check(is_zero_approx(shooter.aim_recoil_pitch), "empty part %s recoiled" % part)

	_prepare(world, shooter, Parts.Part.ARC)
	shooter.bottle_charge = 1.0
	shooter.firing = true
	for tick in 9:
		_step(world, shooter)
	_check(is_equal_approx(rad_to_deg(asin(shooter.attack_direction.y)), 21.0),
		"the charged mortar did not reach its full aim lift")

	_probe_projectile_ribbons(world, shooter)
	await _probe_sniper_range(world, shooter)

	shooter.aim_pitch = deg_to_rad(world.pitch_limit_degrees)
	shooter.aim_recoil_pitch = deg_to_rad(5.0)
	world.apply_look(Vector2(0.0, 1.0 / world.mouse_sensitivity))
	_check(is_equal_approx(rad_to_deg(world.effective_aim_pitch(shooter)), world.pitch_limit_degrees - 1.0),
		"recoil at the pitch limit hid the player's downward mouse correction")


## Sample the fitted wrist from the same Mixamo rig used by Grasp.fit.
func _drawn_hand(arms, side: int) -> Vector3:
	var bone: int = arms._rig.find_bone("mixamorig_" + ("Left" if side == 0 else "Right") + "Hand")
	assert(bone >= 0)
	return arms.to_local(arms._rig.to_global(arms._rig.get_bone_global_pose(bone).origin))


func _reticle_direction(world) -> Vector3:
	var point: Vector2 = world._crosshair.size * 0.5
	return world._camera.project_ray_normal(point)


func _step_stream(world, shooter) -> void:
	_step(world, shooter)
	world._apply_nozzle_sway(shooter)
	world._simulate_points(STEP, shooter)
	world._update_connections(shooter)
	if shooter.was_firing:
		world._enforce_spacing_constraint(shooter)
	world._update_camera()


## Matching the launch direction alone misses a jet that arrives several
## degrees below the moving sight. Measure new wall contacts on arrival.
func _probe_rising_stream(world, shooter) -> void:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 8.0, 0.1)
	collider.shape = box
	wall.add_child(collider)
	world.add_child(wall)
	var jitter: float = world.speed_magnitude_jitter
	world.speed_magnitude_jitter = 0.0
	for scenario in ["near", "far", "repeat"]:
		var distance := 4.25 if scenario == "near" else 9.34
		if scenario == "repeat":
			# Start the next jet as soon as the short trigger lock ends,
			# while the previous recoil is still coming down.
			shooter.firing = false
			for tick in 16:
				_step(world, shooter)
			shooter.points.clear()
			_check(not shooter.was_firing and shooter.stream_recoil_pitch > 0.0,
				"repeat squeeze did not start during recoil recovery")
		else:
			_prepare(world, shooter, Parts.Part.STANDARD)
		wall.global_position = shooter.aim_pivot.global_position + Vector3.FORWARD * (distance + 0.05)
		await physics_frame
		shooter.firing = true
		var hits := 0
		var worst_hit := 0.0
		var worst_gap := 0.0
		for tick in 48:
			_step_stream(world, shooter)
			if tick < 18:
				continue
			var eye: Vector3 = world._camera.global_position
			var sight := _reticle_direction(world)
			var nearest := INF
			for point in shooter.points:
				if point.phase == world.PointPhase.AIR:
					var drawn: Vector3 = world._ribbon_point_position(point, true)
					nearest = minf(nearest, sight.angle_to(drawn - eye))
				elif is_zero_approx(point.landing_age):
					hits += 1
					worst_hit = maxf(worst_hit, sight.angle_to(point.position - eye))
			worst_gap = maxf(worst_gap, nearest)
		print("Rising stream %s, %.2f m, %d hits, worst %.3f deg, visible %.3f deg" % [
			scenario, distance, hits, rad_to_deg(worst_hit), rad_to_deg(worst_gap)])
		_check(hits >= 30 and worst_hit < deg_to_rad(0.65),
			"held stream missed the rising reticle (%s)" % scenario)
		_check(worst_gap < deg_to_rad(0.6), "visible stream fell behind (%s)" % scenario)
	wall.free()
	# Past the apex the spacing constraint must not pull a falling drop
	# back toward the camera so quickly that it jumps above the sight.
	_prepare(world, shooter, Parts.Part.STANDARD)
	world.debug_set_aim(0.0, 15.0)
	shooter.firing = true
	var peak := -INF
	for tick in 60:
		_step_stream(world, shooter)
		var view: Transform3D = world._camera.global_transform.affine_inverse()
		for point in shooter.points:
			var pos: Vector3 = view * world._ribbon_point_position(point, true)
			peak = maxf(peak, atan2(pos.y, -pos.z))
	_check(absf(peak) < deg_to_rad(0.25), "uphill stream peaked %.3f degrees off sight" % rad_to_deg(peak))
	world.speed_magnitude_jitter = jitter


func _probe_stream_turns(world, shooter) -> void:
	_prepare(world, shooter, Parts.Part.STANDARD)
	shooter.firing = true
	_step(world, shooter)
	var tip = shooter.points.front()
	var start: Vector3 = tip.position
	var velocity: Vector3 = tip.velocity
	# Cancel the recoil with the mouse. Skip integration to isolate any turn
	# added by the nozzle itself.
	for tick in 14:
		world._advance_stream_aim_recoil(shooter, STEP)
		world.debug_set_aim(0.0, 0.0)
		world._advance_strand(shooter, STEP)
	_check(shooter.stream_recoil_pitch > 0.0 and tip.position.is_equal_approx(start)
		and tip.velocity.is_equal_approx(velocity), "countering recoil still lifted the jet")
	world.debug_set_aim(30.0, 15.0)
	world._advance_strand(shooter, STEP)
	_check(tip.velocity.is_equal_approx(velocity), "a manual turn steered flying sauce")
	var attached = shooter.points.back()
	attached.severed = true
	# A slow jet may be past its apex but still joined to the nozzle.
	# Its downward slope and speed in sight space should survive the turn.
	attached.age = attached.aimed_until + STEP
	var falling := Vector3(0.0, -2.0, -12.0)
	attached.velocity = shooter.attack_basis * falling
	var sweep: Vector3 = attached.last_collision_position
	_step(world, shooter)
	_check(tip.position.is_equal_approx(start) and tip.velocity.is_equal_approx(velocity),
		"recoil pulled a detached strand")
	var after: Vector3 = shooter.attack_basis.transposed() * attached.velocity
	_check(after.is_equal_approx(falling) and attached.last_collision_position == sweep,
		"recoil changed the falling jet's slope or skipped a collision sweep")


func _probe_projectile_ribbons(world, shooter) -> void:
	var system = world._sauce_parts
	system.reset()
	var origin: Vector3 = shooter.aim_pivot.global_position + Vector3.UP * 12.0
	var parts := [Parts.Part.BURST, Parts.Part.ARC, Parts.Part.CANNON, Parts.Part.SNIPER]
	var widths := {}
	var lengths := {}
	var pooled_ribbon: StreamVisual
	for i in parts.size():
		var part: int = parts[i]
		var sauce: int = i % world.SAUCE_TINTS.size()
		system.show_volley(shooter.peer_id, part, sauce, origin, Vector3.FORWARD)
		system.advance_projectiles(0.18, false)
		_check(system._projectiles.size() == 1, "open-air projectile %s did not survive" % part)
		if system._projectiles.size() != 1:
			continue
		var shot: Dictionary = system._projectiles[0]
		var ribbon := shot.node as StreamVisual
		_check(ribbon != null and ribbon.visible, "part %s did not draw a sauce ribbon" % part)
		if ribbon != null:
			_check(pooled_ribbon == null or pooled_ribbon == ribbon, "part %s did not reuse a ribbon" % part)
			_check(ribbon.ribbon_material == world.SAUCE_STREAM_MATERIALS[sauce],
				"part %s drew the wrong sauce material" % part)
			_check(ribbon.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV != 0,
				"part %s drew a ribbon without sauce coordinates" % part)
			_check(ribbon.custom_aabb.has_point(shot.head), "part %s ribbon missed its own projectile tip" % part)
			var size := ribbon.custom_aabb.size
			widths[part] = maxf(size.x, size.y)
			lengths[part] = size.z
			pooled_ribbon = ribbon
		system.reset()
	if widths.size() == parts.size():
		_check(widths[Parts.Part.ARC] > widths[Parts.Part.BURST] and widths[Parts.Part.CANNON] > widths[Parts.Part.BURST],
			"heavy projectile ribbons were not thicker than the burst")
		_check(widths[Parts.Part.SNIPER] < widths[Parts.Part.BURST] and lengths[Parts.Part.SNIPER] > lengths[Parts.Part.ARC]
			and lengths[Parts.Part.SNIPER] > lengths[Parts.Part.CANNON], "sniper ribbon was not the longest and thinnest")


func _probe_sniper_range(world, shooter) -> void:
	_prepare(world, shooter, Parts.Part.SNIPER)
	var eye: Vector3 = shooter.aim_pivot.global_position
	var index: int = world.tutorial_add_enemy(MayoTutorial.KIND_TOMATO_BRUTE, eye)
	var target: MayoEnemy = world.enemy_at(index)
	target.global_position = eye + Vector3.UP * 0.12 + Vector3.FORWARD * 58.0
	await physics_frame
	Input.action_press("aim_sniper")
	world._sniper_zoom = 1.0
	world._update_camera()
	world._sauce_aim_feedback._update_aim_feedback()
	_check(not world._crosshair.effective_range, "scope marked a target 58 m away as in range")
	target.global_position -= Vector3.FORWARD * 6.0
	await physics_frame
	world._sauce_aim_feedback._update_aim_feedback()
	_check(world._crosshair.scope > 0.99 and world._crosshair.effective_range,
		"scope did not mark a target 52 m away as in range")
	var health := target.health
	shooter.firing = true
	_step(world, shooter)
	shooter.firing = false
	for tick in 3:
		_step(world, shooter)
	world._update_camera()
	_check(world._crosshair.scope > 0.99 and is_equal_approx(rad_to_deg(asin(_reticle_direction(world).y)), 6.0),
		"scoped sniper pitch did not reach six degrees")
	for tick in 36:
		world._sauce_parts.advance_projectiles(STEP, true)
	_check(target.health < health, "the sniper shot did not hit the target 52 m away")
	Input.action_release("aim_sniper")
	world._sniper_zoom = 0.0


func _prepare(world, shooter, part: int) -> void:
	world._sauce_parts.reset()
	world.debug_equip_part(shooter.peer_id, part)
	shooter.points.clear()
	shooter.side_points.clear()
	shooter.sauce = 1.0
	shooter.bottle_charge = 0.0
	shooter.firing = false
	shooter.was_firing = false
	shooter.fire_cooldown = 0.0
	shooter.fire_hold = 0.0
	shooter.part_cooldown = 0.0
	shooter.part_trigger_down = false
	shooter.stream_recoil_pitch = 0.0
	shooter.stream_recoil_yaw = 0.0
	shooter.stream_recoil_time = 0.0
	shooter.aim_recoil_pitch = 0.0
	shooter.aim_recoil_pending = 0.0
	shooter.aim_recoil_hold = 0.0
	world.debug_set_aim(0.0, 0.0)


func _step(world, shooter) -> void:
	world._advance_stream_aim_recoil(shooter, STEP)
	world._advance_aim_recoil(shooter, STEP)
	world._update_aim(shooter)
	world._advance_strand(shooter, STEP)


func _fire_burst(world, shooter, compensate: bool) -> void:
	_prepare(world, shooter, Parts.Part.BURST)
	shooter.firing = true
	for tick in 20:
		world._advance_aim_recoil(shooter, STEP)
		if compensate:
			var error: float = world.effective_aim_pitch(shooter)
			world.apply_look(Vector2(0.0, rad_to_deg(error) / world.mouse_sensitivity))
		world._update_aim(shooter)
		world._advance_strand(shooter, STEP)
		shooter.firing = false


func _make_network_world(stage: PackedScene, view_name: String) -> Node3D:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	var world := stage.instantiate() as Node3D
	world.name = "World"
	viewport.add_child(world)
	set_multiplayer(SceneMultiplayer.new(), world.get_path())
	return world


func _network_tick() -> void:
	await process_frame
	await physics_frame


func _probe_network() -> void:
	var tutorial := OS.get_cmdline_user_args().has("--tutorial")
	var stage_one := OS.get_cmdline_user_args().has("--stage1")
	var stage := Tutorial if tutorial else (StageOne if stage_one else Stage)
	var host = _make_network_world(stage, "HostView")
	var guest = _make_network_world(stage, "GuestView")
	var port := 24820 if tutorial else (24819 if stage_one else 24818)
	if not host._net.host(port, true) or not guest._net.join("127.0.0.1", port):
		failures.append("could not open the loopback session")
		return
	for frame in 180:
		if guest.shooter_ids().size() == 2 and guest._net.debug_state_packets > 0:
			break
		await _network_tick()
	var host_copy = host.shooter_for(guest._net.local_id())
	if host_copy == null or guest.shooter_ids().size() != 2:
		failures.append("the loopback guest did not join")
		return
	if is_instance_valid(host._truck_rescue):
		host._truck_rescue.vans.clear()
	host._stage_roster_initialized = false
	host.debug_clear_enemies()
	if tutorial:
		host.tutorial().advance(1.0)
		var station: Dictionary = host.refill_stations()[host.tutorial().station_index()]
		for shooter in [host._local, host_copy]:
			shooter.player.global_position = station.position + station.facing * 1.5
			_check(host.refill_for(shooter.peer_id, 0), "could not receive the tutorial bottle")
		await _network_tick()
	# The stage starts with empty bottles until players reach the supply stall.
	host_copy.sauce = 1.0
	host._local.sauce = 1.0
	var expected_peak := float(Parts.SHOT_AIM_RECOIL[Parts.Part.BURST].lift) * Parts.BURST_SHOTS
	if stage_one or tutorial:
		var rack: Node3D = host._sauce_part_racks[0]
		var at: Vector3 = rack.get_child(Parts.Part.BURST).global_position
		host_copy.player.global_position = Vector3(at.x, 1.28, at.z + 1.0)
		await _network_tick()
		guest.request_range_part(Parts.Part.BURST)
	else:
		_check(host.debug_equip_part(host_copy.peer_id, Parts.Part.BURST), "host could not equip the guest's burst valve")
	# The first pose can arrive before the reliable join snapshots and the
	# equipment update queued behind them. Start firing only after it arrives.
	for frame in 2400:
		if guest._local.sauce_part == Parts.Part.BURST:
			break
		await _network_tick()
	if guest._local.sauce_part != Parts.Part.BURST:
		failures.append("the burst valve did not reach the guest")
		return
	if tutorial:
		# Keep the recoil fixture out of the tutorial encounter after taking the part.
		host._local.player.set_physics_process(false)
		host_copy.player.set_physics_process(false)
		host._local.player.global_position = Vector3(-3.0, 30.0, 0.0)
		host_copy.player.global_position = Vector3(3.0, 30.0, 0.0)
		await _network_tick()
	guest.debug_set_aim(0.0, 0.0)
	guest.debug_set_input(Vector2.ZERO, false, true)
	var host_peak := 0.0
	var guest_peak := 0.0
	for frame in 120:
		await _network_tick()
		host_peak = maxf(host_peak, rad_to_deg(host_copy.aim_recoil_pitch))
		guest_peak = maxf(guest_peak, rad_to_deg(guest._local.aim_recoil_pitch))
		if host_peak >= expected_peak - 0.01 and guest_peak >= expected_peak - 0.01:
			break
	guest.debug_clear_input_override()
	_check(absf(host_peak - expected_peak) < 0.25 and absf(guest_peak - host_peak) < 0.25,
		"guest burst kicks differed on host (%.2f°) and guest (%.2f°)" % [host_peak, guest_peak])
	_check(is_zero_approx(host_copy.aim_pitch), "the guest sent recoil back as mouse input")

	host.debug_equip_part(host._local.peer_id, Parts.Part.CANNON)
	host.debug_set_aim(0.0, 0.0)
	host.debug_set_input(Vector2.ZERO, false, true)
	var remote_copy = guest.shooter_for(host._local.peer_id)
	var remote_peak := 0.0
	for frame in 110:
		await _network_tick()
		remote_peak = maxf(remote_peak, rad_to_deg(guest.effective_aim_pitch(remote_copy)))
		if remote_peak >= float(Parts.SHOT_AIM_RECOIL[Parts.Part.CANNON].lift) - 0.01:
			break
	host.debug_clear_input_override()
	var cannon_lift := float(Parts.SHOT_AIM_RECOIL[Parts.Part.CANNON].lift)
	# A remote observer samples unreliable aim snapshots; the firing player
	# still gets the full profile, verified by the local and guest burst checks.
	var minimum_remote_lift := cannon_lift * 0.5 if tutorial else cannon_lift - 0.25
	_check(remote_peak >= minimum_remote_lift and remote_peak <= cannon_lift + 0.25
		and is_zero_approx(remote_copy.aim_recoil_pitch),
		"the guest did not display the host's cannon recoil once (peak %.2f°)" % remote_peak)

	# The held-stream check starts from rest, after the prior volley settles.
	for frame in 42:
		await _network_tick()
	host_copy.sauce = 1.0
	_check(host.debug_equip_part(host_copy.peer_id, Parts.Part.FAN), "host could not equip the guest's three-way nozzle")
	for frame in 60:
		if guest._local.sauce_part == Parts.Part.FAN:
			break
		await _network_tick()
	guest._local.aim_yaw = 0.0
	guest._local.aim_pitch = 0.0
	guest.debug_set_input(Vector2.ZERO, false, true)
	var recoil_peak := 0.0
	var camera_peak := 0.0
	var side_peak := 0.0
	var camera_side_peak := 0.0
	for frame in 110:
		await _network_tick()
		recoil_peak = maxf(recoil_peak, guest._local.stream_recoil_pitch)
		camera_peak = maxf(camera_peak, asin(_reticle_direction(guest).y))
		side_peak = maxf(side_peak, absf(guest._local.stream_recoil_yaw))
		camera_side_peak = maxf(camera_side_peak, absf(guest._camera.global_basis.get_euler().y))
	guest.debug_clear_input_override()
	_check(recoil_peak > deg_to_rad(9.5) and absf(camera_peak - recoil_peak) < deg_to_rad(0.2),
		"the guest camera did not follow the authoritative stream pitch")
	_check(side_peak > deg_to_rad(0.75) and side_peak < deg_to_rad(1.03)
		and absf(camera_side_peak - side_peak) < deg_to_rad(0.1),
		"the guest camera did not follow the small authoritative side recoil")
	_check(is_zero_approx(host_copy.aim_yaw) and is_zero_approx(host_copy.aim_pitch),
		"the guest sent the stream offset back as mouse input")
