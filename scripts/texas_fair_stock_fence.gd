@tool
extends "res://addons/level_designer/imported_map_mesh.gd"
## The two rails, their posts and the blocking beam are batched separately
## in Sector2.glb. Cut only the south fence, leaving the imported kit shared.
const FENCE_Z := -163.0
const WEST := -124.9
const EAST := -113.1
const ENTRY_WEST := -169.9
const ENTRY_EAST := -162.1
const POST_HALF := .11


func _refresh_mesh() -> void:
	super()
	if mesh == null or source_node.is_empty():
		return
	var arrays := mesh.surface_get_arrays(0)
	match source_node.get_name(source_node.get_name_count() - 1):
		&"Livestock__N2_P1":
			_move_posts(arrays[Mesh.ARRAY_VERTEX])
		&"Livestock__Wide":
			_open_paths(arrays, POST_HALF)
		&"Solid_Livestock":
			_open_paths(arrays, 0.0)
		_:
			return
	var cut := ArrayMesh.new()
	cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	cut.surface_set_material(0, mesh.surface_get_material(0))
	mesh = cut


func _move_posts(vertices: PackedVector3Array) -> void:
	# The source fence has 23 equal bays from x=-86 to -198. Reuse the
	# displaced third post to halve the span just west of the new opening.
	const SPACING := 112.0 / 23.0
	var centers := {
		6: EAST + POST_HALF, 7: WEST - POST_HALF,
		8: lerpf(WEST - POST_HALF, -86.0 - 9 * SPACING, .5),
		16: ENTRY_EAST + POST_HALF, 17: ENTRY_WEST - POST_HALF,
	}
	for index in vertices.size():
		var point := vertices[index]
		if absf(point.z - FENCE_Z) > .12:
			continue
		var bay := roundi((-86.0 - point.x) / SPACING)
		if not centers.has(bay):
			continue
		var offset := point.x - (-86.0 - bay * SPACING)
		if absf(offset) <= .12:
			point.x = centers[bay] + signf(offset) * POST_HALF
			vertices[index] = point


func _open_paths(arrays: Array, overlap: float) -> void:
	# Split off the return lane, then cut the public entrance in the west run.
	_split_beams(arrays, -86.0, WEST - overlap, EAST + overlap)
	_split_beams(arrays, WEST - overlap, ENTRY_WEST - overlap, ENTRY_EAST + overlap)


func _beam_end(at: Vector3, end_x: float) -> bool:
	return absf(at.z - FENCE_Z) < 1.5 and (absf(at.x - end_x) < .015 or absf(at.x + 198.0) < .015)


func _split_beams(arrays: Array, end_x: float, west: float, east: float) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var copies: Dictionary[int, int] = {}
	for start in range(0, indices.size(), 3):
		if not (_beam_end(vertices[indices[start]], end_x) and _beam_end(vertices[indices[start + 1]], end_x)
				and _beam_end(vertices[indices[start + 2]], end_x)):
			continue
		# Retain each outside end. A copy of the opposite end terminates the
		# shortened beam, including the end caps on the collision diamond.
		for corner in range(start, start + 3):
			var index := indices[corner]
			var point := vertices[index]
			var left := point.x < west
			if not copies.has(index):
				copies[index] = vertices.size()
				point.x = east if left else west
				vertices.append(point)
				arrays[Mesh.ARRAY_NORMAL].append(arrays[Mesh.ARRAY_NORMAL][index])
				if arrays[Mesh.ARRAY_COLOR] != null:
					arrays[Mesh.ARRAY_COLOR].append(arrays[Mesh.ARRAY_COLOR][index])
				if arrays[Mesh.ARRAY_TANGENT] != null:
					var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
					tangents.append_array(tangents.slice(index * 4, index * 4 + 4))
			indices[corner] = index if left else copies[index]
			indices.append(copies[index] if left else index)
