@tool
extends "res://scripts/texas_fair_promenade.gd"
## The thick blue pipe is one continuous walking guide. Small teal feeds
## end at the attractions. Nothing in this placement order gates a repair.
const STATIONS := ["물총 경주대", "덩크 탱크", "물벼락 양동이", "버섯 분수", "실내 분무 터널"]
const COATS := 4
const MISSING_WHEEL := 2 # The tipping bucket's stem is exposed at the start.
const MAIN := Color("227bb6")
const FEED := Color("185c69")
const SKY := Color("49c3d0")
const SUN := Color("ffbf32")
const CHERRY := Color("e44532")
const WHITE := Color("fff0ce")
const NAVY := Color("233e55")
const LIME := Color("9dd554")
const STRIPES := [CHERRY, SUN, SKY, LIME]
const HEIGHT := 5.6
const BACK := .70
const HUB_HEIGHT := 1.77
# Dial and pointer are relative to the handwheel, on either side of the static/animated split.
const DIAL := Vector3(0, 1.79, -.177)
const DIAL_SCALE := .61
const WATERLINE := .425
const COPING_TOP := .686
const PUMP_X := [-109., -95.]
const EAST_POOL := Rect2(-83.72, 128.27, 29.44, 11.46)
const WEST_POOL := Rect2(-129.22, 110.27, 8.44, 33.46)
const RACE_LANES := [-2.85, -.95, .95, 2.85]
const ARCHES := [4.3, .75, -2.8]

const PLANT := preload("res://assets/props/Stage3_WaterPlant/Stage3_WaterPlant.res")
const PLANT_SHADER := preload("res://assets/props/Stage3_WaterPlant/water_plant.gdshader")
const ELBOW_RATIO := 2.1
const TRUNK_RADIUS := .44
const FEED_RADIUS := .22

@export var attractions: PackedVector3Array
@export var valve_sites: PackedVector3Array
@export var reservoirs: PackedVector4Array
@export var hall_inlet: Vector2
@export var lounge: Vector3
var _enamel := plant_material(true)
var _pipe_finish := plant_material(true, true)


func valve_frame(index: int) -> Transform3D:
	return pose(valve_sites[index]).translated_local(Vector3.UP * HUB_HEIGHT)


func _junction(index: int) -> Vector3:
	return pose(valve_sites[index]) * Vector3(0, HEIGHT, -BACK)


func _tank_port(index: int) -> Vector3:
	return Vector3(reservoirs[index].x, HEIGHT, reservoirs[index].y)


func pipeline() -> PackedVector3Array:
	var trunk := _tank_port(0)
	var a := _junction(0)
	var b := _junction(1)
	var c := _junction(2)
	var d := _junction(3)
	var e := _junction(4)
	var end := _tank_port(5)
	return PackedVector3Array([trunk, Vector3(trunk.x, HEIGHT, a.z), a, b,
		Vector3(c.x, HEIGHT, b.z), c, d, Vector3(d.x, HEIGHT, hall_inlet.y),
		Vector3(hall_inlet.x, HEIGHT, hall_inlet.y), Vector3(hall_inlet.x, HEIGHT, e.z),
		e, Vector3(end.x, HEIGHT, e.z), end])


func _build() -> void:
	super._build()
	# The editor may attach the script before assigning the scene exports.
	if valve_sites.is_empty():
		return
	for i in reservoirs.size():
		_reservoir(reservoirs[i], i)
	_pipes()
	for i in valve_sites.size():
		_stand(pose(valve_sites[i]))
	_pool_edges(EAST_POOL, false)
	_pool_edges(WEST_POOL, true)
	_guard_chair(pose(Vector3(-131.26, 140.47, 90)))
	_race(pose(attractions[0]))
	_dunk(pose(attractions[1]))
	_bucket(pose(attractions[2]))
	_kiddie(pose(attractions[3]))
	_hall(pose(attractions[4]))
	_lounge(pose(lounge))


static func plant_material(instanced := false, weathered := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PLANT_SHADER
	material.set_shader_parameter("use_tint", instanced)
	material.set_shader_parameter("pipe_rust", weathered)
	return material


static func fitting(part: String) -> Mesh:
	return PLANT.get_item_mesh(PLANT.find_item_by_name(part))


func _fit(part: String, frame: Transform3D, tint := Color.TRANSPARENT, size := Vector3.ONE) -> void:
	frame.basis = frame.basis.scaled_local(size)
	var finish := _pipe_finish if part in ["Pipe", "Elbow", "Union", "Band", "Tee", "PumpElbow"] else _enamel
	model(frame, fitting(part), finish, tint)


static func _axis(at: Vector3, direction: Vector3) -> Transform3D:
	var guide := Vector3.UP if absf(direction.y) < .98 else Vector3.FORWARD
	var side := direction.cross(guide).normalized()
	return Transform3D(Basis(side, direction, side.cross(direction)), at)


func _tube(f: Transform3D, a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	if a.distance_squared_to(b) > .0001:
		_fit("Bar", f * _axis((a + b) * .5, a.direction_to(b)), tint,
			Vector3(radius, a.distance_to(b), radius))


func _run(points: PackedVector3Array, radius := FEED_RADIUS) -> void:
	var trunk := is_equal_approx(radius, TRUNK_RADIUS)
	var tint := MAIN if trunk else FEED
	var bend := ELBOW_RATIO * radius
	var trim := PackedFloat32Array()
	trim.resize(points.size())
	# Tangent quarter circles. Inline taps stay straight, even when
	# the walking guide contains multiple collinear valve positions.
	for j in range(1, points.size() - 1):
		var corner := points[j]
		var incoming := points[j - 1].direction_to(corner)
		var outgoing := corner.direction_to(points[j + 1])
		if absf(incoming.dot(outgoing)) > .001 or incoming.is_zero_approx() or outgoing.is_zero_approx():
			continue
		if corner.distance_to(points[j - 1]) < bend + trim[j - 1] or corner.distance_to(points[j + 1]) < bend:
			continue
		trim[j] = bend
		var center := corner + (outgoing - incoming) * bend
		var axes := Basis(-outgoing, incoming.cross(outgoing), -incoming)
		_fit("Elbow", Transform3D(axes, center), tint, Vector3.ONE * radius)
	for j in range(1, points.size()):
		var axis := points[j - 1].direction_to(points[j])
		var a := points[j - 1] + axis * trim[j - 1]
		var b := points[j] - axis * trim[j]
		var length := a.distance_to(b)
		if length < .01:
			continue
		_fit("Pipe", _axis((a + b) * .5, axis), tint, Vector3(radius, length, radius))
		if trim[j - 1] > 0. and length > radius:
			_fit("Band", _axis(a, axis), Color("ecb34b"), Vector3.ONE * radius)
		if trim[j] > 0. and length > radius:
			_fit("Band", _axis(b, axis), Color("ecb34b"), Vector3.ONE * radius)
		if length < radius * 3.6:
			continue
		var intervals := maxi(1, ceili(length / 5.4))
		for k in intervals:
			var p := a.lerp(b, (k + .5) / intervals)
			_fit("Union", _axis(p, axis), SUN if trunk else STEEL, Vector3.ONE * radius)
			if trunk and length / intervals > 2.9:
				_fit("Arrow", _axis(p + axis * .98, axis), Color.TRANSPARENT, Vector3.ONE * radius)


func _port(at: Vector3, direction: Vector3, radius := FEED_RADIUS) -> void:
	_fit("Port", _axis(at, direction), SUN, Vector3.ONE * radius)


func _tap(at: Vector3, direction: Vector3, outer := TRUNK_RADIUS, radius := FEED_RADIUS) -> void:
	_port(at + direction * (outer + radius * .45), direction, radius)


# Clip visible pipe runs to the tank wall. A short overlap sits inside
# the flange. Compression joints and arrows then stay on the exposed span.
func _socket(index: int, direction: Vector3, radius := FEED_RADIUS, offset := Vector3.ZERO) -> Vector3:
	var depth := sqrt(maxf(0., reservoirs[index].z ** 2 - offset.length_squared()))
	var at := _tank_port(index) + offset + direction * depth
	_port(at, direction, radius)
	return at - direction * .11


func _pipes() -> void:
	var route := pipeline()
	route[0] = _socket(0, Vector3.BACK, TRUNK_RADIUS)
	route[-1] = _socket(5, Vector3.BACK, TRUNK_RADIUS)
	_run(route, TRUNK_RADIUS)
	var a := _junction(0)
	var b := _junction(1)
	var c := _junction(2)
	var d := _junction(3)
	var e := _junction(4)
	var first := _tank_port(1)
	var offset := Vector3.RIGHT * (a.x - first.x)
	_run([a, _socket(1, Vector3.BACK, FEED_RADIUS, offset)])
	_run([_socket(1, Vector3.LEFT), _socket(2, Vector3.RIGHT,
		FEED_RADIUS, Vector3.BACK * (first.z - _tank_port(2).z))])
	_tap(a, Vector3.FORWARD)
	_tap(b, Vector3.FORWARD)
	_tap(c, Vector3.LEFT)
	var drum := _socket(3, Vector3.LEFT)
	_run([b, Vector3(b.x, HEIGHT, drum.z), drum])
	var west := _socket(4, Vector3.RIGHT)
	var west_tap := Vector3(c.x, HEIGHT, west.z)
	_run([west_tap, west])
	_tap(west_tap, Vector3.LEFT)
	_pump_housings(Vector3(d.x, HEIGHT, hall_inlet.y + 1.54))
	var race := pose(attractions[0]) * Vector3(0, 2.87, -2.27)
	var race_tap := Vector3(race.x, HEIGHT, first.z)
	_run([race_tap, Vector3(race.x, HEIGHT, race.z), race])
	_tap(race_tap, Vector3.BACK, FEED_RADIUS)
	# The dunk tank feeds its paired nozzles behind the seat.
	var dunk := pose(attractions[1]) * Vector3(0, 3.9, -1.5)
	var dunk_tap := Vector3(dunk.x, HEIGHT, drum.z)
	_run([dunk_tap, Vector3(dunk.x, HEIGHT, dunk.z), dunk])
	_tap(dunk_tap, Vector3.BACK, FEED_RADIUS)
	var cap := pose(attractions[3]) * Vector3(0, 3.35, 0)
	var cap_tap := Vector3(d.x, HEIGHT, cap.z)
	_run([cap_tap, Vector3(cap.x, HEIGHT, cap.z), cap])
	_tap(cap_tap, Vector3.LEFT)
	var hall := pose(attractions[4])
	var gallery := hall * Vector3(1.29, 4.1, ARCHES[1])
	var header := Vector3(hall_inlet.x + 1.53, HEIGHT, e.z)
	_tap(header, Vector3.DOWN, TRUNK_RADIUS, .143)
	_run([header, Vector3(header.x, gallery.y, e.z), Vector3(gallery.x, gallery.y, e.z)], .143)
	for point: Vector3 in [Vector3(-52.3, 0, a.z), Vector3(-70.6, 0, a.z),
			Vector3(-100.2, 0, b.z), Vector3(c.x, 0, b.z), Vector3(-121.68, 0, hall_inlet.y)]:
		_fit("Strut", Transform3D(Basis.IDENTITY, point))
		block(Transform3D.IDENTITY, point + Vector3.UP * 2.6, Vector3(.49, 5., .49))
	_tube(hall, Vector3(1.29, 4.1, ARCHES[0]), Vector3(1.29, 4.1, ARCHES[2]), .115, FEED)
	for z: float in ARCHES:
		var style := "Cap" if z == ARCHES[1] else "Plug"
		var axis := Vector3.BACK if z > 0. else Vector3.FORWARD
		var scale_y := .54 if style == "Cap" else .278
		_fit(style, hall * _axis(Vector3(1.29, 4.1, z), axis), SUN, Vector3(.242, scale_y, .242))


func _pump_housings(tap: Vector3) -> void:
	# Fit the original pair of court tanks without changing their hulls.
	_tap(tap, Vector3.RIGHT)
	var start := tap
	for x: float in PUMP_X:
		var base := Transform3D(Basis.IDENTITY, Vector3(x, 0, 107.))
		_fit("Jacket", base, Color("317f90"))
		_fit("PumpElbow", base)
		var side := 1. if x == PUMP_X[0] else -1.
		_fit("Badge", base.rotated_local(Vector3.UP, side * .454).translated_local(Vector3(0, 4.17, 3.53)),
			Color.TRANSPARENT, Vector3.ONE * 1.61)
		_fit("Sight", base.rotated_local(Vector3.UP, -side * .49).translated_local(Vector3(0, 4.11, 3.53)))
		var dz := tap.z - base.origin.z
		var dx := sqrt(maxf(0., 3.53 ** 2 - dz ** 2))
		var intake := Vector3(x - dx, HEIGHT, tap.z)
		_port(intake, Vector3.LEFT)
		_run([start, intake + Vector3.RIGHT * .11])
		if x == PUMP_X[0]:
			var outlet := Vector3(x + dx, HEIGHT, tap.z)
			_port(outlet, Vector3.RIGHT)
			start = outlet + Vector3.LEFT * .11


func _reservoir(data: Vector4, i: int) -> void:
	var f := pose(Vector3(data.x, data.y, 0))
	var r := data.z
	var h := data.w
	_fit("Reservoir", f, Color("20867e") if i % 2 == 0 else Color("318ea9"), Vector3(r * .5, h / 8., r * .5))
	# Orient each ladder away from its pipe connection. The seal and sight
	# face the walkway, with their own unscaled circular fasteners.
	var facing: float = [-.86, .24, .09, .35, 2.77, -.81][i]
	var access: float = [1.19, 1.2, 1.05, 1.31, 3.73, 1.09][i]
	var side := f.rotated_local(Vector3.UP, facing)
	_fit("Badge", side.translated_local(Vector3(0, h * .518, r)))
	_fit("Sight", side.rotated_local(Vector3.UP, -.68).translated_local(Vector3(0, h * .536, r)))
	var ladder := f.rotated_local(Vector3.UP, access)
	_fit("Ladder", ladder.translated_local(Vector3(0, 0, r)), Color.TRANSPARENT, Vector3(1, h / 8., 1))
	round_block(f, Vector3(0, h * .5 + .18, 0), r, h - .36)


func _stand(f: Transform3D) -> void:
	var stand := f.translated_local(Vector3(0, 0, -BACK))
	_fit("Pedestal", stand)
	_fit("Tee", stand.translated_local(Vector3.UP * HEIGHT))
	_fit("ValveGauge", f.translated_local(Vector3.UP * HUB_HEIGHT + DIAL), Color.TRANSPARENT, Vector3.ONE * DIAL_SCALE)
	block(stand, Vector3.UP * 1.72, Vector3(.92, 3.1, .85))
	# A small fixed flange remains on the stem even when the wheel is out.
	round_block(f, Vector3(0, HUB_HEIGHT, -.12), .87, .34, FRONT)


func _hoop(f: Transform3D, at: Vector3, r: float, width: float, color: Color) -> void:
	_fit("LifeRing", f.translated_local(at), color, Vector3(r, width / .254, r))


func _flags(f: Transform3D, a: Vector3, b: Vector3, count: int, drop := .78) -> void:
	var previous := a
	for i in count:
		var t := float(i + 1) / count
		var next := a.lerp(b, t) - Vector3.UP * .54 * sin(PI * t)
		beam(f, previous, next, .049, LINEN)
		pennant(f, previous.lerp(next, .09), previous.lerp(next, .91), drop, STRIPES[i % 4])
		previous = next


func _pool_edges(area: Rect2, west: bool) -> void:
	var center := area.get_center()
	var f := pose(Vector3(center.x, center.y, 90 if west else 0))
	# Local X runs along the long sides of both pools.
	var half := (area.size.y if west else area.size.x) * .5
	var depth := (area.size.x if west else area.size.y) * .5
	var tile := half * 2. / 25.
	for side: float in [-1., 1.]:
		var edge := side * (depth - .24)
		for i in 25:
			var local_x := -half + (i + .5) * tile
			box(f, Vector3(local_x, .65, edge + side * .54), Vector3(tile - .018, .072, .51),
				WHITE if i % 2 else (SKY if west else CHERRY))
		beam(f, Vector3(-half + .3, .43, edge), Vector3(half - .3, .43, edge), .042, LINEN)
		for j in 17:
			var offset := lerpf(-half + .5, half - .5, j / 16.)
			if not west and side > 0 and absf(offset - 6.) < 4.52:
				continue
			if west and side < 0 and absf(offset + 11.) < 1.34:
				continue
			_fit("Float", _axis(f * Vector3(offset, .43, edge), f.basis.x),
				WHITE if j % 2 else CHERRY, Vector3(.137, .44, .137))
	# The five unmoored rings are dynamic receivers in texas_water_fx.
	# Rings hanging on hooks still belong to this static batch.
	for side: float in [-1., 1.]:
		var end := f.translated_local(Vector3(side * (half + .30), COPING_TOP, 0)).rotated_local(Vector3.UP, side * PI * .5)
		# Behind the eastern end is a solid fence, with no way onto the deck.
		_pool_end(end, depth, SKY if west else CHERRY, west or side < 0.)
		if west:
			# The paired sails share the same footprint rotated half a turn.
			var corner := end.translated_local(Vector3(depth + .30, 0, 0)).rotated_local(Vector3.UP, PI)
			_pool_shade(corner, side > 0.)


func _pool_end(f: Transform3D, depth: float, tint: Color, accessible: bool) -> void:
	var span := depth * 2. / 9.
	for j in 9:
		box(f, Vector3((j - 4) * span, -.036, 0), Vector3(span - .018, .072, .51), WHITE if j % 2 == 0 else tint)
	for side: float in [-1., 1.]:
		box(f, Vector3(side * (depth + .30), -.036, 0), Vector3(.51, .072, .51), tint)
	if not accessible:
		return
	var ladder := f.translated_local(Vector3(depth * .55, 0, 0))
	var caution := f.translated_local(Vector3(-depth * .55, 0, 0))
	_fit("PoolSteps", ladder)
	_fit("PoolCaution", caution, Color.TRANSPARENT, Vector3.ONE * .84)
	block(caution, Vector3.UP * .55, Vector3(.63, 1.1, .23))
	for side: float in [-1., 1.]:
		block(ladder, Vector3(side * .553, .46, -.453), Vector3(.14, 1.04, .94))


func _pool_shade(f: Transform3D, north: bool) -> void:
	# Socket positions follow the three feet in sun_sail(). All sit on
	# the tiled rim so the original repair path stays clear.
	_fit("SunSail", f, Color("237bdf") if north else SUN)
	for base: Vector3 in [Vector3.ZERO, Vector3(9.04, 0, 0), Vector3(0, 0, 14.48)]:
		block(f, base + Vector3.UP * 2.05, Vector3(.248, 4.1, .248))


func _guard_chair(f: Transform3D) -> void:
	# The tall lifeguard stand occupies the dry bank behind the shallow end.
	for side: float in [-1., 1.]:
		var x := .78 * side
		beam(f, Vector3(x, .04, -.89), Vector3(x, 3.65, -.66), .15, WHITE)
		beam(f, Vector3(x, .04, 1.13), Vector3(x, 3.21, .24), .15, WHITE)
		beam(f, Vector3(x, 3.16, -.66), Vector3(x, 3.16, .27), .15, CHERRY)
		beam(f, Vector3(x, .21, -.88), Vector3(x, 2.29, .53), .128, WHITE)
	for i in 5:
		box(f, Vector3(0, .35 + .45 * i, 1.04 - .126 * i), Vector3(1.65, .12, .28), WHITE)
	box(f, Vector3(0, 2.58, 0), Vector3(1.81, .21, 1.63), CHERRY)
	for i in 3:
		box(f, Vector3(0, 2.87 + .317 * i, -.69), Vector3(1.68, .27, .129), CHERRY)
	block(f, Vector3(0, 1.38, .06), Vector3(1.64, 2.58, 1.92))
	block(f, Vector3(0, 3.14, -.68), Vector3(1.68, 1.18, .14))
	cylinder(f, Vector3(0, 3.51, -.86), .065, 3.38, NAVY)
	cylinder(f, Vector3(0, 4.87, -.16), 2.04, .18, WHITE)
	cylinder(f, Vector3(0, 5.24, -.16), 2.11, .64, CHERRY, Vector3.ZERO, .34)
	cylinder(f, Vector3(0, 5.58, -.16), .37, .14, WHITE)
	var hook := f.translated_local(Vector3(.94, 1.83, -.06)).rotated_local(Vector3.FORWARD, PI * .5)
	_hoop(hook, Vector3.ZERO, .61, .166, CHERRY)


func _bullseye(f: Transform3D, at: Vector3, r: float, lane: Color) -> void:
	_fit("Target", f.translated_local(at + Vector3.BACK * .07), lane, Vector3.ONE * r)
	round_block(f, at + Vector3.BACK * (.07 + .051 * r), r, .26 * r, FRONT)


static func gun_frame(x: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, .24), Vector3(x, 1.93, 1.77))


func _blaster(f: Transform3D, x: float, lane: Color) -> void:
	_fit("Cap", f.translated_local(Vector3(x, 1.59, 1.77)), NAVY, Vector3(.28, .12, .28))
	_tube(f, Vector3(x, 1.61, 1.77), Vector3(x, 1.85, 1.77), .098, STEEL)
	_fit("Blaster", f * gun_frame(x), lane)
	block(f * gun_frame(x), Vector3(0., 0., -.19), Vector3(.46, .48, 1.35))


func _race(f: Transform3D) -> void:
	# The raised booth has a dry apron up to the coping. Its walkable top
	# meets the original rim without adding a lip over the service road.
	for j in 16:
		box(f, Vector3((j - 7.5) * .55, .546, 3.29), Vector3(.546, .155, 1.81),
			OAK if j % 2 else Color("ce955f"))
	block(f, Vector3(0, .465, 3.29), Vector3(8.78, .301, 1.766))
	for x: float in [-4.23, 4.23]:
		for z: float in [2.64, 4.12]:
			cylinder(f, Vector3(x, .934, z), .115, 1.34, OAK)
		beam(f, Vector3(x, 1.49, 2.58), Vector3(x, 1.49, 4.2), .132, WHITE)
		block(f, Vector3(x, 1.09, 3.39), Vector3(.21, .98, 1.68))
	box(f, Vector3(0, 1.07, 1.83), Vector3(8.72, .91, 1.17), MAIN, true)
	box(f, Vector3(0, 1.52, 1.83), Vector3(9., .15, 1.34), WHITE)
	box(f, Vector3(0, 2.43, -1.93), Vector3(8.7, 3.92, .26), NAVY, true)
	# Feed the four lanes through a brass distributor behind the targets.
	_tube(f, Vector3(-3., 2.87, -2.27), Vector3(3., 2.87, -2.27), .129, SUN)
	_fit("Cap", f.translated_local(Vector3(0, 2.98, -2.27)), FEED, Vector3(.281, .48, .281))
	for j in 4:
		var x: float = RACE_LANES[j]
		_tube(f, Vector3(x, 2.87, -2.27), Vector3(x, 2.87, -1.92), .118, FEED)
		_fit("Cap", f.translated_local(Vector3(x, 2.87, -2.27)), MAIN, Vector3(.169, .34, .169))
		var lane: Color = STRIPES[j]
		box(f, Vector3(x, 1.05, 2.44), Vector3(1.62, .64, .14), lane)
		box(f, Vector3(x, 2.46, -1.76), Vector3(1.68, 3.32, .12), lane.darkened(.24))
		_bullseye(f, Vector3(x, 2.81, -1.59), .77, lane)
		_blaster(f, x, lane)
		for offset: float in [-.89, .89]:
			beam(f, Vector3(x + offset, .49, -1.7), Vector3(x + offset, .49, 1.4), .097, WHITE)
	for x: float in [-4.25, 4.25]:
		for z: float in [-1.8, 2.26]:
			cylinder(f, Vector3(x, 2.43, z), .118, 4.68, CHERRY)
			cylinder(f, Vector3(x, .62, z), .24, .78, WHITE)
			round_block(f, Vector3(x, 2.43, z), .153, 4.68)
	for i in 11:
		var x := (i - 5) * .87
		var tint := CHERRY if i % 2 == 0 else WHITE
		box(f, Vector3(x, 4.64, .12), Vector3(.875, .22, 5.39), tint, false, Vector3(.092, 0, 0))
		box(f, Vector3(x, 4.15, 2.74), Vector3(.87, .48, .127), tint)
		cylinder(f, Vector3(x, 3.98, 2.81), .091, .07, SUN, FRONT)
	_flags(f, Vector3(-4.2, 1.42, 2.6), Vector3(4.2, 1.42, 2.6), 12)


func _dunk(f: Transform3D) -> void:
	_fit("DunkBase", f)
	_fit("Cap", f.translated_local(Vector3(0, 3.94, -1.5)), FEED, Vector3(.26, .39, .26))
	for side: float in [-1., 1.]:
		var end := Vector3(side * 1.64, 3.44, -1.59)
		var elbow := Vector3(end.x, 3.9, end.z)
		_run([f * Vector3(0, 3.9, -1.5), f * elbow, f * end], .104)
		_fit("Nozzle", f * _axis(end, Vector3.BACK), SUN, Vector3.ONE * .15)
	round_block(f, Vector3(0, 1.09, 0), 2.43, 1.64)
	for y: float in [.52, 1.87, 4.93]:
		_fit("DunkRail", f.translated_local(Vector3(0, y, 0)))
	for i in 13:
		var angle := (i - 6) * PI / 10.
		var rail := Vector3(2.34 * sin(angle), 3.2, -2.34 * cos(angle))
		_tube(f, rail - Vector3.UP * 1.74, rail + Vector3.UP * 1.74, .061, WHITE)
		# Adjacent bars are closer than the player's diameter. Three bars
		# share a chord, leaving the open front of the seat unobstructed.
		if i % 3 == 1:
			block(f, rail, Vector3(2.21, 3.48, .19), Vector3(0., -angle, 0.))
		elif i == 12:
			round_block(f, rail, .074, 3.48)
	_tube(f, Vector3(0, 2.76, -.6), Vector3(3.48, 2.76, -.6), .134, SUN)
	cylinder(f, Vector3(3.47, 1.66, -.6), .133, 2.6, NAVY)
	round_block(f, Vector3(3.47, 1.66, -.6), .138, 2.6)
	block(f, Vector3(1.74, 2.76, -.6), Vector3(3.48, .26, .26))
	_bullseye(f, Vector3(3.47, 2.87, -.44), 1.03, CHERRY)
	# A ladder to the tipping seat, with a yellow hand rail on either side.
	for z: float in [-.58, .58]:
		_tube(f, Vector3(-3.46, .42, z), Vector3(-2.35, 3.2, z), .093, SUN)
	for i in 6:
		cylinder(f, Vector3(-3.34 + .16 * i, .72 + .4 * i, 0), .082, 1.18, WHITE, FRONT)
	block(f, Vector3(-2.91, 1.8, 0), Vector3(.21, 3.02, 1.29), Vector3(0., 0., -.38))
	_flags(f, Vector3(-2.3, 4.9, 1.04), Vector3(2.3, 4.9, 1.04), 7, .55)


func _bucket(f: Transform3D) -> void:
	for x: float in [-2.65, 2.65]:
		_tube(f, Vector3(x, .15, 0), Vector3(x, 7.75, 0), .179, MAIN)
		_fit("Cap", f.translated_local(Vector3(x, 1.46, 0)), SUN, Vector3(.31, 2.32, .31))
		block(f, Vector3(x, 3.16, 0), Vector3(.48, 5.74, .48))
		_tube(f, Vector3(x, 3.45, 0), Vector3(x, .38, -1.9), .126, MAIN)
		block(f, Vector3(x, 1.915, -.95), Vector3(.252, 3.61, .252), Vector3(.554, 0., 0.))
		_tube(f, Vector3(x * .597, 5.17, 0), Vector3(x, 5.17, 0), .155, STEEL)
		_fit("Plug", f * _axis(Vector3(x, 5.17, 0), Vector3.RIGHT * signf(x)), SUN, Vector3(.265, .29, .265))
		_tube(f, Vector3(x * 1.056, 7.78, 0), Vector3(0, 7.78, 0), .174, CHERRY)
		_fit("Cap", f.translated_local(Vector3(x, 7.75, 0)), SUN, Vector3(.24, .46, .24))
	# Run behind the moving bucket, clear of its entire tipping arc.
	var source := _junction(2)
	var rear := f * Vector3(0, HEIGHT, -2.58)
	_run([source, Vector3(rear.x, HEIGHT, source.z), rear, f * Vector3(0, 8.51, -2.58),
		f * Vector3(0, 8.51, 0), f * Vector3(0, 7.28, 0)])
	_fit("Cap", f.translated_local(Vector3(0, 7.78, 0)), FEED, Vector3(.28, .52, .28))
	_fit("Nozzle", f * _axis(Vector3(0, 7.28, 0), Vector3.DOWN), SUN, Vector3.ONE * FEED_RADIUS)
	_flags(f, Vector3(-2.6, 3.54, 0), Vector3(2.6, 3.54, 0), 8)


func _kiddie(f: Transform3D) -> void:
	_fit("Mushroom", f)
	block(f, Vector3(0, 1.63, 0), Vector3(.69, 2.92, .69))


func _hall(f: Transform3D) -> void:
	# Close the unplayable rear opening in front of the park perimeter.
	box(f, Vector3(0, 5.52, -7.65), Vector3(27.94, 11., .36), FEED, true)
	for i in 16:
		var x := (i - 7.5) * 1.74
		box(f, Vector3(x, 4.74, -7.42), Vector3(1.71, 8.83, .14), SKY if i % 2 else MAIN)
	for y: float in [.44, 2.98, 9.29]:
		box(f, Vector3(0, y, -7.26), Vector3(27.85, .2, .25), WHITE)
	for side: float in [-1., 1.]:
		var wall := f.translated_local(Vector3(side * 13.74, 0, 0)).rotated_local(Vector3.UP, -side * PI * .5)
		box(wall, Vector3(0, 1.46, 0), Vector3(14.1, 2.83, .27), SKY)
		block(wall, Vector3(0, 1.53, 0), Vector3(14.1, 2.96, .28))
		box(wall, Vector3(0, 2.97, 0), Vector3(14.1, .18, .39), SUN)
		for i in 3:
			var hook := wall.translated_local(Vector3(i * 4.3 - 4.3, 4.18, .43))
			_hoop(hook.rotated_local(Vector3.RIGHT, PI * .5), Vector3.ZERO, .84, .22, CHERRY)
		# Locker doors with ventilation slats and handles.
		var lockers := f.translated_local(Vector3(side * 9., 0, 6.71)).rotated_local(Vector3.UP, PI)
		block(lockers, Vector3(0, 1.66, 0), Vector3(6.38, 3.1, .88))
		for j in 6:
			var x := (j - 2.5) * 1.06
			box(lockers, Vector3(x, 1.64, 0), Vector3(1.03, 3.11, .95), STRIPES[(j + 1) % 4])
			box(lockers, Vector3(x - .32, 1.57, .498), Vector3(.1, .35, .08), NAVY)
			for k in 3:
				box(lockers, Vector3(x, 2.5 + .12 * k, .485), Vector3(.59, .047, .035), NAVY)
	for x: float in [-8.5, 0., 8.5]:
		for z: float in [-3.8, 4.6]:
			cylinder(f, Vector3(x, 11.57, z), .055, 3.9, NAVY)
			cylinder(f, Vector3(x, 9.51, z), .96, .46, SUN, Vector3.ZERO, .36)
			cylinder(f, Vector3(x, 9.25, z), .87, .12, WHITE)
	_flags(f, Vector3(-13.87, 8.66, 4.7), Vector3(13.87, 8.66, 4.7), 24)
	# Water wheel and header, connected back to the main indoor reservoir.
	box(f, Vector3(-8.45, .44, -2.58), Vector3(7.48, .76, 4.14), MAIN, true)
	for x: float in [-11.91, -4.99]:
		box(f, Vector3(x, 2., -2.58), Vector3(.47, 3.81, 1.21), NAVY, true)
	# Two bearing posts carry the axle, clear of the paddles.
	round_block(f, Vector3(-8.45, 3.765, -2.58), 2.79, 1.7, FRONT)
	for z: float in [-3.82, -1.34]:
		var support := f.translated_local(Vector3(-8.45, 0, z))
		round_block(support, Vector3.UP * 2.23, .34, 3.16)
		_fit("Bearing", support.rotated_local(Vector3.UP, PI) if z < -2.58 else support)
	_tube(f, Vector3(-8.45, 3.765, -3.82), Vector3(-8.45, 3.765, -1.34), .174, STEEL)
	_run([_socket(5, Vector3.FORWARD), f * Vector3(9.2, HEIGHT, -5.98), f * Vector3(-8.45, HEIGHT, -5.98),
		f * Vector3(-8.45, 7.66, -5.98), f * Vector3(-8.45, 7.66, -2.58),
		f * Vector3(-8.45, 6.82, -2.58)])
	_fit("Nozzle", f * _axis(Vector3(-8.45, 6.82, -2.58), Vector3.DOWN), SUN, Vector3.ONE * .27)
	for j in ARCHES.size():
		_arch(f.translated_local(Vector3(0, 0, ARCHES[j])), STRIPES[j])
	# Inlaid drain grates down each side of the walk-through splash pad.
	for x: float in [-1.88, 1.88]:
		box(f, Vector3(x, .117, .76), Vector3(.47, .036, 9.5), NAVY)
		for j in 29:
			box(f, Vector3(x, .139, -3.77 + .32 * j), Vector3(.47, .03, .096), STEEL)
	_fit("WaveTile", f.translated_local(Vector3(0, 8.38, 8.52)))
	# A high-contrast Texas star at the far end of the tunnel.
	cylinder(f, Vector3(0, 5.82, -7.03), 2.8, .43, WHITE, FRONT)
	cylinder(f, Vector3(0, 5.82, -6.77), 2.57, .17, NAVY, FRONT)
	for i in 5:
		var star := f.translated_local(Vector3(0, 5.82, -6.62)).rotated_local(Vector3.FORWARD, i * TAU / 5. + PI)
		pennant(star, Vector3(-.93, .31, 0), Vector3(.93, .31, 0), 2.48, SUN)


func _arch(f: Transform3D, tint: Color) -> void:
	_fit("Arch", f, tint)
	for side: float in [-1., 1.]:
		block(f, Vector3(side * 2.23, 1.31, 0), Vector3(.51, 2.32, .51))


func _lounge(f: Transform3D) -> void:
	# The smaller hall stays a through route to the garden. Keep the
	# centre and both doors open, with dry seating and towel racks to the sides.
	_fit("WaveTile", f.translated_local(Vector3(0, 8.42, 8.02)), FEED)
	for z: float in [-4.7, 4.7]:
		_flags(f, Vector3(-12.62, 6.83, z), Vector3(12.62, 6.83, z), 22)
	for side: float in [-1., 1.]:
		var stand := f.translated_local(Vector3(10.9 * side, 0, 0)).rotated_local(Vector3.UP, -PI * .5 * side)
		box(stand, Vector3(0, 2.19, -1.27), Vector3(11.23, 4.24, .25), FEED)
		block(stand, Vector3(0, 2.19, -1.27), Vector3(11.23, 4.24, .25))
		for j in 13:
			box(stand, Vector3((j - 6) * .89, 4.57, .03), Vector3(.896, .211, 3.05),
				WHITE if j % 2 else (SKY if side < 0. else CHERRY), false, Vector3(.15, 0, 0))
		for x: float in [-4.15, 4.15]:
			var rack := stand.translated_local(Vector3(x, 0, -.38))
			box(rack, Vector3(0, 1.52, 0), Vector3(2.42, 2.88, 1.49), OAK, true)
			for j in 3:
				box(rack, Vector3(0, 2.54 - j * .895, .764), Vector3(2.19, .721, .084), BARK)
				for k in 3:
					box(rack, Vector3(0, 2.29 - .895 * j + k * .187, .846), Vector3(1.57, .171, .399),
						WHITE if k % 2 else STRIPES[j])
			_hoop(rack.translated_local(Vector3(0, 3.46, .73)).rotated_local(Vector3.RIGHT, PI * .5),
				Vector3.ZERO, .65, .171, CHERRY)
		var bench := stand.translated_local(Vector3(0, 0, .22))
		box(bench, Vector3(0, .61, 0), Vector3(5.41, .26, 1.17), OAK, true)
		for x: float in [-2.23, 2.23]:
			box(bench, Vector3(x, .34, 0), Vector3(.39, .58, 1.), BARK)
		for y: float in [1.18, 1.54]:
			box(bench, Vector3(0, y, -.54), Vector3(5.37, .28, .138), OAK)
		block(bench, Vector3(0, 1.18, -.54), Vector3(5.37, 1., .138))
		for k in 3:
			_hoop(stand.translated_local(Vector3((k - 1) * 1.75, 2.88, -.86)).rotated_local(Vector3.RIGHT, PI * .5),
				Vector3.ZERO, .57, .168, STRIPES[k + 1])
		_picnic(f.translated_local(Vector3(side * 6.69, 0, -2.56)), SKY if side > 0. else CHERRY)
