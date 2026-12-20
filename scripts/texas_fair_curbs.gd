extends RefCounted

const Layout := preload("res://scripts/texas_fair_layout.gd")
const Woodland := preload("res://scripts/texas_fair_woodland.gd")
const FENCE := preload("res://scripts/texas_fair_garden_fence.gd")
const CURB_PATHS := preload("res://assets/props/Stage3_TexasFair/Stage3_TexasFair_curbs.tres")
const BLOCK_LENGTH := 1.18
const MAX_CORRECTION := .48 # Stay within half a cell of the one-metre turf mask.
const STRAIGHT_RUN := 8.0
const PROFILE := [Vector2(-.34, -.16), Vector2(-.34, -.025), Vector2(-.145, .14),
	Vector2(.145, .14), Vector2(.34, -.025), Vector2(.34, -.16)]


class SectorCurbs:
	var mesh: ArrayMesh
	var collision: ConcavePolygonShape3D


# These resources contain only curb geometry. The scene still owns every
# visual instance and body, so leaving a sector removes both from the world.
var _sectors: Dictionary[int, SectorCurbs] = {}
var _paths: Array[PackedVector3Array] = []


func build(parent: Node3D, sector: int) -> void:
	if _paths.is_empty():
		_paths = _planting_paths()
	if not _sectors.has(sector):
		_sectors[sector] = _generate(sector, _paths)
	var geometry := _sectors[sector]
	if geometry.mesh == null:
		return
	var curbs := MeshInstance3D.new()
	curbs.name = "PlantingCurbs"
	curbs.mesh = geometry.mesh
	parent.add_child(curbs)
	var body := StaticBody3D.new()
	body.collision_layer = FENCE.ACTOR_MASK
	body.collision_mask = 0
	curbs.add_child(body)
	var collider := CollisionShape3D.new()
	collider.shape = geometry.collision
	body.add_child(collider)


## A single baked edge can run for hundreds of metres. Split only where the
## district translation changes or a new road crosses it. Long straight runs
## retain one collision span, and a cut end gets the same cap as a map edge.
static func _planting_paths() -> Array[PackedVector3Array]:
	var paths: Array[PackedVector3Array] = []
	var lane_tiles := {}
	for outline: PackedVector3Array in CURB_PATHS.get_meta("paths"):
		var line := _smooth_outline(outline)
		var first := paths.size()
		var path := PackedVector3Array()
		var shift := Vector3.INF
		for i in range(line.size() - 1):
			var a := line[i]
			var b := line[i + 1]
			var steps := maxi(1, ceili(a.distance_to(b) / BLOCK_LENGTH))
			for j in steps:
				var mid := a.lerp(b, (j + .5) / steps)
				var at := Woodland.planting_at(mid, lane_tiles)
				var offset := Layout.shift(mid) if at.is_finite() else Vector3.INF
				if offset == shift and j > 0:
					continue
				var point := a.lerp(b, float(j) / steps)
				if offset != shift and not path.is_empty():
					path.append(point + shift)
					paths.append(path)
					path = PackedVector3Array()
				shift = offset
				if shift.is_finite():
					path.append(point + shift)
		if not path.is_empty():
			path.append(line[-1] + shift)
			# A road cut can split a ring across its arbitrary first vertex.
			# Rejoin only the coincident ends so they share a single miter.
			if paths.size() > first and path[-1] == paths[first][0]:
				path.append_array(paths[first].slice(1))
				paths[first] = path
				continue
			paths.append(path)
	_join_midway_entry(paths)
	return paths


## The retained plaza entrance cuts the translated Midway turf at x=110.
## Follow that cut between the two exposed ends, never across a lane.
static func _join_midway_entry(paths: Array[PackedVector3Array]) -> void:
	const ENTRY_X := 110.0
	for start in paths.size():
		var b := paths[start][0]
		if absf(b.x - ENTRY_X) > BLOCK_LENGTH * .5 or b.z <= 65 or b.z >= 205:
			continue
		if b == paths[start][-1]:
			continue
		for end in paths.size():
			var a := paths[end][-1]
			if start == end or a == paths[end][0] or absf(a.x - ENTRY_X) > BLOCK_LENGTH * .5:
				continue
			if a.distance_to(b) > BLOCK_LENGTH * 2 or Layout.in_lane(a.lerp(b, .5)):
				continue
			paths[end][-1].x = ENTRY_X
			paths[start][0].x = ENTRY_X
			paths[end].append_array(paths[start])
			paths.remove_at(start)
			return


## Relax bends from tracing a diagonal through the turf grid. Project onto
## the nearby chord so unequal block lengths don't pull the ends along it.
## Do this before lane clearance, sector clipping and collision generation.
static func _smooth_outline(outline: PackedVector3Array) -> PackedVector3Array:
	var last := outline.size() - 1
	var closed := outline[0] == outline[last]
	var pinned := PackedByteArray()
	pinned.resize(outline.size())
	# Preserve long runs and the legs of square corners fitted around props.
	# Mark these on the source so later passes can't erode a fixed corner.
	for i in range(0 if closed else 1, last):
		var prev := i - 1 if i > 0 else last - 1
		var incoming := outline[i] - outline[prev]
		var outgoing := outline[i + 1] - outline[i]
		if incoming.dot(outgoing) <= 0.0:
			pinned[prev] = 1
			pinned[i] = 1
			pinned[0 if closed and i + 1 == last else i + 1] = 1
		elif maxf(incoming.length(), outgoing.length()) >= STRAIGHT_RUN:
			pinned[i] = 1
	var line := outline
	for pass_index in 4:
		var result := line.duplicate()
		for i in range(0 if closed else 1, last):
			if pinned[i]:
				continue
			var prev := i - 1 if i > 0 else last - 1
			var before := line[i] + (line[prev] - line[i]).limit_length(3.0)
			var after := line[i] + (line[i + 1] - line[i]).limit_length(3.0)
			var on_chord := Geometry3D.get_closest_point_to_segment(line[i], before, after)
			var offset := line[i].lerp(on_chord, .55) - outline[i]
			result[i] = outline[i] + offset.limit_length(MAX_CORRECTION)
		if closed:
			result[last] = result[0]
		line = result
	return line


static func _generate(sector: int, paths: Array[PackedVector3Array]) -> SectorCurbs:
	var geometry := SectorCurbs.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var playable := FENCE.playable_outline(sector)
	var collision := PackedVector3Array()
	for line in paths:
		var closed := line[0] == line[-1]
		var miters := PackedVector3Array()
		for i in line.size():
			miters.append(_miter(line, i, closed))
		var spans: Array[PackedVector3Array] = []
		for i in range(line.size() - 1):
			for interval: Vector2 in _playable_intervals(line[i], line[i + 1], playable):
				var a := line[i].lerp(line[i + 1], interval.x)
				var b := line[i].lerp(line[i + 1], interval.y)
				var left := miters[i].lerp(miters[i + 1], interval.x)
				var right := miters[i].lerp(miters[i + 1], interval.y)
				spans.append(PackedVector3Array([a, b, left, right]))
		for i in spans.size():
			var span := spans[i]
			var previous := spans[posmod(i - 1, spans.size())][1]
			var next := spans[(i + 1) % spans.size()][0]
			if not previous.is_equal_approx(span[0]):
				_add_cap(surface, collision, span[0], span[2], true)
			var blocks := maxi(1, roundi(span[0].distance_to(span[1]) / BLOCK_LENGTH))
			for block in blocks:
				var first := float(block) / blocks
				var last := float(block + 1) / blocks
				_add_block(surface, span[0].lerp(span[1], first), span[0].lerp(span[1], last),
					span[2].lerp(span[3], first), span[2].lerp(span[3], last))
			if not next.is_equal_approx(span[1]):
				_add_cap(surface, collision, span[1], span[3], false)
			# The beveled cross-section is identical along this span. The
			# visible block joints and color subdivisions need no collision.
			for face in PROFILE.size():
				collision.append_array(_face(span[0], span[1], span[2], span[3], face))
	if collision.is_empty():
		return geometry
	surface.generate_normals()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = .94
	surface.set_material(finish)
	geometry.mesh = surface.commit()
	geometry.collision = ConcavePolygonShape3D.new()
	geometry.collision.set_faces(collision)
	return geometry


static func _playable_intervals(a: Vector3, b: Vector3, polygon: PackedVector2Array) -> PackedVector2Array:
	var start := Vector2(a.x, a.z)
	var end := Vector2(b.x, b.z)
	var direction := end - start
	var length_squared := direction.length_squared()
	if length_squared < 1e-8:
		return PackedVector2Array()
	var breaks := PackedFloat32Array([0, 1])
	for i in polygon.size():
		var point: Variant = Geometry2D.segment_intersects_segment(start, end,
			polygon[i], polygon[(i + 1) % polygon.size()])
		if point != null:
			var crossing: Vector2 = point
			breaks.append(clampf((crossing - start).dot(direction) / length_squared, 0, 1))
	breaks.sort()
	var intervals := PackedVector2Array()
	for i in range(breaks.size() - 1):
		var inside := Vector2(breaks[i], breaks[i + 1])
		if inside.y - inside.x > .0001 and Geometry2D.is_point_in_polygon(
				start.lerp(end, (inside.x + inside.y) * .5), polygon):
			intervals.append(inside)
	return intervals


static func _add_cap(surface: SurfaceTool, collision: PackedVector3Array, point: Vector3,
		miter: Vector3, start: bool) -> void:
	var rim := PackedVector3Array()
	for edge: Vector2 in PROFILE:
		rim.append(point + miter * edge.x + Vector3.UP * edge.y)
	surface.set_color(Color("#6e6961"))
	for i in range(1, rim.size() - 1):
		var triangle := PackedVector3Array([rim[0], rim[i] if start else rim[i + 1],
			rim[i + 1] if start else rim[i]])
		collision.append_array(triangle)
		for vertex in triangle:
			surface.add_vertex(vertex)


static func _miter(line: PackedVector3Array, i: int, closed: bool) -> Vector3:
	var last := line.size() - 1
	var previous := line[i - 1] if i > 0 else (line[last - 1] if closed else line[0])
	var next := line[i + 1] if i < last else (line[1] if closed else line[last])
	var incoming := Vector3(-(line[i].z - previous.z), 0, line[i].x - previous.x).normalized()
	var outgoing := Vector3(-(next.z - line[i].z), 0, next.x - line[i].x).normalized()
	var join := (incoming + outgoing).normalized()
	var tangent := outgoing if outgoing != Vector3.ZERO else incoming
	return tangent if join == Vector3.ZERO else join / maxf(.65, join.dot(tangent))


static func _add_block(surface: SurfaceTool, a: Vector3, b: Vector3, left: Vector3, right: Vector3) -> void:
	var span := a.distance_to(b)
	var joint := minf(.022 / maxf(span, .001), .1)
	var variation := lerpf(.93, 1.06, float(posmod(roundi(a.x * 41 + a.z * 17), 11)) / 10.0)
	_strip(surface, a, a.lerp(b, joint), left, left.lerp(right, joint), .83 * variation)
	_strip(surface, a.lerp(b, joint), b, left.lerp(right, joint), right, variation)


static func _strip(surface: SurfaceTool, a: Vector3, b: Vector3, left: Vector3, right: Vector3,
		shade: float) -> void:
	for face in PROFILE.size():
		var tint := Color("#827e74") if face == 2 else Color("#6e6961")
		surface.set_color(Color(tint.r * shade, tint.g * shade, tint.b * shade))
		for vertex in _face(a, b, left, right, face):
			surface.add_vertex(vertex)


static func _face(a: Vector3, b: Vector3, left: Vector3, right: Vector3, index: int) -> PackedVector3Array:
	var p: Vector2 = PROFILE[index]
	var q: Vector2 = PROFILE[(index + 1) % PROFILE.size()]
	var first := a + left * p.x + Vector3.UP * p.y
	var second := b + right * p.x + Vector3.UP * p.y
	var third := b + right * q.x + Vector3.UP * q.y
	var fourth := a + left * q.x + Vector3.UP * q.y
	return PackedVector3Array([first, second, third, first, third, fourth])
