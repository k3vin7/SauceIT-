extends RefCounted

# Floor locations along the authored circuit. Outer groups come
# from the main paths and the separate service walks, in route order.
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
		Vector2(-619.98, -104.46), Vector2(-145.92, 228.76), Vector2(-140.08, 239.24),
	],
	[
		Vector2(-55.00, 11.00), Vector2(-55.00, -1.00), Vector2(-130.68, -100.94),
		Vector2(-119.32, -97.06), Vector2(-141.33, -185.75), Vector2(-142.73, -175.45),
		Vector2(-150.95, -181.81), Vector2(-217.70, -263.99), Vector2(-224.30, -274.01),
		Vector2(-237.81, -358.49), Vector2(-226.19, -361.51), Vector2(-248.55, -437.98),
		Vector2(-244.04, -428.62), Vector2(-254.41, -429.40), Vector2(-217.48, -483.64),
		Vector2(-228.52, -488.36), Vector2(-131.02, -464.54), Vector2(-122.98, -473.46),
		Vector2(-346.92, -180.24), Vector2(-338.00, -174.91), Vector2(-347.08, -169.85),
		Vector2(-73.10, -220.07), Vector2(-84.90, -217.93), Vector2(29.10, -221.07),
		Vector2(30.90, -232.93), Vector2(140.68, -218.77), Vector2(151.06, -219.23),
		Vector2(146.26, -210.01),
	],
	[
		Vector2(99.00, 145.00), Vector2(99.00, 133.00), Vector2(168.32, 154.06),
		Vector2(178.52, 152.05), Vector2(175.16, 161.89), Vector2(255.67, 123.25),
		Vector2(248.33, 132.75), Vector2(336.30, 141.01), Vector2(329.70, 130.99),
		Vector2(422.19, 148.51), Vector2(429.60, 141.22), Vector2(432.21, 151.28),
		Vector2(523.45, 147.02), Vector2(522.55, 158.98), Vector2(628.52, 155.36),
		Vector2(617.48, 150.64), Vector2(689.98, 138.46), Vector2(692.15, 128.29),
		Vector2(699.87, 135.25), Vector2(728.08, 186.76), Vector2(733.92, 197.24),
		Vector2(427.90, 63.93), Vector2(416.10, 66.07), Vector2(388.10, -63.07),
		Vector2(384.31, -72.74), Vector2(394.59, -71.19), Vector2(313.68, -144.77),
		Vector2(324.32, -139.23), Vector2(117.34, 242.86), Vector2(108.66, 251.14),
	],
	[
		Vector2(91.00, 27.00), Vector2(85.80, 18.00), Vector2(96.20, 18.00),
		Vector2(157.32, -74.94), Vector2(168.68, -71.06), Vector2(249.67, -175.75),
		Vector2(242.33, -166.25), Vector2(324.30, -256.99), Vector2(315.01, -261.64),
		Vector2(323.69, -267.37), Vector2(407.19, -304.49), Vector2(418.81, -307.51),
		Vector2(468.87, -382.49), Vector2(473.55, -371.02), Vector2(562.52, -428.64),
		Vector2(552.20, -427.40), Vector2(556.29, -436.96),
	],
]

# Baked service-side locations and yaw, grouped west, north, and east.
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
		[Vector2(-137.87, 226.61), -0.6069],
	],
	[
		[Vector2(-62.47, 10.03), 2.1632],
		[Vector2(-132.47, -93.97), 2.1632],
		[Vector2(-153.74, -178.87), 1.8100],
		[Vector2(-214.19, -274.88), -0.8584],
		[Vector2(-240.93, -358.92), 1.6911],
		[Vector2(-240.24, -434.07), -1.3389],
		[Vector2(-231.11, -489.90), 1.1221],
		[Vector2(-128.57, -460.14), 2.9663],
		[Vector2(-336.76, -169.66), -2.2066],
		[Vector2(-77.53, -210.12), -2.9771],
		[Vector2(29.34, -235.98), 0.0733],
		[Vector2(145.15, -207.04), 3.0470],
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
		[Vector2(425.42, 56.68), -0.3900],
		[Vector2(380.26, -66.85), 1.8123],
		[Vector2(325.50, -148.23), -0.8064],
		[Vector2(120.95, 251.21), -2.0578],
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
