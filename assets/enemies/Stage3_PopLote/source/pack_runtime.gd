extends SceneTree
## Pack the two staged glTF files with Godot 4.7.2 and --script ... -- <staging folder>.

const DEST := "res://assets/enemies/Stage3_PopLote/"
const Ink := preload("res://scripts/enemy_ink.gd")


func _import_glb(variant: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var source := OS.get_cmdline_user_args()[0].path_join(variant + ".glb")
	var error := doc.append_from_file(source, state)
	assert(error == OK)
	var node := doc.generate_scene(state, 30.0, true) as Node3D
	var piece := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	assert(piece.mesh.get_surface_count() == 1)
	var colors: PackedColorArray = piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert(not colors.is_empty() and colors.count(colors[0]) < colors.size())
	print(variant, " ", piece.mesh.get_aabb())
	return node


func _save(node: Node3D) -> void:
	var scene := PackedScene.new()
	var error := scene.pack(node)
	assert(error == OK)
	error = ResourceSaver.save(scene, DEST + node.name + ".scn", ResourceSaver.FLAG_COMPRESS)
	assert(error == OK)


func _initialize() -> void:
	_build.call_deferred()


func _verify() -> void:
	var scene: PackedScene = ResourceLoader.load(DEST + "PopLote.scn", "", ResourceLoader.CACHE_MODE_IGNORE)
	var body := scene.instantiate() as Node3D
	root.add_child(body)
	var rig := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	var scales: Array[int] = []
	var lime := rig.find_bone("Lime")
	assert(lime != -1)
	for i in rig.get_bone_count():
		var bone := rig.get_bone_name(i)
		if bone.begins_with("Kernel") or bone.begins_with("Seed") or bone == "Crema":
			scales.append(i)
	assert(scales.size() == 37)
	for clip in [&"Waddle", &"Shake", &"Waddle"]:
		player.play(clip)
		var elapsed := 0
		for k in range(roundi(player.current_animation_length * 60)):
			player.seek(k / 60.0, true)
			var gone := 0
			for i in scales:
				if rig.get_bone_pose_scale(i).x < 0.05:
					gone += 1
			if clip == &"Waddle" or k >= 218:
				assert(gone == 37)
			elif k < 41:
				assert(gone == 0)
			assert(gone >= elapsed)
			assert(rig.get_bone_global_pose(lime).origin.y > 1.6)
			elapsed = gone
	body.free()
	print("Reloaded Waddle -> Shake -> Waddle, checked 37 stripped groups and lime attachment.")


func _build() -> void:
	var body := _import_glb("PopLote")
	body.name = "PopLote"
	body.rotation.y = PI # Blender -Y becomes +Z. Face Godot -Z like the burger.
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	print(player.get_animation_list())
	var walk := player.get_animation(&"Waddle")
	var shake := player.get_animation(&"Shake")
	assert(absf(walk.length - 20.0 / 30.0) < 0.001)
	assert(absf(shake.length - 156.0 / 30.0) < 0.001)
	walk.loop_mode = Animation.LOOP_LINEAR
	shake.loop_mode = Animation.LOOP_NONE
	# Some imports omit constant tracks. The walk must start stripped even
	# when a late arrival never sees the initial animation.
	var hidden := 0
	for i in shake.get_track_count():
		var path := shake.track_get_path(i)
		var type := shake.track_get_type(i)
		if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var last: Variant = shake.track_get_key_value(i, shake.track_get_key_count(i) - 1)
		if walk.find_track(path, type) < 0:
			var j := walk.add_track(type)
			walk.track_set_path(j, path)
			walk.track_insert_key(j, 0.0, last)
		if type == Animation.TYPE_SCALE_3D and last.x < 0.05:
			hidden += 1
			assert(walk.track_get_key_value(walk.find_track(path, type), 0).x < 0.05)
	print("Stripped kernel groups plus crema: ", hidden)
	assert(hidden == 37)
	_save(body)
	body.free()

	var source := _import_glb("Popcorn")
	Ink.apply(source, true)
	var piece := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var corn := MeshInstance3D.new()
	corn.name = "Popcorn"
	corn.mesh = piece.mesh
	corn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corn.set_surface_override_material(0, piece.get_active_material(0))
	_save(corn)
	corn.free()
	source.free()
	_verify()
	quit()
