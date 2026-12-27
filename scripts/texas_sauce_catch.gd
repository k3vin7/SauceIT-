extends MeshInstance3D
## A splash from a PopLote can land in a nearby burger's mouth. This is
## presentation only. Nothing here participates in collision or damage.
const DETACH := 3. / 24.
const CATCH := 18. / 24.
const SINK := 20.25 / 24.
var _origin: Vector3
var _mouth: Vector3
var _loaf: int
var _rig: Skeleton3D
var _player: AnimationPlayer
var _looks: Array[Follow] = []


# Skeleton modifiers run after the hand IK / shake poses and Godot restores
# the original pose afterwards. The eyes cannot accumulate a permanent offset.
class Follow extends SkeletonModifier3D:
	var drop: MeshInstance3D
	var clock := 0.
	var corn := false
	var pupils := PackedInt32Array()

	func _process_modification() -> void:
		if not is_instance_valid(drop) or not drop.is_inside_tree():
			return
		var k := smoothstep(.39 if corn else .19,.68,clock) * (1.-smoothstep(1.12,1.7,clock))
		if k <= 0.:
			return
		var rig := get_skeleton()
		var focus := rig.to_local(drop.global_position)
		for id in pupils:
			var pose := rig.get_bone_global_pose(id)
			var to := focus - pose.origin
			var yaw := clampf(atan2(to.x,maxf(.1,to.z)),-.32,.32)
			var down := clampf(atan2(-to.y,maxf(.1,Vector2(to.x,to.z).length())),-.24,.31)
			pose.basis = Basis.from_euler(Vector3(down*k,yaw*k,0.)) * pose.basis
			rig.set_bone_global_pose(id,pose)


func start(player: AnimationPlayer, at: Vector3, tint: Color, corn: Skeleton3D, runner: Skeleton3D) -> void:
	name = "SauceCatch"
	_origin = at
	_player = player
	_rig = player.get_parent().find_child("Skeleton3D",true,false)
	_loaf = _rig.find_bone("Loaf")
	_mouth = _rig.get_bone_global_rest(_loaf).affine_inverse() * Vector3(0.,.338,.157)
	var shape := SphereMesh.new()
	shape.radial_segments = 10
	shape.rings = 6
	shape.radius = .105
	shape.height = .22
	mesh = shape
	var glaze := StandardMaterial3D.new()
	glaze.albedo_color = tint
	glaze.roughness = .22
	material_override = glaze
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_meta(&"cast_layer","accent")
	set_meta(&"cosmetic",true)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 4
	_player.speed_scale = 1.
	_player.play(&"Catch",.045)
	_watch(corn,true)
	_watch(runner,false)
	_process(0.)


func _watch(rig: Skeleton3D, corn: bool) -> void:
	if not rig:
		return
	var look := Follow.new()
	look.corn = corn
	look.drop = self
	for side in ["-1","1"]:
		var index := rig.find_bone(("Look." if corn else "Look")+side)
		if index >= 0:
			look.pupils.append(index)
	rig.add_child(look)
	_looks.append(look)


func _exit_tree() -> void:
	for look in _looks:
		if is_instance_valid(look):
			look.queue_free()


func _process(_delta: float) -> void:
	if not is_instance_valid(_player) or _player.current_animation != &"Catch" or not _player.is_playing():
		hide()
		queue_free()
		return
	var t := _player.current_animation_position
	for look in _looks:
		if is_instance_valid(look):
			look.clock = t
	var end := _rig.to_global(_rig.get_bone_global_pose(_loaf) * _mouth)
	var u := clampf((t-DETACH)/(CATCH-DETACH),0.,1.)
	var lift := .5*9.81*(CATCH-DETACH)**2 * u*(1.-u)
	global_position = _origin.lerp(end,u) + Vector3.UP*lift
	var k := smoothstep(DETACH-.04,DETACH+.05,t) * (1.-smoothstep(CATCH,SINK,t))
	visible = k > .001
	if visible:
		rotation.x = -.92-1.69*u
		scale = Vector3(1.,1.+.39*absf(2.*u-1.),1.)*k
