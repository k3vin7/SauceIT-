extends SceneTree
## Bake the Blender builders' JSON handoff from ../outputs into one surface
## per prop. Blender -Y faces the customer, Godot +Z faces the customer.
func _initialize() -> void:
	var gear := OS.get_cmdline_user_args().has("gear")
	var jobs: Array = []
	if gear:
		jobs = JSON.parse_string(FileAccess.get_file_as_string("res://../outputs/Stage3_FairGear.json"))
	else:
		for stand in ["Stage3_SauceRack", "Stage3_SaucePumps"]:
			var source := "res://../outputs/%s.json" % stand
			jobs.append(JSON.parse_string(FileAccess.get_file_as_string(source)))
	for data: Dictionary in jobs:
		var name: String = data.name
		if name != name.get_file() or not name.begins_with("Stage3_"):
			push_error("Invalid fair prop name")
			quit(1)
			return
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		var points := PackedVector3Array()
		for v: Array in data.vertices:
			points.append(Vector3(v[0], v[2], -v[1]))
		for i in data.faces.size():
			var face: Array = data.faces[i]
			var tint := Color.from_string(data.palette[data.colors[i]], Color.WHITE)
			var a := points[face[0]]
			var normal := (points[face[1]] - a).cross(points[face[2]] - a).normalized()
			for k in range(2, face.size()):
				for index in [0, k, k - 1]:
					mesh.set_color(tint)
					mesh.set_normal(normal)
					mesh.add_vertex(points[face[index]])
		mesh.index()
		var finish := StandardMaterial3D.new()
		finish.vertex_color_use_as_albedo = true
		finish.vertex_color_is_srgb = true
		finish.roughness = .87
		mesh.set_material(finish)
		var result := mesh.commit()
		result.resource_name = name
		var path := "res://assets/props/%s/%s.res" % ["Stage3_FairGear" if gear else name, name]
		var error := ResourceSaver.save(result, path, ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			push_error(error_string(error))
			quit(1)
			return
		print(name, "  ", result.get_aabb(), "  surfaces ", result.get_surface_count())
	quit()
