extends MayoEnemy

# The original slot is part of the replicated spawn ID.
enum Role { DONUT = 11 }
const DonutFX := preload("res://scripts/texas_donut_fx.gd")
const DONUT_RANGE := 19.0
const DONUT_POSE_STRIDE := 8.0
const ATTACK_RANGE := 16.0
const WINDUP := 0.70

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
var _donut_packet_step := Vector3.ZERO


func build_fair(mesh: Mesh, shape: Shape3D, cell_size: float, brush_radius: float) -> void:
	var bounds := mesh.get_aabb()
	height = bounds.size.y
	radius = maxf(0.19, minf(bounds.size.x, bounds.size.z) * 0.49)
	_rest_radius = bounds.size.z * 0.5
	grade = Grade.MINION
	max_health = 32.0
	solo_health = max_health
	health = max_health
	move_speed = 6.2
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
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_piece = piece
	_attack_pose.add_child(piece)
	_finish_primitive_body(cell_size, brush_radius, mesh, visual, Color.WHITE)
	_donut = DonutFX.new()
	_donut.setup(piece, encounters, donut_flavour)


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
	return pose


func apply_network_state(new_position: Vector3, yaw: float, new_health: float,
		new_fall_angle: float, new_max_health := 0.0, interpolate := false) -> void:
	if _donut and new_health > 0.0:
		_donut_packet_step = new_position - (_remote_position if _remote_position != Vector3.INF else global_position)
		var code := roundi(new_fall_angle / DONUT_POSE_STRIDE)
		new_fall_angle -= code * DONUT_POSE_STRIDE
		_inflate_donut(clampf(code / 1024., 0., 1.))
	super.apply_network_state(new_position, yaw, new_health, new_fall_angle, new_max_health, interpolate)


func update_visual_distance(distance_squared: float, grunt_shadow_distance: float) -> void:
	super.update_visual_distance(distance_squared, grunt_shadow_distance)
	if not is_instance_valid(_piece):
		return
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if distance_squared <= grunt_shadow_distance * grunt_shadow_distance:
		shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _piece.cast_shadow != shadow:
		_piece.cast_shadow = shadow


func emerge(from: Vector3, duration := .32, rise := 0.0) -> void:
	hold_attack(duration, .18)
	_emergence.global_position = from
	var flight := create_tween()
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
		var pace := minf(2.7, _drive_remaining / maxf(move_speed * delta, .001))
		return {"flat": _drive, "pace": pace}
	if _preparing > 0.0:
		_preparing = maxf(0.0, _preparing - delta)
		if not is_instance_valid(bait):
			return {"flat": Vector3.ZERO}
		_preparing = 0.0
	if target == null:
		return {}
	var gap := target.global_position - global_position
	var reach := ATTACK_RANGE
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
	hold_attack(encounters.begin_attack(self, target.global_position, WINDUP), 0.0)
	return {"flat": Vector3.ZERO}


func hold_attack(windup: float, recovery: float) -> void:
	_preparing = maxf(_preparing, windup)
	_attack_wait = maxf(_attack_wait, windup + recovery)


func launch_drive(origin: Vector3, footprint: Vector3) -> void:
	drive_origin = origin
	drive_footprint = footprint
	var flat := Vector3(footprint.x, 0.0, footprint.z)
	_drive = flat.normalized()
	_drive_remaining = flat.length()


func show_attack_pose(windup: float) -> void:
	_donut.wind_up(windup)


func _advance_gait(step: Vector3, walking: bool, delta: float) -> void:
	if not is_instance_valid(_piece) or not is_alive():
		return
	if _drive_step:
		var travel := (global_position - drive_origin).dot(_drive)
		_inflate_donut(clampf(travel / DONUT_RANGE, _donut_progress, 1.0))
	_donut.roll(step if authority else _donut_packet_step, delta)
	if _drive_step:
		_drive_step = false
		var progress := maxf(0.0, step.dot(_drive))
		var start := global_position - step
		var touched: bool = encounters.donut_contact(self, start, global_position)
		if touched:
			_drive_remaining = 0.0
		else:
			_drive_remaining = maxf(0.0, _drive_remaining - progress)
			for index in get_slide_collision_count():
				var collision := get_slide_collision(index)
				if collision.get_normal().dot(_drive) < -.15 and absf(collision.get_normal().y) < .55:
					_drive_remaining = 0.0
					break
		if _drive_remaining <= .001:
			_drive_remaining = 0.0
			encounters.burst_donut(self)
