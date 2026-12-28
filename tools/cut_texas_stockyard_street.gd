extends SceneTree
## Opens the livestock street and the show hall in the baked district 2 court.
## Court2.res and CourtSolid2.res come from a generator outside this
## repository. Run this again after they are rebaked:
##   godot --headless --path . --script res://tools/cut_texas_stockyard_street.gd
## It removes the rail and the hay bale that split the east lane in two and
## the two hay stacks at the hall's north end, and opens three doors in the
## hall: east to the street, west to the pig aisle, north-east to the hens'
## lane. A rail fence like the pig paddock's keeps that lane apart from the
## cows' side of the plaza (2026-12-29). A second run changes nothing.
const MESH_PATH := "res://assets/props/Stage3_TexasFair/Sectors/Court2.res"
const SOLID_PATH := "res://assets/props/Stage3_TexasFair/Sectors/CourtSolid2.res"
## Pieces that lie wholly inside one of these boxes are removed.
const CLEAR := [
	AABB(Vector3(-28.0, -.01, 38.5), Vector3(2.0, 2.6, 35.5)),
	AABB(Vector3(-27.5, -.01, 72.5), Vector3(7.0, 2.6, 1.0)),
	AABB(Vector3(-29.5, -.01, 47.0), Vector3(7.0, 3.0, 4.0)),
	AABB(Vector3(-62.05, .05, 44.95), Vector3(6.1, 4.0, 4.1)),
	AABB(Vector3(-42.05, .05, 44.95), Vector3(6.1, 4.0, 4.1)),
]
## The doors: the axis their wall's two face planes cross (0 for x, 2 for z),
## those planes, and the opening along the wall, up to DOOR_HEIGHT.
const DOORS := [
	{axis = 0, faces = [-35.2, -35.8], span = Vector2(55.4, 59.2)},
	{axis = 0, faces = [-62.8, -62.2], span = Vector2(55.4, 59.2)},
	{axis = 2, faces = [43.18, 43.82], span = Vector2(-41.25, -37.45)},
]
const DOOR_HEIGHT := 3.4
## The cream trim of the hall's other doors, wrapped round the new one.
const TRIM := Color(0.9686, 0.8941, 0.7529, 0.0)
const TRIM_WIDTH := .25
const TRIM_PROUD := .11
## The hens' lane fence, from the hall's north door to the coop's corner.
const FENCE_FROM := Vector2(-43.3, 36.0)
const FENCE_TO := Vector2(-21.0, 36.0)
const FENCE_COLOR := Color(0.5843, 0.4118, 0.2784, 0.0)
const POST_SIZE := Vector3(.22, 1.8, .22)
const POST_GAP := 2.82
const RAIL_SIZE := Vector2(.14, .12)
const RAIL_HEIGHTS := [.55, 1.65]
var _changed := 0


func _initialize() -> void:
	var mesh := load(MESH_PATH) as ArrayMesh
	var solid := load(SOLID_PATH) as ConcavePolygonShape3D
	var opened: Array[bool] = []
	for door: Dictionary in DOORS:
		opened.append(_door_open(solid.get_faces(), door))
	var fenced := _fenced(solid.get_faces())
	var mesh_uid := ResourceLoader.get_resource_uid(MESH_PATH)
	var solid_uid := ResourceLoader.get_resource_uid(SOLID_PATH)
	_cut_mesh(mesh, opened, fenced)
	solid.set_faces(_cut_faces(solid.get_faces(), opened, fenced))
	if _changed == 0:
		print("STOCKYARD_STREET already open")
		quit()
		return
	var code := ResourceSaver.save(mesh, MESH_PATH, ResourceSaver.FLAG_COMPRESS)
	if code == OK:
		code = ResourceSaver.save(solid, SOLID_PATH, ResourceSaver.FLAG_COMPRESS)
	if code != OK or ResourceLoader.get_resource_uid(MESH_PATH) != mesh_uid \
			or ResourceLoader.get_resource_uid(SOLID_PATH) != solid_uid:
		push_error("Could not save the district 2 court with its UIDs")
		quit(1)
		return
	print("STOCKYARD_STREET changed=%d" % _changed)
	quit()


## Whether an earlier run already cut the door: no wall face covers its middle.
func _door_open(faces: PackedVector3Array, door: Dictionary) -> bool:
	var span: Vector2 = door.span
	var middle := Vector2((span.x + span.y) * .5, DOOR_HEIGHT * .5)
	for i in range(0, faces.size(), 3):
		if _wall_face(faces[i], faces[i + 1], faces[i + 2], door) and Geometry2D.point_is_inside_triangle(middle,
				_plane(faces[i], door), _plane(faces[i + 1], door), _plane(faces[i + 2], door)):
			return false
	return true


## Whether an earlier run already built the fence: a face lies in its first post.
func _fenced(faces: PackedVector3Array) -> bool:
	var post := AABB(Vector3(FENCE_FROM.x - POST_SIZE.x, -.01, FENCE_FROM.y - POST_SIZE.z),
		Vector3(POST_SIZE.x * 2., POST_SIZE.y + .02, POST_SIZE.z * 2.))
	for i in range(0, faces.size(), 3):
		if post.has_point(faces[i]) and post.has_point(faces[i + 1]) and post.has_point(faces[i + 2]):
			return true
	return false


## The door a wall triangle covers, or -1.
func _door_over(points: Array, opened: Array[bool]) -> int:
	for d in DOORS.size():
		if not opened[d] and _wall_face(points[0], points[1], points[2], DOORS[d]) and _over_door(points, DOORS[d]):
			return d
	return -1


func _cut_mesh(mesh: ArrayMesh, opened: Array[bool], fenced: bool) -> void:
	assert(mesh.get_surface_count() == 1 and mesh.get_blend_shape_count() == 0)
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var walls := {}
	for i in range(0, indices.size(), 3):
		var corner := [indices[i], indices[i + 1], indices[i + 2]]
		var points := [vertices[corner[0]], vertices[corner[1]], vertices[corner[2]]]
		if _cleared(points):
			_changed += 1
			continue
		var d := _door_over(points, opened)
		if d >= 0:
			_changed += 1
			walls[d] = corner[0]
			for piece in _outside_door(points, DOORS[d]):
				for point: Vector3 in piece:
					kept.append(_copy_vertex(arrays, corner[0], point))
			continue
		kept.append_array(PackedInt32Array(corner))
	for d: int in walls:
		# The trim covers the jambs, so only the collision needs them.
		for point in _trim(DOORS[d]):
			kept.append(_copy_vertex(arrays, walls[d], point[0], point[1], TRIM))
	if not fenced:
		_changed += 1
		for point in _fence():
			kept.append(_copy_vertex(arrays, kept[0], point[0], point[1], FENCE_COLOR))
	if _changed == 0:
		return
	arrays[Mesh.ARRAY_INDEX] = kept
	var material := mesh.surface_get_material(0)
	var name := mesh.surface_get_name(0)
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	mesh.surface_set_name(0, name)


func _cut_faces(faces: PackedVector3Array, opened: Array[bool], fenced: bool) -> PackedVector3Array:
	var kept := PackedVector3Array()
	var cut := {}
	for i in range(0, faces.size(), 3):
		var points := [faces[i], faces[i + 1], faces[i + 2]]
		if _cleared(points):
			_changed += 1
			continue
		var d := _door_over(points, opened)
		if d >= 0:
			_changed += 1
			cut[d] = true
			for piece in _outside_door(points, DOORS[d]):
				kept.append_array(PackedVector3Array(piece))
			continue
		kept.append_array(PackedVector3Array(points))
	for d: int in cut:
		for point in _jambs(DOORS[d]):
			kept.append(point[0])
	if not fenced:
		_changed += 1
		for point in _fence():
			kept.append(point[0])
	return kept


func _cleared(points: Array) -> bool:
	for box: AABB in CLEAR:
		if box.has_point(points[0]) and box.has_point(points[1]) and box.has_point(points[2]):
			return true
	return false


func _wall_face(a: Vector3, b: Vector3, c: Vector3, door: Dictionary) -> bool:
	var axis: int = door.axis
	for plane: float in door.faces:
		if absf(a[axis] - plane) < .01 and absf(b[axis] - plane) < .01 and absf(c[axis] - plane) < .01:
			return true
	return false


func _over_door(points: Array, door: Dictionary) -> bool:
	var span: Vector2 = door.span
	var low := Vector2.INF
	var high := -Vector2.INF
	for point: Vector3 in points:
		low = low.min(_plane(point, door))
		high = high.max(_plane(point, door))
	return low.x < span.y and high.x > span.x and low.y < DOOR_HEIGHT


## A point's place in the wall: along it, then up.
static func _plane(point: Vector3, door: Dictionary) -> Vector2:
	return Vector2(point.z if door.axis == 0 else point.x, point.y)


## The world point at a place along the wall, its height and its depth.
static func _point(door: Dictionary, along: float, up: float, depth: float) -> Vector3:
	return Vector3(depth, up, along) if door.axis == 0 else Vector3(along, up, depth)


## The parts of one wall triangle beside and above the door, in its own winding.
func _outside_door(points: Array, door: Dictionary) -> Array:
	var span: Vector2 = door.span
	var depth: float = points[0][door.axis]
	var regions := [
		[Vector3(1, 0, -span.x)],
		[Vector3(-1, 0, span.y)],
		[Vector3(-1, 0, span.x), Vector3(1, 0, -span.y), Vector3(0, -1, DOOR_HEIGHT)],
	]
	var pieces := []
	for region: Array in regions:
		var polygon: Array = points.map(func(p: Vector3) -> Vector2: return _plane(p, door))
		for edge: Vector3 in region:
			polygon = _clip(polygon, edge)
		for i in range(1, polygon.size() - 1):
			var area: float = (polygon[i] - polygon[0]).cross(polygon[i + 1] - polygon[0])
			if absf(area) > 1e-6:
				pieces.append([_point(door, polygon[0].x, polygon[0].y, depth),
					_point(door, polygon[i].x, polygon[i].y, depth),
					_point(door, polygon[i + 1].x, polygon[i + 1].y, depth)])
	return pieces


## Keeps the part of a convex polygon where edge.x*z + edge.y*y + edge.z <= 0.
static func _clip(polygon: Array, edge: Vector3) -> Array:
	var out := []
	for i in polygon.size():
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % polygon.size()]
		var da := edge.x * a.x + edge.y * a.y + edge.z
		var db := edge.x * b.x + edge.y * b.y + edge.z
		if da <= 0.0:
			out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## The two jambs and the lintel inside the wall's thickness.
func _jambs(door: Dictionary) -> Array:
	var span: Vector2 = door.span
	var a: float = door.faces[0]
	var b: float = door.faces[1]
	var into := Vector3.BACK if door.axis == 0 else Vector3.RIGHT
	return _wind([
		[_point(door, span.x, 0, a), _point(door, span.x, 0, b),
			_point(door, span.x, DOOR_HEIGHT, b), _point(door, span.x, DOOR_HEIGHT, a), into],
		[_point(door, span.y, 0, b), _point(door, span.y, 0, a),
			_point(door, span.y, DOOR_HEIGHT, a), _point(door, span.y, DOOR_HEIGHT, b), -into],
		[_point(door, span.x, DOOR_HEIGHT, a), _point(door, span.x, DOOR_HEIGHT, b),
			_point(door, span.y, DOOR_HEIGHT, b), _point(door, span.y, DOOR_HEIGHT, a), Vector3.DOWN],
	])


## Two posts and a lintel that pass through the wall and stand proud of both
## faces, drawn only. They follow the jambs, so the opening keeps its width.
func _trim(door: Dictionary) -> Array:
	var span: Vector2 = door.span
	var depth := Vector2(minf(door.faces[0], door.faces[1]) - TRIM_PROUD,
		maxf(door.faces[0], door.faces[1]) + TRIM_PROUD)
	var top := DOOR_HEIGHT + TRIM_WIDTH
	var boxes := [
		_box(door, Vector3(span.x - TRIM_WIDTH, 0, depth.x), Vector3(TRIM_WIDTH, top, depth.y - depth.x)),
		_box(door, Vector3(span.y, 0, depth.x), Vector3(TRIM_WIDTH, top, depth.y - depth.x)),
		_box(door, Vector3(span.x, DOOR_HEIGHT, depth.x), Vector3(span.y - span.x, TRIM_WIDTH, depth.y - depth.x)),
	]
	return _boxes(boxes)


## A box given along the wall, up and through it.
static func _box(door: Dictionary, at: Vector3, size: Vector3) -> AABB:
	if door.axis == 0:
		return AABB(Vector3(at.z, at.y, at.x), Vector3(size.z, size.y, size.x))
	return AABB(at, size)


## Posts and two rails, the paddock fence's sizes, from FENCE_FROM to FENCE_TO.
func _fence() -> Array:
	var run := FENCE_TO - FENCE_FROM
	var posts := maxi(1, ceili(run.length() / POST_GAP))
	var boxes := []
	for i in posts + 1:
		var at := FENCE_FROM + run * (float(i) / posts)
		boxes.append(AABB(Vector3(at.x - POST_SIZE.x * .5, 0, at.y - POST_SIZE.z * .5), POST_SIZE))
	assert(is_zero_approx(run.y), "The lane fence runs along x")
	for height: float in RAIL_HEIGHTS:
		boxes.append(AABB(Vector3(minf(FENCE_FROM.x, FENCE_TO.x), height - RAIL_SIZE.y * .5, FENCE_FROM.y - RAIL_SIZE.x * .5),
			Vector3(absf(run.x), RAIL_SIZE.y, RAIL_SIZE.x)))
	return _boxes(boxes)


## The faces of boxes, open underneath where they stand on the ground.
static func _boxes(boxes: Array) -> Array:
	var quads := []
	for box: AABB in boxes:
		var a := box.position
		var b := box.end
		quads.append_array([
			[Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3.RIGHT],
			[Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z), Vector3.LEFT],
			[Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.UP],
			[Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), Vector3.FORWARD],
			[Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.BACK],
		])
		if a.y > 0.0:
			quads.append([Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.DOWN])
	return _wind(quads)


## Splits quads into triangles. The court's front faces wind clockwise, seen
## from the side the normal points to.
static func _wind(quads: Array) -> Array:
	var corners := []
	for quad: Array in quads:
		var normal: Vector3 = quad[4]
		var a: Vector3 = quad[0]
		var b: Vector3 = quad[1]
		var c: Vector3 = quad[2]
		var order := [0, 1, 2, 0, 2, 3]
		if (b - a).cross(c - a).dot(normal) > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		for k: int in order:
			corners.append([quad[k], normal])
	return corners


## Appends a vertex with the source vertex's colour, or the one given, and
## returns its index.
static func _copy_vertex(arrays: Array, source: int, point: Vector3, normal := Vector3.ZERO,
		color := Color(0, 0, 0, -1)) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	vertices.append(point)
	normals.append(normals[source] if normal == Vector3.ZERO else normal)
	for k in 4:
		tangents.append(tangents[source * 4 + k])
	colors.append(colors[source] if color.a < 0.0 else color)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	return vertices.size() - 1
