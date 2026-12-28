extends RefCounted

# Keep the original donuts first in the replicated roster.
const STANDING := [
	[Vector2(-3.30, 164.99)],
	[Vector2(-65, 150)],
	# The stockyard has more ground to hold (2026-12-29): the pig's aisle
	# and the west side of the generator plaza each get a roll too.
	[Vector2(-49, 57), Vector2(-65.3, 52), Vector2(-60.5, 29)],
	[Vector2(100, 144)],
	[Vector2(30, 60)],
]

# Along the main walkways, outside the shelter and travel portals.
const BURGERS := [
	[Vector2(-4, 215), Vector2(-15, 179)],
	[],
	[Vector2(-34, 87), Vector2(-65.3, 74), Vector2(-47, 50), Vector2(-17, 50), Vector2(-20, 27)],
	[Vector2(85, 153)],
	[Vector2(22, 72), Vector2(57, 25)],
]

# Extra ranged guards on the two longer walks.
const CHILI_DOGS := [
	[Vector2(4, 257)],
	[],
	[Vector2(-14, 33)],
	[],
	[Vector2(39, 53)],
]

# The first tip is four metres past the entrance arch. Keep all three
# return shortcuts free of buried corn and its lingering minefields.
const POPLOTES := [
	[Vector2(0, 295), Vector2(-1, 266), Vector2(0, 232), Vector2(13, 192)],
	[Vector2(-46, 134)],
	[Vector2(-49, 72)],
	[Vector2(58, 148), Vector2(96, 155)],
	[Vector2(16, 81.5), Vector2(48, 35)],
]

# Closer-range guards on the bends and opposite sides of the lanes. Each
# district gets a second roll flavour alongside its regular vendor waves.
const STREET_MIX := [
	{ "burger": Vector2(-5, 282), "roll": Vector2(7, 245), "chili": Vector2(5, 156) },
	{ "burger": Vector2(-53, 144), "roll": Vector2(-93, 152), "chili": Vector2(-105, 132) },
	{ "burger": Vector2(-49, 42), "roll": Vector2(-35, 38), "chili": Vector2(-56, 33) },
	{ "burger": Vector2(104, 130), "roll": Vector2(49, 137), "chili": Vector2(66, 157) },
	{ "burger": Vector2(77, 5), "roll": Vector2(65, 8), "chili": Vector2(85, 11) },
]

# Sector 1 to 4, in deterministic network order. A window serves a single
# sauce and a one-time encounter. Choice bars have no ambush. A fourth value
# ranks the window in one shuffled order of the three sauces, so ranked
# windows never repeat a sauce. The livestock street offers two of them;
# the third waits past the hall, beside the way to the pig.
const SPAWN_WINDOW := Vector3(0.0, 1.44, 0.85)
const REFILLS := [
	[
		[Vector2(-81, 156), PI, SPAWN_WINDOW],
	],
	[
		[Vector2(-33.6, 51.2), PI / 2.0, SPAWN_WINDOW, 0],
		[Vector2(-10.8, 63.2), -PI / 2.0, SPAWN_WINDOW, 1],
		[Vector2(-55, 53), PI / 2.0, SPAWN_WINDOW],
		[Vector2(-61.8, 37.5), PI / 2.0, SPAWN_WINDOW, 2],
	],
	[
		[Vector2(79, 161), PI, SPAWN_WINDOW],
		[Vector2(115, 119), -PI / 2.0],
	],
	[
		[Vector2(30, 77), -PI / 2.0, SPAWN_WINDOW],
		[Vector2(10, 76), PI / 2.0],
		[Vector2(47, 24), PI / 2.0, SPAWN_WINDOW],
		[Vector2(78, 25), PI],
	],
]

# Food stalls with a serving hatch but no sauce, per sector 1 to 4. Their
# vendors still answer the route anchors beside them.
const FOOD_STALLS := [
	[],
	[
		[Vector2(-33.6, 46.6), PI / 2.0, "콘도그"],
		[Vector2(-33.6, 63.4), PI / 2.0, "박람회 버거"],
		[Vector2(-33.6, 68.4), PI / 2.0, "솥 팝콘"],
		[Vector2(-10.8, 51.6), -PI / 2.0, "핫도그"],
		[Vector2(-10.8, 57.4), -PI / 2.0, "피클 튀김"],
		[Vector2(-10.8, 69.0), -PI / 2.0, "퍼널 케이크"],
		[Vector2(-48, 90), PI, "오레오 튀김"],
	],
	[],
	[],
]

const BARS := preload("res://maps/texas_fair/sauce_bars.tscn")
const RACK := preload("res://assets/props/Stage3_SauceRack/Stage3_SauceRack.res")
const PUMPS := preload("res://assets/props/Stage3_SaucePumps/Stage3_SaucePumps.res")
const LETTERS := preload("res://scripts/world_sign.gd")
const FLAVOURS := ["1  마요네즈", "2  머스타드", "3  케찹"]
const CANVAS_COLORS := [Color("#398082"), Color("#c78632"), Color("#a54733")]
const OAK := Color("#966647")
const IRON := Color("#454848")
const CREAM := Color("#e9d7af")

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}


static func build_refills(fair: Node3D, stations: Array[Dictionary], windows: Array[Dictionary] = []) -> void:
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
				_add_bar(fair, stand, stations, route + 1)
				continue
			# Leave the serving hatch unobstructed for vendor encounters.
			_build_stand(fair, stand, (i + route) % CANVAS_COLORS.size())
			var station := _counter(stand)
			station["sector"] = route + 1
			station["vendor_type"] = &"stall"
			station["spawn_window"] = stand.to_global(stops[i][2])
			if stops[i].size() > 3:
				station["sauce_rank"] = stops[i][3]
			stations.append(station)
	for route in FOOD_STALLS.size():
		var stalls: Array = FOOD_STALLS[route]
		for i in stalls.size():
			var point: Vector2 = stalls[i][0]
			var stand := Node3D.new()
			stand.name = "FoodStall_%d_%02d" % [route, i]
			stand.position = Vector3(point.x, .015, point.y)
			stand.rotation.y = stalls[i][1]
			root.add_child(stand)
			_build_stand(fair, stand, (i + route + 1) % CANVAS_COLORS.size(), stalls[i][2], false)
			var window := _counter(stand)
			window["sector"] = route + 1
			window["vendor_type"] = &"stall"
			window["spawn_window"] = stand.to_global(SPAWN_WINDOW)
			windows.append(window)


static func _counter(stand: Node3D) -> Dictionary:
	return {
		"position": stand.to_global(Vector3(0, 1.26, 1.28)),
		"facing": stand.global_basis * Vector3.BACK,
		"service_half_width": 1.65,
		"kiosk": false,
	}


static func _add_bar(fair: Node3D, stand: MeshInstance3D, stations: Array[Dictionary], sector := -1) -> void:
	var station := _counter(stand)
	station["sector"] = sector if sector >= 0 else fair.SECTORS.at_position(stand.position)
	station["choice"] = true
	stations.append(station)
	stand.visibility_range_end = 150.0
	stand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not fair._paint.has("sauce_counter"):
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://assets/props/Stage3_TexasFair/fair_furniture.gdshader")
		finish.set_shader_parameter("sauce_counter", true)
		fair._paint["sauce_counter"] = finish
	stand.material_override = fair._paint["sauce_counter"]
	var rack := stand.mesh == RACK
	var title := LETTERS.mount(stand, "소스 바", Vector3(0, 2.8, 1.464), Vector2(2.18, .48))
	title.visibility_range_end = 62
	var panel := LETTERS.mount(stand, "셀프 서비스", Vector3(0, .67, .552), Vector2(2.3, .32))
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


static func _build_stand(fair: Node3D, stand: Node3D, sauce: int, title := "박람회 먹거리", bottles := true) -> void:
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
	var sign: Label3D = fair._add_sign(title, stand.to_global(Vector3(0, 2.77, 1.155)),
		.29, stand.global_rotation_degrees.y, Vector2(2.36, .39))
	sign.visibility_range_end = 85.0
	sign.reparent(stand)
	if not bottles:
		return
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


static func _finish(tint: Color) -> Material:
	if _materials.has(tint):
		return _materials[tint]
	if tint == IRON:
		_materials[tint] = preload("res://scripts/prop_metal.gd").solid(tint)
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.roughness = .91
		_materials[tint] = material
	return _materials[tint]
