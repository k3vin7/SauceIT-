extends SceneTree
## Pack the two staged glTF files with Godot 4.7.2 and --script ... -- <staging folder>.

const DEST := "res://assets/enemies/Stage3_Hiccup/"
const Ink := preload("res://scripts/enemy_ink.gd")
const PAYLOAD := ^"Hiccup/Skeleton3D:Dollop"
# Relative samples in the attack clip, which starts at frame 33 of the full take.
const RELEASE := 83 - 33
const RESET := 159 - 33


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


func _handoff(lob: Animation, walk: Animation) -> void:
	# Keep the swelling and gathering motion. Hand the payload to the gameplay
	# projectile at release, then let the authored refill emerge from the trough.
	for type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
		var track := lob.find_track(PAYLOAD, type)
		assert(track >= 0 and lob.track_get_key_count(track) == 209)
		var time := lob.track_get_key_time(track, RELEASE)
		var launch: Variant = lob.track_get_key_value(track, RELEASE)
		var empty: Variant = lob.track_get_key_value(track, RESET)
		for i in range(RESET - 1, RELEASE - 1, -1):
			lob.track_remove_key(track, i)
		# A sub-frame cut prevents a visible trail as the payload disappears.
		lob.track_insert_key(track, time - 0.001, launch)
		lob.track_insert_key(track, time - 0.0001, empty)
		# glTF omits constant tracks. Ensure a walk interrupt always restores the filling.
		if walk.find_track(PAYLOAD, type) == -1:
			var reset := walk.add_track(type)
			walk.track_set_path(reset, PAYLOAD)
			walk.track_insert_key(reset, 0.0, lob.track_get_key_value(track, 0))


func _initialize() -> void:
	var body := _import_glb("Hiccup")
	body.name = "Hiccup"
	body.rotation.y = PI # Blender -Y becomes +Z. Face Godot -Z like the burger.
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	var walk := player.get_animation(&"Waddle")
	var lob := player.get_animation(&"ChiliLob")
	assert(absf(walk.length - 32.0 / 30.0) < 0.001)
	assert(absf(lob.length - 208.0 / 30.0) < 0.001)
	walk.loop_mode = Animation.LOOP_LINEAR
	lob.loop_mode = Animation.LOOP_NONE
	_handoff(lob, walk)
	_save(body)
	body.free()

	var source := _import_glb("Chili")
	Ink.apply(source, true)
	var piece := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var chili := MeshInstance3D.new()
	chili.name = "Chili"
	chili.mesh = piece.mesh
	chili.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chili.set_surface_override_material(0, piece.get_active_material(0))
	_save(chili)
	chili.free()
	source.free()
	quit()
