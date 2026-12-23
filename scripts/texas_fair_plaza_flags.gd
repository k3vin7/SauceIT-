@tool
extends "res://addons/level_designer/imported_map_mesh.gd"
## The market mesh holds both the bunting and nine 10 x 16 m decks.
## The top triangles are also the patio paint receivers.
const Paving := preload("res://scripts/texas_fair_paving.gd")
var patio_faces := PackedVector3Array()

## Both halves of the cable cross the approach at z=165. Lift its two
## post tops and the bunting together to clear the new shelter sign.
@export var lift := 1.75:
	set(value):
		lift = value
		_refresh_mesh()


func _refresh_mesh() -> void:
	super._refresh_mesh()
	patio_faces.clear()
	if mesh == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var lift_flags := lift != 0.0 and mesh.get_aabb().position.z < 166.0
	if lift_flags:
		for i in vertices.size():
			var p := vertices[i]
			if absf(p.z - 165.) < .24 and absf(p.x) < 14.7 and p.y > 5.:
				vertices[i].y += lift
		arrays[Mesh.ARRAY_VERTEX] = vertices
	for i in range(0, indices.size(), 3):
		var first := indices[i]
		var kind := colors[first].a8
		if kind != 2 and kind != Paving.PATIO:
			continue
		var tri := PackedVector3Array([vertices[first], vertices[indices[i + 1]], vertices[indices[i + 2]]])
		if not is_equal_approx(tri[0].y, tri[1].y) or not is_equal_approx(tri[0].y, tri[2].y) \
				or absf(tri[0].y - .133) > .001:
			continue
		_patio_corners(tri, indices, i, colors)
		patio_faces.append_array(tri)
	arrays[Mesh.ARRAY_COLOR] = colors
	var adjusted := ArrayMesh.new()
	adjusted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	adjusted.surface_set_material(0, mesh.surface_get_material(0))
	mesh = adjusted

# The diagonal bisects the slab. Its shortest edge identifies the 10 m
# axis regardless of triangle order or deck rotation. Store the two corner
# bits in colour instead of adding UVs to all the unrelated stall meshes.
static func _patio_corners(tri: PackedVector3Array, indices: PackedInt32Array,
		first: int, colors: PackedColorArray) -> void:
	var center := Vector3.ZERO
	var across := Vector3.ZERO
	var longest := 0.0
	var shortest := INF
	for i in 3:
		var edge := tri[i] - tri[i - 1]
		var d := edge.length_squared()
		if d > longest:
			longest = d
			center = (tri[i] + tri[i - 1]) * .5
		if d < shortest:
			shortest = d
			across = edge
	if (across.x if absf(across.x) >= absf(across.z) else across.z) < 0.0:
		across = -across
	var along := across.cross(Vector3.UP)
	for i in 3:
		var offset := tri[i] - center
		colors[indices[first + i]] = Color(float(across.dot(offset) > 0.0),
				float(along.dot(offset) > 0.0), 0.0, Paving.PATIO / 255.0)
