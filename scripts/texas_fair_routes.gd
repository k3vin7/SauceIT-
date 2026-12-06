extends RefCounted

# Floor locations along the main paths and inside the mission districts.
const STANDING := [
	[
		Vector2(0.00, 351.00), Vector2(0.00, 339.00), Vector2(-5.68, 288.06),
		Vector2(4.52, 286.05), Vector2(1.16, 295.89), Vector2(3.67, 225.25),
		Vector2(-3.67, 234.75), Vector2(3.30, 175.01), Vector2(-3.30, 164.99),
	],
	[
		Vector2(-101.45, 145.13), Vector2(-110.20, 140.00), Vector2(-99.80, 140.00),
		Vector2(-186.68, 144.06), Vector2(-175.32, 147.94), Vector2(-258.33, 111.25),
		Vector2(-265.67, 120.75), Vector2(-329.70, 112.01), Vector2(-338.99, 107.36),
		Vector2(-330.31, 101.63), Vector2(-432.81, 51.51), Vector2(-421.19, 48.49),
		Vector2(-488.55, -66.98), Vector2(-489.45, -55.02), Vector2(-529.48, -90.64),
		Vector2(-539.80, -89.40), Vector2(-535.71, -98.96), Vector2(-628.02, -95.54),
		Vector2(-619.98, -104.46),
	],
	[
		Vector2(-49, 24), Vector2(-60, 29), Vector2(-78, -21), Vector2(-89, -18),
		Vector2(-111, -47), Vector2(-106, -56), Vector2(-155, -70),
		Vector2(-181, -88), Vector2(-188, -99), Vector2(-213, -135),
		Vector2(-223, -132), Vector2(-237.81, -233.49), Vector2(-226.19, -236.51),
		Vector2(-248.55, -312.98), Vector2(-244.04, -303.62), Vector2(-254.41, -304.40),
		Vector2(-217.48, -358.64), Vector2(-228.52, -363.36),
		Vector2(-131.02, -339.54), Vector2(-122.98, -348.46),
	],
	[
		Vector2(99.00, 145.00), Vector2(99.00, 133.00), Vector2(168.32, 154.06),
		Vector2(178.52, 152.05), Vector2(175.16, 161.89), Vector2(255.67, 123.25),
		Vector2(248.33, 132.75), Vector2(336.30, 141.01), Vector2(329.70, 130.99),
		Vector2(422.19, 148.51), Vector2(429.60, 141.22), Vector2(432.21, 151.28),
		Vector2(523.45, 147.02), Vector2(522.55, 158.98), Vector2(628.52, 155.36),
		Vector2(617.48, 150.64), Vector2(689.98, 138.46), Vector2(692.15, 128.29),
		Vector2(699.87, 135.25), Vector2(728.08, 186.76), Vector2(733.92, 197.24),
	],
	[
		Vector2(79, 42), Vector2(85, 48), Vector2(116, 7), Vector2(126, 8),
		Vector2(151, -22), Vector2(177, -32), Vector2(182, -42),
		Vector2(220, -60), Vector2(250, -77), Vector2(256, -88),
		Vector2(284, -102), Vector2(300, -126), Vector2(320, -150),
		Vector2(337, -183), Vector2(419, -232), Vector2(497.20, -282.40),
		Vector2(501.29, -291.96),
	],
]

# Service-side locations and yaw, grouped by the three original sauce rotations.
const REFILLS := [
	[
		[Vector2(-105.35, 134.01), 0.0395],
		[Vector2(-181.35, 137.01), 0.0395],
		[Vector2(-265.13, 124.44), 2.7869],
		[Vector2(-331.87, 98.07), -0.1261],
		[Vector2(-431.67, 57.70), 2.5965],
		[Vector2(-481.14, -65.39), -1.0614],
		[Vector2(-540.14, -85.61), 2.5338],
		[Vector2(-623.29, -108.97), -0.0785],
		[Vector2(-559, -91), 0.0],
	],
	[
		[Vector2(-49, 57), 2.03],
		[Vector2(-74, 2), 1.94],
		[Vector2(-106, -37), 1.25],
		[Vector2(-155, -59), 2.09],
		[Vector2(-208, -142), -0.54],
		[Vector2(-240.93, -233.92), 1.6911],
		[Vector2(-240.24, -309.07), -1.3389],
		[Vector2(-231.11, -364.90), 1.1221],
		[Vector2(-128.57, -335.14), 2.9663],
		[Vector2(77, 28), 0.79],
		[Vector2(204, -39), -2.04],
		[Vector2(319, -125), -0.86],
	],
	[
		[Vector2(100.99, 130.22), -0.2229],
		[Vector2(172.01, 164.78), 2.9187],
		[Vector2(248.96, 119.53), 0.3446],
		[Vector2(332.12, 144.96), 3.0431],
		[Vector2(429.04, 138.06), -0.1153],
		[Vector2(522.43, 161.98), 3.0785],
		[Vector2(623.00, 144.00), 0.0000],
		[Vector2(696.33, 142.69), -2.8801],
		[Vector2(738.59, 187.16), -1.0030],
		[Vector2(148, -34), 0.9],
		[Vector2(292, -112), 0.45],
		[Vector2(318, -173), 1.08],
		[Vector2(361, -167), -1.85],
	],
]

const SAUCE_SIGNS := ["MAYO REFILL", "MUSTARD REFILL", "KETCHUP REFILL"]
const CANVAS_COLORS := [Color("#398082"), Color("#c78632"), Color("#a54733")]
const OAK := Color("#966647")
const IRON := Color("#454848")
const CREAM := Color("#e9d7af")

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


static func build_refills(fair: Node3D, stations: Array[Dictionary]) -> void:
	var root := Node3D.new()
	root.name = "MissionRouteRefills"
	fair.add_child(root)
	for route in REFILLS.size():
		var stops: Array = REFILLS[route]
		for i in stops.size():
			var point: Vector2 = stops[i][0]
			var stand := Node3D.new()
			stand.name = "SauceStand_%d_%02d" % [route, i]
			stand.position = Vector3(point.x, .015, point.y)
			stand.rotation.y = stops[i][1]
			root.add_child(stand)
			var sauce := (i + route) % SAUCE_SIGNS.size()
			_build_stand(fair, stand, sauce)
			stations.append({
				"position": stand.to_global(Vector3(0.0, 1.26, 1.28)),
				"facing": stand.global_basis * Vector3.BACK,
				"service_half_width": 1.65,
				"sauce": sauce,
				"kiosk": false,
			})


static func _build_stand(fair: Node3D, stand: Node3D, sauce: int) -> void:
	var canvas: Color = CANVAS_COLORS[sauce]
	_solid(fair, stand, Vector3(0, .53, -.42), Vector3(3.58, 1.06, 1.63), OAK)
	_solid(fair, stand, Vector3(0, 1.14, .64), Vector3(3.95, .16, 1.28), CREAM)
	_box(stand, Vector3(0, .72, .401), Vector3(3.36, .45, .045), canvas.darkened(.24))
	_box(stand, Vector3(0, .44, .432), Vector3(3.42, .13, .06), OAK.darkened(.25))
	for slat in 9:
		_box(stand, Vector3((slat - 4) * .36, .72, .441), Vector3(.035, .45, .033), OAK)
	for x: float in [-1.74, 1.74]:
		for z: float in [-.94, .68]:
			_solid(fair, stand, Vector3(x, 1.63, z), Vector3(.11, 3.26, .11), IRON)
	_solid(fair, stand, Vector3(0, 3.19, -.03), Vector3(4.10, .16, 2.67), CREAM)
	for stripe in 8:
		var x := (stripe - 3.5) * .51
		var tone := canvas if stripe % 2 == 0 else CREAM
		_box(stand, Vector3(x, 3.277, -.03), Vector3(.51, .028, 2.66), tone)
		_box(stand, Vector3(x, 3.10, 1.32), Vector3(.51, .25, .045), tone)
	_box(stand, Vector3(0, 2.77, 1.09), Vector3(2.56, .49, .11), canvas.darkened(.41))
	var sign: Label3D = fair._add_sign(SAUCE_SIGNS[sauce], stand.to_global(Vector3(0, 2.77, 1.155)),
		.29, stand.global_rotation_degrees.y)
	sign.visibility_range_end = 85.0
	sign.reparent(stand)
	for i in 3:
		var at := Vector3(.65 + i * .31, 1.43, .62 + (i % 2) * .22)
		var bottle_color := canvas.lerp(Color("#fff6df"), i * .16)
		var shell := CylinderMesh.new()
		shell.top_radius = .084
		shell.bottom_radius = .102
		shell.height = .40
		shell.radial_segments = 9
		shell.rings = 1
		shell.material = _finish(bottle_color)
		_mount(stand, shell, at)
		_box(stand, at + Vector3.UP * .224, Vector3(.10, .078, .10), CREAM)
	_box(stand, Vector3(-1.07, 1.34, .69), Vector3(.63, .24, .57), OAK.darkened(.07))
	_box(stand, Vector3(-1.02, 1.49, .69), Vector3(.52, .085, .50), CREAM.darkened(.12))


static func _solid(fair: Node3D, stand: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	_box(stand, at, size, tint)
	fair._add_paint_target(stand, at, size, 0.0, true)


static func _box(stand: Node3D, at: Vector3, size: Vector3, tint: Color) -> void:
	var key := [size, tint]
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = _finish(tint)
		_meshes[key] = mesh
	_mount(stand, _meshes[key], at)


static func _mount(stand: Node3D, mesh: Mesh, at: Vector3) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	piece.visibility_range_end = 150.0
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(piece)


static func _finish(tint: Color) -> StandardMaterial3D:
	if not _materials.has(tint):
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.roughness = .91
		_materials[tint] = material
	return _materials[tint]
