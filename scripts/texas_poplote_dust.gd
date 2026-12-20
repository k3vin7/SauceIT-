extends Node3D

# A low skirt of loose soil and a handful of heavier clods. Sample both from
# the ambush clock so joining during the rise cannot restart the burst.
const LIFETIME := .72
const PUFFS := 16
const CLODS := 11

var dust: MultiMesh
var soil: MultiMesh


func _init() -> void:
	var puff := SphereMesh.new()
	puff.radius = 1.
	puff.height = 2.
	puff.radial_segments = 8
	puff.rings = 4
	dust = _batch(puff, PUFFS, true)
	soil = _batch(BoxMesh.new(), CLODS, false)


func _batch(mesh: PrimitiveMesh, count: int, translucent: bool) -> MultiMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.
	if translucent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.custom_aabb = AABB(Vector3(-2., -.25, -2.), Vector3(4., 1.2, 4.))
	var pieces := MultiMeshInstance3D.new()
	pieces.multimesh = batch
	pieces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pieces)
	return batch


func animate(seconds: float) -> void:
	for i in PUFFS:
		var angle := TAU * i / PUFFS + .18 * sin(i * 4.1)
		var size := .31 + .095 * cos(i * 2.34)
		var t := clampf((seconds - .016 * (i % 4)) / (.54 + .12 * sin(i * 1.8)), 0., 1.)
		var spread := 1. - (1. - t) ** 3
		var p := Vector3(cos(angle), 0., sin(angle)) * (.28 + (.87 + .19 * sin(i * 2.)) * spread)
		p.y = .045 + .21 * t + (.11 + .075 * sin(i * 1.4)) * sin(PI * t)
		var radius := size * (.39 + .75 * spread)
		var scale3 := Vector3(1.1, .59 + .17 * sin(i * 3.7), 1.) * radius
		var tint := Color("ad7145").lerp(Color("edc88a"), .18 * (i % 3) + .60 * t)
		tint.a = .54 * smoothstep(0., .1, t) * (1. - smoothstep(.18, 1., t))
		_place(dust, i, Transform3D(Basis.from_scale(scale3), p), tint)
	for i in CLODS:
		var angle := i * 2.39996 + .41
		var duration := .39 + .12 * cos(i * 3.8)
		var t := clampf((seconds - .022 * (i % 3)) / duration, 0., 1.)
		var p := Vector3(cos(angle), 0., sin(angle)) * (.36 + (1. + .28 * sin(i * 5.1)) * t)
		p.y = .035 + 9.1 * duration * duration * t * (1. - t)
		var size := (.099 + .043 * cos(i * 1.7)) * smoothstep(0., .09, t) * (1. - smoothstep(.8, 1., t))
		var spin := Basis.from_euler(Vector3(i + 6. * t, angle, t * 4.))
		var clod := spin * Basis.from_scale(Vector3(1., .65, .86) * size)
		_place(soil, i, Transform3D(clod, p), Color("86512e").lerp(Color("bf8551"), .25 * (i % 5)))


func _place(batch: MultiMesh, index: int, pose: Transform3D, tint: Color) -> void:
	batch.set_instance_transform(index, pose)
	batch.set_instance_color(index, tint)
