extends SkeletonModifier3D
## The festival guests face local +Z. Layer the listener's direction over
## their Talk gestures, leaving the mouth, hands and carried props animated.
const PIVOT_LIMIT := PI * .5
const STEP_THRESHOLD := deg_to_rad(12.)

var actor: Node3D
var seated: bool
var home: float
var _target: float
var _pitch := 0.
var _listening := false
var _chest := 0.
var _neck := 0.
var _tilt := 0.
var _start := 0.
var _arc := 0.
var _phase := 1.


func setup(guest: Node3D, on_bench: bool) -> void:
	actor = guest
	seated = on_bench
	home = actor.rotation.y
	var skeleton := guest.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton.add_child(self)
	reset_pose()


func face(offset: Vector3) -> void:
	# Don't flip between opposite headings when the player overlaps the guest.
	var distance := Vector2(offset.x, offset.z).length()
	if distance < .15:
		return
	_target = atan2(offset.x, offset.z)
	_pitch = clampf(-atan2(offset.y, distance), -.36, .26)
	_listening = true
	active = true
	set_process(true)


func release() -> void:
	_listening = false
	_target = home
	_pitch = 0.


func reset_pose() -> void:
	release()
	_phase = 1.
	_chest = 0.
	_neck = 0.
	_tilt = 0.
	actor.rotation.y = home
	active = false
	set_process(false)


func _process(delta: float) -> void:
	var remaining := angle_difference(actor.rotation.y, _target)
	# Keep the feet planted for small changes of gaze. Finish a pair of steps
	# before starting the next, even if the player crosses behind the speaker.
	if not seated and _phase >= 1. and absf(remaining) > (STEP_THRESHOLD if _listening else .0001):
		_start = actor.rotation.y
		_arc = clampf(remaining, -PIVOT_LIMIT, PIVOT_LIMIT)
		_phase = 0.
	if _phase < 1.:
		_phase = minf(1., _phase + delta / (.18 + .17 * absf(_arc) / PIVOT_LIMIT))
		actor.rotation.y = _start + _arc * smoothstep(0., 1., _phase)
		remaining = angle_difference(actor.rotation.y, _target)

	# Look first, then bring the shoulders round. A seated guest turns from
	# the waist, keeping both knees clear of the bench.
	var chest_limit := .68 if seated else .42
	_chest = move_toward(_chest, clampf(remaining * .45, -chest_limit, chest_limit), delta * 3.5)
	_neck = move_toward(_neck, clampf(remaining - _chest, -.88, .88), delta * 6.)
	_tilt = move_toward(_tilt, _pitch, delta * 1.9)
	if not _listening and _phase >= 1. and absf(remaining) < .0001 \
			and absf(_chest) + absf(_neck) + absf(_tilt) < .001:
		reset_pose()


func _process_modification() -> void:
	var sk := get_skeleton()
	var body := sk.find_bone("Body")
	var head := sk.find_bone("Head")
	sk.set_bone_pose_rotation(body, Quaternion(Vector3.UP, _chest) * sk.get_bone_pose_rotation(body))
	sk.set_bone_pose_rotation(head, Quaternion(Vector3.UP, _neck) * Quaternion(Vector3.RIGHT, _tilt)
		* sk.get_bone_pose_rotation(head))
	if _phase >= 1.:
		return
	var root := sk.find_bone("Root")
	var dip := .022 * sin(PI * _phase) * absf(_arc) / PIVOT_LIMIT
	sk.set_bone_pose_position(root, sk.get_bone_pose_position(root) + Vector3.DOWN * dip)
	_step(sk, "L", 0. if _arc > 0. else .5)
	_step(sk, "R", .5 if _arc > 0. else 0.)


func _step(sk: Skeleton3D, side: String, start: float) -> void:
	# Counter-rotate the planted shoe around the pivot. Each foot travels
	# only during its own half of the turn, with the knee bending forward.
	var thigh := sk.find_bone("Thigh." + side)
	var shin := sk.find_bone("Shin." + side)
	var foot := sk.find_bone("Foot." + side)
	var hip := sk.get_bone_global_pose(thigh)
	var knee := sk.get_bone_global_pose(shin)
	var shoe := sk.get_bone_global_rest(foot)
	var t := clampf((_phase - start) * 2., 0., 1.)
	var yaw := _arc * (smoothstep(0., 1., t) - smoothstep(0., 1., _phase))
	shoe = shoe.rotated(Vector3.UP, yaw)
	shoe.origin.y += .085 * sin(PI * t) * minf(1., absf(_arc) / .8)

	var upper := sk.get_bone_rest(shin).origin.length()
	var lower := sk.get_bone_rest(foot).origin.length()
	var leg := shoe.origin - hip.origin
	var axis := leg.normalized()
	var along := (upper * upper - lower * lower + leg.length_squared()) / (2. * leg.length())
	var forward := Vector3.BACK.rotated(Vector3.UP, yaw * .5).slide(axis).normalized()
	var joint := hip.origin + axis * along + forward * sqrt(maxf(upper * upper - along * along, 0.))
	var ankle := sk.get_bone_global_pose(foot).origin
	hip.basis = Basis(Quaternion(hip.origin.direction_to(knee.origin), hip.origin.direction_to(joint))) * hip.basis
	knee.basis = Basis(Quaternion(knee.origin.direction_to(ankle), joint.direction_to(shoe.origin))) * knee.basis
	knee.origin = joint
	sk.set_bone_global_pose(thigh, hip)
	sk.set_bone_global_pose(shin, knee)
	sk.set_bone_global_pose(foot, shoe)
