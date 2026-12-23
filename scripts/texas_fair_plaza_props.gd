@tool
extends "res://addons/level_designer/imported_map_mesh.gd"
## The old entrance and market meshes include their own floors. Exclude
## only the paving under the new walk, so furniture stays in its saved
## position and the old slabs cannot intercept sauce below the surface.
const HEIGHT := .066
const SOUTH_EDGE := 347.0


func _refresh_mesh() -> void:
	super._refresh_mesh()
	if mesh == null:
		return
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var retained := PackedInt32Array()
	var entrance := source_node == NodePath("./Entrance")
	var plaza := source_node == NodePath("./BigTexPlaza")
	var planting := String(source_node).begins_with("./EntrancePlanting__")
	var garden := String(source_node).begins_with("./RefugePlanting__")
	for i in range(0, indices.size(), 3):
		var index := indices[i]
		var a := points[index]
		var tint := colors[index]
		if planting and _displaced_undergrowth(a, tint):
			continue
		if garden and tint.a8 == 8 and replaced_bed(a):
			continue
		var paving := tint.a8 == 2
		# The oldest red disc predates the paving material flag.
		if not paving and plaza:
			paving = tint.r8 == 149 and tint.g8 == 77 and tint.b8 == 71
		if paving and a.y <= HEIGHT:
			var b := points[indices[i + 1]]
			var c := points[indices[i + 2]]
			if maxf(b.y, c.y) <= HEIGHT:
				if maxf(a.z, maxf(b.z, c.z)) < SOUTH_EDGE:
					continue
				if entrance:
					# The approach behind the fence remains part of the scenery.
					for j in range(i, i + 3):
						var id := indices[j]
						points[id].z = maxf(points[id].z, SOUTH_EDGE)
		retained.append(indices[i])
		retained.append(indices[i + 1])
		retained.append(indices[i + 2])
	arrays[Mesh.ARRAY_INDEX] = retained
	arrays[Mesh.ARRAY_VERTEX] = points
	var fixtures := ArrayMesh.new()
	fixtures.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	fixtures.surface_set_material(0, mesh.surface_get_material(0))
	mesh = fixtures


## The two irregular sod patches are now part of the curb-bounded gardens.
## Apply this test to both the imported scenery and the original paint mesh.
static func replaced_bed(at: Vector3) -> bool:
	return absf(at.x) < 45.0 and at.z > 220.0 and at.z < 240.0


## These two planting batches predate the market. Drop whole clumps at the
## grocer stalls, and the scattered rocks and low shrubs beneath the patios.
## The seven-sided trunks, their root flares and the outer crowns stay put.
static func _displaced_undergrowth(at: Vector3, tint: Color) -> bool:
	if at.z > 266.0 and at.z < 283.0:
		return true
	if at.z < 242.0 or at.z > 254.0 or at.y > 2.3:
		return false
	if tint.a8 == 6:
		return absf(at.x) < 38.8
	var trunk := tint.r8 == 99 and tint.g8 == 74 and tint.b8 == 60
	return tint.a8 == 0 and not trunk
