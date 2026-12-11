class_name FestivalStreetLayout
extends RefCounted

var scene: Node3D


func _init(root: Node3D) -> void:
	scene = root


func floor_cells() -> Dictionary:
	var cells := {}
	var floor_map := scene.get_node("Ground") as GridMap
	var corner_offset := floor_map.position / StreetMap.CELL
	var shift := Vector2i(roundi(corner_offset.x), roundi(corner_offset.z)) + StreetMap.ORIGIN_CELL
	for cell in floor_map.get_used_cells():
		cells[Vector2i(cell.x, cell.z) + shift] = true
	return cells


func bounds() -> Rect2i:
	var bounds_rect := Rect2i()
	for cell: Vector2i in floor_cells():
		var next := Rect2i(cell, Vector2i.ONE)
		bounds_rect = bounds_rect.merge(next) if bounds_rect.has_area() else next
	return bounds_rect


func blocked_cells() -> Dictionary:
	var cells := {}
	for node in scene.find_children("*", "Node3D", true, false):
		if not node.has_meta(&"street_blocking_size") and not node is ContaminableObject:
			continue
		var size: Vector3 = node.size if node is ContaminableObject else node.get_meta(&"street_blocking_size")
		var transform := TomatinaAuthoredMap.relative_transform(node, scene)
		var area: AABB = transform * AABB(-size * 0.5, size)
		var first := StreetMap.cell_at(area.position + Vector3.ONE * 0.001)
		var last := StreetMap.cell_at(area.end - Vector3.ONE * 0.001)
		for z in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				cells[Vector2i(x, z)] = true
	return cells
