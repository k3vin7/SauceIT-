extends RefCounted

# Keep the original donuts first in the replicated roster.
const STANDING := [
	[Vector2(-3.30, 164.99)],
	[Vector2(-164.99, 132.36), Vector2(-271, 59)],
	[Vector2(-89, -18), Vector2(-150, -133)],
	[Vector2(96, 133), Vector2(235, 205), Vector2(272, 86)],
	[Vector2(151, -22), Vector2(284, -102), Vector2(501.29, -291.96)],
]

# Along the main walkways, outside the shelter and travel portals.
const BURGERS := [
	[Vector2(-4, 215), Vector2(-15, 179)],
	[Vector2(-101.45, 145.13), Vector2(-210, 126), Vector2(-284, -7)],
	[Vector2(-49, 24), Vector2(-155, -70), Vector2(-178, -174)],
	[Vector2(125, 184), Vector2(187, 246), Vector2(291, 179)],
	[Vector2(116, 7), Vector2(220, -60), Vector2(320, -150), Vector2(497.20, -282.40)],
]

# One ranged guard on each approach, clear of the portals and refill counters.
const CHILI_DOGS := [
	[Vector2(4, 257)],
	[Vector2(-183, 141)],
	[Vector2(-127, -92)],
	[Vector2(179, 229)],
	[Vector2(251, -85)],
]

# The first tip is four metres past the entrance arch. The side missions
# each have a separate ambush on the return shortcut after the shutter.
const POPLOTES := [
	[Vector2(0, 295), Vector2(-1, 266), Vector2(0, 232), Vector2(13, 192)],
	[Vector2(-118, 130), Vector2(-187, 135), Vector2(-241, 98), Vector2(-158, 66)],
	[Vector2(-70, 11), Vector2(-115, -64), Vector2(-166, -155), Vector2(-119, -108)],
	[Vector2(111, 141), Vector2(197, 226), Vector2(253, 172.5), Vector2(218, 65)],
	[Vector2(83, 23), Vector2(185, -42), Vector2(303, -125), Vector2(337, -182)],
]

# Closer-range guards on the bends and opposite sides of the lanes. Each
# district gets a second roll flavour alongside its regular vendor waves.
const STREET_MIX := [
	{ "burger": Vector2(-5, 282), "roll": Vector2(7, 245), "chili": Vector2(9, 158) },
	{ "burger": Vector2(-139, 139), "roll": Vector2(-221, 4), "chili": Vector2(-266, 42) },
	{ "burger": Vector2(-145, -168), "roll": Vector2(-119, -148), "chili": Vector2(-83, -9) },
	{ "burger": Vector2(205, 225), "roll": Vector2(267, 138), "chili": Vector2(151, 65) },
	{ "burger": Vector2(133, -10), "roll": Vector2(267, -92), "chili": Vector2(483, -283) },
]

# Service-side locations and yaw, grouped by the three original sauce rotations.
# Supply a window on the shortened routes where permanent kiosks alone
# would put the encounter beyond the enemies' targeting range.
const SPAWN_WINDOW := Vector3(0.0, 1.44, 0.85)
const REFILLS := [
	[
		[Vector2(-105.35, 138.01), -3.0876],
		[Vector2(-157.87, 123.07), -0.1261, SPAWN_WINDOW],
		[Vector2(-207, 140), -3.05, SPAWN_WINDOW],
		[Vector2(-277, 62), 1.72, SPAWN_WINDOW],
		[Vector2(-279, 14), 1.47, SPAWN_WINDOW],
		[Vector2(-293, -30), 1.14, SPAWN_WINDOW],
	],
	[
		[Vector2(-52, 39), 2.68],
		[Vector2(-82, 5), 1.94],
		[Vector2(-155, -59), 2.09],
		[Vector2(-171, -126), 1.57],
		[Vector2(-152, -148), -1.57],
		[Vector2(-144, -199), 0.0],
		[Vector2(77, 28), 0.79],
		[Vector2(204, -39), -2.04],
		[Vector2(319, -133), -0.86],
	],
	[
		[Vector2(106.99, 131.22), -0.2229],
		[Vector2(144, 183), -1.5708],
		[Vector2(152, 245), 3.1416],
		[Vector2(235, 218), -1.5708],
		[Vector2(276.43, 161.98), -1.57],
		[Vector2(264, 86), 2.52, SPAWN_WINDOW],
		[Vector2(148, -34), 0.9],
		[Vector2(292, -112), 0.45],
		[Vector2(318, -173), 1.08],
		[Vector2(361, -167), -1.85],
	],
]

const BARS := preload("res://maps/texas_fair/sauce_bars.tscn")
const RACK := preload("res://assets/props/Stage3_SauceRack/Stage3_SauceRack.res")
const PUMPS := preload("res://assets/props/Stage3_SaucePumps/Stage3_SaucePumps.res")
const LETTERS := preload("res://scripts/world_sign.gd")
const FLAVOURS := ["1  MAYO", "2  MUSTARD", "3  KETCHUP"]
const CANVAS_COLORS := [Color("#398082"), Color("#c78632"), Color("#a54733")]
const OAK := Color("#966647")
const IRON := Color("#454848")
const CREAM := Color("#e9d7af")

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


static func build_refills(fair: Node3D, stations: Array[Dictionary]) -> void:
	var root := BARS.instantiate()
	fair.add_child(root)
	for stand: MeshInstance3D in root.get_children():
		_add_bar(fair, stand, stations)
	for route in REFILLS.size():
		var stops: Array = REFILLS[route]
		for i in stops.size():
			var point: Vector2 = stops[i][0]
			var window: bool = stops[i].size() > 2
			var stand := Node3D.new() if window else MeshInstance3D.new()
			stand.name = "SauceStand_%d_%02d" % [route, i]
			stand.position = Vector3(point.x, .015, point.y)
			stand.rotation.y = stops[i][1]
			root.add_child(stand)
			if not window:
				stand.mesh = RACK if (i + route) % 2 == 0 else PUMPS
				_add_bar(fair, stand, stations)
				continue
			# Leave the serving hatch unobstructed for vendor encounters.
			_build_stand(fair, stand, (i + route) % CANVAS_COLORS.size())
			var station := _counter(stand)
			station["vendor_type"] = &"stall"
			station["spawn_window"] = stand.to_global(stops[i][2])
			stations.append(station)


static func _counter(stand: Node3D) -> Dictionary:
	return {
		"position": stand.to_global(Vector3(0, 1.26, 1.28)),
		"facing": stand.global_basis * Vector3.BACK,
		"service_half_width": 1.65,
		"kiosk": false,
	}


static func _add_bar(fair: Node3D, stand: MeshInstance3D, stations: Array[Dictionary]) -> void:
	var station := _counter(stand)
	station["choice"] = true
	stations.append(station)
	stand.visibility_range_end = 150.0
	stand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rack := stand.mesh == RACK
	var title := LETTERS.mount(stand, "SAUCE BAR", Vector3(0, 2.8, 1.464), Vector2(2.18, .48))
	title.visibility_range_end = 62
	var panel := LETTERS.mount(stand, "SELF SERVICE", Vector3(0, .67, .552), Vector2(2.3, .32))
	panel.visibility_range_end = 28
	for i in FLAVOURS.size():
		var tag := Vector3((i - 1) * .76, 2.0 if rack else 1.665, .931 if rack else .891)
		var label := LETTERS.mount(stand, FLAVOURS[i], tag, Vector2(.417, .115))
		label.visibility_range_end = 12.0
	fair._add_paint_target(stand, Vector3(0, .53, -.42), Vector3(3.58, 1.06, 1.63), 0.0, true)
	fair._add_paint_target(stand, Vector3(0, 1.14, .64), Vector3(3.95, .16, 1.28), 0.0, true)
	for x: float in [-1.74, 1.74]:
		for z: float in [-.94, .68]:
			fair._add_paint_target(stand, Vector3(x, 1.60, z), Vector3(.11, 3.20, .11), 0.0, true)
	fair._add_paint_target(stand, Vector3(0, 3.19, -.03), Vector3(4.10, .16, 2.67), 0.0, true)
	for x: float in [-.76, 0.0, .76]:
		var center := Vector3(x, 1.986 if rack else 1.657, .64 if rack else .56)
		var size := Vector3(.50, .42, .51) if rack else Vector3(.55, .62, .55)
		fair._add_paint_target(stand, center, size, 0.0, true)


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
	var sign: Label3D = fair._add_sign("FAIR FOOD", stand.to_global(Vector3(0, 2.77, 1.155)),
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
