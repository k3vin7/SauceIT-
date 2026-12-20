extends SceneTree
## Run in the game project with --script <this script> -- <staging folder>.

const DEST := "res://assets/enemies/Stage3_FlutterBurger/"

func _initialize() -> void:
	for variant in ["Flap", "Flip", "Flop"]:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var source := OS.get_cmdline_user_args()[0].path_join(variant + ".glb")
		assert(doc.append_from_file(source, state) == OK)
		var body := doc.generate_scene(state, 30.0, true) as Node3D
		var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var piece := body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		print(variant, " ", piece.mesh.get_aabb(), " ", player.get_animation_list())
		assert(piece.mesh.get_surface_count() == 1 and piece.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR)
		for clip in [&"Flutter", &"SnapRush"]:
			var anim := player.get_animation(clip)
			print(clip, " ", anim.length, " ", anim.get_track_count())
			assert(absf(anim.length - 2.0/3.0) < .001)
			anim.loop_mode = Animation.LOOP_LINEAR
		# Blender -Y exports facing Godot +Z.
		body.rotation.y = PI
		body.name = variant
		var scene := PackedScene.new()
		assert(scene.pack(body) == OK)
		assert(ResourceSaver.save(scene, DEST + variant + ".scn", ResourceSaver.FLAG_COMPRESS) == OK)
		body.free()
	quit()
