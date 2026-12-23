extends RefCounted

const FENCE := preload("res://scripts/texas_fair_garden_fence.gd")
const BLOCK_LENGTH := 1.45
const PROFILE := [Vector2(-.235, -.03), Vector2(-.235, .112), Vector2(-.18, .162),
	Vector2(.18, .162), Vector2(.235, .112), Vector2(.235, -.03)]

# A shallow lead-in on the actor layer lets the capsule climb from rest.
# Spray and shading still use the actual stone bevels.
const WALK_PROFILE := [Vector2(-.62, -.03), Vector2(-.18, .162),
	Vector2(.18, .162), Vector2(.62, -.03)]
const STONE_FLAG := preload("res://scripts/texas_fair_paving.gd").CURB / 255.0


class SectorCurbs:
	var mesh: ArrayMesh
	var collision: ConcavePolygonShape3D


# These resources contain only curb geometry. The scene still owns every
# visual instance and body, so leaving a sector removes both from the world.
var _sectors: Dictionary[int, SectorCurbs] = {}


func build(parent: Node3D, sector: int, paths: Array[PackedVector3Array]) -> void:
	if not _sectors.has(sector):
		_sectors[sector] = _generate(sector, paths)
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


## The same authored outline builds the ground mesh and the kerb. Only
## cut spans where the playable fence crosses the edge of a planting bed.
static func _generate(sector: int, paths: Array[PackedVector3Array]) -> SectorCurbs:
	var geometry := SectorCurbs.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	surface.set_uv(Vector2.ZERO)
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
			# No joints or buried underside on the actor ramp.
			for face in WALK_PROFILE.size() - 1:
				var p: Vector2 = WALK_PROFILE[face]
				var q: Vector2 = WALK_PROFILE[face + 1]
				var v0 := span[0] + span[2] * p.x + Vector3.UP * p.y
				var v1 := span[1] + span[3] * p.x + Vector3.UP * p.y
				var v2 := span[1] + span[3] * q.x + Vector3.UP * q.y
				var v3 := span[0] + span[2] * q.x + Vector3.UP * q.y
				collision.append_array(PackedVector3Array([v0, v1, v2, v0, v2, v3]))
	if collision.is_empty():
		return geometry
	surface.generate_normals()
	surface.index()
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
	surface.set_uv(Vector2.ZERO)
	surface.set_color(Color("#ad977e"))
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
	# UV gives distance in metres from each end of the stone. Filtering
	# the narrow mortar line in the shader avoids a second strip of faces.
	var length := a.distance_to(b)
	var start := Vector2(0, length)
	var end := Vector2(length, 0)
	var shade := lerpf(.97, 1.025, float(posmod(roundi(a.x * 41 + a.z * 17), 11)) / 10.0)
	var first := a + left * PROFILE[0].x + Vector3.UP * PROFILE[0].y
	var second := b + right * PROFILE[0].x + Vector3.UP * PROFILE[0].y
	for face in PROFILE.size() - 1:
		var q: Vector2 = PROFILE[face + 1]
		var third := b + right * q.x + Vector3.UP * q.y
		var fourth := a + left * q.x + Vector3.UP * q.y
		var tint := Color("#dfc9a7") if face == 2 else Color("#ad977e")
		surface.set_color(Color(tint * shade, STONE_FLAG))
		surface.set_uv(start)
		surface.add_vertex(first)
		surface.set_uv(end)
		surface.add_vertex(second)
		surface.add_vertex(third)
		surface.set_uv(start)
		surface.add_vertex(first)
		surface.set_uv(end)
		surface.add_vertex(third)
		surface.set_uv(start)
		surface.add_vertex(fourth)
		first = fourth
		second = third
