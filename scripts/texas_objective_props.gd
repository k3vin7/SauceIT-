extends Node3D
## Animated pieces fitted to the pump, pens, prize counter and transmitter.
const CANNON := Vector3(75.53, 3.44, 14.99)
const LANDING := Vector3(93.5, .18, 8.2)
const IRON := Color("303b43")
const GOLD := Color("f9b72e")
const CREAM := Color("fff2cb")
const RED := Color("ce3f32")
const GREEN := Color("70f197")
const PALE := Color("defaf6")
const WATER := Color("3ec6eb")
const GUARD := preload("res://scripts/stage_boundary.gd")
const PEN_CLOSED := Vector3(-48.8, .05, 24.34)
const PEN_BARRIER_Z := 24.0
const PEN_BARRIER_DEPTH := .35
const PEN_OPEN_X := -60.94
const VALVE_X := [-109., -95.]
const DUCK_COUNT := 3
const SIGNAL_BARS := 3

var _areas: Array[Node3D] = []
var _finish: Dictionary = {}
var _streams: Array[Node3D] = []
var _valve_lights: Array[MeshInstance3D] = []
var _foam: Array[MeshInstance3D] = []
var _plug: Node3D
var _pen: Node3D
var _pen_slide: Tween
var _barrier: StaticBody3D
var _bell: Node3D
var _power: Node3D
var _floodlights := MultiMeshInstance3D.new()
var _ducks: Array[Node3D] = []
var _prize: Node3D
var _cannon: Node3D
var _lamps: Array[MeshInstance3D] = []
var _opened := false
var _fed := false
var _clock := 0.


func build() -> void:
	for district: String in ["Water", "Stockyard", "Midway", "CottonBowl"]:
		var area := Node3D.new()
		area.name = district
		add_child(area)
		_areas.append(area)
	_pump(_areas[0])
	_stockyard(_areas[1])
	_prizes(_areas[2])
	_build_floodlights()
	var bowl := _areas[3]
	_cannon = _jet(bowl, CANNON, LANDING, 3.2)
	for i in SIGNAL_BARS:
		var lamp := _tube(bowl, Vector3(64 + i, 2.9, 16.33), .415, .11, IRON)
		lamp.rotation.x = PI * .5
		_lamps.append(lamp)


func _build_floodlights() -> void:
	# The five towers belong to the shared skyline. Their lamps respond to
	# the generator while the players are still looking out from the barn.
	var lens := CylinderMesh.new()
	lens.radial_segments = 8
	lens.rings = 1
	lens.top_radius = .395
	lens.bottom_radius = .395
	lens.height = .055
	var lamps := MultiMesh.new()
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	lamps.mesh = lens
	lamps.instance_count = 5 * 8 * 4
	var slot := 0
	for section: float in [6.4, 33.45, 49.72, 61.35, 72.75]:
		var angle := section * TAU / 80.
		var facing := 1. if section > 40 else -1.
		var base := Vector3(83 + 70.6 * cos(angle), 24.43, 2 + 49.6 * sin(angle) + facing * .62)
		for col in 8:
			for row in 4:
				var at := base + Vector3((col - 3.5) * .925, row * .955, 0)
				lamps.set_instance_transform(slot, Transform3D(Basis(Vector3.RIGHT, PI * .5), at))
				slot += 1
	_floodlights.name = "CottonBowlFloodlights"
	_floodlights.multimesh = lamps
	_floodlights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floodlights)


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	parent.add_child(root)
	return root


func _material(color: Color) -> StandardMaterial3D:
	if not _finish.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = .8
		if color == GREEN or color == GOLD or color == PALE:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = .55
		_finish[color] = mat
	return _finish[color]


func _piece(parent: Node3D, at: Vector3, mesh: Mesh, tint: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.position = at
	view.mesh = mesh
	view.material_override = _material(tint)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _piece(parent, at, box, tint)


func _tube(parent: Node3D, at: Vector3, radius: float, height: float,
		color: Color, top := -1.) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0. else top
	mesh.height = height
	return _piece(parent, at, mesh, color)


func _round(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 9
	mesh.rings = 4
	var view := _piece(parent, at, mesh, tint)
	view.scale = size
	return view


func _jet(parent: Node3D, start: Vector3, end: Vector3, rise: float) -> Node3D:
	var root := _pivot(parent, start)
	var last := Vector3.ZERO
	for step in range(1, 13):
		var u := step / 12.
		var next := (end - start) * u + Vector3.UP * (4. * rise * u * (1. - u))
		var diff := next - last
		var ribbon := _tube(root, (last + next) * .5, .22 + u * .125, diff.length() + .07,
			PALE if step == 12 else WATER)
		ribbon.quaternion = Quaternion(Vector3.UP, diff.normalized())
		last = next
	for i in 9:
		var edge := Vector3(cos(i * 2.4), 0, sin(i * 2.4))
		_foam.append(_round(root, last + edge * (.28 + .14 * i),
			Vector3(.43, .35, .43), PALE if i % 3 else WATER))
	return root


func _pump(root: Node3D) -> void:
	for x: float in VALVE_X:
		var side := signf(x + 102.)
		var source := Vector3(x, 3.05, 116.2)
		_streams.append(_jet(root, source, Vector3(-102 + 1.6 * side, .25, 126.), 1.65))
		_streams.append(_jet(root, source, Vector3(-102, .25, 117.3), 1.35))
		var light := _tube(root, Vector3(source.x, 1.77, 119.2), .32, .09, GREEN)
		light.rotation.x = PI * .5
		_valve_lights.append(light)
	_plug = _pivot(root, Vector3(-102, .26, 117.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 431
	for i in 35:
		var at := Vector3(rng.randf_range(-3.1, 3.1), .31, rng.randf_range(-2.55, 2.55))
		var scale_factor := rng.randf_range(.55, 1.1)
		_round(_plug, at, Vector3(1.7, 1.6, 1.5) * scale_factor, GOLD if i % 4 == 0 else CREAM)
		_round(_plug, at + Vector3(.37, .38, .17), Vector3.ONE * scale_factor, CREAM)


func _stockyard(root: Node3D) -> void:
	# Park the sliding panel against the west timber fence. Its old swing
	# left an 11.8 m rail across the open aisle beside the trough.
	_pen = _pivot(root, PEN_CLOSED)
	_pen.name = "SlidingPenGate"
	for row: float in [.42, 1.10, 1.8]:
		_box(_pen, Vector3(5.8, row, 0), Vector3(11.78, .19, .28), RED)
	for column: float in [0., 2.9, 5.8, 8.7, 11.6]:
		_box(_pen, Vector3(column, 1.06, 0), Vector3(.28, 2.12, .38), CREAM)
	_box(_pen, Vector3(5.8, 1.1, .14), Vector3(11.68, .14, .12), CREAM).rotation.z = .122
	_barrier = StaticBody3D.new()
	_barrier.collision_mask = 0
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(11.8, 2.2, PEN_BARRIER_DEPTH)
	collider.shape = box
	collider.position = Vector3(5.8, 1.1, 0)
	_barrier.add_child(collider)
	# Keep the closed collision at the original threshold. The existing
	# fixed fence protects the parked panel after the herd is released.
	_barrier.position = Vector3(PEN_CLOSED.x, PEN_CLOSED.y, PEN_BARRIER_Z)
	root.add_child(_barrier)
	_bell = _pivot(root, Vector3(-41.25, 3.7, 30))
	_tube(_bell, Vector3(0, -.31, 0), .09, .68, IRON)
	_tube(_bell, Vector3(0, -1.04, 0), .71, .99, GOLD, .34)
	_tube(_bell, Vector3(0, -1.58, 0), .94, .26, GOLD, .73)
	_tube(_bell, Vector3(0, -1.71, 0), .96, .09, Color("c2771f"))
	_round(_bell, Vector3(0, -1.93, 0), Vector3.ONE * .53, IRON)
	_tube(_bell, Vector3(0, -2.36, 0), .065, .64, RED)
	_power = _pivot(root, Vector3(-27, 3.93, 28.75))
	for i in 3:
		_tube(_power, Vector3((i - 1) * 1.49, 0, 0), .34, .16, GREEN).rotation.x = PI * .5


func radio_point() -> Vector3:
	return _prize.to_global(Vector3(0, .68, .22))


static func duck_position(i: int) -> Vector3:
	return Vector3(104 + (i - (DUCK_COUNT - 1) * .5) * 3.72, 1.39, 111.72)


func _prizes(root: Node3D) -> void:
	for i in DUCK_COUNT:
		var duck := _pivot(root, duck_position(i))
		_ducks.append(duck)
		_tube(duck, Vector3(0, .56, -.72), .074, 1.15, IRON)
		for ring in 3:
			var target := _tube(duck, Vector3(0, 1.21, -.66 + .07 * ring), 1.06 - .126 * ring,
				.085, [CREAM, RED, Color("195058")][ring])
			target.rotation.x = PI * .5
		_round(duck, Vector3(-.09, .63, 0), Vector3(1.31, 1.62, .56), GOLD)
		_round(duck, Vector3(.25, 1.26, 0), Vector3(.88, 1.02, .76), GOLD)
		_round(duck, Vector3(-.21, .69, .23), Vector3(.75, .81, .33), Color("ef8522"))
		_round(duck, Vector3(.69, 1.22, .07), Vector3(.55, .39, .54), Color("f47520"))
		_round(duck, Vector3(-.64, .75, 0), Vector3(.42, .68, .44), GOLD)
		_round(duck, Vector3(.34, 1.44, .36), Vector3(.17, .35, .14), IRON)
		_round(duck, Vector3(.35, 1.49, .396), Vector3(.06, .118, .07), PALE)
	_prize = _pivot(root, Vector3(104, .57, 115.49))
	_box(_prize, Vector3(0, .36, 0), Vector3(.61, .72, .39), IRON)
	_box(_prize, Vector3(0, .49, .2), Vector3(.44, .19, .04), GREEN)
	for row in 3:
		_box(_prize, Vector3(0, .13 + row * .07, .2), Vector3(.36, .03, .04), CREAM)
	_tube(_prize, Vector3(-.18, .96, 0), .05, .52, IRON)
	_tube(_prize, Vector3(.16, .77, 0), .068, .11, RED)


func display(sector: int, valves: int, opened: bool, fed: bool, powered: bool,
		ducks: int, collected: bool, sending: bool, bars: int, instant: bool) -> void:
	for i in _areas.size():
		var active := sector == -1 or sector == i + 1
		_areas[i].visible = active
		_areas[i].process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	for i in _streams.size():
		_streams[i].visible = ((valves >> (i / 2)) & 1) == (i % 2)
	for i in _valve_lights.size():
		_valve_lights[i].visible = (valves & (1 << i)) != 0
	var pumping := valves == (1 << _valve_lights.size()) - 1
	if not pumping or instant:
		_plug.scale = Vector3.ONE * .001 if pumping else Vector3.ONE
	elif _plug.scale.x > .99:
		create_tween().tween_property(_plug, "scale", Vector3.ONE * .001, .58)
	_barrier.collision_layer = GUARD.GUARD_MASK if not opened else 0
	if not opened or instant:
		if _pen_slide and _pen_slide.is_valid():
			_pen_slide.kill()
		_pen.position.x = PEN_OPEN_X if opened else PEN_CLOSED.x
	elif not _opened:
		_pen_slide = create_tween()
		_pen_slide.tween_property(_pen, "position:x", PEN_OPEN_X, .58).set_trans(Tween.TRANS_SINE)
	if fed and not _fed and not instant:
		var swing := create_tween().set_trans(Tween.TRANS_SINE)
		for angle: float in [.7, -.54, .4, -.27, .18, 0.]:
			swing.tween_property(_bell, "rotation:z", angle, .16)
	_opened = opened
	_fed = fed
	_power.visible = powered
	_floodlights.material_override = _material(PALE if powered else IRON)
	for i in _ducks.size():
		var raised := (ducks & (1 << i)) == 0
		var duck := _ducks[i]
		if raised or instant:
			duck.position.y = 1.39 if raised else -.9
		elif duck.position.y >= 1.38:
			create_tween().tween_property(duck, "position:y", -.9, .24).set_trans(Tween.TRANS_QUAD)
	var won := ducks == (1 << DUCK_COUNT) - 1 and not collected
	if won and not _prize.visible and not instant:
		_prize.position.y = 1.5
		create_tween().tween_property(_prize, "position:y", .57, .43).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_prize.visible = won
	for i in _lamps.size():
		_lamps[i].material_override = _material(GREEN if i < bars else (GOLD if i == bars and sending else IRON))
	_cannon.visible = sending
	set_process(sector == 1 or sector == -1 or (sector == 4 and sending))


func _process(delta: float) -> void:
	_clock += delta
	for i in _foam.size():
		if _foam[i].is_visible_in_tree():
			_foam[i].position.y = -2.76 + .67 * absf(sin(_clock * 7. + i * 2.4))
