extends SceneTree

# Use the Blender script's -- clip output. Bake the rigid wheel as one surface.
const DIR := "res://assets/enemies/Stage3_JamRoll/"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var model := args[1] if args.size() > 1 else "JamRoll"
	if model not in ["JamRoll", "CookieRoll", "MapleRoll"]:
		quit(1)
		return
	var path := args[0] if not args.is_empty() else DIR + model + "_frames.json"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for tri in data.geo.Pastry:
		var finish := .35 if tri[3] in ["Jam", "Glaze", "Berry", "Blush", "Ooze", "Gum", "Skin", "Flush", "Custard", "Coral"] else .76
		st.set_color(Color(data.palette[tri[3]]))
		for i in 3:
			var p: Array = tri[i]
			# Local shape key delta and distance offset. Dough vertices have zero delta.
			st.set_custom(0, Color(p[7], p[9], -p[8], p[10]))
			st.set_custom(1, Color(p[11], p[13], -p[12], p[14]))
			st.set_normal(Vector3(p[3], p[5], -p[4]).normalized())
			st.set_uv(Vector2(p[6], finish))
			st.add_vertex(Vector3(p[0], p[2], -p[1]))
	st.index()
	st.optimize_indices_for_cache()
	var mesh := st.commit()
	var offsets: PackedFloat32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	var reach := 0.0
	for i in range(0, offsets.size(), 4):
		reach = maxf(reach, absf(offsets[i]))
	print("Baked ", mesh.get_aabb(), " offset ", reach)
	if reach < .23:
		quit(1)
		return
	quit(ResourceSaver.save(mesh, DIR + model + ".res", ResourceSaver.FLAG_COMPRESS))
