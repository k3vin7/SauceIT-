extends Node3D
## Moving parts live with the objective snapshot. Static supports and spray
## receivers stay in the sector's batched scenery.
const Works := preload("res://scripts/texas_waterworks.gd")
const Spray := preload("res://scripts/water_spray.gd")
const SPILL := preload("res://assets/props/Stage3_TexasFair/Sectors/PumpSpill.res")
const MAYO := Color("fff2cb")
const SWEEP := 1.34
const TILT := 1.98

class Valve:
	var wheel: MeshInstance3D
	var cast: ShaderMaterial
	var dabs: Array[Node3D] = []
	var needle: MeshInstance3D
	var sweep: Tween
	var level := -1

var _props
var _metal := Works.plant_material()
var _valves: Array[Valve] = []
var _water: Array[Node3D] = []
var _gauges: Array[Node3D] = []
var _pump: Node3D
var _seat: Node3D
var _pail: Node3D
var _inlet: MeshInstance3D
var _fill: MeshInstance3D
var _cascade: Node3D
var _wheel: Node3D
var _floaters: Array[Node3D] = []
var _time := 0.
var _bob_time := 0.


func build(props: Node3D, layout: Works, drain: Vector3) -> void:
	_props = props
	for basin: Rect2 in [Works.EAST_POOL, Works.WEST_POOL]:
		var at := basin.get_center()
		Spray.pool(self, Vector3(at.x, Works.WATERLINE, at.y), basin.size)
	_beach_balls()
	for i in layout.valve_sites.size():
		_valve(layout.valve_frame(i))
		var attraction: Node3D = _props._pivot(self, Vector3.ZERO)
		attraction.transform = layout.pose(layout.attractions[i])
		_water.append(_props._pivot(attraction, Vector3.ZERO))
		match i:
			0: _race(_water[i])
			1: _dunk(attraction, _water[i])
			2: _bucket(attraction, _water[i])
			3: _kiddie(attraction, _water[i])
			4: _gallery(attraction, _water[i])
	_pump = _props._pivot(self, Vector3.ZERO)
	Spray.surface(_pump, drain, SPILL, Vector2(16., 16.))
	for x: float in Works.PUMP_X:
		var at := Vector3(x, 1.77, 119.)
		_moving(self, "Manometer", at)
		_gauges.append(_pointer(self, at, 1.))
		Spray.jet(_pump, Vector3(x, 3.05, 116.2), drain, 1.35, .24, 3.4)


func _moving(parent: Node3D, part: String, at: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = part
	piece.mesh = Works.fitting(part)
	piece.material_override = _metal
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.position = at
	parent.add_child(piece)
	return piece


func _pointer(parent: Node3D, center: Vector3, size: float) -> MeshInstance3D:
	var pin := _moving(parent, "Needle", center + Vector3.BACK * (.248 * size))
	pin.scale = Vector3.ONE * size
	return pin


func _valve(frame: Transform3D) -> void:
	var assembly: Node3D = _props._pivot(self, Vector3.ZERO)
	assembly.transform = frame
	var valve := Valve.new()
	_valves.append(valve)
	valve.wheel = _moving(assembly, "Handwheel", Vector3.ZERO)
	valve.needle = _pointer(assembly, Works.DIAL, Works.DIAL_SCALE)
	# Keep the mesh shared. Every station has an independent patina as
	# players work on different wheels and revisit partially oiled ones.
	valve.cast = Works.plant_material()
	valve.wheel.material_override = valve.cast
	for i in Works.COATS:
		var angle := (1.5 - i) * PI * .5
		var at := Vector3(cos(angle), sin(angle), 0) * .827
		var dab: Node3D = _props._pivot(valve.wheel, at + Vector3.BACK * .154)
		_props._round(dab, Vector3.ZERO, Vector3(.48, .29, .175), MAYO).rotation.z = angle - .35
		_props._round(dab, Vector3(-.06, -.136, 0), Vector3(.145, .33, .128), MAYO)
		valve.dabs.append(dab)


func _beach_balls() -> void:
	for site: Vector3 in [Vector3(-127.25, 141., 1.29), Vector3(-122.46, 135.2, .91),
			Vector3(-69.82, 131.83, 1.15), Vector3(-56.58, 138.09, .87)]:
		var pivot: Node3D = _props._pivot(self, Vector3(site.x, Works.WATERLINE + site.z * .26, site.y))
		var view := _moving(pivot, "BeachBall", Vector3.ZERO)
		view.scale = Vector3.ONE * site.z
		view.rotation = Vector3(.63, site.x * .83, 0.)
		_floaters.append(view)


func _duck(parent: Node3D, at: Vector3, size: float) -> Node3D:
	var duck := _moving(parent, "Duck", at)
	duck.scale = Vector3.ONE * size
	return duck


func _race(active: Node3D) -> void:
	for x: float in Works.RACE_LANES:
		var barrel := Works.gun_frame(x) * Vector3(0, .05, -.93)
		Spray.jet(active, barrel, Vector3(x, 2.81, -1.352), .104, .049)


func _dunk(f: Node3D, active: Node3D) -> void:
	Spray.pool(f, Vector3(0, 1.94, 0), Vector2.ONE * 4.59, true)
	_seat = _props._pivot(f, Vector3.ZERO)
	_props._box(_seat, Vector3.ZERO, Vector3(1.74, .165, 1.64), Works.CHERRY)
	var duck := _duck(_seat, Vector3(0, .066, 0), 1.41)
	_moving(duck, "Hat", Vector3(0, 1.167, .298)).rotation.z = -.068
	for side: float in [-1., 1.]:
		Spray.jet(active, Vector3(side * 1.64, 3.44, -1.59), Vector3(side * .86, 1.963, .91), .47, .112, 1.19)


func _bucket(f: Node3D, active: Node3D) -> void:
	_pail = _props._pivot(f, Vector3(0, 5.17, 0))
	_moving(_pail, "Bucket", Vector3.ZERO)
	_inlet = Spray.jet(active, Vector3(0, 7.28, 0), Vector3(0, 5.21, 0), .026, .143)
	_fill = Spray.pool(_pail, Vector3(0, .91, 0), Vector2.ONE * 2.85, true)
	_cascade = _props._pivot(active, Vector3.ZERO)
	for i in 7:
		var x := (i - 3) * .32
		Spray.jet(_cascade, Vector3(x, 3.54 + x * x * .36, .39 + x * x * .15),
			Vector3(x * 1.4, .44, 2.56 - x * x * .27), .18, .188, 1.37 if i % 2 else 0.)


func _kiddie(f: Node3D, active: Node3D) -> void:
	# This shallow end shares its water plane with the tipping bucket.
	var waterline: Node3D = _props._pivot(f, Vector3.UP * Works.WATERLINE)
	for i in 3:
		var angle := TAU * i / 3. + .34
		var duck := _duck(waterline, Vector3(2.08 * sin(angle), 0., 2.08 * cos(angle)), .58)
		duck.rotation.y = angle + .73
		_floaters.append(duck)
	for i in 9:
		var side := Vector3(cos(TAU * i / 9.), 0., sin(TAU * i / 9.))
		Spray.jet(active, side * 1.517 + Vector3.UP * 3.02,
			side * 2.4 + Vector3.UP * (Works.WATERLINE + .025), .117, .064, .754)


func _gallery(f: Node3D, active: Node3D) -> void:
	_wheel = _moving(f, "PaddleWheel", Vector3(-8.45, 3.765, -2.58))
	Spray.pool(f, Vector3(-8.45, .86, -2.58), Vector2(7.31, 4.05))
	Spray.jet(active, Vector3(-8.45, 6.82, -2.58), Vector3(-10.82, .88, -2.4), .19, .23, 1.81)
	for z: float in Works.ARCHES:
		for side: float in [-1., 1.]:
			for y: float in [1.32, 2.19]:
				Spray.jet(active, Vector3(side * 2.05, y, z), Vector3(side * .67, .129, z + .37),
					.132, .046, .727)


func refresh(levels: PackedInt32Array, instant: bool) -> void:
	var count := 0
	for i in levels.size():
		var v := _valves[i]
		var level := levels[i]
		var done := level == Works.COATS
		if done:
			count += 1
		if v.level == level and not instant:
			continue
		_water[i].visible = done
		var progress := float(level) / Works.COATS
		v.cast.set_shader_parameter("corrosion", 1. - progress)
		var angle := lerpf(SWEEP, -SWEEP, progress)
		if v.sweep != null and v.sweep.is_valid():
			v.sweep.kill()
		if instant or v.level < 0:
			v.needle.rotation.z = angle
		else:
			v.sweep = _props._motion()
			v.sweep.tween_property(v.needle, "rotation:z", angle, .12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		for j in Works.COATS:
			v.dabs[j].visible = j < level and not done
		if done and not instant and v.level >= 0:
			_props._motion().tween_property(v.wheel, "rotation:z", -3.61, .59).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			v.wheel.rotation.z = -3.61 if done else -.095 * level
		v.level = level
	_pump.visible = count == levels.size()
	for needle in _gauges:
		needle.rotation.z = lerpf(SWEEP, -SWEEP, float(count) / levels.size())
	if instant or not _water[1].visible:
		_seat.position.y = 1.84 if _water[1].visible else 2.87
	elif _seat.position.y > 2.86:
		_props._motion().tween_property(_seat, "position:y", 1.84, .35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if instant or not _water[2].visible:
		_time = 0.
		_pail.rotation.x = 0.
		_inlet.show()
		_fill.hide()
		_cascade.hide()
	if not _water[4].visible:
		_wheel.rotation.z = 0.


func _process(delta: float) -> void:
	_bob_time += delta
	if _water[2].visible:
		_time = fmod(_time + delta, 4.8)
		var tilt := smoothstep(.97, 1.59, _time) - smoothstep(2.59, 3.56, _time)
		_pail.rotation.x = TILT * tilt
		_cascade.visible = tilt > .83
		_inlet.visible = tilt < .38
		_fill.visible = tilt < .38
		var fill := smoothstep(3.23, 5.78, _time + (4.8 if _time < 2. else 0.))
		_fill.position.y = lerpf(.02, .91, fill)
		_fill.scale = Vector3.ONE * lerpf(.856, 1., fill)
	if _water[4].visible:
		_wheel.rotation.z += .84 * delta
	for i in _floaters.size():
		_floaters[i].position.y = .045 * sin(2.63 * _bob_time + i)
		_floaters[i].rotation.z = .108 * sin(_bob_time * 1.87 + i * 2.2)
