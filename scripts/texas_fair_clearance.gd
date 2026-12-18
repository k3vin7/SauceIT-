@tool
extends "res://addons/level_designer/imported_map_mesh.gd"
## Remove one complete prop group from an imported batch. Each authored
## rectangle lies in the empty space between groups, in source XZ coordinates.
@export var clearance: Rect2:
	set(value):
		clearance = value
		_refresh_mesh()


func _refresh_mesh() -> void:
	super()
	if mesh == null or source_node.is_empty() or not clearance.has_area():
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		if _inside(vertices[indices[i]]) and _inside(vertices[indices[i + 1]]) and _inside(vertices[indices[i + 2]]):
			continue
		keep.append(indices[i])
		keep.append(indices[i + 1])
		keep.append(indices[i + 2])
	arrays[Mesh.ARRAY_INDEX] = keep
	var trimmed := ArrayMesh.new()
	trimmed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	trimmed.surface_set_material(0, mesh.surface_get_material(0))
	mesh = trimmed


func _inside(point: Vector3) -> bool:
	return clearance.has_point(Vector2(point.x, point.z))
