extends SceneTree

## Ray audit: from eye height on walkable cells, compares the first drawn
## surface (temporary trimesh colliders on VISUAL_LAYER) with where the sauce
## ray lands and whether it can paint there. Reports drawn meshes the sauce
## passes through, stains hidden behind (sauce stops > HIDDEN_DEPTH behind the
## drawn face), or lands on an unpaintable body.

const VISUAL_LAYER := 1 << 24
const HIDDEN_DEPTH := 0.05
const CELL_STRIDE := 2
const REACH := 14.0

var scene: Node
var owners := {}


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("run")


func run() -> void:
	scene = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(scene)
	for index in 5:
		await process_frame
	var holder := Node3D.new()
	holder.name = "VisualAudit"
	scene.add_child(holder)
	_collect_visuals(scene, holder)
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = scene.get_world_3d().direct_space_state
	var visual_query := PhysicsRayQueryParameters3D.new()
	visual_query.collision_mask = VISUAL_LAYER
	visual_query.hit_back_faces = false
	var sauce_query := PhysicsRayQueryParameters3D.new()
	var results := {}
	var samples := {}
	var rays := 0
	var cells: Array = TomatinaMap.floor_cells().keys()
	var directions: Array[Vector3] = []
	for yaw_step in 16:
		var yaw := TAU * yaw_step / 16.0
		for pitch in [-0.45, -0.12, 0.2, 0.6]:
			directions.append(Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)))
	for index in range(0, cells.size(), CELL_STRIDE):
		var cell: Vector2i = cells[index]
		var eye: Vector3 = TomatinaMap.at_cell(Vector2(cell) + Vector2(0.5, 0.5)) + Vector3.UP * 1.6
		for direction in directions:
			rays += 1
			var to := eye + direction * REACH
			visual_query.from = eye
			visual_query.to = to
			var seen := space.intersect_ray(visual_query)
			if seen.is_empty():
				continue
			var seen_distance: float = eye.distance_to(seen.position)
			sauce_query.from = eye
			sauce_query.to = eye + direction * (seen_distance + 0.6)
			sauce_query.collision_mask = scene.GAMEPLAY_RAY_MASK & ~VISUAL_LAYER
			sauce_query.collide_with_areas = true
			sauce_query.exclude = []
			var hit: Dictionary = scene.cast_sauce_ray(space, sauce_query)
			var problem := ""
			if hit.is_empty():
				problem = "through"
			else:
				var collider := hit.collider as Node
				var depth: float = eye.distance_to(hit.position) - seen_distance
				if collider == null:
					problem = "through"
				elif not (collider.is_in_group("mayo_floor") or collider.is_in_group("mayo_contaminable")):
					problem = "unpaintable:" + _key(collider)
				elif depth > HIDDEN_DEPTH:
					problem = "hidden"
			if problem.is_empty():
				continue
			var key := "%-12s %s" % [problem.get_slice(":", 0), owners.get(seen.collider, "?")]
			if problem.begins_with("unpaintable"):
				key += " -> " + problem.get_slice(":", 1)
			results[key] = int(results.get(key, 0)) + 1
			if not samples.has(key):
				samples[key] = seen.position
	print("rays=%d" % rays)
	var keys := results.keys()
	keys.sort_custom(func(a, b): return results[a] > results[b])
	for key in keys:
		var at: Vector3 = samples[key]
		print("%5d  %s  @(%.1f, %.1f, %.1f)" % [results[key], key, at.x, at.y, at.z])
	print("PAINT_RAY_AUDIT_DONE")
	quit()


func _collect_visuals(node: Node, holder: Node3D) -> void:
	if node is MayoPlayer or node is MayoEnemy or node is ContaminableObject \
			or node.name == "FloorContamination" or node == holder:
		return
	if node is Node3D and not (node as Node3D).visible:
		return
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var view := node as MeshInstance3D
		if view.transparency < 0.5 and not String(view.name).contains("Flame"):
			var visual := view.mesh
			if view.skin != null and DisplayServer.get_name() != "headless":
				var posed := view.bake_mesh_from_current_skeleton_pose()
				if posed != null:
					visual = posed
			_add_visual(holder, visual.get_faces(), view.global_transform, view)
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		var batch := node as MultiMeshInstance3D
		var multimesh := batch.multimesh
		if multimesh.mesh != null:
			var faces := multimesh.mesh.get_faces()
			var poses: Array = batch.get_meta(&"authored_poses", [])
			var count := multimesh.visible_instance_count
			if count < 0:
				count = multimesh.instance_count
			for index in count:
				var pose: Transform3D = poses[index] if not poses.is_empty() else multimesh.get_instance_transform(index)
				_add_visual(holder, faces, batch.global_transform * pose, batch)
	for child in node.get_children():
		_collect_visuals(child, holder)


func _add_visual(holder: Node3D, faces: PackedVector3Array, placement: Transform3D, source: Node) -> void:
	if faces.is_empty() or is_zero_approx(placement.basis.determinant()):
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.collision_layer = VISUAL_LAYER
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	holder.add_child(body)
	body.global_transform = placement
	owners[body] = _key(source)


func _key(body: Node) -> String:
	var path := str(scene.get_path_to(body))
	var regex := RegEx.create_from_string("\\d+")
	return regex.sub(path, "#", true)
