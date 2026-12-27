extends Node3D
## RollingTomato.glb and its paint stay in the same projection frame. Motion
## is distance-driven so parked actors, packet gaps and relaunches don't drift.
const Motion := preload("res://scripts/cast_motion.gd")
var _radius: float
var _clock := 0.
var _rig: Skeleton3D
var _player: AnimationPlayer
var _fruit: int
var _spin: int
var _base: float
var _stage: Node3D


func setup(model: Node3D, size: float) -> void:
	name = "RollingFruit"
	_radius = size
	model.scale = Vector3.ONE*size
	add_child(model)
	_stage = Node3D.new()
	_stage.name = "Bounce"
	add_child(_stage)
	var bank := Motion.library("Toma_Ball") as Motion
	_player = bank.standalone(_stage)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_rig = _stage.get_node("Skeleton3D")
	_fruit = _rig.find_bone("Fruit")
	_spin = _rig.find_bone("Spin")
	_player.play(&"Act")
	_player.seek(0.,true)
	_base = _rig.get_bone_global_pose(_fruit).origin.y
	reset()


func reset() -> void:
	_clock = 0.
	transform = Transform3D.IDENTITY
	_player.play(&"Idle")
	_player.seek(0.,true)
	_stage.hide()


func roll(covered: float) -> void:
	_clock += covered/_radius
	# The launch has two bounces over two revolutions. Once settled, keep
	# the squash and wobble subtle, with the actual travelled arc as spin.
	var start := _clock < TAU*2.
	var weight := 1.-smoothstep(TAU*1.6,TAU*2.,_clock)
	var clip := &"Act" if start else &"Idle"
	if _player.assigned_animation != clip:
		_player.play(clip)
	_player.seek(_clock/TAU if start else fposmod((_clock-2.*TAU)/TAU,4.),true)
	var pose := _rig.get_bone_global_pose(_fruit)
	var offset := pose.origin - Vector3.UP*_base
	var axis := Basis(Vector3.LEFT,_clock)
	if start:
		var authored := _rig.get_bone_pose_rotation(_spin)
		axis = Basis(axis.get_rotation_quaternion().slerp(authored,.48*weight))
	transform = Transform3D(pose.basis*axis,offset*_radius)
	_stage.visible = start and _clock/TAU < 1.36
	if _stage.visible:
		# Juice hits the floor, independent of shell rotation.
		_stage.transform = transform.affine_inverse()*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*_radius),Vector3.DOWN*_base*_radius)
