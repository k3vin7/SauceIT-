extends SceneTree
## Run after moving the fairgrounds scenes. Only this small world-space
## overlay changes, the original terrain and sun atlases stay intact.
const SCENE := preload("res://maps/texas_fair/fairgrounds.tscn")
const HALL := preload("res://maps/texas_fair/compact_refuge.tscn")
const Sectors := preload("res://scripts/texas_fair_sectors.gd")
const Fence := preload("res://scripts/texas_fair_garden_fence.gd")
const OUTPUT := "res://assets/props/Stage3_TexasFair/FairgroundShade.res"
const COURT_EDGE := "res://assets/props/Stage3_TexasFair/CourtEdgeShade.res"
const Layout := preload("res://scripts/texas_fair_layout.gd")
const ORIGIN := Vector2(Layout.SHADE_BOUNDS.position)
const EXTENT := Layout.SHADE_BOUNDS.size
const SUN := Vector2(.367, -.690)
# Two samples per final texel on each axis. The tighter crop raises
# density from three to seven texels per metre with a smaller image.
const SAMPLES := 14
const ENTRANCE_CASTERS := [&"BigTex", &"BigTexPlaza", &"Entrance", &"EntranceFlagSupports",
	&"EntrancePennants", &"FoodStreetArch", &"FoodStreetLights", &"EntranceGrove",
	&"EntranceTruckCourt", &"EntranceMarketSideSpaces", &"EntranceRoadsideFood",
	&"RefugeFairStreets", &"EntrancePlanting", &"RefugePlanting", &"EntranceBoulders"]


var overflow := false


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	var scene := SCENE.instantiate()
	scene.add_child(HALL.instantiate())
	var image := Image.create_empty(EXTENT.x * SAMPLES, EXTENT.y * SAMPLES, false, Image.FORMAT_R8)
	var shapes := {}
	var plaza := scene.get_node("PlazaDetails")
	for district in scene.get_children():
		if district != plaza:
			_cast_detail(image, district, shapes)
	# The court meshes are already in world space. Project each elevated
	# triangle separately to preserve entrances and the gaps between stands.
	for sector in range(1, Sectors.NAMES.size()):
		var court := load(Sectors.SCENES + "Court%d.res" % sector) as ArrayMesh
		_cast_mesh(image, court, Transform3D.IDENTITY)
		_cast_barriers(image, sector)
	# The imported pennants, kiosks and trees are still in the original
	# scene. Bake their actual silhouettes inside this crop as well.
	var art := preload("res://maps/texas_fair/shared.tscn").instantiate()
	root.add_child(art)
	_cast_imports(image, art)
	_close_arcade_seams(image)
	# Keep only a small cutout from before the hub-only tents and stalls
	# cast shadows. In either outer court the hub scene is unloaded.
	var strip := Layout.COURT_EDGE_BOUNDS
	var edge := image.get_region(Rect2i((strip.position - Layout.SHADE_BOUNDS.position) * SAMPLES,
		strip.size * SAMPLES))
	_cast_detail(image, plaza, shapes)
	_cast_barriers(image, 0)
	scene.free()
	var hub := preload("res://maps/texas_fair/sector_0.tscn").instantiate()
	art.add_child(hub)
	_cast_imports(image, hub)
	art.free()
	if overflow:
		push_error("New scenery outside the ground shade atlas")
		quit(1)
		return
	var error := _save(edge, COURT_EDGE)
	if error == OK:
		error = _save(image, OUTPUT)
	if error != OK:
		push_error(error_string(error))
	else:
		print("FAIRGROUND_SHADE_OK ", image.get_size(), " court edge ", edge.get_size())
	quit(error)


func _save(image: Image, path: String) -> Error:
	image.shrink_x2()
	image.generate_mipmaps()
	return ResourceSaver.save(ImageTexture.create_from_image(image), path, ResourceSaver.FLAG_COMPRESS)


func _close_arcade_seams(image: Image) -> void:
	# The gap between the projected column and wall is narrower than
	# one output texel. Join only such gaps under the entrance canopy.
	var center := (Vector2i(0, Sectors.FRONT_WALL_Z) - Layout.SHADE_BOUNDS.position) * SAMPLES
	for y in range(center.y - 6 * SAMPLES, center.y + SAMPLES):
		var last := -4
		for x in range(center.x - 8 * SAMPLES, center.x + 8 * SAMPLES):
			if image.get_pixel(x, y).r == 0:
				continue
			if x - last in [2, 3]:
				image.fill_rect(Rect2i(last + 1, y, x - last - 1, 1), Color.WHITE)
			last = x


func _cast_detail(image: Image, district: Node, shapes: Dictionary) -> void:
	district._build()
	for key: Vector3i in district._tiles:
		if key.z <= district.FIRST_MODEL:
			# Elbows, handrails and inflatable rings are not convex. Project
			# the actual faces so their openings don't cast a solid shadow.
			var model: Mesh = district._shape(key.z)
			for piece: Array in district._tiles[key]:
				_cast_mesh(image, model, piece[0])
			continue
		if not shapes.has(key.z):
			var mesh: Mesh = district._shape(key.z)
			shapes[key.z] = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for piece in district._tiles[key]:
			if piece[0].origin.y >= .12:
				_project(image, shapes[key.z], piece[0])


func _cast_barriers(image: Image, sector: int) -> void:
	var batches := Fence.barricade_placements(sector)
	for mesh: Mesh in batches:
		for frame: Transform3D in batches[mesh]:
			_cast_mesh(image, mesh, frame)


func _cast_imports(image: Image, group: Node) -> void:
	for piece: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
		if StringName(String(piece.name).get_slice("__", 0)) in ENTRANCE_CASTERS:
			_cast_mesh(image, piece.mesh, piece.global_transform, true)


func _cast_mesh(image: Image, mesh: Mesh, frame: Transform3D, clip_to_park := false) -> void:
	var faces := frame * mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var high := maxf(a.y, maxf(b.y, c.y))
		if high <= .25:
			continue
		# A long balloon cord or wire narrower than one subsample
		# projects as a trail of isolated dots. Keep the balloons and
		# pennant faces, but leave these filaments out of the ground map.
		if high - minf(a.y, minf(b.y, c.y)) > 1.65:
			var width_sq := minf(a.distance_squared_to(b), minf(a.distance_squared_to(c), b.distance_squared_to(c)))
			if width_sq < 1.0 / (SAMPLES * SAMPLES):
				continue
		_project(image, faces.slice(i, i + 3), Transform3D.IDENTITY, clip_to_park)


func _project(image: Image, vertices: PackedVector3Array, frame: Transform3D,
		clip_to_park := false) -> void:
	var points := PackedVector2Array()
	for vertex in vertices:
		var p := frame * vertex
		points.append((Vector2(p.x, p.z) + p.y * SUN - ORIGIN) * SAMPLES)
	# All source primitives are convex. Scan each silhouette just once.
	var hull := points
	if points.size() == 3:
		hull.append(points[0])
	else:
		hull = Geometry2D.convex_hull(points)
	if hull.size() < 4:
		return
	var bounds := Rect2(hull[0], Vector2.ZERO)
	for p in hull:
		bounds = bounds.expand(p)
	var canvas := Rect2(Vector2.ZERO, image.get_size())
	if not canvas.encloses(bounds):
		if not clip_to_park:
			overflow = true
			return
		bounds = bounds.intersection(canvas)
		if not bounds.has_area():
			return
	for y in range(roundi(bounds.position.y), roundi(bounds.end.y)):
		var left := bounds.end.x
		var right := bounds.position.x
		for i in range(1, hull.size()):
			var a := hull[i - 1]
			var b := hull[i]
			if (a.y > y + .5) != (b.y > y + .5):
				var x := lerpf(a.x, b.x, inverse_lerp(a.y, b.y, y + .5))
				left = minf(left, x)
				right = maxf(right, x)
		var start := maxi(roundi(left), 0)
		var width := mini(roundi(right), image.get_width()) - start
		if width > 0:
			image.fill_rect(Rect2i(start, y, width, 1), Color.WHITE)
