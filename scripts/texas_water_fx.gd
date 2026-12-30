extends Node3D
## Moving parts live with the objective snapshot. Static supports and spray
## receivers stay in the sector's batched scenery.
const Works := preload("res://scripts/texas_waterworks.gd")
const Toy := preload("res://scripts/texas_loose_prop.gd")
const Spray := preload("res://scripts/water_spray.gd")
const SPILL := preload("res://assets/props/Stage3_TexasFair/Sectors/PumpSpill.res")
const MAYO := Color("fff2cb")
const SWEEP := 1.34
const BucketSpill := preload("res://scripts/texas_bucket_spill.gd")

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
var _cascade := BucketSpill.new()
var _wheel: Node3D
var _spare: MeshInstance3D
var _locator: Node3D
var _socket: Node3D
var _drop_clock := 0.
var _spare_at := Vector3.ZERO
var toys: Array[Toy] = []
var _shades: MultiMesh
var _time := 0.
var _swell_time := 0.
var _next_swell := 0.


func build(props: Node3D, layout: Works, drain: Vector3) -> void:
	_props = props
	for basin: Rect2 in [Works.EAST_POOL, Works.WEST_POOL]:
		var at := basin.get_center()
		Spray.pool(self, Vector3(at.x, Works.WATERLINE, at.y), basin.size)
	_pool_toys()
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
	_build_spare()
	_build_shades()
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


func _build_spare() -> void:
	var wheel := _valves[Works.MISSING_WHEEL].wheel
	_socket = _props._pivot(wheel.get_parent(), Vector3.ZERO)
	# The bronze spindle and its square key should read as an empty mount.
	_props._tube(_socket, Vector3.FORWARD * .12, .27, .24, Works.NAVY).rotation.x = PI * .5
	_props._tube(_socket, Vector3.ZERO, .20, .07, Works.SUN).rotation.x = PI * .5
	_props._box(_socket, Vector3.BACK * .13, Vector3(.19, .19, .235), Works.NAVY)
	_spare = _moving(self, "Handwheel", Vector3.ZERO)
	_spare.scale = Vector3.ONE * .53
	_spare.material_override = wheel.material_override
	_spare.hide()
	var marker := Label3D.new()
	marker.text = "▼"
	marker.font_size = 72
	marker.outline_size = 16
	marker.modulate = Works.SUN
	marker.outline_modulate = Works.NAVY
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.fixed_size = true
	marker.pixel_size = .00049
	marker.hide()
	add_child(marker)
	_locator = marker


func show_spare(installed: bool, drop: Vector3, instant: bool, carried: bool) -> void:
	var wheel := _valves[Works.MISSING_WHEEL].wheel
	var install_now := not instant and not wheel.visible and installed
	wheel.visible = installed
	_socket.visible = not installed
	if install_now:
		wheel.position.z = .47
		_props._motion().tween_property(wheel, "position:z", 0., .27).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif instant:
		wheel.position.z = 0.
	_spare.visible = drop.is_finite()
	_locator.visible = _spare.visible or carried
	if _spare.visible and not _spare_at.is_equal_approx(drop):
		_spare_at = drop
		_spare.position = drop
		_drop_clock = 0.
	if _locator.visible:
		_locator.global_position = (_spare.global_position + Vector3.UP * .97 if _spare.visible
			else _socket.global_position + Vector3.UP * .89)


func _build_shades() -> void:
	_shades = Toy.contact_layer(self, toys.size())
	for i in toys.size():
		toys[i].place_shade(_shades, i)


func _add_toy(view: MeshInstance3D, kind: Toy.Kind) -> void:
	var toy := Toy.new()
	add_child(toy)
	toy.build(view, kind)
	toys.append(toy)


func _pool_toys() -> void:
	for site: Vector3 in [Vector3(-127.25, 141., 1.29), Vector3(-122.46, 135.2, .91),
			Vector3(-69.82, 131.83, 1.15), Vector3(-56.58, 138.09, .87)]:
		var view := _moving(self, "BeachBall", Vector3(site.x, Works.WATERLINE + site.z * .26, site.y))
		view.scale = Vector3.ONE * site.z
		view.rotation = Vector3(.63, site.x * .83, 0.)
		_add_toy(view, Toy.Kind.BALL)
	for area: Rect2 in [Works.WEST_POOL, Works.EAST_POOL]:
		var west := area == Works.WEST_POOL
		var center := area.get_center()
		var half := (area.size.y if west else area.size.x) * .5
		var basis := Basis(Vector3.UP, PI * .5 if west else 0.)
		for i in (2 if west else 3):
			var x: float = [-half + 2.2, half - 2.05, -3.51][i]
			var z: float = ([1.7, -1.95] if west else [2.93, 1.24, 3.47])[i]
			var ring := _moving(self, "LifeRing", Vector3(center.x, .51, center.y) + basis * Vector3(x, 0., z))
			var r := .72 if i == 2 else .68
			ring.basis = basis.scaled_local(Vector3(r, r * .25 / .254, r))
			var finish := Works.plant_material()
			finish.set_shader_parameter("toy_color", [Works.CHERRY, Works.SKY, Works.SUN][i])
			ring.material_override = finish
			_add_toy(ring, Toy.Kind.RING)


func _duck(parent: Node3D, at: Vector3, size: float) -> MeshInstance3D:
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
	_pail = _props._pivot(f, Vector3.UP * BucketSpill.PIVOT_Y)
	_moving(_pail, "Bucket", Vector3.ZERO)
	_inlet = Spray.jet(active, Vector3(0, 7.28, 0), Vector3(0, 5.21, 0), .026, .143)
	active.add_child(_cascade)
	_cascade.build(_pail, _inlet, Works.WATERLINE)


func _kiddie(f: Node3D, active: Node3D) -> void:
	# This shallow end shares its water plane with the tipping bucket.
	var waterline: Node3D = _props._pivot(f, Vector3.UP * Works.WATERLINE)
	for i in 3:
		var angle := TAU * i / 3. + .34
		var duck := _duck(waterline, Vector3(2.08 * sin(angle), 0., 2.08 * cos(angle)), .58)
		duck.rotation.y = angle + .73
		_add_toy(duck, Toy.Kind.DUCK)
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
		_time = BucketSpill.START
		_cascade.present(_time)
	if not _water[4].visible:
		_wheel.rotation.z = 0.


func _process(delta: float) -> void:
	_swell_time += delta
	if _swell_time >= _next_swell:
		_next_swell = _swell_time + 1. / 30.
		var camera := get_viewport().get_camera_3d()
		if camera:
			var eye := camera.global_position
			for i in toys.size():
				toys[i].place_shade(_shades, i)
				toys[i].float_on_water(eye, _swell_time + i * 1.61)
	if _spare.visible:
		_drop_clock += delta
		_spare.rotation.y = _drop_clock * 1.82
		_spare.position.y = _spare_at.y + .085 * sin(_drop_clock * 3.8) + .42 * sin(PI * minf(1., _drop_clock / .54))
	if _water[2].visible:
		_time = fmod(_time + delta, BucketSpill.CYCLE)
		_cascade.present(_time)
	if _water[4].visible:
		_wheel.rotation.z += .84 * delta
