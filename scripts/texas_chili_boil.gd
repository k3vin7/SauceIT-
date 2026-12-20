extends MultiMeshInstance3D

const HEAT := preload("res://assets/enemies/Stage3_Hiccup/boiling_chili.gdshader")
const TEXAS_RED := preload("res://assets/enemies/Stage3_Hiccup/TexasRed.res")
const SIZZLE := preload("res://assets/audio/combat/chili_sizzle.wav")
const AUDIBLE_DISTANCE := 8.0
const VENTS := 9

var sizzle: AudioStreamPlayer3D
var _sauce: ShaderMaterial


func start(piece: MeshInstance3D, at: Vector3, elapsed: float) -> void:
	global_position = at
	rotation.y = piece.rotation.y
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sauce = ShaderMaterial.new()
	_sauce.shader = HEAT
	_sauce.set_shader_parameter("texas_red", TEXAS_RED)
	piece.material_override = _sauce
	var bubble := SphereMesh.new()
	bubble.radius = 1.
	bubble.height = 2.
	bubble.radial_segments = 10
	bubble.rings = 5
	var skin := ShaderMaterial.new()
	skin.shader = HEAT
	skin.set_shader_parameter("bubble", true)
	bubble.material = skin
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = bubble
	# Each vent has a growing dome and two drops. Reuse them for every pop.
	multimesh.instance_count = VENTS * 3
	multimesh.custom_aabb = AABB(Vector3(-1.4, -.2, -1.4), Vector3(2.8, 1.6, 2.8))

	sizzle = AudioStreamPlayer3D.new()
	sizzle.name = "ChiliSizzle"
	sizzle.stream = SIZZLE
	sizzle.bus = &"SFX"
	sizzle.unit_size = 2.2
	sizzle.max_distance = AUDIBLE_DISTANCE
	sizzle.volume_db = -7.
	sizzle.max_db = -4.
	sizzle.position.y = .12
	add_child(sizzle)
	# A late join uses the remaining part of the hiss.
	sizzle.play(elapsed)
	reset_physics_interpolation()


func animate(seconds: float, heat: float) -> void:
	_sauce.set_shader_parameter("seconds", seconds)
	_sauce.set_shader_parameter("heat", heat)
	for i in VENTS:
		var angle := i * 2.39996
		var axis := Vector3(cos(angle), 0., sin(angle))
		var size := .116 + .075 * fposmod(i * .634 + .72, 1.)
		var period := .76 + .41 * fposmod(.38 + i * .73, 1.)
		var cycle := seconds / period + i * .413
		var phase := fposmod(cycle, 1.)
		var at := axis * (.4 + .51 * fposmod(i * .32 + .23, 1.))
		at.y = .11 - .042 * at.length_squared()
		var swell := smoothstep(0., .6, phase)
		var dome := size * heat * swell * (1. - smoothstep(.6, .69, phase))
		_place(i * 3, at, dome, .58 + .68 * swell)
		# Launch once per pop. Derive positions from impact age, including for
		# clients first seeing a partly cooled puddle.
		var dt := fposmod(phase - .61, 1.) * period
		for j in 2:
			var jump := 2.25 + .7 * sin(i * 4.5 + j * 2.2 + floorf(cycle - .61))
			var lift := dt * (jump - 4.905 * dt)
			var bead := size * (.29 if j == 0 else .185) * heat
			if seconds < dt or lift < 0.:
				bead = 0.
			var side := axis.cross(Vector3.UP) * (.62 if j == 0 else -.42)
			var pos := at + side * dt + Vector3.UP * (maxf(lift, 0.) + dome)
			_place(i * 3 + j + 1, pos, bead, 1. + absf(jump - 9.81 * dt) * .18)


func _place(index: int, at: Vector3, radius: float, stretch: float) -> void:
	var scale3 := Vector3(1., stretch, 1.) * maxf(.0001, radius)
	multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(scale3), at))
