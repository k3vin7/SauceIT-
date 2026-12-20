extends ContaminableObject

## One spray-only body per district. Coats are allocated only where a shot
## lands. A shallow slice separates parallel surfaces (e.g. shelves and seats).
const Faces := preload("res://scripts/texas_prop_faces.gd")
const DEPTH := .25
const EXTENT := Vector2.ONE * (Faces.CELL + 1.)
const NEW_MESHES_PER_FRAME := 2
var sector: int
var _data: Faces
var _collision: CollisionShape3D
var _patches: Dictionary[Vector4i, ContaminationGrid] = {}
var _views: Dictionary[Vector4i, MeshInstance3D] = {}
var _dirty: Dictionary[Vector4i, bool] = {}
var _pending: Array[Vector4i] = []
var _uploads: Array[Vector4i] = []


func _rebuild() -> void:
	set_process(false)
	if _collision == null:
		_collision = CollisionShape3D.new()
		add_child(_collision)


func activate(data: Faces) -> void:
	if _data == data:
		return
	_data = data
	if not data:
		_collision.shape = null
		set_process(false)
		return
	if data.triangles.is_empty():
		data.triangles = data.shape.get_faces()
	_collision.shape = data.shape
	set_process(not _dirty.is_empty())


func _key(at: Vector3, normal: Vector3) -> Vector4i:
	var face := _face_for_normal(global_basis.inverse() * normal)
	if face < 0:
		return Vector4i(-1, 0, 0, 0)
	var axes: Array = FACE_BASIS[face]
	var p := to_local(at)
	return Vector4i(face, floori(p.dot(axes[1]) / Faces.CELL),
		floori(p.dot(axes[2]) / Faces.CELL), roundi(p.dot(axes[0]) / DEPTH))


func _center(key: Vector4i) -> Vector3:
	var axes: Array = FACE_BASIS[key.x]
	return axes[1] * ((key.y + .5) * Faces.CELL) + axes[2] * ((key.z + .5) * Faces.CELL) \
		+ axes[0] * (key.w * DEPTH)


func _project(key: Vector4i, at: Vector3) -> Vector2:
	var local := to_local(at) - _center(key)
	return Vector2(local.dot(FACE_BASIS[key.x][1]), local.dot(FACE_BASIS[key.x][2]))


func _grid(key: Vector4i) -> ContaminationGrid:
	if not _patches.has(key):
		var grid := ContaminationGrid.new()
		grid.configure(EXTENT, cell_size, body_color)
		grid.material.set_shader_parameter("paint_only", true)
		grid.material.set_shader_parameter("wall_face", true)
		_patches[key] = grid
	return _patches[key]


func position_brush(at: Vector3, normal: Vector3, brush: int) -> int:
	var key := _key(at, normal)
	if key.x < 0:
		return brush
	return _grid(key).position_brush(_project(key, at), brush)


func paint_mayo(at: Vector3, normal: Vector3, kind := ContaminationGrid.KIND_MAYO,
		brush := ContaminationGrid.BRUSH_POOL) -> Vector3i:
	var key := _key(at, normal)
	if key.x < 0:
		return Vector3i(-1, -1, -1)
	var cell := _grid(key).paint(_project(key, at), brush_radius, 1, -1, kind, brush)
	if cell.x < 0:
		return Vector3i(-1, -1, -1)
	_mark_dirty(key)
	# Reuse the two signed wall-cell integers. Each local grid fits in the
	# low byte; the upper bits carry U, 11 biased V bits and signed depth.
	return Vector3i(key.x, (key.y << 8) | cell.x,
		(key.w << 19) | ((key.z + 1024) << 8) | cell.y)


func paint_mayo_cell(face: int, cell: Vector2i, kind := ContaminationGrid.KIND_MAYO,
		brush := ContaminationGrid.BRUSH_POOL) -> void:
	if face < 0 or face >= FACE_BASIS.size():
		return
	var key := Vector4i(face, cell.x >> 8, ((cell.y >> 8) & 2047) - 1024, cell.y >> 19)
	_grid(key).paint_cell(Vector2i(cell.x & 255, cell.y & 255), brush_radius, 1, -1, kind, brush)
	_mark_dirty(key)


func _mark_dirty(key: Vector4i) -> void:
	if _dirty.has(key):
		return
	_dirty[key] = true
	if _views.has(key):
		_uploads.append(key)
	else:
		_pending.append(key)
	set_process(_data != null)


func _process(_delta: float) -> void:
	if not _data:
		return
	# A late join can restore a whole district in a single network poll.
	# Keep new shots responsive and apply repeated hits to existing masks
	# immediately, while distributing new geometry over several frames.
	for i in mini(NEW_MESHES_PER_FRAME, _pending.size()):
		var key: Vector4i = _pending.pop_back()
		var grid := _patches[key]
		if grid.painted_cell_count() == 0:
			_dirty.erase(key)
			continue
		var view := MeshInstance3D.new()
		view.mesh = _surface_mesh(key)
		view.material_override = grid.material
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = 65.
		view.visibility_range_end_margin = 5.
		view.position = _center(key)
		add_child(view)
		_views[key] = view
		_uploads.append(key)
	for key in _uploads:
		var grid := _patches[key]
		grid.upload_if_dirty()
		_views[key].visible = grid.painted_cell_count() > 0
		_dirty.erase(key)
	_uploads.clear()
	set_process(not _pending.is_empty())


func _surface_mesh(key: Vector4i) -> ArrayMesh:
	var center := _center(key)
	var normal: Vector3 = FACE_BASIS[key.x][0]
	var u: Vector3 = FACE_BASIS[key.x][1]
	var v: Vector3 = FACE_BASIS[key.x][2]
	var reach := (u.abs() + v.abs()) * (EXTENT.x * .5) + normal.abs() * DEPTH
	var low := Vector3i(((center - reach) / Faces.CELL).floor())
	var high := Vector3i(((center + reach) / Faces.CELL).floor())
	var nearby := {}
	for x in range(low.x, high.x + 1):
		for z in range(low.z, high.z + 1):
			for y in range(low.y, high.y + 1):
				var cell := Vector3i(x, y, z)
				if _data.cells.has(cell):
					for i in _data.cells[cell]:
						nearby[i] = true
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var p := _data.triangles
	var bounds := AABB(-reach, reach * 2.)
	for i: int in nearby:
		var a := p[i] - center
		var b := p[i+1] - center
		var c := p[i+2] - center
		if not bounds.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c)):
			continue
		var outward := (c-a).cross(b-a).normalized()
		# Let a stroke run across the next facet of a wheel or pipe, including
		# the edge where its dominant box face changes. Never project through
		# the back of the object or onto an orthogonal face.
		if outward.dot(normal) < .33:
			continue
		var polygon := PackedVector3Array([a, b, c])
		if not (bounds.has_point(a) and bounds.has_point(b) and bounds.has_point(c)):
			# Restrict long sloping triangles to this patch, so a stroke on
			# the roof does not appear several metres away on the same slope.
			for axis: Vector3 in [normal, u, v]:
				var half := DEPTH if axis == normal else EXTENT.x * .5
				polygon = Geometry3D.clip_polygon(polygon, Plane(axis, half))
				if polygon.size() < 3:
					break
				polygon = Geometry3D.clip_polygon(polygon, Plane(-axis, half))
				if polygon.size() < 3:
					break
		for j in range(1, polygon.size() - 1):
			for point: Vector3 in [polygon[0], polygon[j], polygon[j+1]]:
				# Share the lift across curved facets to avoid opening seams.
				vertices.append(point + normal * .006)
				normals.append(outward)
				uvs.append(Vector2(point.dot(u), point.dot(v)) / EXTENT + Vector2(.5, .5))
	var mesh := ArrayMesh.new()
	if not vertices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func face_count() -> int:
	return FACE_BASIS.size()


func cells_md5() -> String:
	var keys := _patches.keys()
	keys.sort()
	var parts := PackedStringArray()
	for key: Vector4i in keys:
		if _patches[key].painted_cell_count() > 0:
			parts.append(str(key) + _patches[key].cells_md5())
	return "|".join(parts)


func painted_face_cell_count(face: int) -> int:
	var count := 0
	for key in _patches:
		if key.x == face:
			count += _patches[key].painted_cell_count()
	return count


func painted_cell_count() -> int:
	var count := 0
	for key in _patches:
		count += _patches[key].painted_cell_count()
	return count


func snapshot_cells(face: int) -> PackedByteArray:
	var records := {}
	var keys := _patches.keys()
	keys.sort()
	for key: Vector4i in keys:
		if key.x == face and _patches[key].painted_cell_count() > 0:
			records[key] = _patches[key].snapshot()
	return var_to_bytes(records) if not records.is_empty() else PackedByteArray()


func restore_cells(face: int, cells: PackedByteArray) -> bool:
	var records: Variant = bytes_to_var(cells) if not cells.is_empty() else {}
	if not records is Dictionary:
		return false
	for key in records:
		if not key is Vector4i or key.x != face or not records[key] is PackedByteArray:
			return false
	for key in _patches:
		if key.x == face and not records.has(key):
			_patches[key].clear()
			_mark_dirty(key)
	for key: Vector4i in records:
		if not _grid(key).restore_cells(records[key]):
			return false
		_mark_dirty(key)
	return true
