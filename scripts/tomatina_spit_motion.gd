extends SkeletonModifier3D
## The ray starts inside the bottle. Grow the visible lump at the animated
## aperture, then hand it back to the unmodified flying projectile.
const HANDOFF := 1.8
var _pin: Vector3
var _nozzle: int
var _filament := PackedInt32Array()
var _ball: MeshInstance3D
var _launch: Vector3
var _distance := 0.
var _age := 0.


func start(rig: Skeleton3D, ball: MeshInstance3D, origin: Vector3) -> void:
	_ball = ball
	_launch = origin
	_nozzle = rig.find_bone("Nozzle")
	_pin = rig.get_bone_global_rest(_nozzle).affine_inverse() * Vector3(0.,2.479,.9)
	for i in 10:
		_filament.append(rig.find_bone("FX.%02d" % i))
	rig.add_child(self)
	place(origin)


func place(at: Vector3) -> void:
	_distance = at.distance_to(_launch)
	if _distance >= HANDOFF:
		_ball.scale = Vector3.ONE
		return
	var rig := get_skeleton()
	var tip := rig.to_global(rig.get_bone_global_pose(_nozzle) * _pin)
	_ball.global_position = tip.lerp(at,smoothstep(.82,HANDOFF,_distance))
	_ball.scale = Vector3.ONE * lerpf(.04,1.,smoothstep(0.,1.05,_distance))


func _process_modification() -> void:
	# Reuse the recorded pulse and taper. The ten elongated beads form the
	# tail of this one shot. The three late shake-off drops keep their keys.
	var rig := get_skeleton()
	var tip := rig.get_bone_global_pose(_nozzle) * _pin
	var tail := Vector3.ZERO
	if is_instance_valid(_ball) and not _ball.is_queued_for_deletion():
		tail = (rig.to_local(_ball.global_position)-tip).limit_length(1.67)
	var width := smoothstep(.02,.55,tail.length()) * (1.-smoothstep(2.1,4.4,_distance))
	for i in _filament.size():
		var id := _filament[i]
		var pose := rig.get_bone_global_pose(id)
		if width < .001:
			pose.basis = Basis.IDENTITY * .000025
		else:
			var use := 1. - i * .098
			pose.origin = tip + tail * use
			var align := Quaternion(pose.basis.y.normalized(),tail.normalized())
			pose.basis = Basis(align) * pose.basis * (.73*width)
		rig.set_bone_global_pose(id,pose)


func _process(delta: float) -> void:
	_age += delta
	if _age > .72:
		if is_instance_valid(_ball):
			_ball.scale = Vector3.ONE
		queue_free()
