extends Node3D

const FLIGHT_SITES := [
	Vector3(24.0, 1.20, 427.0), Vector3(28.0, 1.35, 421.7),
	Vector3(30.8, 1.46, 428.0), Vector3(40.0, 1.54, 429.0),
	Vector3(50.0, 1.73, 415.0), Vector3(62.0, 1.84, 406.0),
	Vector3(29.0, 1.40, 453.0), Vector3(36.0, 1.36, 375.0),
	Vector3(57.0, 1.65, 352.0), Vector3(39.5, 1.41, 289.0),
]
const WING_COLORS := [Color("#e49b48"), Color("#82a9cb"), Color("#ece0ad")]
const WING_EDGE := Color("#352a29")
const SPOT := Color("#f5e4bd")
const DRAW_DISTANCE := 46.0
const UPDATE_DISTANCE_SQUARED := (DRAW_DISTANCE + 4.0) ** 2

class Butterfly:
	var body: Node3D
	var left: Node3D
	var right: Node3D
	var center: Vector3
	var phase: float
	var pace: float

var _butterflies: Array[Butterfly] = []
var _time := 0.0


func _ready() -> void:
	var wings: Array[ArrayMesh] = []
	for color in WING_COLORS:
		wings.append(_build_wing(color))
	var body_mesh := SphereMesh.new()
	body_mesh.radial_segments = 6
	body_mesh.rings = 3
	var shell := StandardMaterial3D.new()
	shell.albedo_color = WING_EDGE
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mesh.material = shell
	for side: float in [-1.0, 1.0]:
		for index in FLIGHT_SITES.size():
			var site: Vector3 = FLIGHT_SITES[index]
			var animal := Butterfly.new()
			animal.body = Node3D.new()
			animal.body.name = "Butterfly%d" % _butterflies.size()
			add_child(animal.body)
			animal.center = Vector3(side * site.x, site.y, site.z + (1.3 if side < 0.0 else 0.0))
			animal.phase = index * 1.93 + side * 0.54
			animal.pace = 0.76 + float(index % 4) * 0.11
			animal.body.scale = Vector3.ONE * (0.81 + float(index % 3) * 0.13)
			var abdomen := _mesh_part(animal.body, body_mesh)
			abdomen.scale = Vector3(0.028, 0.027, 0.167)
			var head := _mesh_part(animal.body, body_mesh)
			head.position.z = -0.083
			head.scale = Vector3.ONE * 0.034
			animal.left = Node3D.new()
			animal.right = Node3D.new()
			animal.body.add_child(animal.left)
			animal.body.add_child(animal.right)
			var wing := wings[index % wings.size()]
			_mesh_part(animal.left, wing).scale.x = -1.0
			_mesh_part(animal.right, wing)
			_butterflies.append(animal)
	_process(0.0)


func _mesh_part(parent: Node3D, shape: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visibility_range_end = DRAW_DISTANCE
	parent.add_child(part)
	return part


func _process(delta: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	var eye := to_local(camera.global_position) if camera != null else Vector3.INF
	for animal in _butterflies:
		# The flight stays within 3 m of its centre. Advance the shared clock
		# even offscreen, then resume on the current phase when approached.
		if camera != null and eye.distance_squared_to(animal.center) > UPDATE_DISTANCE_SQUARED:
			continue
		var t := _time * animal.pace + animal.phase
		var radius := 1.45 + 0.26 * sin(t * 0.37)
		var x := radius * (sin(t) + 0.19 * sin(t * 2.3))
		var z := 1.75 * (sin(t * 0.77 + 1.2) + 0.16 * cos(t * 2.4))
		var y := 0.39 * sin(t * 1.81) + 0.12 * sin(t * 5.1)
		animal.body.position = animal.center + Vector3(x, y, z)
		var facing_x := radius * (cos(t) + 0.437 * cos(t * 2.3))
		var facing_z := 1.75 * (0.77 * cos(t * 0.77 + 1.2) - 0.384 * sin(t * 2.4))
		animal.body.rotation = Vector3(y * 0.17, atan2(-facing_x, -facing_z), sin(t * 2.1) * 0.17)
		var flutter := 0.28 + 0.89 * sin(_time * TAU * (6.5 + animal.pace) + animal.phase * 3.2)
		animal.left.rotation.z = -flutter
		animal.right.rotation.z = flutter


func _build_wing(color: Color) -> ArrayMesh:
	var outline := StandardMaterial3D.new()
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.vertex_color_use_as_albedo = true
	outline.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	shape.set_material(outline)
	var fore := PackedVector2Array([
		Vector2(0.005,-0.035), Vector2(0.073,-0.118), Vector2(0.169,-0.171),
		Vector2(0.220,-0.146), Vector2(0.211,-0.094), Vector2(0.160,-0.038),
		Vector2(0.072,-0.004), Vector2(0.029,0.019),
	])
	var hind := PackedVector2Array([
		Vector2(0.008,0.003), Vector2(0.071,-0.018), Vector2(0.151,-0.008),
		Vector2(0.181,0.061), Vector2(0.137,0.114), Vector2(0.072,0.125),
		Vector2(0.030,0.085),
	])
	_wing_lobe(shape, fore, Vector2(0.119, -0.079), color)
	_wing_lobe(shape, hind, Vector2(0.090, 0.048), color.darkened(0.12))
	for spot: Vector3 in [
		Vector3(0.195, -0.135, 0.010), Vector3(0.183, -0.110, 0.008),
		Vector3(0.157, 0.067, 0.009), Vector3(0.133, 0.093, 0.008),
	]:
		var point := Vector2(spot.x, spot.y)
		var vertices := PackedVector2Array()
		for i in 5:
			vertices.append(point + Vector2.from_angle(float(i) * TAU / 5.0) * spot.z)
		var marking := WING_EDGE if color.r > 0.90 else SPOT
		_fan(shape, vertices, point, 0.0028, marking, marking)
		_fan(shape, vertices, point, -0.0028, marking, marking)
	return shape.commit()


func _wing_lobe(shape: SurfaceTool, outer: PackedVector2Array, center: Vector2, color: Color) -> void:
	_fan(shape, outer, center, 0.0, WING_EDGE, WING_EDGE)
	var inner := PackedVector2Array()
	for vertex in outer:
		inner.append(center.lerp(vertex, 0.82))
	_fan(shape, inner, center, 0.0017, color, color.lightened(0.09))
	_fan(shape, inner, center, -0.0017, color.darkened(0.10), color)


func _fan(shape: SurfaceTool, points: PackedVector2Array, center: Vector2, height: float,
		color: Color, accent: Color) -> void:
	for index in points.size():
		var a := points[index]
		var b := points[(index + 1) % points.size()]
		shape.set_color(accent if index % 3 == 1 else color)
		shape.add_vertex(Vector3(center.x, height, center.y))
		shape.set_color(color)
		shape.add_vertex(Vector3(a.x, height, a.y))
		shape.add_vertex(Vector3(b.x, height, b.y))
