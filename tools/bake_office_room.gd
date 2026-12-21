extends SceneTree

## Regenerate after editing the office in the editor:
## godot --headless --path . --script res://tools/bake_office_room.gd
const SOURCE := "res://maps/command.tscn"
const DESTINATION := "res://maps/command_runtime.scn"
const KEEP_PATHS := ["MapScreen/Screen", "Locker/Body",
	"ShowerBooth/Curtain", "ShowerBooth/CurtainRail", "ShowerBooth/ShowerHead", "ShowerBooth/Valve"]
## The baked room carries a list of its boxes under this metadata key, for the
## firing range to lay sauce on (`PracticeRange.walls`): [transform, size, solid,
## follow] per box. `solid` is whether a body is stopped by it. `follow` is the
## path of the node the sauce rides on when the thing moves after the bake (a
## curtain drawn, a locker door swung, a reel spun), or "" for what stays put.
const SAUCE_BOXES := "sauce_boxes"
## Too small to show a splat. Curved parts store the actual triangles in
## slot 5, in the paint body's coordinates. The box still sizes the UV grids.
const SAUCE_MIN_SIDE := 0.06
## Made of light, so sauce flies straight through and leaves nothing: the
## doctor's figure and the beam that projects it. The pedestal under them is
## real metal and takes sauce like anything else.
const SAUCE_NEVER := ["DoctorHologram/Doctor", "DoctorHologram/Beam"]
## Things that move after the bake. Each keeps a node of its own in the baked
## room (never merged into the batch), so the sauce on it has something to follow.
const SAUCE_MOVING := ["ShowerBooth/Curtain", "ShowerBooth/ShowerHead", "DoctorHologram", "Locker/Door",
	"Locker/Body",
	"MapScreen/Screen"]
## Furniture the team can move around the office after the bake (`OfficeDecor`,
## `reports/luxury_economy_plan_2026_12_06.md`). Their other boxes ride on the
## furniture's own node, offset as they were baked (a fifth entry), so the sauce on
## a moved locker goes with it. Where each starts and the floor it covers in its
## own space are listed under `FURNITURE_META`: [path, place, floor rect, top].
const FURNITURE := ["Locker", "PartsWorkbench", "TrophyShelf", "Transmitter", "Safe", "DoctorHologram",
	"Rug", "Decor/PlantCorner", "Decor/PlantDoor"]
const FURNITURE_META := "furniture"
## Things that stay put and nothing may be set down on: their floor rects, in the
## room's space, under `FIXED_META`. The storage terminal stands on the sideboard.
const FIXED := ["MapScreen", "Decor/Sideboard"]
const FIXED_META := "fixed_floor"


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	var office := (load(SOURCE) as PackedScene).instantiate() as Node3D
	root.add_child(office)
	await process_frame
	office.set_meta(SAUCE_BOXES, _sauce_boxes(office))
	office.set_meta(FURNITURE_META, _furniture(office))
	office.set_meta(FIXED_META, _fixed_floor(office))
	var groups := {}
	for node in office.find_children("*", "CSGShape3D", true, false):
		var shape := node as CSGShape3D
		if not shape.is_root_shape():
			continue
		var mesh := shape.bake_static_mesh()
		if mesh == null or mesh.get_surface_count() == 0:
			push_error("Cannot bake office shape %s" % office.get_path_to(shape))
			quit(1)
			return
		var parent := shape.get_parent() as Node3D
		var separate := shape.use_collision or not shape.visible \
			or _moves(str(office.get_path_to(shape))) \
			or shape.get_child_count() > 0 or str(office.get_path_to(shape)) in KEEP_PATHS
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if material is BaseMaterial3D and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				separate = true
			if material is ShaderMaterial and material.shader.code.contains("ALPHA"):
				separate = true
		if separate:
			_replace_shape(office, parent, shape, mesh)
		else:
			var surfaces: Dictionary = groups.get_or_add(parent, {})
			for index in mesh.get_surface_count():
				var material := mesh.surface_get_material(index)
				if not surfaces.has(material):
					var builder := SurfaceTool.new()
					builder.begin(Mesh.PRIMITIVE_TRIANGLES)
					builder.set_material(material)
					surfaces[material] = builder
				surfaces[material].append_from(mesh, index, shape.transform)
			shape.free()
	for parent: Node3D in groups:
		var batch_mesh := ArrayMesh.new()
		for builder: SurfaceTool in groups[parent].values():
			builder.commit(batch_mesh)
		var batch := MeshInstance3D.new()
		batch.name = "BakedDecor"
		batch.mesh = batch_mesh
		parent.add_child(batch)
		batch.owner = office
	var scene := PackedScene.new()
	var error := scene.pack(office)
	if error == OK:
		error = ResourceSaver.save(scene, DESTINATION, ResourceSaver.FLAG_COMPRESS)
	if error == OK:
		print("OFFICE_ROOM_BAKED ", DESTINATION)
	else:
		push_error("Could not save the baked office: %s" % error_string(error))
	office.queue_free()
	await process_frame
	quit(0 if error == OK else 1)


## Every box in the room that sauce can be shown on, in the room's own space.
## Floors are left out: the range's floor grid already covers them.
func _sauce_boxes(office: Node3D) -> Array:
	var boxes: Array = []
	for node in office.find_children("*", "CSGShape3D", true, false):
		var shape := node as CSGShape3D
		var path := str(office.get_path_to(shape))
		if not shape.is_root_shape() or not shape.is_visible_in_tree() or shape.get_child_count() > 0 \
				or str(shape.name).begins_with("Floor") or _starts_with_any(path, SAUCE_NEVER):
			continue
		var size := Vector3.ZERO
		if shape is CSGBox3D:
			size = (shape as CSGBox3D).size
		elif shape is CSGCylinder3D:
			var cylinder := shape as CSGCylinder3D
			size = Vector3(cylinder.radius * 2.0, cylinder.height, cylinder.radius * 2.0)
		elif shape is CSGSphere3D:
			size = Vector3.ONE * (shape as CSGSphere3D).radius * 2.0
		else:
			continue
		var place := office.global_transform.affine_inverse() * shape.global_transform
		var scaled := size * place.basis.get_scale()
		var sides := [scaled.x, scaled.y, scaled.z]
		sides.sort()
		if sides[1] < SAUCE_MIN_SIDE:
			continue
		if _moves(path):
			# Laid on the node itself, scale and all, every time it moves.
			boxes.append([place, size, shape.use_collision, path])
		else:
			var level := Transform3D(place.basis.orthonormalized(), place.origin)
			var carrier := _carrier_of(path)
			if carrier.is_empty():
				boxes.append([level, scaled, shape.use_collision, ""])
			else:
				var root := office.global_transform.affine_inverse() * (office.get_node(carrier) as Node3D).global_transform
				boxes.append([level, scaled, shape.use_collision, carrier, root.affine_inverse() * level])
		if not shape is CSGBox3D:
			var entry: Array = boxes.back()
			if entry.size() == 4:
				entry.append(Transform3D.IDENTITY)
			var local := (entry[0] as Transform3D).affine_inverse() * place
			entry.append(local * shape.bake_static_mesh().get_faces())
	for node: MeshInstance3D in office.find_children("*", "MeshInstance3D", true, false):
		var cell_size := float(node.get_meta(&"paint_cell_size", 0.0))
		if cell_size > 0.0 and node.is_visible_in_tree():
			_add_mesh_paint(boxes, node, office.global_transform.affine_inverse(), cell_size)
	return boxes


## A single render batch can contain many unrelated fittings. Partition it at
## bake time so paint stays near the impact, even on parallel walls. Only a
## cell hit by sauce needs to allocate its paint grids in the running office.
func _add_mesh_paint(boxes: Array, node: MeshInstance3D, to_room: Transform3D, cell_size: float) -> void:
	var points := (to_room * node.global_transform) * node.mesh.get_faces()
	var cells: Dictionary[Vector3i, PackedVector3Array] = {}
	for i in range(0, points.size(), 3):
		var centre := (points[i] + points[i + 1] + points[i + 2]) / 3.0
		var key := Vector3i((centre / cell_size).floor())
		if not cells.has(key):
			cells[key] = PackedVector3Array()
		cells[key].append(points[i])
		cells[key].append(points[i + 1])
		cells[key].append(points[i + 2])
	for triangles: PackedVector3Array in cells.values():
		var bounds := AABB(triangles[0], Vector3.ZERO)
		for point in triangles:
			bounds = bounds.expand(point)
		var place := Transform3D(Basis.IDENTITY, bounds.get_center())
		boxes.append([place, bounds.size.max(Vector3.ONE * 0.01), false, "",
			Transform3D.IDENTITY, place.inverse() * triangles])


func _carrier_of(path: String) -> String:
	for furniture: String in FURNITURE:
		if path == furniture or path.begins_with(furniture + "/"):
			return furniture
	return ""


func _furniture(office: Node3D) -> Array:
	var out: Array = []
	for path: String in FURNITURE:
		var node := office.get_node_or_null(path) as Node3D
		if node == null:
			push_error("The office has no furniture %s" % path)
			continue
		var bounds := _bounds(node, node.global_transform.affine_inverse())
		out.append([path, office.global_transform.affine_inverse() * node.global_transform,
			Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z), bounds.end.y])
	return out


func _fixed_floor(office: Node3D) -> Array:
	var out: Array = []
	for path: String in FIXED:
		var node := office.get_node_or_null(path) as Node3D
		if node == null:
			push_error("The office has no %s" % path)
			continue
		var bounds := _bounds(node, office.global_transform.affine_inverse())
		out.append(Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z))
	return out


## What `node` shows, in the space `to_space` takes the world to. Writing is left out.
func _bounds(node: Node3D, to_space: Transform3D) -> AABB:
	var bounds := AABB()
	var first := true
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		var geometry := child as GeometryInstance3D
		if not geometry.is_visible_in_tree() or geometry is Label3D \
				or (geometry is CSGShape3D and not (geometry as CSGShape3D).is_root_shape()):
			continue
		var box := (to_space * geometry.global_transform) * geometry.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


func _moves(path: String) -> bool:
	return _starts_with_any(path, SAUCE_MOVING)


func _starts_with_any(path: String, prefixes: Array) -> bool:
	for prefix: String in prefixes:
		if path.begins_with(prefix):
			return true
	return false


func _replace_shape(office: Node3D, parent: Node3D, shape: CSGShape3D, mesh: ArrayMesh) -> void:
	var replacement := MeshInstance3D.new()
	replacement.name = shape.name
	replacement.transform = shape.transform
	replacement.visible = shape.visible
	replacement.cast_shadow = shape.cast_shadow
	replacement.mesh = mesh
	replacement.material_override = shape.material_override
	var collision_shape: Shape3D
	if shape.use_collision:
		if shape is CSGBox3D and shape.get_child_count() == 0:
			var box := BoxShape3D.new()
			box.size = shape.size
			collision_shape = box
		else:
			collision_shape = shape.bake_collision_shape()
		var body := StaticBody3D.new()
		body.collision_layer = shape.collision_layer
		body.collision_mask = shape.collision_mask
		body.collision_priority = shape.collision_priority
		replacement.add_child(body)
		var collider := CollisionShape3D.new()
		collider.shape = collision_shape
		body.add_child(collider)
	parent.remove_child(shape)
	parent.add_child(replacement)
	replacement.owner = office
	for child in replacement.find_children("*", "", true, false):
		child.owner = office
	for child in shape.get_children():
		# CSG descendants have already been baked into the replacement mesh.
		if child is CSGShape3D:
			continue
		shape.remove_child(child)
		replacement.add_child(child)
		child.owner = office
	shape.free()
