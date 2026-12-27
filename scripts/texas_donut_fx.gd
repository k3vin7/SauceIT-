extends RefCounted

const INK := preload("res://assets/enemies/Stage3_JamRoll/jam.gdshader")
const RADIUS := .62
const Motion := preload("res://scripts/cast_motion.gd")
const FLAVOURS := ["TX_JamRoll", "TX_CookieRoll", "TX_MapleRoll"]
const PALETTES := [
	[Color("f65785"), Color("a11035"), Color("ffb853"), Color("fff2cf"), Color("54e8ca")],
	[Color("763d2c"), Color("351b26"), Color("ffe4ad"), Color("b36a45"), Color("fff3d9")],
	[Color("ffac35"), Color("ab2618"), Color("ffdb70"), Color("ed5715"), Color("ffecbb")],
]
var _piece: MeshInstance3D
var _ink: ShaderMaterial
var _spin := 0.0
var _pressure := 0.0
var _left := 0.0
var _duration := 0.0
var _trail: CPUParticles3D
var _idle_time := 0.0
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _blisters: PackedFloat32Array
var _hub: int
var _jaw: int
var _split: int
var _pastry: int


func setup(piece: MeshInstance3D, flavour := 0) -> void:
	_piece = piece
	piece.extra_cull_margin = .5
	_ink = ShaderMaterial.new()
	_ink.shader = INK
	_ink.set_shader_parameter("vertex_pigment", true)
	piece.set_surface_override_material(0, _ink)
	var bank := Motion.library(FLAVOURS[flavour]) as Motion
	var stage := Node3D.new()
	stage.name = "RollingRig"
	stage.rotation.y = PI
	piece.get_parent().add_child(stage)
	_player = bank.standalone(stage)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_skeleton = stage.get_node("Skeleton3D")
	_hub = _skeleton.find_bone("Hub")
	_pastry = _skeleton.find_bone("Pastry")
	_jaw = _skeleton.find_bone("Jaw")
	_split = _skeleton.find_bone("Split")
	_blisters = bank.pressure
	_idle_time = fposmod(piece.get_instance_id() % 997 * .037, 4.)
	roll(Vector3.ZERO, 0.)
	if DisplayServer.get_name() != "headless":
		# One reusable world-space trail. Keep it off the spinning mesh.
		_trail = CPUParticles3D.new()
		_trail.emitting = false
		_trail.amount = 21
		_trail.lifetime = .24
		_trail.local_coords = false
		_trail.position = Vector3.UP * .09
		_trail.direction = Vector3(0, .7, 1).normalized()
		_trail.spread = 37.
		_trail.initial_velocity_min = 1.6
		_trail.initial_velocity_max = 3.
		_trail.gravity = Vector3.DOWN * 19.
		_trail.scale_amount_min = .016
		_trail.scale_amount_max = .053
		var palette := Gradient.new()
		palette.colors = PackedColorArray(PALETTES[flavour])
		palette.offsets = PackedFloat32Array([0., .32, .55, .78, .93])
		palette.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		_trail.color_initial_ramp = palette
		_trail.mesh = _drop_mesh()
		_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.get_parent().add_child(_trail)


func wind_up(duration: float) -> void:
	_left = duration
	_duration = duration
	roll(Vector3.ZERO, 0.)


func set_pressure(progress: float) -> void:
	_pressure = progress
	_ink.set_shader_parameter("pressure", progress)
	if progress > 0.:
		_left = 0. # Remote snapshots can skip the end of the windup.


func roll(step: Vector3, delta: float) -> void:
	var travel := Vector2(step.x, step.z).length()
	_spin = fposmod(_spin + travel / RADIUS, TAU)
	var frame := -1.
	var heat := .08 + .08 * _pressure if travel > 9. * delta else 0.
	if _left > 0.:
		_left = maxf(0., _left - delta)
		var t := 1. - _left / _duration
		frame = 17. * t
		heat = t * (.60 + .35 * sin(t * TAU * 4.))
	elif _pressure > 0.:
		frame = 17. + 31. * _pressure
	else:
		_idle_time = fposmod(_idle_time + delta, 4.)
	var clip := &"Idle" if frame < 0. else &"Act"
	if _player.current_animation != clip:
		_player.play(clip)
	_player.seek(_idle_time if frame < 0. else frame / 24., true)
	# The skinned rig supplies the axle, jaw, sidewalls and flavour-specific
	# debris. Keep the original pastry with its custom pressure and paint data.
	var hub := _skeleton.get_bone_global_pose(_hub)
	var tip := _skeleton.get_bone_pose_rotation(_pastry).get_euler().x
	if frame >= 17.:
		# Replace only the studio revolution with the actual distance rolled.
		tip *= 1. - smoothstep(17., 20., frame)
	var basis := _skeleton.get_parent_node_3d().basis * hub.basis * Basis(Vector3.RIGHT, _spin + tip)
	var pivot := _skeleton.get_parent_node_3d().basis * hub.origin
	_piece.transform = Transform3D(basis, pivot - basis * Vector3.UP * RADIUS)
	_ink.set_shader_parameter("heat", heat)
	_ink.set_shader_parameter("bite", clampf((1. - _skeleton.get_bone_pose_scale(_jaw).y) / .53, 0., 1.))
	_ink.set_shader_parameter("split", _skeleton.get_bone_pose_scale(_split).x)
	var swell := Vector3.ZERO
	if frame >= 0.:
		var i := mini(int(frame), 47)
		for j in 3:
			swell[j] = lerpf(_blisters[3*i+j], _blisters[3*i+3+j], frame-i)
	_ink.set_shader_parameter("blisters", swell)
	if _trail:
		_trail.emitting = travel > delta * 9. or (_left > 0. and _left < _duration * .67)


static func burst(parent: Node3D, at: Vector3, radius: float, center_height: float, flavour: int) -> void:
	_spray(parent, at, 56, .67, center_height, flavour)
	_crumble(parent, at, center_height, flavour)
	var ripple := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = .84
	torus.outer_radius = 1.
	torus.rings = 36
	torus.ring_segments = 6
	ripple.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color("ffedb7")
	ripple.material_override = mat
	ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ripple)
	ripple.global_position = at - Vector3.UP*(center_height - .18)
	ripple.scale = Vector3.ONE*.25
	var tween := ripple.create_tween().set_parallel()
	tween.tween_property(ripple, "scale", Vector3(radius,.24,radius), .29).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0., .27).set_delay(.02)
	tween.chain().tween_callback(ripple.queue_free)


static var _crumbs: Dictionary[int, ArrayMesh] = {}
static var _drop: SphereMesh


# Short curved pieces of fried dough with exposed crumb at both cut ends.
static func _wedge(flavour: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for i in 5:
		var a := (i - 2) * .194
		var ring := PackedVector3Array()
		for j in 12:
			var b := TAU * j / 12.
			var r := .4 + .195*cos(b)
			ring.append(Vector3(.202*sin(b), r*cos(a)-.4, r*sin(a)))
		rings.append(ring)
	for j in 12:
		var k := (j+1)%12
		st.set_color(Color("ffcd81"))
		for end in [0,4]:
			var ring := rings[end]
			st.add_vertex((ring[0]+ring[6])*.5)
			st.add_vertex(ring[j])
			st.add_vertex(ring[k])
		st.set_color(Color("e98930") if j%6 in [0,5] else PALETTES[flavour][0])
		for i in 4:
			var u := rings[i]
			var v := rings[i+1]
			for p: Vector3 in [u[j], v[j], v[k], u[j], v[k], u[k]]:
				st.add_vertex(p)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


static func _crumble(parent: Node3D, at: Vector3, center_height: float, flavour: int) -> void:
	if not _crumbs.has(flavour):
		_crumbs[flavour] = _wedge(flavour)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _crumbs[flavour]
	batch.instance_count = 8
	var chunks := MultiMeshInstance3D.new()
	chunks.multimesh = batch
	chunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(chunks)
	chunks.global_position = at
	var animate := func(t: float) -> void:
		for i in 8:
			var a := TAU*i/8.
			var p := Vector3(cos(a),0.,sin(a)) * (.18+t*(2.3+.67*(i%3)))
			p.y = maxf(.21-center_height, (.85+1.65*(i%4))*t-10.*t*t)
			var spin := Basis.from_euler(Vector3(a+9.*t, a-7.*t, 4.*t))
			var size := (.85-.09*(i%3)) * (1.-smoothstep(.35,.69,t)) * (center_height + .40)
			batch.set_instance_transform(i,Transform3D(spin.scaled(Vector3.ONE*size),p))
	animate.call(0.)
	var tween := chunks.create_tween()
	tween.tween_method(animate,0.,.69,.69)
	tween.tween_callback(chunks.queue_free)


static func _drop_mesh() -> SphereMesh:
	if _drop == null:
		_drop = SphereMesh.new()
		_drop.radius = 1.
		_drop.height = 2.
		_drop.radial_segments = 7
		_drop.rings = 3
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .51
		_drop.material = mat
	return _drop


static func _spray(parent: Node, at: Vector3, count: int, lifetime: float, center_height: float, flavour: int) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _drop_mesh()
	batch.instance_count = count
	var splash := MultiMeshInstance3D.new()
	splash.multimesh = batch
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(splash)
	splash.global_position = at
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	var speeds := PackedVector3Array()
	var scales := PackedFloat32Array()
	for i in count:
		var v := Vector3.FORWARD.rotated(Vector3.UP, 2.4*i) * rng.randf_range(1.6,6.7)
		v.y = rng.randf_range(.5,8.5)
		speeds.append(v)
		scales.append(rng.randf_range(.024,.094))
		batch.set_instance_color(i,PALETTES[flavour][i%3 if i%4 else i%5])
	var animate := func(t: float) -> void:
		for i in count:
			var v := speeds[i]
			var p := v*t - Vector3.UP * 10.*t*t
			p.y = maxf(.10-center_height,p.y)
			var s := scales[i]*(1.-smoothstep(lifetime*.4, lifetime,t))
			var basis := Basis.looking_at(v.normalized(),Vector3.UP)
			basis = basis * Basis(Vector3.RIGHT, t*6.) * Basis.from_scale(Vector3(s,s,s*(2.-t)))
			batch.set_instance_transform(i,Transform3D(basis,p))
	animate.call(0.)
	var tween := splash.create_tween()
	tween.tween_method(animate,0.,lifetime,lifetime)
	tween.tween_callback(splash.queue_free)
