extends SceneTree
## Guard the material boundaries of the compact fair, including the section
## where the old 1.5 m checkerboard used to stop at Z = 166.5.
const Fair := preload("res://scripts/texas_fair.gd")
const Paving := preload("res://scripts/texas_fair_paving.gd")
const Plaza := preload("res://scripts/texas_fair_plaza_ground.gd")
var failed := false
var fair: Fair


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	fair = Fair.new()
	fair.stream_sectors = true
	root.add_child(fair)
	await physics_frame
	await physics_frame
	var plaza := fair.art.get_node("BigTexPlaza") as Plaza
	var floor_view := plaza.get_node("Promenade") as MeshInstance3D
	_check(_matches(floor_view.mesh, plaza.ground_faces), "Promenade and ground paint disagree")
	_imported_ground(plaza)
	_patios()
	_patio_clearance()
	_curb_finish()
	for point in [Vector2(0, 121), Vector2(0, 134.99), Vector2(-4, 143), Vector2(2, 166.45),
			Vector2(2, 166.55), Vector2(0, 175.3), Vector2(5, 265), Vector2(26, 281), Vector2(37, 315)]:
		_paint(point, Plaza.HEIGHT)
	var mask := plaza.grass_mask()
	for point in [Vector2(0, 165), Vector2(-24.3, 267), Vector2(27.5, 271.9), Vector2(35, 315)]:
		_check(_blocked(mask, point), "Grass on the promenade at %s" % point)
	for well in plaza.tree_wells:
		_paint(Vector2(well.x, well.y), Plaza.HEIGHT)
	for path in plaza.curb_paths:
		for i in range(1, path.size()):
			var delta := path[i] - path[i - 1]
			_check(delta.length() > .3, "Curb sliver at %s" % path[i])
			_curb_clear(path[i - 1], path[i])
			if i >= 2:
				var before := path[i - 1] - path[i - 2]
				_check(before.dot(delta) > 0.0, "Curb folded back at %s" % path[i - 1])
	for side: float in [-1, 1]:
		for bed in plaza.verges:
			var point := bed.get_center() * Vector2(side, 1)
			_check(not _blocked(mask, point), "Planted verge masked at %s" % point)
			_paint(point, Plaza.BED_HEIGHT)
		for z: float in [303, 315, 327]:
			_check(_blocked(mask, Vector2(32 * side, z)), "Grass through the curb at %s" % z)
	for sector in range(1, Fair.SECTORS.NAMES.size()):
		var road := fair._streets.get_child(sector)
		var name := String(road.name) + "Paving"
		var view := plaza.get_node(name) as MeshInstance3D
		_check(view.is_visible_in_tree() and _matches(view.mesh, road._floor), name + " paint mismatch")
		var points: PackedVector2Array = road.outbound.duplicate()
		var door := Fair.SECTORS.door(sector, 0)
		points[0] = Vector2(door.x, door.z)
		_road(road._floor, Paving.round_bends(points, 5.6), name)
		if not road.shortcut.is_empty():
			_road(road._floor, Paving.round_bends(road.shortcut, 4.8), name + " shortcut")
		_paint(road.outbound[0], Paving.COURT_HEIGHT)
		_paint(road.outbound[1], Paving.COURT_HEIGHT)
		_junction(road, view.mesh)
		_materials(sector)
	# Outside the main ribbon, the terrace and yard now meet the bend
	# without a triangular patch of grass under the edge of a stall.
	_paint(Vector2(-38.1, 128), .022)
	_paint(Vector2(-32, 83.65), .016)
	_paint(Vector2(38, 127), .018)
	# The stadium stalls sit on earth. Match the top of the stone at the
	# join, then drop gently to the existing yard away from the seam.
	for x: float in [36.4, 41, 53]:
		_paint(Vector2(x, 60.49), .015)
		_paint(Vector2(x, 60.51), .015)
	_paint(Vector2(51, 62), .008)
	_paint(Vector2(45, 72), .007)
	_paint(Vector2(32.25, 41.23), .015)
	_paint(Vector2(135.2, 39.6), .015)
	_paint(Vector2(83, 2), .102)
	_paint(Vector2(69, 12), .087)
	_paint(Vector2(67, 12), .066)
	fair.queue_free()
	await process_frame
	if not failed:
		print("TEXAS_PAVING_OK")
	quit(1 if failed else 0)


func _imported_ground(plaza: Plaza) -> void:
	for piece: MeshInstance3D in [plaza, fair.art.get_node("Entrance"),
			fair._sector_art.get_node("EntranceMarketSideSpaces"), fair._sector_art.get_node("EntranceTruckCourt")]:
		var faces := piece.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			if maxf(maxf(a.y, b.y), c.y) <= Plaza.HEIGHT and minf(minf(a.z, b.z), c.z) < Plaza.SOUTH_EDGE - .01:
				# Downward faces are the retained bases of the four planters.
				if (c - a).cross(b - a).y > 20.0:
					_check(false, "Old floor under %s at %s" % [piece.name, a])
					break
	# Raised patio slabs and sod patches must not cross a curb centreline.
	for piece: MeshInstance3D in fair._sector_art.find_children("Refuge*", "MeshInstance3D", false, false):
		if not (piece.name.begins_with("RefugePlanting__") or piece.name.begins_with("RefugeFairStreets__")):
			continue
		var data := piece.mesh.surface_get_arrays(0)
		var pts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		for i in range(0, ids.size(), 3):
			if colors[ids[i]].a8 not in [2, 8, Paving.PATIO]:
				continue
			var a := pts[ids[i]]
			var b := pts[ids[i + 1]]
			var c := pts[ids[i + 2]]
			if a.y < .075 or a.y > .135 or (c - a).cross(b - a).y < .1:
				continue
			var top := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
			for path in plaza.curb_paths:
				for j in range(1, path.size()):
					var start := Vector2(path[j - 1].x, path[j - 1].z)
					var end := Vector2(path[j].x, path[j].z)
					for k in top.size():
						if Geometry2D.segment_intersects_segment(start, end, top[k - 1], top[k]) != null:
							_check(false, "%s crosses curb at %s" % [piece.name, start])
							return


func _patios() -> void:
	var count := 0
	for piece in fair._sector_art.get_children():
		if not piece is Fair.PlazaFlags:
			continue
		var data: Array = piece.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var painted := PackedVector3Array()
		for i in range(0, indices.size(), 3):
			if colors[indices[i]].a8 != Paving.PATIO:
				continue
			var center := Vector3.ZERO
			for j in 3:
				var a := indices[i + j]
				var b := indices[i + (j + 1) % 3]
				var local := Vector2(colors[a].r - colors[b].r, colors[a].g - colors[b].g)
				var width := (local * Vector2(10, 16)).length()
				_check(colors[b].a8 == Paving.PATIO and absf(vertices[a].distance_to(vertices[b]) - width) < .02,
					"Stretched terrace paving at %s" % vertices[a])
				painted.append(vertices[a])
				center += piece.to_global(vertices[a]) / 3.0
			_paint(Vector2(center.x, center.z), center.y)
			count += 1
		_check(painted == piece.patio_faces, "%s patio tops differ from paint" % piece.name)
	_check(count == 18, "Expected two triangles for each of nine patio tops, got %d" % count)


func _patio_clearance() -> void:
	var fixtures := fair._sector_art.get_node("PatioFixtures") as StaticBody3D
	var space := fair.get_world_3d().direct_space_state
	_check(fixtures.collision_layer == Fair.GARDEN_FENCE.ACTOR_MASK, "Furniture blocks sauce rays")
	for point in [Vector2(-31.34, 165.49), Vector2(-35.37, 167.05), Vector2(44.79, 168.43),
			Vector2(40.96, 166.41), Vector2(35.80, 162.71), Vector2(-14.5, 165), Vector2(14.5, 165)]:
		var query := PhysicsRayQueryParameters3D.create(Vector3(point.x, 10, point.y),
				Vector3(point.x, .25, point.y), Fair.GARDEN_FENCE.ACTOR_MASK)
		_check(space.intersect_ray(query).get("collider") == fixtures, "Missing patio solid at %s" % point)
	# The old Midway back panel crossed the hub walkway in the far mesh.
	var court := load(Fair.SECTORS.OVERVIEW % 3) as ArrayMesh
	for vertex: Vector3 in court.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if vertex.x >= 46.5 and vertex.x <= 55.5 and vertex.z >= 169.0 and vertex.z <= 172.0 \
				and vertex.y > .5 and vertex.y < 4.0:
			_check(false, "Midway scenery in the east terrace at %s" % vertex)
			break


func _curb_finish() -> void:
	var curbs := fair._sector_entries.get_node("PlantingCurbs") as MeshInstance3D
	var data := curbs.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	_check(curbs.material_override == fair._paint["fair_palette"] and indices.size() > colors.size(),
		"Curb faces should reuse the shared stone shader and indexed vertices")
	var joints := 0
	for i in uv.size():
		if colors[i].a8 != Paving.CURB:
			continue
		joints += 1
		if minf(uv[i].x, uv[i].y) != 0.0 or maxf(uv[i].x, uv[i].y) <= 0.0:
			_check(false, "Invalid curb seam distance at vertex %d" % i)
			break
	_check(joints > 0, "Missing distance-filtered curb joints")


func _curb_clear(a: Vector3, b: Vector3) -> void:
	var space := fair.get_world_3d().direct_space_state
	var samples := ceili(a.distance_to(b) * 6)
	for i in samples:
		var at := a.lerp(b, float(i) / samples)
		# The two open kerbs terminate against the shelter walls.
		if at.z < Fair.SECTORS.FRONT_WALL_Z + .5:
			continue
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.83, at + Vector3.UP * .19, 1)
		ray.hit_from_inside = true
		if not space.intersect_ray(ray).is_empty():
			_check(false, "Furniture or tree through curb at %s" % at)
			return


func _matches(mesh: Mesh, paint: PackedVector3Array) -> bool:
	# Mesh.get_faces() rounds the vertices when building its collision
	# triangle cache. Compare the exact indexed draw data with the paint.
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.size() != paint.size():
		return false
	for i in indices.size():
		if vertices[indices[i]] != paint[i]:
			return false
	return true


func _blocked(mask: Image, point: Vector2) -> bool:
	var pixel := Vector2i((point - Plaza.MASK_BOUNDS.position) * Plaza.MASK_DENSITY)
	return mask.get_pixelv(pixel).r > .5


func _paint(at: Vector2, height: float) -> void:
	var region := Rect2(at - Vector2(.31, .31), Vector2(.62, .62))
	var tile := fair.ground_paint_tile(region, Vector3.ZERO)
	var top := -INF
	if tile:
		var faces := tile.get_faces()
		var p := Vector3(at.x, 1, at.y)
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(p, Vector3.DOWN, faces[i], faces[i+1], faces[i+2])
			if hit != null:
				top = maxf(top, hit.y)
	_check(absf(top - height - .003) < .001, "Paint at %s is %s, expected %s + lift" % [at, top, height])


func _road(faces: PackedVector3Array, line: PackedVector2Array, label: String) -> void:
	# Test both sides of the playable lane plus the common path, sampling
	# off the exact triangle edges to catch folds or doubled junctions.
	for i in range(1, line.size()):
		var d := line[i] - line[i - 1]
		var count := ceili(d.length() / 1.4)
		var side := d.orthogonal().normalized()
		for j in count:
			var center := line[i - 1] + d * ((j + .417) / count)
			for offset: float in [-1.93, .031, 1.93]:
				var at := center + side * offset
				var p := Vector3(at.x, 1, at.y)
				var layers := 0
				for k in range(0, faces.size(), 3):
					if Geometry3D.ray_intersects_triangle(p, Vector3.DOWN, faces[k], faces[k+1], faces[k+2]) != null:
						layers += 1
				if layers != 1:
					_check(false, "%s has %d road faces at %s" % [label, layers, at])
					return


func _junction(road, mesh: Mesh) -> void:
	var data := mesh.surface_get_arrays(0)
	var path: PackedVector2Array = road.outbound
	var lane: PackedVector2Array = road.shortcut
	if lane.is_empty():
		var axis := path[-1].direction_to(path[-2])
		for side: float in [-4.52, 0.0, 4.52]:
			var edge := path[-1] + axis.orthogonal() * side
			_finish_at(data, edge + axis * .14, Paving.ROAD_TRIM)
		_finish_at(data, path[-1] + axis * .47, Paving.WALKWAY)
		return
	# Both mouths of a shortcut should have a straight, 14 cm inset,
	# perpendicular to the local direction of travel even after a bend.
	for end in [0, -1]:
		var from := path[1] if end == 0 else path[-1]
		var axis := lane[end].direction_to(lane[1] if end == 0 else lane[-2])
		for offset: float in [-1.81, .04, 1.81]:
			var at: Vector2 = from + axis * road.road_width + axis.orthogonal() * offset
			_finish_at(data, at - axis * .10, Paving.EARTH if road.sector == 2 else Paving.WALKWAY)
			_finish_at(data, at + axis * .07, Paving.ROAD_TRIM)
			_finish_at(data, at + axis * .24, Paving.SERVICE_LANE)


func _finish_at(data: Array, point: Vector2, expected: int) -> void:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var p := Vector3(point.x, 1, point.y)
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var hit: Variant = Geometry3D.ray_intersects_triangle(p, Vector3.DOWN, vertices[a],
			vertices[indices[i + 1]], vertices[indices[i + 2]])
		if hit != null:
			_check(colors[a].a8 == expected, "Unexpected paving finish %d at %s" % [colors[a].a8, point])
			return
	_check(false, "Missing pavement at %s" % point)


func _materials(sector: int) -> void:
	var court := load(Fair.SECTORS.SCENES + "Court%d.res" % sector) as ArrayMesh
	var far := load(Fair.SECTORS.OVERVIEW % sector) as ArrayMesh
	_check(far.get_surface_count() == 1 and far.surface_get_array_index_len(0) < court.surface_get_array_index_len(0),
		"District %d uses the full court for its skyline" % sector)
	var data := court.surface_get_arrays(0)
	_check(_ground_samples(data) == _ground_samples(far.surface_get_arrays(0)),
		"District %d changes ground when the detailed scene loads" % sector)
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var flags := {}
	for c in colors:
		flags[c.a8] = true
	_check(not flags.has(Paving.WALKWAY), "Old road layer still present in court %s" % sector)
	_check(flags.has(Paving.SOD), "Missing planting material in court %s" % sector)
	if sector == 2:
		_check(flags.has(Paving.EARTH), "No packed soil in the stockyard")
		# The plinth at (-27, 28) supports the pump. The other two steel
		# bases from the exhibition model used to protrude across the lane.
		var faces := court.get_faces()
		for at in [Vector3(-22.86, .3, 28.2), Vector3(-21.11, .3, 31.17)]:
			for i in range(0, faces.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(at, Vector3.DOWN, faces[i], faces[i+1], faces[i+2])
				if hit != null and hit.y > .12:
					_check(false, "Stray generator pad at %s" % hit)
					break
	if sector == 4:
		_check(flags.has(Paving.FIELD) and flags.has(Paving.INLAY), "Field or markings still paved")


# Mesh optimization can renumber vertices. Compare the occurrence count
# for each ground position and finish, independently of triangle order.
func _ground_samples(data: Array) -> Dictionary:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var samples := {}
	for i in indices:
		if colors[i].a8 == 0:
			continue
		var key := [vertices[i], colors[i]]
		samples[key] = samples.get(key, 0) + 1
	return samples


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true
