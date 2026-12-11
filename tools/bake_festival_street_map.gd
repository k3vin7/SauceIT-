extends SceneTree

class StreetBuilder extends "res://scripts/mayo_prototype.gd":
	func _ready() -> void:
		_build_street()


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var production := OS.get_cmdline_user_args().has("--create-production")
	var directory := "res://maps/festival_street" if production else "res://.godot/festival_street_bake"
	if production and DirAccess.dir_exists_absolute(directory):
		push_error("The Festival Street destination already exists.")
		quit(1)
		return
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		quit(error)
		return
	StreetMap.layout_override = null
	var builder := StreetBuilder.new()
	root.add_child(builder)
	var map := Node3D.new()
	map.name = "FestivalStreetMap"
	var ground := GridMap.new()
	ground.name = "Ground"
	var library := MeshLibrary.new()
	var paver := BoxMesh.new()
	paver.size = Vector3(StreetMap.CELL, 0.08, StreetMap.CELL)
	var pavement := StandardMaterial3D.new()
	pavement.albedo_color = Color("64676b")
	paver.material = pavement
	library.create_item(0)
	library.set_item_name(0, "Street")
	library.set_item_mesh(0, paver)
	ground.mesh_library = library
	ground.cell_size = Vector3(StreetMap.CELL, 0.1, StreetMap.CELL)
	ground.position = StreetMap.cell_corner(Vector2i.ZERO)
	ground.cell_center_y = false
	for cell: Vector2i in StreetMap.floor_cells():
		ground.set_cell_item(Vector3i(cell.x, 0, cell.y), 0)
	map.add_child(ground)
	ground.owner = map
	var groups := {}
	for key in ["Buildings", "FoodStalls", "VendingMachines", "Landmarks"]:
		var group := Node3D.new()
		group.name = key
		groups[key] = group
	for node: Node3D in builder.get_children():
		var group: Node3D = groups[_category(node)]
		node.reparent(group, false)
	var stage := Node3D.new()
	stage.name = "StagePlatform"
	var landmarks: Node3D = groups["Landmarks"]
	landmarks.add_child(stage)
	landmarks.get_node("Stage").reparent(stage, false)
	landmarks.get_node("StageLip").reparent(stage, false)
	var tower := landmarks.get_node("KodanikeTorn")
	tower.set_meta(&"street_blocking_size",
		Vector3(StreetMap.TOWER_RADIUS * 2.0, StreetMap.TOWER_HEIGHT, StreetMap.TOWER_RADIUS * 2.0))
	for index in builder._refill_stations.size():
		var station: Dictionary = builder._refill_stations[index]
		var stall: Node3D = groups["FoodStalls"].get_child(index)
		var marker := Marker3D.new()
		marker.name = "Refill"
		marker.position = station.position
		marker.rotation.y = atan2(station.facing.x, station.facing.z)
		marker.set_meta(&"street_sauce", station.sauce)
		stall.add_child(marker)
		var pivot := Vector3(marker.position.x, 0.0, marker.position.z)
		for child: Node3D in stall.get_children():
			child.position -= pivot
		stall.position = pivot
	var enemies := Node3D.new()
	enemies.name = "EnemySpawns"
	map.add_child(enemies)
	enemies.owner = map
	for index in builder.ENEMY_SPAWNS.size():
		var spawn: Array = builder.ENEMY_SPAWNS[index]
		_marker(enemies, map, "Bruiser%02d" % index, StreetMap.from_pixels(spawn[0], spawn[1]))
	var fry: Array = builder.FRY_STALKER_SPAWN
	_marker(enemies, map, "FryStalker", StreetMap.from_pixels(fry[0], fry[1]))
	var output := Node3D.new()
	root.add_child(output)
	for group: Node3D in groups.values():
		output.add_child(group)
		_clean_generated_children(group, group)
		var destination := directory.path_join(String(group.name).to_snake_case() + ".tscn")
		error = _save(group, destination)
		if error != OK:
			break
		var part := (load(destination) as PackedScene).instantiate()
		map.add_child(part)
		part.owner = map
	if error == OK:
		error = _save(map, directory.path_join("festival_street_map.tscn"))
	print("BAKE_FESTIVAL_STREET ", error_string(error))
	for group: Node3D in groups.values():
		if group.get_parent() == null:
			group.free()
	output.free()
	map.free()
	builder.free()
	quit(0 if error == OK else 1)


func _category(node: Node3D) -> String:
	if node.name.begins_with("StreetWall"):
		return "Buildings"
	if node.name.begins_with("Stall"):
		return "FoodStalls"
	if node.name.begins_with("VendingMachine"):
		return "VendingMachines"
	return "Landmarks"


func _marker(parent: Node3D, map: Node3D, marker_name: String, position: Vector3) -> void:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.position = position
	parent.add_child(marker)
	marker.owner = map


func _clean_generated_children(parent: Node, owner_node: Node) -> void:
	for child in parent.get_children():
		child.owner = owner_node
		if child is ContaminableObject or child is StallRoof:
			for generated in child.get_children():
				generated.free()
			if child is StallRoof:
				child.set_meta(&"street_roof_radius", child.radius)
				child.set_meta(&"street_roof_height", child.height)
			else:
				child.set_meta(&"street_corner_cut", child.collision_corner_cut)
				if child.visible_surface:
					_add_box_preview(child, owner_node)
		elif not child.scene_file_path.is_empty():
			# Imported booth materials and gameplay groups are applied by the same runtime builder.
			for group in ["food_booth_visual", "food_truck_visual"]:
				if child.is_in_group(group):
					child.remove_from_group(group)
					child.add_to_group(group, true)
		else:
			_clean_generated_children(child, owner_node)


func _add_box_preview(body: ContaminableObject, owner_node: Node) -> void:
	var view := MeshInstance3D.new()
	view.name = "EditorPreview"
	var geometry := BoxMesh.new()
	geometry.size = body.size
	var material := StandardMaterial3D.new()
	material.albedo_color = body.body_color
	geometry.material = material
	view.mesh = geometry
	body.add_child(view)
	view.owner = owner_node
	body.set_meta("_edit_group_", true)


func _save(root_node: Node, path: String) -> Error:
	var packed := PackedScene.new()
	var error := packed.pack(root_node)
	return ResourceSaver.save(packed, path) if error == OK else error
