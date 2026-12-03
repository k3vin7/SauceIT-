extends SceneTree

## Tomatina sauce coverage audit.
## 1. Bodies the sauce ray can stop on that take no paint.
## 2. Paintable walls missing from the synced `_walls` list.
## 3. Visible meshes with no paintable collider inside their bounds (sauce
##    passes straight through them).

const MIN_SIZE := 0.45
const FLOOR_LEVEL := 0.2

var scene: Node


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("run")


func run() -> void:
	scene = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(scene)
	for index in 5:
		await process_frame
	await physics_frame
	await physics_frame
	var mask: int = scene.GAMEPLAY_RAY_MASK
	var bad := {}
	var unsynced := {}
	var bare := {}
	var space: PhysicsDirectSpaceState3D = scene.get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var probe_box := BoxShape3D.new()
	probe.shape = probe_box
	probe.collision_mask = mask
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MayoPlayer or node is MayoEnemy or node is ContaminableObject:
			if node is ContaminableObject and scene._walls.find(node) < 0:
				_count(unsynced, _key(node))
			continue
		for child in node.get_children():
			stack.push_back(child)
		if node is PhysicsBody3D:
			var body := node as PhysicsBody3D
			if body.collision_layer & mask == 0 or body.is_in_group("mayo_floor"):
				pass
			elif body.has_meta(&"sauce_pass_through"):
				pass
			elif body.has_meta(&"sauce_paint_proxy"):
				var proxy = body.get_meta(&"sauce_paint_proxy")
				if scene._walls.find(proxy) < 0:
					_count(unsynced, _key(proxy) + " (proxy)")
			elif not body.is_in_group("mayo_contaminable"):
				_count(bad, _key(body) + " layer=%d" % body.collision_layer)
		if node is GeometryInstance3D and (node is MeshInstance3D or node is MultiMeshInstance3D):
			var geometry := node as VisualInstance3D
			if not geometry.is_visible_in_tree():
				continue
			var box: AABB = geometry.global_transform * geometry.get_aabb()
			if box.size.x < MIN_SIZE and box.size.y < MIN_SIZE and box.size.z < MIN_SIZE:
				continue
			if box.end.y < FLOOR_LEVEL or box.position.y > 40.0:
				continue
			if node is MultiMeshInstance3D:
				_count(bare, _key(node) + " (multimesh, check by eye)")
				continue
			probe_box.size = (box.size * 0.6).max(Vector3.ONE * 0.08)
			probe.transform = Transform3D(Basis.IDENTITY, box.get_center())
			var covered := false
			for result in space.intersect_shape(probe, 32):
				var collider := result.collider as Node
				if collider == null:
					continue
				if collider.is_in_group("mayo_floor") or collider.is_in_group("mayo_contaminable") \
						or collider.has_meta(&"sauce_paint_proxy"):
					covered = true
					break
			if not covered:
				_count(bare, "%s size=(%.1f,%.1f,%.1f)" % [_key(node), box.size.x, box.size.y, box.size.z])
	print("== NOT PAINTABLE BODIES ==")
	_dump(bad)
	print("== PAINTABLE BUT NOT IN _walls (no net sync) ==")
	_dump(unsynced)
	print("== VISIBLE MESHES WITH NO PAINTABLE COLLIDER ==")
	_dump(bare)
	print("PAINT_AUDIT_DONE")
	quit()


func _dump(table: Dictionary) -> void:
	var keys := table.keys()
	keys.sort()
	for key in keys:
		print("%4d  %s" % [table[key], key])


func _count(table: Dictionary, key: String) -> void:
	table[key] = int(table.get(key, 0)) + 1


func _key(body: Node) -> String:
	var path := str(scene.get_path_to(body))
	# Collapse numbered siblings so repeated props group together.
	var regex := RegEx.create_from_string("\\d+")
	path = regex.sub(path, "#", true)
	var script: Script = body.get_script()
	var script_name := script.resource_path.get_file() if script != null else body.get_class()
	return "%s [%s]" % [path, script_name]
