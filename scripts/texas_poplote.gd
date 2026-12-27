extends "res://scripts/texas_fair_enemy.gd"

# A single timeline leaves no path back from the stripped cob to the ambush.
const RANGE := 3.0
const RISE := .32
# Both the rig and the release poses in scatter.gd use the same source clock.
const SHAKE_SPEED := 3.2
const TIP_HEIGHT := .16
const WALK_SPEED := 1.65
const WALK_CODE := 200

var elapsed := -1.0
var _animator: AnimationPlayer
var _end: float
var _body: CollisionShape3D


func _start_rig(rig: Node3D) -> void:
	move_speed = WALK_SPEED
	_body = get_node("Body")
	_body.disabled = true
	_animator = rig.get_node("AnimationPlayer")
	_animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_animator.play(&"Shake")
	_animator.advance(0.)
	_end = RISE + _animator.current_animation_length / SHAKE_SPEED
	_emergence.position.y = TIP_HEIGHT - height


func is_shaking() -> bool:
	return elapsed >= 0. and elapsed < _end


func advance_walk(delta: float, targets: Array, target_load: Dictionary, walk_ticks: int) -> MayoPlayer:
	if not authority or not is_alive() or elapsed >= _end:
		return super.advance_walk(delta, targets, target_load, walk_ticks)
	if elapsed < 0.:
		if _player_detection_blocked:
			return null
		for player: MayoPlayer in targets:
			var gap := player.global_position - global_position
			if player.is_incapacitated() or absf(gap.y + stand_height() - MayoPlayer.CAPSULE_HEIGHT * .5) > 1.55:
				continue
			if Vector2(gap.x, gap.z).length_squared() > RANGE * RANGE or not _has_clear_shot(player, global_position):
				continue
			facing_yaw = atan2(-gap.x, -gap.z)
			_apply_pose()
			_alerted = true
			encounters.start_poplote(self)
			_set_time(0.)
			break
		return null
	# Stay planted through the release even if the triggering player retreats.
	_advance_flinch(delta)
	mustard_slow = maxf(0., mustard_slow - delta)
	_set_time(elapsed + delta)
	return null


func _set_time(seconds: float) -> void:
	elapsed = minf(seconds, _end)
	var u := clampf(elapsed / RISE, 0., 1.)
	_emergence.position.y = (TIP_HEIGHT - height) * (1. - u) ** 3 + .38 * sin(PI * u)
	if u >= .5 and _body.disabled:
		_body.disabled = false
	if elapsed >= _end:
		_emergence.position.y = 0.
		# A late join may switch straight from buried to a stationary bare cob.
		_animator.play(&"Waddle")
		_animator.advance(0.)
	elif elapsed >= RISE:
		_animator.seek((elapsed - RISE) * SHAKE_SPEED, true)


func _advance_special(_delta: float, _target: MayoPlayer) -> Dictionary:
	# All damage belongs to the popcorn. The bare cob only chases.
	_contact_cooldown = .2
	return {}


func _present_motion(step: Vector3, delta: float, _rushing: bool) -> void:
	if elapsed >= _end:
		var distance := Vector2(step.x, step.z).length()
		_still_for = _still_for + delta if distance < delta * .06 else 0.
		var clip := &"Idle" if _still_for > .45 else &"Waddle"
		if _animator.current_animation != clip:
			_animator.play(clip, .09)
		_animator.advance(delta if clip == &"Idle" else distance / WALK_SPEED)
	elif not authority and is_shaking() and encounters.world._stage_input_enabled:
		_set_time(elapsed + delta)


func take_sauce_hit(from := Vector3.INF, damage := -1.0) -> bool:
	return false if _body.disabled else super.take_sauce_hit(from, damage)


func take_shove(from: Vector3, strength := 1.) -> void:
	if elapsed >= _end:
		super.take_shove(from, strength)


func take_blast(from: Vector3, speed: float) -> bool:
	return elapsed >= _end and super.take_blast(from, speed)


func network_pose() -> float:
	var pose := super.network_pose()
	if elapsed >= 0. and is_alive():
		var code := WALK_CODE if elapsed >= _end else 1 + roundi(elapsed * 30.)
		pose += DONUT_POSE_STRIDE * code
	return pose


func apply_network_state(at: Vector3, yaw: float, hp: float, angle: float,
		max_hp := 0., interpolate := false) -> void:
	if hp > 0.:
		var code := roundi(angle / DONUT_POSE_STRIDE)
		angle -= code * DONUT_POSE_STRIDE
		if code > 0 and elapsed < _end:
			var seconds := _end if code == WALK_CODE else (code - 1) / 30.
			if seconds > elapsed:
				_set_time(seconds)
	super.apply_network_state(at, yaw, hp, angle, max_hp, interpolate)
