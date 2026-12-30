extends MayoEnemy

# The original slot is part of the replicated spawn ID.
enum Role { POPLOTE = 10, DONUT = 11, BURGER = 14, CHILI = 15 }
const DonutFX := preload("res://scripts/texas_donut_fx.gd")
const DONUT_RANGE := 19.0
const BURGER_RANGE := 5.5
const BURGER_SPEED := 2.46 # 1.64 m per Flutter loop
const DONUT_POSE_STRIDE := 8.0
const ATTACK_RANGE := 16.0
const WINDUP := 0.70
# Blender's ChiliLob uses frames 33..241. Frame 83 hands off to the live projectile.
const CHILI_RELEASE := 50.0 / 30.0
const CHILI_CYCLE := 208.0 / 30.0
const CHILI_RANGE := preload("res://scripts/texas_chili.gd").RANGE
const CHILI_SPEED := 2.0

var encounters
var role := Role.DONUT
var home: Vector3
var _attack_wait := 0.0
var _preparing := 0.0
var _drive_remaining := 0.0
var _drive_step := false
var _drive := Vector3.ZERO
var drive_origin := Vector3.ZERO
var drive_footprint := Vector3.ZERO
var _last_wall_side := 1.0
var _wall_left := 0.0
var _steer_left := 0.0
var _steer_forward := Vector3.ZERO
var _steer_direction := Vector3.ZERO
var _piece: MeshInstance3D
var _emergence: Node3D
var _attack_pose: Node3D
var donut_flavour := 0
var _donut: DonutFX
var _donut_progress := 0.0
var _burger: AnimationPlayer
var _chili: AnimationPlayer
var _remote_travel_left := 0.0
var _remote_rushing := false
var _still_for := 0.0
var _snap_frame := -1.0
var _snap_lead := .42
var _was_rushing := false
var _flight_time := 0.
var _landing := Transform3D.IDENTITY
var _spot_time := 0.
var _chasing := false
var _bank_side := 1.


func build_fair(mesh: Mesh, shape: Shape3D, cell_size: float, brush_radius: float, rig: Node3D = null) -> void:
	var bounds := mesh.get_aabb()
	if rig:
		bounds = rig.transform * bounds
	height = bounds.size.y
	radius = maxf(0.19, minf(bounds.size.x, bounds.size.z) * 0.49)
	_rest_radius = bounds.size.z * 0.5
	grade = Grade.MINION
	max_health = 24.0 if rig else 32.0
	solo_health = max_health
	health = max_health
	move_speed = BURGER_SPEED if rig else 6.2
	if role == Role.CHILI:
		move_speed = CHILI_SPEED
	sauce_damage_per_hit = 0.74
	turn_speed = 6.2
	sight_range = 34.0
	give_up_range = 56.0
	contact_damage = 0.0
	shove_needs_party = false
	floor_snap_length = 0.38
	skip_idle_ground_motion = true
	var collider := CollisionShape3D.new()
	collider.name = "Body"
	collider.shape = shape
	collider.position = bounds.get_center() - Vector3.UP * stand_height()
	add_child(collider)
	var visual := Node3D.new()
	visual.position.y = -stand_height()
	_emergence = Node3D.new()
	visual.add_child(_emergence)
	_attack_pose = Node3D.new()
	_emergence.add_child(_attack_pose)
	if rig:
		_attack_pose.add_child(rig)
		_piece = rig.find_children("*", "MeshInstance3D", true, false)[0]
		var bank := CastMotion.library("TX_" + String(rig.name)) as CastMotion
		var action := &"SnapRush" if role == Role.BURGER else &"ChiliLob"
		if role == Role.POPLOTE:
			action = &"Shake"
		var clips := {action: bank.get_animation(&"Act"), &"Idle": bank.get_animation(&"Idle")}
		if role == Role.BURGER:
			# Fair.blend, relative to the splash at frame offset 22.
			clips[&"Catch"] = bank.timed(&"Catch",PackedVector2Array([
				Vector2.ZERO,Vector2(7.,7./24.),Vector2(12.,12./24.),Vector2(18.,18./24.),
				Vector2(23.,23./24.),Vector2(29.,29./24.),Vector2(37.,37./24.),Vector2(48.,49./24.)]))
		bank.install(rig, rig.get_node("AnimationPlayer"), clips)
		EnemyInk.apply(rig, true)
	else:
		_piece = MeshInstance3D.new()
		_piece.mesh = mesh
		_attack_pose.add_child(_piece)
	_piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_finish_primitive_body(cell_size, brush_radius, mesh, visual, Color.WHITE)
	if rig:
		_start_rig(rig)
	else:
		_donut = DonutFX.new()
		_donut.setup(_piece, donut_flavour)


func _start_rig(rig: Node3D) -> void:
	var animator: AnimationPlayer = rig.get_node("AnimationPlayer")
	if role == Role.CHILI:
		_chili = animator
		# Advance before the encounter clock so a lob always starts at time zero.
		_chili.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
		_chili.process_physics_priority = encounters.world.process_physics_priority - 1
	else:
		_burger = animator
		_bank_side = -1. if rig.name == &"Flip" else 1.
	animator.play(&"Waddle" if _chili else &"Flutter")
	animator.seek(fposmod(encounters.world._enemies.size() * .257, animator.current_animation_length), true)
	animator.speed_scale = .2


func _inflate_donut(progress: float) -> void:
	if progress == _donut_progress:
		return
	_donut_progress = progress
	_donut.set_pressure(progress)


func network_pose() -> float:
	var pose := super.network_pose()
	if _donut and is_alive():
		# Absolute blister pressure survives a dropped snapshot. Preserve the underlying flinch.
		pose += DONUT_POSE_STRIDE * roundi(_donut_progress * 1024.)
	elif _burger and is_alive() and _drive_remaining > 0.0:
		# Preserve time in the air when a guest first sees a rush halfway through.
		pose += DONUT_POSE_STRIDE * (1 + roundi(_flight_time * 60.))
	elif _chili and is_alive() and _chili.current_animation == &"ChiliLob":
		# A late joiner may first see the empty bun or a partially refilled one.
		pose += DONUT_POSE_STRIDE * (1 + roundi(_chili.current_animation_position * 30.0))
	return pose


func apply_network_state(new_position: Vector3, yaw: float, new_health: float,
		new_fall_angle: float, new_max_health := 0.0, interpolate := false) -> void:
	if new_health > 0.0:
		var code := roundi(new_fall_angle / DONUT_POSE_STRIDE)
		new_fall_angle -= code * DONUT_POSE_STRIDE
		if _donut:
			_inflate_donut(clampf(code / 1024., 0., 1.))
		elif _chili:
			if code > 0:
				_play_lob((code - 1) / 30.0)
			elif _chili.current_animation == &"ChiliLob":
				_chili.play(&"Waddle")
		elif _burger:
			if code > 0 and (not _remote_rushing or absf((code - 1) / 60. - _flight_time) > .08):
				_flight_time = (code - 1) / 60.
			_remote_rushing = code > 0
	super.apply_network_state(new_position, yaw, new_health, new_fall_angle, new_max_health, interpolate)
	_remote_travel_left = float(MayoNet.WORLD_SNAPSHOT_TICKS) / Engine.physics_ticks_per_second


func _interpolate_remote_position(delta: float) -> void:
	# Spend the entire snapshot interval moving, without a pause at each packet.
	if delta >= _remote_travel_left:
		global_position = _remote_position
		_remote_position = Vector3.INF
	else:
		global_position = global_position.lerp(_remote_position, delta / _remote_travel_left)
	_remote_travel_left -= delta


func _update_enemy_frame_processing() -> void:
	# Authority animates in the physics step. Distant guests still need to
	# finish interpolation and collision clearance after receiving a packet.
	if is_inside_tree():
		set_process(show_sight_rings or (not authority and (near_visuals
			or _remote_position != Vector3.INF or _escape_collision_left > 0.0)))


func _process(delta: float) -> void:
	var before := global_position
	super._process(delta)
	if not authority and is_alive() and not vanished and near_visuals:
		_present_motion(global_position - before, delta, _remote_rushing)


func update_visual_distance(distance_squared: float, grunt_shadow_distance: float) -> void:
	super.update_visual_distance(distance_squared, grunt_shadow_distance)
	if not is_instance_valid(_piece):
		return
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if grunt_shadow_distance > 0. and distance_squared <= grunt_shadow_distance * grunt_shadow_distance:
		shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _piece.cast_shadow != shadow:
		_piece.cast_shadow = shadow


func emerge(from: Vector3, duration := .32, rise := 0.0) -> void:
	hold_attack(duration, .18)
	_emergence.global_position = from
	var flight := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	flight.tween_method(func(t: float) -> void:
		_emergence.global_position = from.lerp(_visual_root.global_position, t) + Vector3.UP * (rise * sin(t * PI)),
		0.0, 1.0, duration)


func _step_toward(goal: Vector3, delta: float) -> Vector3:
	var step := goal - global_position
	step.y = 0.0
	if step.length_squared() < 0.04:
		return global_position
	var forward := step.normalized()
	_wall_left = maxf(0.0, _wall_left - delta)
	_steer_left -= delta
	if _steer_left > 0.0 and forward.dot(_steer_forward) > 0.94:
		return global_position + _steer_direction * 2.0
	_steer_left = 0.10
	_steer_forward = forward
	_steer_direction = Vector3.ZERO
	if not test_move(global_transform, forward * 0.72):
		_steer_direction = forward
		return goal
	for side: float in [_last_wall_side, -_last_wall_side]:
		for angle: float in [0.85, 1.45, 2.10]:
			var bypass := forward.rotated(Vector3.UP, angle * side)
			if not test_move(global_transform, bypass * 0.72):
				_steer_direction = bypass
				if _wall_left <= 0.0:
					_last_wall_side = side
					_wall_left = 0.65
				return global_position + bypass * 2.0
	return global_position


func _advance_special(delta: float, target: MayoPlayer) -> Dictionary:
	# Fair combat supplies its own timed hits. Overlap alone never hurts.
	_contact_cooldown = 0.2
	_attack_wait = maxf(0.0, _attack_wait - delta)
	if _drive_remaining > 0.0:
		_drive_step = true
		var pace := minf(3.0 if _burger else 2.7, _drive_remaining / maxf(move_speed * delta, .001))
		return {"flat": _drive, "pace": pace}
	if _preparing > 0.0:
		_preparing = maxf(0.0, _preparing - delta)
		if not is_instance_valid(bait):
			return {"flat": Vector3.ZERO}
		_preparing = 0.0
	if target == null:
		return {}
	var gap := target.global_position - global_position
	var reach := BURGER_RANGE - .4 if _burger else ATTACK_RANGE
	if _chili:
		reach = CHILI_RANGE
	if gap.x * gap.x + gap.z * gap.z > reach * reach or absf(gap.y \
			+ stand_height() - MayoPlayer.CAPSULE_HEIGHT * .5) > 1.55:
		return {}
	if _attack_wait > 0.0 or is_instance_valid(bait):
		return {}
	if not _has_clear_shot(target, global_position):
		return {}
	if attack_permission.is_valid() and not attack_permission.call(self, target):
		return {}
	var flat := Vector3(gap.x, 0.0, gap.z)
	if flat.length_squared() > 0.001:
		facing_yaw = atan2(-flat.x, -flat.z)
		_apply_pose()
	if _chili:
		var aim := target.global_position - Vector3.UP * _target_height(target) * .5
		if not encounters.begin_chili(self, aim):
			_attack_wait = .25
			return {}
		hold_attack(CHILI_CYCLE, .35)
	else:
		hold_attack(encounters.begin_attack(self, target.global_position, .42 if _burger else WINDUP), 0.0)
	return {"flat": Vector3.ZERO}


func hold_attack(windup: float, recovery: float) -> void:
	_preparing = maxf(_preparing, windup)
	_attack_wait = maxf(_attack_wait, windup + recovery)


func launch_drive(origin: Vector3, footprint: Vector3) -> void:
	_flight_time = 0.
	drive_origin = origin
	drive_footprint = footprint
	var flat := Vector3(footprint.x, 0.0, footprint.z)
	_drive = flat.normalized()
	_drive_remaining = flat.length()


func show_attack_pose(windup: float) -> void:
	if _donut:
		_donut.wind_up(windup)
	elif _burger:
		_attack_pose.transform = Transform3D.IDENTITY
		_spot_time = 0.
		_flight_time = 0.
		_landing = Transform3D.IDENTITY
		_snap_lead = maxf(windup, .01)
		_snap_frame = 0.
		_show_snap()
	elif _chili and _chili.current_animation != &"ChiliLob":
		_play_lob(0.)


func _play_lob(seconds: float) -> void:
	var start := _chili.current_animation != &"ChiliLob"
	if start:
		_chili.speed_scale = 1.0
		_chili.play(&"ChiliLob")
	if start or absf(_chili.current_animation_position - seconds) > .1:
		_chili.seek(seconds, true)


func _show_snap() -> void:
	if _burger.current_animation != &"SnapRush":
		_burger.play(&"SnapRush")
	_burger.speed_scale = 0.
	_burger.seek(_snap_frame / 24., true)


func _clap() -> void:
	# A close target or a wall can end the rush on its very first tick.
	# Close the jaw on that tick, then let Flop's second clap play out.
	_was_rushing = false
	_landing = _attack_pose.transform
	_snap_frame = 22.
	_show_snap()


func _fly(delta: float) -> void:
	# Sample the stretch between the two buns, including all eight cheese
	# strands. Never hold the last open pose during a long or slowed rush.
	_flight_time += delta
	var t := _flight_time
	var spring := smoothstep(0., .145, t)
	var beat := TAU * (t - .145) * 2.65
	var flutter := sin(beat * .5)
	_snap_frame = lerpf(13., 18.4 - 3.9 * flutter * flutter, spring)
	var lift := (.235 + .068 * cos(beat)) * spring
	var pitch := (.34 + .105 * sin(beat)) * spring
	var roll := _bank_side * (.245 * flutter - .09 * cos(beat)) * spring
	_attack_pose.rotation = Vector3(pitch, -.36 * roll, roll)
	_attack_pose.position = Vector3(-roll * .24, lift, -.07 * spring)


func _advance_snap(delta: float, rushing: bool) -> bool:
	if rushing:
		_was_rushing = true
		_fly(delta)
	elif _was_rushing:
		_clap()
		return true
	elif _snap_frame < 0.:
		return false
	elif _snap_frame < 13.:
		_snap_frame = minf(13., _snap_frame + 13. * delta / _snap_lead)
		var coil := sin(PI * _snap_frame / 13.)
		_attack_pose.rotation.z = .16 * _bank_side * coil
		_attack_pose.position = Vector3(0., .05 * coil, .12 * coil)
	else:
		# A blocked lane still finishes the anticipation and settles.
		_snap_frame += delta * 32.
		if _snap_frame >= 22.:
			_attack_pose.transform = _landing.interpolate_with(Transform3D.IDENTITY, smoothstep(22., 26., _snap_frame))
		if _snap_frame >= 48.:
			_snap_frame = -1.
			_attack_pose.transform = Transform3D.IDENTITY
			return false
	_show_snap()
	return true


func _present_motion(step: Vector3, delta: float, rushing: bool) -> void:
	if _donut:
		_donut.roll(step, delta)
		return
	if _chili and _chili.current_animation == &"ChiliLob":
		return
	if _burger and _advance_snap(delta, rushing):
		_chasing = true
		return
	if _burger and _burger.current_animation == &"Catch" and _burger.is_playing():
		return
	var speed := Vector2(step.x, step.z).length() / maxf(delta, .001)
	_still_for = _still_for + delta if speed < .06 else 0.
	if _burger:
		# A quick double take when the chase starts. Stay on the visual pivot
		# so neither the hit footprint nor the path around obstacles changes.
		if not _chasing and speed > .4 and (not authority or _alerted):
			_spot_time = .46
			_chasing = true
		if _still_for > .34:
			_chasing = false
		if _spot_time > 0.:
			_spot_time = maxf(0., _spot_time - delta)
			var u := 1. - _spot_time / .46
			var hop := smoothstep(.1, .39, u) * (1. - smoothstep(.44, .94, u))
			_attack_pose.position.y = hop * .19
			_attack_pose.rotation = Vector3(.31 * hop, 0., .23 * sin(TAU * u) * hop * _bank_side)
	var animator := _chili if _chili else _burger
	var clip := &"Waddle" if _chili else &"Flutter"
	if _still_for > .34:
		clip = &"Idle"
	if animator.current_animation != clip:
		animator.play(clip, .075)
	animator.speed_scale = 1. if clip == &"Idle" else clampf(speed / move_speed, .20, 1.12)


func _advance_gait(step: Vector3, walking: bool, delta: float) -> void:
	if not authority or not is_instance_valid(_piece) or not is_alive():
		return
	if _drive_step and _donut:
		var travel := (global_position - drive_origin).dot(_drive)
		_inflate_donut(clampf(travel / DONUT_RANGE, _donut_progress, 1.0))
	_present_motion(step, delta, _drive_step)
	if _drive_step:
		_drive_step = false
		var progress := maxf(0.0, step.dot(_drive))
		var start := global_position - step
		var touched: MayoPlayer = encounters.drive_contact(self, start, global_position)
		if touched:
			_drive_remaining = 0.0
			if _burger:
				encounters.bite(self, touched)
		else:
			_drive_remaining = maxf(0.0, _drive_remaining - progress)
			for index in get_slide_collision_count():
				var collision := get_slide_collision(index)
				if collision.get_normal().dot(_drive) < -.15 and absf(collision.get_normal().y) < .55:
					_drive_remaining = 0.0
					break
		if _drive_remaining <= .001:
			_drive_remaining = 0.0
			if _burger:
				_clap()
				hold_attack(.55, .95)
			else:
				encounters.burst_donut(self)
