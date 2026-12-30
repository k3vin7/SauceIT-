extends Node3D
## The pivot, rim and liner follow Stage3_WaterPlant_build.py::bucket_and_arch.
## Built once. Each vertex represents a parcel emitted by the rotating rim.
const Wet := preload("res://assets/props/Stage3_WaterPlant/bucket_spill.gdshader")
const Spray := preload("res://scripts/water_spray.gd")
const PIVOT_Y := 5.17
const CYCLE := 7.0
const START := CYCLE - 1.48
const BOUNDS := AABB(Vector3(-3.8, -.2, -2.3), Vector3(7.6, 7.6, 8.2))

var _level: MeshInstance3D
var _sheet: MeshInstance3D
var _drops: MultiMeshInstance3D
var _foam: MeshInstance3D
var _inlet: MeshInstance3D
var _pail: Node3D
var _pool_y: float
var _fill_mat: ShaderMaterial
var _sheet_mat: ShaderMaterial
var _drops_mat: ShaderMaterial
var _foam_mat: ShaderMaterial
var _last_inlet := -INF


func _plane(columns: int, rows: int, material: ShaderMaterial) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.subdivide_width = columns - 1
	plane.subdivide_depth = rows - 1
	var view := MeshInstance3D.new()
	view.mesh = plane
	view.custom_aabb = BOUNDS
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


func _water(part: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Wet
	mat.set_shader_parameter("part", part)
	mat.set_shader_parameter("waterline", _pool_y)
	mat.render_priority = part + 1
	return mat


func build(pail: Node3D, inlet: MeshInstance3D, pool_y: float) -> void:
	name = "TippingBucketWater"
	_pail = pail
	_inlet = inlet
	_pool_y = pool_y
	_fill_mat = _water(0)
	_sheet_mat = _water(1)
	_drops_mat = _water(2)
	_level = _plane(1, 1, _fill_mat)
	_sheet = _plane(40, 40, _sheet_mat)
	_foam_mat = ShaderMaterial.new()
	_foam_mat.shader = Spray.IMPACT
	_foam = _plane(1, 1, _foam_mat)
	_foam.custom_aabb = AABB()
	_foam.position.y = _pool_y + .022
	var droplet := SphereMesh.new()
	droplet.radius = 1.
	droplet.height = 2.
	droplet.radial_segments = 5
	droplet.rings = 2
	var spray := MultiMesh.new()
	spray.transform_format = MultiMesh.TRANSFORM_3D
	spray.mesh = droplet
	spray.instance_count = 288
	for i in spray.instance_count:
		spray.set_instance_transform(i, Transform3D.IDENTITY)
	spray.custom_aabb = BOUNDS
	_drops = MultiMeshInstance3D.new()
	_drops.multimesh = spray
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.material_override = _drops_mat
	add_child(_drops)
	present(START)


static func angle(t: float) -> float:
	# Slow overbalance, rapid spill, recoil against the stop and a damped return.
	return .19 * smoothstep(0., .61, t) + 1.76 * smoothstep(.48, 1.67, t) \
		- .10 * smoothstep(1.67, 1.93, t) - 1.94 * smoothstep(2.04, 3.34, t) \
		+ .124 * smoothstep(3.34, 3.75, t) - .034 * smoothstep(3.75, 4.24, t)


func present(t: float) -> void:
	var tilt := angle(t)
	_pail.rotation.x = tilt
	_inlet.visible = t < .33 or t > 3.13
	_level.visible = t < 2.02 or t > 3.26
	if _level.visible:
		var level := -.982 + 1.985 * clampf((t - 3.26) / (CYCLE - 3.26), 0., 1.)
		if t < 2.02:
			var overflow := 1.17 * cos(tilt) - 1.46 * sin(tilt)
			level = minf(1.003, overflow + .85 * smoothstep(.38, 1.06, t) * (1. - smoothstep(1.45, 2.20, t)))
		_fill_mat.set_shader_parameter("level", level)
		_fill_mat.set_shader_parameter("tilt", tilt)
		_fill_mat.set_shader_parameter("phase", t)
		if _inlet.visible and absf(level - _last_inlet) > .06:
			_last_inlet = level
			Spray.aim(_inlet, Vector3(0., 7.28, 0.), Vector3.UP * (PIVOT_Y + level - .09), .026)
	_sheet.visible = t > .38 and t < 3.16
	if _sheet.visible:
		_sheet_mat.set_shader_parameter("phase", t)
	_drops.visible = t > .54 and t < 3.54
	if _drops.visible:
		_drops_mat.set_shader_parameter("phase", t)
	# First dribbles reach the pool after a fall. The impact sweeps back
	# beneath the emptying rim before the foam disperses.
	_foam.visible = t > 1.35 and t < 3.57
	if _foam.visible:
		var rush := smoothstep(1.35, 1.78, t) * (1. - smoothstep(2.44, 3.57, t))
		_foam.position.z = 2.08 + 1.24 * smoothstep(1.35, 1.75, t) - 2.25 * smoothstep(1.75, 2.8, t)
		_foam.scale = Vector3(.7 + 2.26 * rush, 1., .56 + 1.47 * rush)
		_foam_mat.set_shader_parameter("strength", rush)
