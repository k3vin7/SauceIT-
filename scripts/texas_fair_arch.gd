@tool
extends "res://addons/level_designer/imported_map_mesh.gd"
## The red entrance and the distant blue arch share one imported surface.
const SOURCE_Z := 339.0

@export var entrance_z := SOURCE_Z:
	set(value):
		entrance_z = value
		_refresh_mesh()


func _refresh_mesh() -> void:
	super._refresh_mesh()
	if mesh == null or entrance_z == SOURCE_Z:
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		if absf(vertices[i].z - SOURCE_Z) < 2.0:
			vertices[i].z += entrance_z - SOURCE_Z
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var arches := ArrayMesh.new()
	arches.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	arches.surface_set_material(0, mesh.surface_get_material(0))
	mesh = arches


func align_pillar(at: Vector3) -> Vector3:
	# The pedestal and column each have a matching paintable collider.
	if is_equal_approx(at.z, SOURCE_Z) and is_equal_approx(absf(at.x), 8.8):
		at.z = entrance_z
	return at
