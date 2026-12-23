extends SceneTree
## Derive distant scenery from the existing Court meshes. Keep every ground
## triangle and every large connected part. Only the streamed sector owns
## gameplay collision, full-detail paint and close-range dressing.
const Fence := preload("res://scripts/texas_fair_garden_fence.gd")
const Sectors := preload("res://scripts/texas_fair_sectors.gd")


func _initialize() -> void:
	for sector in range(1, Sectors.NAMES.size()):
		var source := load(Sectors.SCENES + "Court%d.res" % sector) as ArrayMesh
		var far := _overview(source, sector)
		var error := ResourceSaver.save(far, Sectors.OVERVIEW % sector, ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			push_error("Cannot save district %d: %s" % [sector, error_string(error)])
			quit(1)
			return
		print("District %d  vertices %d -> %d  faces %d -> %d" % [sector,
			source.surface_get_array_len(0), far.surface_get_array_len(0),
			source.surface_get_array_index_len(0) / 3, far.surface_get_array_index_len(0) / 3])
	print("TEXAS_FAIR_OVERVIEW_OK")
	quit()


static func _root(links: PackedInt32Array, i: int) -> int:
	while links[i] != i:
		links[i] = links[links[i]]
		i = links[i]
	return i


static func _keep(bounds: AABB, sector: int) -> bool:
	var extent := bounds.get_longest_axis_size()
	if extent >= 1.20:
		return true
	var center := bounds.get_center()
	var point := Vector2(center.x, center.z)
	var distance_squared := INF
	for other in Sectors.NAMES.size():
		if other == sector:
			continue
		var line := Fence.playable_outline(other)
		if Geometry2D.is_point_in_polygon(point, line):
			return true
		for j in line.size():
			var nearest := Geometry2D.get_closest_point_to_segment(point, line[j - 1], line[j])
			distance_squared = minf(distance_squared, point.distance_squared_to(nearest))
	var gap := sqrt(distance_squared) - bounds.size.length() * .5
	# Keep all nearby features, and be more conservative on the skyline.
	return gap <= 12.0 or extent >= gap * (.009 if bounds.end.y > 2.0 else .017)


static func _overview(mesh: ArrayMesh, sector: int) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# Join the split vertices at flat-shaded edges for component selection
	# only. The output always uses the original position, colour and normal.
	var links := PackedInt32Array()
	var first: Dictionary[Vector3, int] = {}
	for vertex in vertices:
		if not first.has(vertex):
			first[vertex] = links.size()
		links.append(first[vertex])
	for i in range(0, indices.size(), 3):
		var a := _root(links, indices[i])
		var b := _root(links, indices[i + 1])
		var c := _root(links, indices[i + 2])
		var leader := mini(a, mini(b, c))
		links[a] = leader
		links[b] = leader
		links[c] = leader
	var bounds: Dictionary[int, AABB] = {}
	var retained: Dictionary[int, bool] = {}
	for i in vertices.size():
		var id := _root(links, i)
		links[i] = id
		if colors[i].a8 != 0:
			retained[id] = true
		elif bounds.has(id):
			bounds[id] = bounds[id].expand(vertices[i])
		else:
			bounds[id] = AABB(vertices[i], Vector3.ZERO)
	for id in bounds:
		if not retained.has(id):
			retained[id] = _keep(bounds[id], sector)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Runtime uses the shared fair palette. Referencing a material inside
	# the source resource here would also load the full-detail mesh.
	for i in indices:
		if retained[links[i]]:
			surface.set_color(colors[i])
			surface.set_normal(normals[i])
			surface.add_vertex(vertices[i])
	surface.index()
	surface.optimize_indices_for_cache()
	return surface.commit()
