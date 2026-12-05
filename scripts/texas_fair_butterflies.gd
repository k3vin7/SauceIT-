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
const CELL_SIZE := 24.0
const VISIBLE_CAPACITY := 192

var meadow_sites: PackedVector3Array
var _cells: Dictionary[Vector2i, Array] = {}
var _flights: Array[Vector3] = []
var _wings: Array[MultiMesh] = []
var _bodies: MultiMesh
var _focus := Vector2i.MAX
var _time := 0.0


func _ready() -> void:
	for color in WING_COLORS:
		_wings.append(_make_batch(_build_wing(color), VISIBLE_CAPACITY * 2))
	var body_mesh := SphereMesh.new()
	body_mesh.radial_segments = 6
	body_mesh.rings = 3
	var shell := StandardMaterial3D.new()
	shell.albedo_color = WING_EDGE
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mesh.material = shell
	_bodies = _make_batch(body_mesh, VISIBLE_CAPACITY)
	for side: float in [-1.0, 1.0]:
		for site: Vector3 in FLIGHT_SITES:
			_add_flight(Vector3(side * site.x, site.y, site.z + (1.3 if side < 0.0 else 0.0)))
	for site in meadow_sites:
		for i in 4:
			var angle := i * 2.4 + site.x
			_add_flight(site + Vector3(cos(angle) * 1.5, 1.14 + i * 0.19, sin(angle) * 1.5))


func _make_batch(mesh: Mesh, capacity: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(Vector3(-930, -2, -670), Vector3(1910, 12, 1340))
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return batch


func _cell_at(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.z / CELL_SIZE))


func _add_flight(point: Vector3) -> void:
	var cell := _cell_at(point)
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append(point)


func _process(delta: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_bodies.visible_instance_count = 0
		for wings in _wings:
			wings.visible_instance_count = 0
		return
	var eye := to_local(camera.global_position)
	var focus := _cell_at(eye)
	if focus != _focus:
		_focus = focus
		_flights.clear()
		for x in range(focus.x - 3, focus.x + 4):
			for z in range(focus.y - 3, focus.y + 4):
				_flights.append_array(_cells.get(Vector2i(x, z), []))
	var counts := Vector3i.ZERO
	var bodies := 0
	for center in _flights:
		var distance := eye.distance_squared_to(center)
		if distance >= DRAW_DISTANCE * DRAW_DISTANCE:
			continue
		var variant := posmod(hash(center), _wings.size())
		var phase := center.x * 0.271 + center.z * 0.423
		var pace := 0.88 + 0.16 * sin(phase)
		var t := _time * pace + phase
		var radius := 1.45 + 0.26 * sin(t * 0.37)
		var x := radius * (sin(t) + 0.19 * sin(t * 2.3))
		var z := 1.75 * (sin(t * 0.77 + 1.2) + 0.16 * cos(t * 2.4))
		var y := 0.39 * sin(t * 1.81) + 0.12 * sin(t * 5.1)
		var dx := radius * (cos(t) + 0.437 * cos(t * 2.3))
		var dz := 1.75 * (0.77 * cos(t * 0.77 + 1.2) - 0.384 * sin(t * 2.4))
		var heading := Vector3(y * 0.17, atan2(-dx, -dz), sin(t * 2.1) * 0.17)
		var scale := (1.1 + 0.25 * sin(phase)) * (1.0 - smoothstep(37.0, DRAW_DISTANCE, sqrt(distance)))
		var pose := Transform3D(Basis.from_euler(heading).scaled(Vector3.ONE * scale), center + Vector3(x, y, z))
		var flap := 0.28 + 0.89 * sin(_time * TAU * (6.5 + pace) + phase * 3.2)
		var wings := _wings[variant]
		var slot := counts[variant] * 2
		wings.set_instance_transform(slot, pose * Transform3D(Basis(Vector3.BACK, flap), Vector3.ZERO))
		var left := Basis(Vector3.BACK, -flap) * Basis.from_scale(Vector3(-1, 1, 1))
		wings.set_instance_transform(slot + 1, pose * Transform3D(left, Vector3.ZERO))
		counts[variant] += 1
		_bodies.set_instance_transform(bodies, pose.scaled_local(Vector3(0.028, 0.027, 0.17)))
		bodies += 1
		if bodies == VISIBLE_CAPACITY:
			break
	for variant in _wings.size():
		_wings[variant].visible_instance_count = counts[variant] * 2
	_bodies.visible_instance_count = bodies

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
