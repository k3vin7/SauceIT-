extends SceneTree
## Bake the authored GLB placement trees as text scenes, preserving the imported
## mesh resources and the node names consumed by the streaming and paint code.
const SECTORS := preload("res://scripts/texas_fair_sectors.gd")
const MESH_SCRIPT := preload("res://addons/level_designer/imported_map_mesh.gd")
const SOURCE_DIR := "res://assets/props/Stage3_TexasFair/"
const MIDWAY := SOURCE_DIR + "MidwayFestival/Stage3_MidwayFestival.glb"


func _initialize() -> void:
	var production := OS.get_cmdline_user_args().has("--create-production")
	var output := "res://maps/texas_fair" if production else "res://.godot/texas_fair_map_bake"
	if production and DirAccess.dir_exists_absolute(output):
		push_error("The Texas Fair destination already exists.")
		quit(1)
		return
	var result := DirAccess.make_dir_recursive_absolute(output)
	if result != OK:
		quit(result)
		return
	var paths := [SECTORS.SCENES + "Shared.glb"]
	for index in SECTORS.NAMES.size():
		paths.append(SECTORS.SCENES + "Sector%d.glb" % index)
	paths.append(MIDWAY)
	var overview := Node3D.new()
	overview.name = "TexasFairMap"
	for path: String in paths:
		var output_name := path.get_file().get_basename().to_snake_case()
		var destination := output.path_join(output_name + ".tscn")
		result = _bake(path, destination)
		if result != OK:
			break
		var zone := (load(destination) as PackedScene).instantiate()
		overview.add_child(zone)
		zone.owner = overview
	if result == OK:
		result = _save(overview, output.path_join("texas_fair_map.tscn"))
	overview.free()
	print("BAKE_TEXAS_FAIR ", error_string(result))
	quit(0 if result == OK else 1)


func _bake(path: String, destination: String) -> Error:
	var source := load(path) as PackedScene
	if source == null:
		return ERR_CANT_OPEN
	var root := source.instantiate() as Node3D
	var count := 0
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var source_node := "./" + String(root.get_path_to(node))
		node.set_script(MESH_SCRIPT)
		node.source = source
		node.source_node = NodePath(source_node)
		count += 1
	_own(root, root)
	var result := _save(root, destination)
	root.free()
	print("%s: %d individual meshes" % [destination, count])
	return result


func _own(parent: Node, root: Node) -> void:
	for child in parent.get_children():
		child.owner = root
		_own(child, root)


func _save(root: Node, destination: String) -> Error:
	var scene := PackedScene.new()
	var error := scene.pack(root)
	return ResourceSaver.save(scene, destination) if error == OK else error
