@tool
extends RefCounted
## Plan coordinates are world XZ. The mesh, colour boundaries and paint
## receivers all come from these contours. Shader flags occupy COLOR.a.
## Match the material codes in texas_fair_surfaces.gdshader.
const WALKWAY := 13
const SERVICE_LANE := 14
const PROMENADE := 15
const INLAY := 16
const SOD := 17
const EARTH := 18
const DECK := 19
const FIELD := 20
const TERRACE := 21
const CURB := 22
const PATIO := 23
const ROAD_TRIM := 24
const INSETS := [0.0, .27, .39]
const LIMESTONE := Color("f3d79e")
const COURT_HEIGHT := .086

var _surface := SurfaceTool.new()
var faces := PackedVector3Array()


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_normal(Vector3.UP)


func finish() -> ArrayMesh:
	var base := StandardMaterial3D.new()
	base.vertex_color_use_as_albedo = true
	base.roughness = .94
	_surface.set_material(base)
	_surface.index()
	return _surface.commit()


static func oval(at: Vector2, radii: Vector2, steps := 24) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in steps:
		line.append(at + Vector2.from_angle(TAU * i / steps) * radii)
	return line


## Cut back each corner by a fixed distance and join the tangents with
## a quadratic arc. Straight stretches stay exactly on their authored axis.
static func round_bends(path: PackedVector2Array, setback: float, segments := 5) -> PackedVector2Array:
	var line := PackedVector2Array([path[0]])
	for i in range(1, path.size() - 1):
		var point := path[i]
		var enter := point - path[i - 1]
		var leave := path[i + 1] - point
		if absf(enter.normalized().cross(leave.normalized())) < .001:
			continue
		var length := minf(setback, minf(enter.length(), leave.length()) * .48)
		var a := point - enter.normalized() * length
		var b := point + leave.normalized() * length
		for j in segments + 1:
			var t := float(j) / segments
			line.append(a.lerp(point, t).lerp(point.lerp(b, t), t))
	line.append(path[-1])
	return line


func _triangle(a: Vector2, b: Vector2, c: Vector2, height: float) -> void:
	if (b - a).cross(c - a) < .000001:
		return
	for at: Vector2 in [a, b, c]:
		var p := Vector3(at.x, height, at.y)
		_surface.add_vertex(p)
		faces.append(p)


## The district loop has an inner island. Each nested pair of contours
## describes a distinct course of stone. Split at every change of edge
## slope so an even-odd fill handles both the island and the fork without
## covering the centre twice or laying a stripe across a junction.
func fill(rings: Array[PackedVector2Array], height: float, color: Color, flag: int) -> void:
	_surface.set_color(Color(color, flag / 255.0))
	if rings.size() == 1:
		var line := rings[0]
		var ids := Geometry2D.triangulate_polygon(line)
		assert(not ids.is_empty(), "Invalid fair paving contour")
		for i in range(0, ids.size(), 3):
			_triangle(line[ids[i]], line[ids[i + 1]], line[ids[i + 2]], height)
		return
	var events: Dictionary[float, PackedInt32Array] = {}
	var edges: Array[Vector4] = []
	for line in rings:
		for i in line.size():
			var a := line[i - 1]
			var b := line[i]
			if a.y == b.y:
				continue
			# Each edge enters once and leaves once. Unrelated bends must
			# not trigger another scan of all the planting beds and islands.
			if not events.has(a.y):
				events[a.y] = PackedInt32Array()
			if not events.has(b.y):
				events[b.y] = PackedInt32Array()
			events[a.y].append(edges.size())
			events[b.y].append(edges.size())
			edges.append(Vector4(a.x, a.y, b.x, b.y))
	var hits: Array[int] = []
	var cuts := events.keys()
	cuts.sort()
	# Extend a strip so long as the same two edges face one another. A
	# turn on the far side of the plaza need not split this straightaway.
	var open: Dictionary[Vector2i, float] = {}
	for i in cuts.size():
		var low: float = cuts[i]
		var active: Dictionary[Vector2i, float] = {}
		if i + 1 < cuts.size():
			var high: float = cuts[i + 1]
			var mid := (low + high) * .5
			for k in events[low]:
				var e := edges[k]
				if minf(e.y, e.w) == low:
					hits.append(k)
				else:
					hits.erase(k)
			hits.sort_custom(func(a: int, b: int): return _x(edges[a], mid) < _x(edges[b], mid))
			assert(hits.size() % 2 == 0, "Unpaired edge in fair paving")
			for j in range(0, hits.size(), 2):
				var pair := Vector2i(hits[j], hits[j + 1])
				active[pair] = open.get(pair, low)
		for pair in open:
			if not active.has(pair):
				_strip(edges[pair.x], edges[pair.y], open[pair], low, height)
		open = active


static func _x(edge: Vector4, z: float) -> float:
	return lerpf(edge.x, edge.z, inverse_lerp(edge.y, edge.w, z))


func _strip(left: Vector4, right: Vector4, low: float, high: float, height: float) -> void:
	var a := Vector2(_x(left, low), low)
	var b := Vector2(_x(right, low), low)
	var c := Vector2(_x(right, high), high)
	var d := Vector2(_x(left, high), high)
	_triangle(a, b, c, height)
	_triangle(a, c, d, height)


## Use the public path all the way from the door. The narrower return
## lane branches off at the first bend, beyond the common threshold.
## The map uses these same rounded centre lines, including the fork.
func street(main: PackedVector2Array, service: PackedVector2Array, width: float,
		landings: PackedVector3Array, edging: Color, stone: Color, flag: int) -> Array[PackedVector2Array]:
	var path := round_bends(main, 5.6)
	var lane := round_bends(service, 4.8) if service.size() > 1 else PackedVector2Array()
	var previous: Array[PackedVector2Array] = []
	# round_bends already supplies the tangents. Miter each course on
	# those same corners to keep its width and avoid tiny extra arcs.
	for course in INSETS.size():
		var inset: float = INSETS[course]
		var course_path := path
		if lane.is_empty() and landings.is_empty() and inset > 0.0:
			# Close the two stadium courses with square, nested corners.
			course_path = path.duplicate()
			course_path[-1] = path[-1].move_toward(path[-2], inset)
		var road := Geometry2D.offset_polyline(course_path, width * .5 - inset,
			Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0]
		for landing in landings:
			var pad := oval(Vector2(landing.x, landing.y), Vector2.ONE * (landing.z - inset), 32)
			road = Geometry2D.merge_polygons(road, pad)[0]
		var contours: Array[PackedVector2Array] = [road]
		var branch := PackedVector2Array()
		if not lane.is_empty():
			branch = Geometry2D.offset_polyline(lane, minf(3.1, width * .5) - inset,
				Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0]
			contours = Geometry2D.merge_polygons(road, branch)
		if not previous.is_empty():
			fill(previous + contours, COURT_HEIGHT, edging if course == 1 else LIMESTONE, ROAD_TRIM)
		previous = contours
		if course == INSETS.size() - 1:
			fill([road], COURT_HEIGHT, stone, flag)
			if not branch.is_empty():
				# Carry the main finish through the fork and around the
				# landing. Only change material across the clear lane width.
				for link in Geometry2D.clip_polygons(branch, road):
					for end in [0, -1]:
						var origin := main[1] if end == 0 else main[-1]
						var axis := lane[end].direction_to(lane[1] if end == 0 else lane[-2])
						link = _cut_course(link, origin, axis, width, stone, flag)
						link = _cut_course(link, origin, axis, width + .14, LIMESTONE, ROAD_TRIM)
					if link.size() >= 3:
						fill([link], COURT_HEIGHT, Color("b5a38b"), SERVICE_LANE)
	return [path, lane]


## Clip a single end of a ribbon, using the same intersection on both
## materials. This also keeps the paint mesh continuous at each sill.
func _cut_course(line: PackedVector2Array, origin: Vector2, axis: Vector2, depth: float,
		color: Color, flag: int) -> PackedVector2Array:
	var cap := PackedVector2Array()
	var rest := PackedVector2Array()
	for i in line.size():
		var a := line[i - 1]
		var b := line[i]
		var da := (a - origin).dot(axis) - depth
		var db := (b - origin).dot(axis) - depth
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			var point := a.lerp(b, da / (da - db))
			cap.append(point)
			rest.append(point)
		if db <= 0.0:
			cap.append(b)
		if db >= 0.0:
			rest.append(b)
	if cap.size() >= 3:
		fill([cap], COURT_HEIGHT, color, flag)
	return rest
