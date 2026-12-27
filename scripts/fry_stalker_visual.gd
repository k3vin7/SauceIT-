class_name FryStalkerVisual
extends Node3D

## Eight planted claws on the approved carton. The clip supplies the shell,
## eye, loose fries and impact. Walking is solved from actual ground travel.
const Motion := preload("res://scripts/cast_motion.gd")
const PLANT_AT := .40
const STRIDE := 2.10
const STANCE_SHARE := .62
const STEP_LIFT := .50
const ROWS := ["Front","MidFront","MidRear","Rear"]

var _rig: Skeleton3D
var _player: AnimationPlayer
var _legs: Array[PackedInt32Array] = []
var _tips: Array[Vector3] = []
var _distance := 0.
var _walking := false
var _idle := 0.
var _attack_elapsed := 0.
var _attack_duration := 0.
var _attacking := false
var _step_blend := 0.


func _init() -> void:
	var model := Node3D.new()
	model.name = "Carton"
	model.rotation.y = PI
	add_child(model)
	var role := Motion.library("Street_Fry") as Motion
	_player = role.standalone(model)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_rig = model.get_node("Skeleton3D")
	_idle = fposmod(float(get_instance_id()%997)*.073,4.)
	for index in 8:
		var row := index/2
		var left := index%2==0
		var key := "Leg.%s.%s." % [ROWS[row],"L" if left else "R"]
		_legs.append(PackedInt32Array([_rig.find_bone(key+"Upper"),_rig.find_bone(key+"Lower"),_rig.find_bone(key+"Claw")]))
		var tip := Vector3(.643,.011,.974) if row == 0 or row == 3 else Vector3(.974,.011,.665)
		_tips.append(tip*Vector3(-1. if left else 1.,1.,1. if row<2 else -1.))


func _ready() -> void:
	_process(0.)


func set_motion(distance_covered: float, walking: bool) -> void:
	_distance = distance_covered/maxf(.01,scale.x)
	_walking = walking


func play_slam(duration: float, elapsed := 0.) -> void:
	_attack_duration = maxf(duration, .01)
	_attack_elapsed = elapsed
	_attacking = true


func debug_foot_position(index: int) -> Vector3:
	if index<0 or index>=_legs.size():
		return Vector3.ZERO
	var claw := _legs[index][2]
	var rest := _rig.get_bone_global_rest(claw)
	var foot := _rig.get_bone_global_pose(claw)*(rest.affine_inverse()*_tips[index])
	return Basis(Vector3.UP,PI)*foot


func _process(delta: float) -> void:
	if _attacking:
		_attack_elapsed += delta
		_attacking = _attack_elapsed<_attack_duration
	var action := &"Act" if _attacking else &"Idle"
	if _player.assigned_animation != action:
		_player.play(action)
	var t := _attack_elapsed/maxf(_attack_duration,.01)
	_idle = fposmod(_idle+delta,4.)
	var sample := _idle
	if _attacking:
		# Studio stab is on 18/24. Keep it at 40% of the live attack.
		sample = .75*t/PLANT_AT if t<PLANT_AT else lerpf(.75,2.,(t-PLANT_AT)/(1.-PLANT_AT))
	_player.seek(sample,true)
	var stride := _walking and not _attacking
	_step_blend = move_toward(_step_blend,1. if stride else 0.,delta*11.) if delta>0. else float(stride)
	if _step_blend>0.:
		var turn := _distance/STRIDE*TAU
		var body := _rig.find_bone("Body")
		var pose := _rig.get_bone_pose(body)
		pose.origin.y += (1.-cos(turn*2.))*.035*_step_blend
		pose.basis *= Basis(Vector3.BACK,sin(turn)*.025*_step_blend)
		_rig.set_bone_pose(body,pose)
	for i in _legs.size():
		if _attacking and i<2:
			_slam(i,t)
		elif _step_blend>0.:
			_step(i)


func _step(index: int) -> void:
	var phase := fposmod(_distance/STRIDE+index*.125,1.)
	var tip := _tips[index]
	var reach := STRIDE*STANCE_SHARE*.5
	if phase < STANCE_SHARE:
		tip.z += reach-phase*STRIDE
	else:
		var swing := (phase-STANCE_SHARE)/(1.-STANCE_SHARE)
		tip.z += lerpf(-reach,reach,smoothstep(0.,1.,swing))
		tip.x += signf(tip.x)*sin(swing*PI)*.09
		tip.y += sin(swing*PI)*STEP_LIFT
	_solve(index,tip,_step_blend)


func _slam(index: int, t: float) -> void:
	var side := signf(_tips[index].x)
	var wind := smoothstep(0.,.24,t)
	var stab := smoothstep(.24,PLANT_AT,t)
	var retreat := smoothstep(.82,1.,t)
	var tip := _tips[index].lerp(Vector3(side*.82,1.05,1.42),wind)
	tip = tip.lerp(Vector3(side*.76,.004,1.55),stab)
	_solve(index,tip.lerp(_tips[index],retreat),smoothstep(.0,.12,t)*(1.-retreat))


func _solve(index: int, end: Vector3, amount: float) -> void:
	if amount <= 0.:
		return
	var chain := _legs[index]
	var hip := _rig.get_bone_global_pose(chain[0]).origin
	var side := signf(_tips[index].x)
	var tip := (Basis(Vector3.UP,PI)*debug_foot_position(index)).lerp(end,amount)
	var axis := hip.direction_to(tip)
	var out := Vector3(side,.12,.12*signf(tip.z))
	out = (out-axis*axis.dot(out)).normalized()
	var free := maxf(0.,tip.y-_tips[index].y)
	var bend := .20+.19*free
	var knee := hip.lerp(tip,.392)+out*bend
	var ankle := hip.lerp(tip,.759)+out*bend*.53
	_place(chain[0],_rig.get_bone_global_rest(chain[1]).origin,hip,knee)
	_place(chain[1],_rig.get_bone_global_rest(chain[2]).origin,knee,ankle)
	_place(chain[2],_tips[index],ankle,tip)


func _place(index: int, to: Vector3, start: Vector3, end: Vector3) -> void:
	var rest := _rig.get_bone_global_rest(index)
	var old := to-rest.origin
	var dir := end-start
	var rot := Basis(Quaternion(old.normalized(),dir.normalized()))
	_rig.set_bone_global_pose(index,Transform3D((rot*rest.basis).scaled(Vector3.ONE*dir.length()/old.length()),start))
