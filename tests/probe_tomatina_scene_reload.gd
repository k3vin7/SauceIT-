extends SceneTree

## Audit the shipped split scenes, including saved edits, without rebaking them.
const MAP := "res://maps/tomatina/tomatina_map.tscn"
var failures: Array[String] = []
var kit := TomatinaVillageArt.new()

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not kit.load_kit():
		quit(1)
		return
	var first := _snapshot()
	var checked := {}
	for entry in first[0]:
		var key: String = entry[0]
		if not checked.has(key) and not key.begins_with("Fallen"):
			_check_paint(key, entry[1])
			checked[key] = true
	print("paint / wash / replay variants=%d" % checked.size())
	var second := _snapshot()
	if first != second:
		failures.append("World poses or gameplay data changed on reload")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_SCENE_RELOAD_OK")
	quit(0 if failures.is_empty() else 1)


func _snapshot() -> Array:
	var map := (ResourceLoader.load(MAP, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var data := TomatinaAuthoredMap.from_root(map)
	TomatinaMap.use_authored(data)
	var pieces := []
	var curbs := {}
	var styles := {}
	var shops := 0
	for node in map.find_children("*", "", true, false):
		if not node is TomatinaArtPiece:
			continue
		var xf := TomatinaAuthoredMap.relative_transform(node, map)
		var key := TomatinaVillageArt.frontage_model(node.model, xf)
		if node.model in TomatinaVillageArt.STREET_DETAILS:
			var inside := StreetMap.cell_at(xf.origin + xf.basis.z.normalized() * .4)
			if TomatinaMap.safe_room_at(inside) >= 0:
				if not key.is_empty():
					failures.append("Street decoration in shelter: %s" % node.name)
				continue
			if key.is_empty() and (node.model == "TrimStone" or (
					node.model in ["MarketFront", "FestivalFront"] and xf.basis.y.length() < 1.8)):
				continue
			if key in TomatinaVillageArt.WINDOW_STYLES:
				styles[key] = styles.get(key, 0) + 1
			if key.begins_with("Shop"):
				shops += 1
		if kit.mesh_for(key) == null or is_zero_approx(xf.basis.determinant()):
			failures.append("Missing or collapsed mesh %s" % node.name)
		pieces.append([key, xf])
		if key == "BoundaryWall":
			var face := xf.origin + xf.basis.z.normalized() * 0.286
			curbs[Vector2(face.x, face.z).snapped(Vector2.ONE * 0.1)] = true
	if styles.size() != TomatinaVillageArt.WINDOW_STYLES.size() or shops == 0:
		failures.append("Missing street facade variants")
	print("shops=", shops, " windows=", styles)
	var cells := TomatinaMap.floor_cells()
	for cell: Vector2i in cells:
		for step: Vector2i in TomatinaVillageArt.CARDINAL:
			if cells.has(cell + step):
				continue
			var edge := TomatinaMap.at_cell(Vector2(cell) + Vector2.ONE * 0.5 + Vector2(step) * 0.5)
			if not curbs.has(Vector2(edge.x, edge.z).snapped(Vector2.ONE * 0.1)):
				failures.append("Missing visible boundary %s %s" % [cell, step])
	for prop in data.debris + data.parked:
		var holder := map.get_node(prop.node_path)
		if prop.name == "SirenColumn":
			var pump := TomatinaMapProp.GENERATOR.instantiate()
			var view := pump.find_child("Stage2_PumpGenerator", true, false) as MeshInstance3D
			var at := TomatinaMapProp.generator_at(prop)
			if view == null or (view.mesh.get_aabb().get_center() + at).distance_to(prop.position) > 0.2:
				failures.append("Generator does not cover the solid")
			pump.free()
			continue
		if not holder.find_children("*", "", true, false).any(func(n): return n is TomatinaArtPiece):
			failures.append("Undressed prop %s" % holder.name)
	print("pieces=%d curbs=%d props=%d spawns=%d enemies=%d" % [pieces.size(), curbs.size(),
		data.debris.size()+data.parked.size(), data.spawns.size(), data.roster.size()])
	var snapshot := [pieces, cells, TomatinaMap.blocked_cells(), data.walls, data.debris, data.parked,
		data.spawns, data.roster, data.route_points]
	map.free()
	TomatinaMap.use_authored(null)
	return snapshot


func _check_paint(key: String, xf: Transform3D) -> void:
	var mesh := kit.mesh_for(key)
	if mesh == null:
		return
	var points := xf * mesh.get_faces()
	if points.size() < 3:
		failures.append("No paint triangles on " + key)
		return
	var box := xf * mesh.get_aabb()
	var wall := preload("res://scripts/texas_fair_paint_mesh.gd").new()
	wall.position = box.get_center()
	wall.size = box.size.max(Vector3.ONE * 0.05) + Vector3.ONE * 0.002
	wall.triangles = Transform3D(Basis(), -wall.position) * points
	wall.paint_only = true
	wall.lazy_paint = true
	root.add_child(wall)
	var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	var at := (points[0] + points[1] + points[2]) / 3.0
	var mark := wall.paint_mayo(at, normal, ContaminationGrid.KIND_KETCHUP)
	if mark.x < 0 or wall.painted_cell_count() == 0 or not wall._paint_faces[mark.x].visible:
		failures.append("Ketchup did not show on " + key)
	else:
		wall.wash_at(at, normal, 1.0)
		if wall.painted_cell_count() != 0:
			failures.append("Wash failed on " + key)
		wall.paint_mayo_cell(mark.x, Vector2i(mark.y, mark.z))
		if wall.painted_cell_count() == 0 or not wall._paint_faces[mark.x].visible:
			failures.append("Replayed mayo did not show on " + key)
	wall.free()
