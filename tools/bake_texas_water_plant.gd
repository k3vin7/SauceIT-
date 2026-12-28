extends SceneTree
## Import the Blender handoff as one indexed mesh per reusable fitting.
## Run Stage3_WaterPlant_build.py first, then Invoke-GodotCheck.ps1 -Script res://tools/bake_texas_water_plant.gd
const SOURCE := "res://../outputs/texas_pipeworks/Stage3_WaterPlant.json"
const OUTPUT := "res://assets/props/Stage3_WaterPlant/Stage3_WaterPlant.res"


func _initialize() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not data is Dictionary or not data.has("parts") or data.parts.is_empty():
		push_error("Build the Texas water plant models in Blender first")
		quit(1)
		return
	var library := MeshLibrary.new()
	var triangles := 0
	for part: Dictionary in data.parts:
		var mesh := _fitting(part, data.palette)
		if mesh == null or library.find_item_by_name(part.name) != -1:
			push_error("Invalid water plant part %s" % part.name)
			quit(1)
			return
		var id := library.get_last_unused_item_id()
		library.create_item(id)
		library.set_item_name(id, part.name)
		library.set_item_mesh(id, mesh)
		triangles += mesh.surface_get_array_index_len(0) / 3
	var error := ResourceSaver.save(library, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error(error_string(error))
	else:
		print("TEXAS_WATER_PLANT_OK parts=", library.get_item_list().size(), " triangles=", triangles)
	quit(0 if error == OK else 1)


func _fitting(part: Dictionary, palette: Dictionary) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for p: Array in part.vertices:
		vertices.append(Vector3(p[0], p[1], p[2]))
	for n: Array in part.normals:
		normals.append(Vector3(n[0], n[1], n[2]).normalized())
	var offset := 0
	for i in part.faces.size():
		var face: Array = part.faces[i]
		var finish: Array = palette[part.inks[i]]
		var color := Color.from_string(finish[1], Color.WHITE)
		# Godot uses clockwise front faces. Keep the Blender corner
		# normals to blend round walls while retaining hard machined edges.
		for j in range(2, face.size()):
			for k: int in [0, j, j - 1]:
				surface.set_color(color)
				surface.set_uv(Vector2(finish[0], part.ao[offset + k]))
				surface.set_normal(normals[offset + k])
				surface.add_vertex(vertices[face[k]])
		offset += face.size()
	if offset != normals.size() or offset != part.ao.size():
		return null
	surface.index()
	surface.optimize_indices_for_cache()
	var mesh := surface.commit()
	mesh.resource_name = "Stage3_" + part.name
	return mesh
