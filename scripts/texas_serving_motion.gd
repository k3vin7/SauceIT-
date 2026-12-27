extends Node3D
## Counter vignette. Play on the first approach, with the two actors on one
## clock. The pot is farther to the cook's right here than in the study.
const POP := 23.
const SPLASH := 40.
var _cook: AnimationPlayer
var _child: AnimationPlayer
var _rig: Skeleton3D
var _spoon: int
var _local_tip: Vector3
var _carrot: MeshInstance3D
var _drops: Array[MeshInstance3D] = []
var _launch: Vector3
var _landing: Vector3
var _air := false
var _looks: Array[TrackFood] = []


# Adjust the recorded gaze to the actual counter. Preserve the blink, nod,
# brow and squash tracks, and keep the child's later reaction to the splash.
class TrackFood extends SkeletonModifier3D:
	var head: int
	var pupils := PackedInt32Array()
	var eye_target: Vector3
	var chin_target: Vector3

	func bind(rig: Skeleton3D) -> void:
		head = rig.find_bone("Head")
		for side in ["L","R"]:
			pupils.append(rig.find_bone("Pupil."+side))
		active = false
		rig.add_child(self)

	func _process_modification() -> void:
		var rig := get_skeleton()
		var skull := rig.get_bone_global_pose(head)
		var rest := rig.get_bone_global_rest(head)
		var axes := skull.basis * rest.basis.inverse()
		var forward := axes.z.normalized()
		var eye_line := skull.origin + axes.y*.31
		var aim := (rig.to_local(chin_target)-eye_line).normalized()
		var yaw := clampf(atan2(aim.x,aim.z)*.87,-.93,.93)
		var dip := clampf(-asin(clampf(aim.y,-1.,1.))*.73,-.42,.51)
		var turn := angle_difference(atan2(forward.x,forward.z),yaw)
		var tilt := dip+asin(clampf(forward.y,-1.,1.))
		skull.basis = Basis(Vector3.UP,turn) * Basis(axes.x.normalized(),tilt) * skull.basis
		rig.set_bone_global_pose(head,skull)
		var local := (skull*rest.affine_inverse()).affine_inverse() * rig.to_local(eye_target)
		for id in pupils:
			var pupil := rig.get_bone_global_rest(id)
			var direction := (local-pupil.origin).normalized()
			var offset := Vector3(.024*direction.x,.020*direction.y,0.)
			var eye := rig.get_bone_parent(id)
			rig.set_bone_pose_position(id,rig.get_bone_rest(id).origin \
				+ rig.get_bone_global_rest(eye).basis.inverse()*offset)


func setup(cook: AnimationPlayer, kid: AnimationPlayer, pot: Vector3) -> void:
	name = "ServingMotion"
	process_priority = 2
	_cook = cook
	_child = kid
	_rig = cook.get_parent().find_child("Skeleton3D",true,false)
	for rig in [_rig,kid.get_parent().find_child("Skeleton3D",true,false)]:
		var look := TrackFood.new()
		look.bind(rig)
		_looks.append(look)
	_spoon = _rig.find_bone("Spoon")
	_local_tip = _rig.get_bone_global_rest(_spoon).basis.inverse()*Vector3(0,.098,.537)
	_landing = pot + Vector3(.22,.016,-.16)
	var piece := BoxMesh.new()
	piece.size = Vector3(.112,.094,.099)
	_carrot = _fleck(piece,Color("f95713"))
	var soup := SphereMesh.new()
	soup.radial_segments = 8
	soup.rings = 4
	for j in 8:
		_drops.append(_fleck(soup,Color("fdae37") if j%3==0 else Color("e54b1f")))
	hide()
	set_process(false)


func _fleck(mesh: Mesh, tint: Color) -> MeshInstance3D:
	var actor := MeshInstance3D.new()
	var finish := StandardMaterial3D.new()
	finish.albedo_color = tint
	finish.roughness = .37
	actor.mesh = mesh
	actor.material_override = finish
	actor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(actor)
	return actor


func begin() -> void:
	for player in [_cook,_child]:
		player.play(&"Serve",.16)
		player.seek(0.,true)
	_air = false
	set_process(true)
	_process(0.)


func cancel() -> void:
	if not is_processing():
		return
	for player in [_cook,_child]:
		if player.current_animation == &"Serve":
			player.play(&"Idle",.17)
	for look in _looks:
		look.active = false
	hide()
	set_process(false)


func _arc(frame: float) -> Vector3:
	var u := clampf((frame-POP)/(SPLASH-POP),0.,1.)
	var flight := (SPLASH-POP)/24.
	return _launch.lerp(_landing,u)+Vector3.UP*(.5*9.81*flight*flight*u*(1.-u))


func _process(_dt: float) -> void:
	if _cook.current_animation != &"Serve" or _child.current_animation != &"Serve":
		cancel()
		return
	var t := _cook.current_animation_position*24.
	visible = t >= 6. and t < SPLASH+13.
	var spoon := to_local(_rig.to_global(_rig.get_bone_global_pose(_spoon)*_local_tip))
	if not _air:
		_launch = spoon
		_air = t >= POP
	var f := clampf((t-POP)/(SPLASH-POP),0.,1.)
	for i in _looks.size():
		var look := _looks[i]
		var phase := t-i*3.
		look.influence = smoothstep(7.,19.,phase)*(1.-smoothstep(41.,55.,phase))*.86
		look.active = look.influence > .001
		if look.active:
			look.eye_target = to_global(_arc(phase))
			look.chin_target = to_global(_arc(phase-2.))
	if not visible:
		return
	_carrot.visible = t < SPLASH
	_carrot.position = _arc(t)
	_carrot.rotation = Vector3(4.7*f,1.+8.3*f,6.2*f)
	_carrot.scale = Vector3.ONE*maxf(.001,smoothstep(6.,9.,t))
	for j in _drops.size():
		var drop := _drops[j]
		var landing := j<5
		var age := t-(SPLASH if landing else POP)-.31*(j%4)
		drop.visible = age>0. and age<10.
		if drop.visible:
			var a := age/10.
			var v := Vector3(sin(2.4*j),0.,cos(2.4*j))
			drop.position = (_landing if landing else _launch)+v*.34*a+Vector3.UP*a*(1.-a)*(1.4+.13*j)
			drop.scale = Vector3(.064,.093,.064)*maxf(.001,sin(PI*a))
