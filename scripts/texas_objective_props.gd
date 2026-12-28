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
const WaterFx := preload("res://scripts/texas_water_fx.gd")
const WaterSpray := preload("res://scripts/water_spray.gd")
const GUARD := preload("res://scripts/stage_boundary.gd")
const LETTERS := preload("res://scripts/world_sign.gd")
const ANIMALS := "res://assets/characters/Stage3_FairLivestock/Stage3_%s.glb"
## The hall is the stockyard's hub (2026-12-29): a board over each of its three
## doors names the pen behind it, with that animal standing on top. Each row:
## species, caption, where the board's face sits in the hall, which way the
## face looks, board width and height, the animal's scale.
const DOOR_SIGNS := [
	["Pig", "돼지 우리", Vector3(-62.1, 4.3, 57.3), Vector3.RIGHT, 2.8, .74, .62],
	["Cow", "소 우리", Vector3(-49, 8.7, 43.95), Vector3.BACK, 4.2, 1.05, .52],
	["Chicken", "닭장", Vector3(-39.35, 4.3, 43.95), Vector3.BACK, 2.8, .74, 1.1],
]
const BOARD := Color("f1ddad")
const BOARD_EDGE := Color("674a36")
const BOARD_INK := Color("4a2c1d")
const PEN_CLOSED := Vector3(-48.8, .05, 24.34)
const PEN_BARRIER_Z := 24.0
const PEN_BARRIER_DEPTH := .35
const PEN_OPEN_X := -60.94
const PUMP_X := WaterFx.Works.PUMP_X
const DRAIN := Vector3(-102, .265, 117.3)
const DUCK_COUNT := 3
const SIGNAL_BARS := 3

var _areas: Array[Node3D] = []
var _finish: Dictionary = {}
var _works := WaterFx.new()
var _pen: Node3D
var _pen_slide: Tween
var _motions: Array[Tween] = []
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


func build(layout: WaterFx.Works) -> void:
	for district: String in ["Water", "Stockyard", "Midway", "CottonBowl"]:
		var area := Node3D.new()
		area.name = district
		add_child(area)
		_areas.append(area)
	_areas[0].add_child(_works)
	_works.build(self, layout, DRAIN)
	_stockyard(_areas[1])
	_prizes(_areas[2])
	_build_floodlights()
	var bowl := _areas[3]
	_cannon = _pivot(bowl, Vector3.ZERO)
	WaterSpray.jet(_cannon, CANNON, LANDING, 3.2, .24, 3.42)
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


func _material(color: Color) -> Material:
	if _finish.has(color):
		return _finish[color]
	if color == IRON:
		_finish[color] = preload("res://scripts/prop_metal.gd").solid(color)
	else:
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
	for row: Array in DOOR_SIGNS:
		_door_sign(root, row)


func _door_sign(root: Node3D, row: Array) -> void:
	var face: Vector3 = row[3]
	var width: float = row[4]
	var height: float = row[5]
	var holder := _pivot(root, row[2])
	holder.name = "%sDoorSign" % row[0]
	holder.rotation.y = atan2(face.x, face.z)
	_box(holder, Vector3(0, 0, -.06), Vector3(width + .16, height + .16, .1), BOARD_EDGE)
	_box(holder, Vector3(0, 0, 0), Vector3(width, height, .06), BOARD)
	var label := LETTERS.mount(holder, row[1], Vector3(0, 0, .035), Vector2(width * .86, height * .7), BOARD_INK)
	label.visibility_range_end = 70.
	# A shelf on top for the animal, seen side on so it reads at a distance.
	_box(holder, Vector3(0, height * .5 + .1, .12), Vector3(width * .7, .06, .5), BOARD_EDGE)
	var scene := load(ANIMALS % row[0]) as PackedScene
	if scene == null:
		return
	var animal := scene.instantiate() as Node3D
	animal.name = row[0]
	animal.scale = Vector3.ONE * float(row[6])
	animal.position = Vector3(0, height * .5 + .13, .12)
	animal.rotation.y = -PI * .5
	holder.add_child(animal)
	for mesh: MeshInstance3D in animal.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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


func _motion() -> Tween:
	var tween := create_tween()
	_motions.append(tween)
	return tween


func display(sector: int, levels: PackedInt32Array, opened: bool, fed: bool, powered: bool,
		ducks: int, collected: bool, sending: bool, bars: int, instant: bool) -> void:
	if instant:
		# A shot just before a debug reset must not lower the restored target.
		for tween in _motions:
			if tween.is_valid():
				tween.kill()
		_motions.clear()
		_bell.rotation.z = 0.
		_prize.position.y = .57
	for i in _areas.size():
		var active := sector == -1 or sector == i + 1
		_areas[i].visible = active
		_areas[i].process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	_works.refresh(levels, instant)
	_barrier.collision_layer = GUARD.GUARD_MASK if not opened else 0
	if not opened or instant:
		if _pen_slide and _pen_slide.is_valid():
			_pen_slide.kill()
		_pen.position.x = PEN_OPEN_X if opened else PEN_CLOSED.x
	elif not _opened:
		_pen_slide = create_tween()
		_pen_slide.tween_property(_pen, "position:x", PEN_OPEN_X, .58).set_trans(Tween.TRANS_SINE)
	if fed and not _fed and not instant:
		var swing := _motion().set_trans(Tween.TRANS_SINE)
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
			_motion().tween_property(duck, "position:y", -.9, .24).set_trans(Tween.TRANS_QUAD)
	var won := ducks == (1 << DUCK_COUNT) - 1 and not collected
	if won and not _prize.visible and not instant:
		_prize.position.y = 1.5
		_motion().tween_property(_prize, "position:y", .57, .43).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_prize.visible = won
	for i in _lamps.size():
		_lamps[i].material_override = _material(GREEN if i < bars else (GOLD if i == bars and sending else IRON))
	_cannon.visible = sending
