extends Node3D

const ART_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair.glb"
const DRESSING_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_Dressing.glb"
const SIDE_SPACES_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_SideSpaces.glb"
const AFTERMATH_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_Aftermath.glb"
const PAINT_DATA_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_paint.tres"
const FAIR_PAINT_MESH := preload("res://scripts/texas_fair_paint_mesh.gd")
const FAIR_SURFACE := preload("res://assets/props/Stage3_TexasFair/texas_fair_surfaces.gdshader")
const GRASS_WIND := preload("res://assets/props/Stage3_TexasFair/texas_fair_grass.gdshader")
const FAIR_BUTTERFLIES := preload("res://scripts/texas_fair_butterflies.gd")
const FAIR_MEADOW := preload("res://scripts/texas_fair_meadow.gd")
const MEADOW_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_meadow.tres"
const FAIR_LIVESTOCK := preload("res://scripts/texas_fair_livestock.gd")
const MISSION_ROUTES := preload("res://scripts/texas_fair_routes.gd")
const WOODLAND_TINT := Color("#667950")
const WORLD_SIZE := Vector2(1880.0, 1340.0)
const WORLD_CENTER := Vector3(20.0, 0.12, 0.0)
const PAINT_BUCKET_SIZE := 64.0
const LOAD_BATCH_SIZE := 128
const REACH := 4.5
const ALL_MISSIONS := 0b111
const HUB_SUPPLY := 6
const EXTRACTION := 7
const MISSION_COUNT := 3
const REFUGE_INTERIOR := AABB(Vector3(-39.5, -0.5, 67.5), Vector3(79.0, 7.0, 47.0))
const TARGETS := [
	["WaterObjective", "급수 설비 복구"],
	["PowerObjective", "발전기 가동"],
	["RadioObjective", "휴대 무전기 회수"],
	["StadiumHotDogs", "핫도그 매대 상자 수색"],
	["StadiumDrinks", "맥주 매대 아이스박스 수색"],
	["StadiumCart", "판매 카트 아이스박스 수색"],
	["HubSupply", "대피소 보급품 확인"],
	["StadiumExit", "코튼 볼에서 구조 요청"],
]

var art: Node3D
var paint_targets: Array[ContaminableObject] = []
var refill_stations: Array[Dictionary] = []
var _floor_splats: PackedFloat32Array
var paint_cell_size := 0.05
var paint_brush_radius := 0.4
var _raised_faces: PackedVector3Array
var _ground_faces: PackedVector3Array
var _raised_buckets: Dictionary[Vector2i, PackedInt32Array] = {}
var _ground_buckets: Dictionary[Vector2i, PackedInt32Array] = {}
var points: Array[Vector3] = []
var _entrance_spawn: Vector3
var missions := 0
var pending_mission := -1
var extraction_guard_down := false
var searched := 0
var _gate: AnimatableBody3D
var _gate_y := 0.0
var _debug_access := false
var _prompt: Label3D
var _paint: Dictionary[String, ShaderMaterial] = {}
var _art_resources: Dictionary[String, PackedScene] = {}
var staged_loading := false


func prepare_art() -> void:
	# The dummy renderer shares these mesh handles with the main scene
	# throughout headless tests. Let it create them on the main thread.
	if DisplayServer.get_name() == "headless":
		return
	for path in [ART_PATH, DRESSING_PATH, SIDE_SPACES_PATH, AFTERMATH_PATH]:
		if ResourceLoader.has_cached(path):
			_art_resources[path] = load(path) as PackedScene
			continue
		var result := ResourceLoader.load_threaded_request(path, "PackedScene")
		if result != OK and result != ERR_BUSY:
			continue
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_art_resources[path] = ResourceLoader.load_threaded_get(path) as PackedScene


func _art_scene(path: String) -> PackedScene:
	if _art_resources.has(path):
		return _art_resources[path]
	return load(path) as PackedScene


func _ready() -> void:
	if not staged_loading:
		build()


func build() -> void:
	var packed := _art_scene(ART_PATH)
	assert(packed != null, "Texas Fair Blender export could not be loaded.")
	art = packed.instantiate()
	add_child(art)
	var aftermath: Node3D
	for path in [DRESSING_PATH, SIDE_SPACES_PATH, AFTERMATH_PATH]:
		var section := _art_scene(path)
		assert(section != null, "Texas Fair festival asset could not be loaded: %s" % path)
		var section_root := section.instantiate() as Node3D
		art.add_child(section_root)
		if path == AFTERMATH_PATH:
			aftermath = section_root
	_art_resources.clear()
	var pieces := art.find_children("*", "MeshInstance3D", true, false)
	for index in pieces.size():
		if staged_loading and index > 0 and index % LOAD_BATCH_SIZE == 0:
			await get_tree().process_frame
		var piece := pieces[index] as MeshInstance3D
		if piece.name == &"PaintGroundSurface":
			for vertex in piece.mesh.get_faces():
				_ground_faces.push_back(piece.to_global(vertex))
			piece.hide()
			continue
		if piece.name.begins_with("PaintWalk_"):
			for vertex in piece.mesh.get_faces():
				_raised_faces.push_back(piece.to_global(vertex))
			piece.hide()
			continue
		if piece.name == &"Solid_BigTex":
			# The figure now uses its own solid paint mesh. The plinth still
			# uses the separate authored cylinders.
			piece.hide()
			continue
		if not (piece.name.begins_with("Walk_") or piece.name.begins_with("Solid_")):
			_style_surfaces(piece, aftermath.is_ancestor_of(piece))
			if piece.name == &"BigTex":
				_add_mascot_paint(piece)
			continue
		piece.create_trimesh_collision()
		var collider := piece.get_child(0) as StaticBody3D
		if piece.name.begins_with("Walk_"):
			collider.add_to_group("mayo_floor")
		piece.visible = false
	_ground_buckets = _index_paint_faces(_ground_faces)
	_raised_buckets = _index_paint_faces(_raised_faces)
	await _build_authored_surfaces()
	MISSION_ROUTES.build_refills(self, refill_stations)
	if DisplayServer.get_name() != "headless":
		_build_meadow()
	var livestock := FAIR_LIVESTOCK.new()
	livestock.name = "LivestockAnimals"
	add_child(livestock)

	for entry in TARGETS:
		points.push_back(_marker(entry[0]).global_position)
	_entrance_spawn = _marker("EntranceSpawn").global_position
	_add_sign("STATE FAIR OF TEXAS", _marker("GateSign").global_position, 1.85)
	_add_sign("FAIR FOOD", _marker("FoodRowSign").global_position, 0.69)
	_add_sign("FOOD TRUCK COURT", _marker("TruckCourtSign").global_position, 0.54)
	_add_sign("SHELTER", _marker("HubSign").global_position, 1.55)
	_add_sign("COTTON BOWL", _marker("StadiumSign").global_position, 2.05, -27.6)
	_add_sign("HOT DOGS", _marker("HotDogSign").global_position, 0.64)
	_add_sign("COLD BEER", _marker("BeerSign").global_position, 0.48)
	_add_sign("ESPLANADE", Vector3(-311, 3.35, 112), 0.76, 90.0)
	_add_sign("LIVESTOCK", Vector3(-232, 4.0, -286), 0.78)
	_add_sign("MIDWAY", Vector3(331, 3.55, 145), 0.82, -90.0)
	_add_sign("LIVESTOCK  /  SERVICE WALK", Vector3(-490, 2.75, -79), 0.54, 90.0)
	_add_sign("COTTON BOWL  /  SERVICE WALK", Vector3(-169, 2.75, -217), 0.54, 70.0)
	_add_sign("MIDWAY  /  SERVICE WALK", Vector3(315, 2.75, -162), 0.54, 143.0)
	_add_sign("EXHIBITS  /  PICNIC WALK", Vector3(-60, 2.75, 224), 0.54, 80.0)
	_add_sign("MIDWAY  /  PICNIC WALK", Vector3(61, 2.75, 221), 0.54, -80.0)
	_build_gate()
	_build_boundary()
	_prompt = _add_sign("", Vector3.ZERO, 0.34)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.hide()


func _build_meadow() -> void:
	var layout := load(MEADOW_PATH) as Resource
	var packed := Marshalls.base64_to_raw(layout.get_meta("sites"))
	var raw := packed.decompress(layout.get_meta("site_bytes"), FileAccess.COMPRESSION_DEFLATE)
	var values := raw.to_float32_array()
	var tuft_end := int(layout.get_meta("tuft_count")) * 3
	assert(tuft_end > 0 and tuft_end < values.size() and values.size() % 3 == 0)
	var meadow := FAIR_MEADOW.new()
	meadow.name = "FairMeadow"
	meadow.sites = values.slice(0, tuft_end)
	add_child(meadow)
	var butterflies := FAIR_BUTTERFLIES.new()
	butterflies.name = "FairButterflies"
	for i in range(tuft_end, values.size(), 3):
		butterflies.meadow_sites.append(Vector3(values[i], values[i + 1], values[i + 2]))
	add_child(butterflies)


func _add_mascot_paint(view: MeshInstance3D) -> void:
	var target := FAIR_PAINT_MESH.new()
	var bounds := view.mesh.get_aabb()
	target.position = bounds.get_center()
	target.size = bounds.size + Vector3.ONE * .005
	target.triangles = view.mesh.get_faces()
	for i in target.triangles.size():
		target.triangles[i] -= target.position
	_register_paint_target(view, target, true)


func _build_authored_surfaces() -> void:
	var data = load(PAINT_DATA_PATH)
	assert(data != null, "Missing the authored Texas Fair paint surfaces")
	_floor_splats = data.floor_splats
	var boxes: PackedFloat32Array = data.boxes
	for offset in range(0, boxes.size(), 8):
		if staged_loading and offset > 0 and offset % (8 * LOAD_BATCH_SIZE) == 0:
			await get_tree().process_frame
		var at := Vector3(boxes[offset], boxes[offset + 1], boxes[offset + 2])
		var dimensions := Vector3(boxes[offset + 3], boxes[offset + 4], boxes[offset + 5])
		_add_paint_target(self, at, dimensions, boxes[offset + 6], boxes[offset + 7] > 0.5)
	var payload := Marshalls.base64_to_raw(data.mesh_payload)
	var meshes := payload.decompress_dynamic(32 * 1024 * 1024, FileAccess.COMPRESSION_DEFLATE).to_float32_array()
	assert(not meshes.is_empty(), "Missing the authored Texas Fair prop collision meshes")
	var cursor := 0
	var mesh_index := 0
	while cursor < meshes.size():
		if staged_loading and mesh_index > 0 and mesh_index % LOAD_BATCH_SIZE == 0:
			await get_tree().process_frame
		mesh_index += 1
		var solid := meshes[cursor] > 0.5
		var count := int(meshes[cursor + 1])
		cursor += 2
		var points := PackedVector3Array()
		points.resize(count)
		var low := Vector3.INF
		var high := -Vector3.INF
		for i in count:
			var point := Vector3(meshes[cursor], meshes[cursor + 1], meshes[cursor + 2])
			points[i] = point
			low = low.min(point)
			high = high.max(point)
			cursor += 3
		var target := FAIR_PAINT_MESH.new()
		target.position = (low + high) * 0.5
		target.size = (high - low).max(Vector3.ONE * 0.05) + Vector3.ONE * 0.002
		for i in points.size():
			points[i] -= target.position
		target.triangles = points
		_register_paint_target(self, target, solid)
	var vendors: PackedFloat32Array = data.vendors
	var menu_names: PackedStringArray = data.menu_names
	for offset in range(0, vendors.size(), 11):
		var at := Vector3(vendors[offset], vendors[offset + 1], vendors[offset + 2])
		var yaw := vendors[offset + 3]
		var sign_at := Vector3(vendors[offset + 7], vendors[offset + 8], vendors[offset + 9])
		refill_stations.append({
			"position": to_global(at),
			"facing": global_basis * Vector3.BACK.rotated(Vector3.UP, yaw),
			"service_half_width": vendors[offset + 4],
			"sauce": int(vendors[offset + 5]),
			"kiosk": sign_at.y - at.y > 2.4,
		})
		var sign := _add_sign(menu_names[int(vendors[offset + 6])], to_global(sign_at),
			vendors[offset + 10], rad_to_deg(yaw))
		sign.visibility_range_end = 74.0


func seed_floor_stains(floor: FloorContamination) -> void:
	# Bootstrap the same state on every peer. Later snapshots replace it,
	# including any cells washed by a player.
	const STRIDE := 7
	for offset in range(0, _floor_splats.size(), STRIDE):
		if staged_loading and offset > 0 and offset % (STRIDE * LOAD_BATCH_SIZE) == 0:
			await get_tree().process_frame
		var at := Vector3(_floor_splats[offset], _floor_splats[offset + 1], _floor_splats[offset + 2])
		var sauce := int(_floor_splats[offset + 3])
		var brush := int(_floor_splats[offset + 4])
		if brush == ContaminationGrid.BRUSH_STROKE:
			var travel := Vector2(_floor_splats[offset + 5], _floor_splats[offset + 6])
			brush = ContaminationGrid.stroke_brush(travel)
		floor.paint_impact(to_global(at), -1, sauce, brush)


func _add_paint_target(parent: Node3D, at: Vector3, dimensions: Vector3, yaw: float,
		solid: bool) -> void:
	var target := ContaminableObject.new()
	target.size = dimensions
	target.position = at
	target.rotation.y = yaw
	_register_paint_target(parent, target, solid)


func _register_paint_target(parent: Node3D, target: ContaminableObject, solid: bool) -> void:
	target.name = "FairPaint%d" % paint_targets.size()
	target.paint_only = true
	target.lazy_paint = true
	target.cell_size = paint_cell_size
	target.brush_radius = paint_brush_radius
	if not solid:
		# Spray can hit a carton or a narrow trim without blocking walking.
		target.collision_layer = 2
		target.collision_mask = 0
	parent.add_child(target)
	paint_targets.append(target)


func raised_paint_tile(region: Rect2, origin: Vector3) -> ArrayMesh:
	return _paint_tile(region, origin, _raised_faces, _raised_buckets, 0.014)


func ground_paint_tile(region: Rect2, origin: Vector3) -> ArrayMesh:
	return _paint_tile(region, origin, _ground_faces, _ground_buckets, 0.003)


func _paint_bucket(at: Vector2) -> Vector2i:
	return Vector2i(floorf(at.x / PAINT_BUCKET_SIZE), floorf(at.y / PAINT_BUCKET_SIZE))


func _index_paint_faces(faces: PackedVector3Array) -> Dictionary[Vector2i, PackedInt32Array]:
	var bins: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in range(0, faces.size(), 3):
		var a := Vector2(faces[i].x, faces[i].z)
		var b := Vector2(faces[i + 1].x, faces[i + 1].z)
		var c := Vector2(faces[i + 2].x, faces[i + 2].z)
		var low := _paint_bucket(a.min(b).min(c))
		var high := _paint_bucket(a.max(b).max(c))
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if not bins.has(cell):
					bins[cell] = PackedInt32Array()
				bins[cell].push_back(i)
	return bins


func _paint_tile(region: Rect2, origin: Vector3, faces: PackedVector3Array,
		bins: Dictionary[Vector2i, PackedInt32Array], lift: float) -> ArrayMesh:
	var world_bounds := Rect2(region.position + Vector2(origin.x, origin.z), region.size)
	var border := PackedVector2Array([world_bounds.position,
		Vector2(world_bounds.end.x, world_bounds.position.y), world_bounds.end,
		Vector2(world_bounds.position.x, world_bounds.end.y)])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_faces := false
	var low_cell := _paint_bucket(world_bounds.position)
	var high_cell := _paint_bucket(world_bounds.end)
	var candidates: PackedInt32Array
	if low_cell == high_cell:
		candidates = bins.get(low_cell, PackedInt32Array())
	else:
		var seen := {}
		for x in range(low_cell.x, high_cell.x + 1):
			for z in range(low_cell.y, high_cell.y + 1):
				for i: int in bins.get(Vector2i(x, z), PackedInt32Array()):
					if not seen.has(i):
						seen[i] = true
						candidates.push_back(i)
		candidates.sort()
	for i in candidates:
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var pa := Vector2(a.x, a.z)
		var pb := Vector2(b.x, b.z)
		var pc := Vector2(c.x, c.z)
		var low := pa.min(pb).min(pc)
		var high := pa.max(pb).max(pc)
		if not world_bounds.intersects(Rect2(low, high - low)):
			continue
		var surf_normal := (b - a).cross(c - a).normalized()
		if absf(surf_normal.y) < 0.1:
			continue
		if surf_normal.y < 0.0:
			surf_normal = -surf_normal
		# An interior triangle needs neither polygon clipping nor triangulation.
		if low.x >= world_bounds.position.x and low.y >= world_bounds.position.y \
				and high.x <= world_bounds.end.x and high.y <= world_bounds.end.y:
			var points := [a, b, c] if (pb - pa).cross(pc - pa) > 0.0 else [a, c, b]
			for point: Vector3 in points:
				surface.set_normal(surf_normal)
				surface.set_uv((Vector2(point.x, point.z) - world_bounds.position) / world_bounds.size)
				surface.add_vertex(point + Vector3.UP * lift - origin)
			has_faces = true
			continue
		var projected := PackedVector2Array([pa, pb, pc])
		for patch: PackedVector2Array in Geometry2D.intersect_polygons(projected, border):
			for index in Geometry2D.triangulate_polygon(patch):
				var point := patch[index]
				var height := a.y - (surf_normal.x * (point.x - a.x) +
					surf_normal.z * (point.y - a.z)) / surf_normal.y
				surface.set_normal(surf_normal)
				surface.set_uv((point - world_bounds.position) / world_bounds.size)
				surface.add_vertex(Vector3(point.x, height + lift, point.y) - origin)
				has_faces = true
	return surface.commit() if has_faces else null


func _style_surfaces(piece: MeshInstance3D, aftermath: bool) -> void:
	var balloon_breeze := piece.name.begins_with("EntranceBalloons")
	var grass_blades := piece.name.begins_with("GrassBlades_")
	var compact_grass := piece.name.begins_with("GrassBlades_EntranceUnderstory")
	if aftermath or grass_blades:
		# Include the bounds so the nearest edge stays visible at the draw distance.
		var size := piece.get_aabb().size * piece.global_basis.get_scale().abs()
		var draw_distance := 30.0 if grass_blades else 65.0
		piece.visibility_range_end = draw_distance + size.length() * 0.5
		piece.visibility_range_end_margin = 5.0
	if balloon_breeze:
		piece.extra_cull_margin = 1.0
	elif grass_blades:
		piece.extra_cull_margin = 0.6
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var grass_key := "wind_understory" if compact_grass else "wind_grass"
		if not _paint.has(grass_key):
			var grass_material := ShaderMaterial.new()
			grass_material.shader = GRASS_WIND
			grass_material.set_shader_parameter("wind_strength", 0.67 if compact_grass else 1.0)
			grass_material.set_shader_parameter("woodland_tint", WOODLAND_TINT)
			grass_material.set_shader_parameter("woodland_blend", 0.74 if compact_grass else 0.54)
			_paint[grass_key] = grass_material
		piece.material_override = _paint[grass_key]
		return
	if not balloon_breeze and piece.name != &"BigTex":
		piece.lod_bias = 0.45
	for surface in piece.mesh.get_surface_count():
		var base := piece.mesh.surface_get_material(surface) as StandardMaterial3D
		if base == null:
			continue
		var key := "balloon" if balloon_breeze else "fair_palette"
		if not _paint.has(key):
			var material := ShaderMaterial.new()
			material.shader = FAIR_SURFACE
			material.set_shader_parameter("balloon_breeze", balloon_breeze)
			material.set_shader_parameter("woodland_tint", WOODLAND_TINT)
			_paint[key] = material
		piece.set_surface_override_material(surface, _paint[key])


func spawn_position(slot: int) -> Vector3:
	return _entrance_spawn + Vector3((float(slot % 4) - 1.5) * 3.0,
		MayoPlayer.CAPSULE_HEIGHT * 0.5, 0.0)


func _marker(marker_name: String) -> Node3D:
	var node := art.find_child(marker_name, true, false) as Node3D
	assert(node != null, "Missing Texas Fair marker %s" % marker_name)
	return node


func _add_sign(text: String, at: Vector3, height: float, heading := 0.0) -> Label3D:
	var sign := Label3D.new()
	sign.text = text
	sign.font_size = 64
	sign.outline_size = 7
	sign.pixel_size = height / 54.0
	sign.modulate = Color("fff2cf")
	sign.rotation_degrees.y = heading
	sign.double_sided = true
	sign.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sign)
	sign.global_position = at
	return sign


func _build_gate() -> void:
	_gate = AnimatableBody3D.new()
	_gate.name = "CottonBowlServiceGate"
	# Mission state moves this gate directly. Physics synchronization would
	# reset the authored transform to the body's previous physics position.
	_gate.sync_to_physics = false
	_gate.position = to_local(_marker("StadiumGate").global_position)
	_gate_y = _gate.position.y
	_gate.rotation_degrees.y = -27.6
	add_child(_gate)
	_box(_gate, Vector3(0, 5.8, 0), Vector3(44, 11.6, 1.08), Color("414b4d"), true)
	_add_paint_target(_gate, Vector3(0, 5.8, 0), Vector3(44, 11.6, 1.51), 0.0, false)
	for section in 4:
		var x := -16.5 + 11.0 * section
		_box(_gate, Vector3(x, 5.8, 0.62), Vector3(10.4, 10.8, 0.18), Color("667071"))
		for wing in [-1, 1]:
			var brace := _box(_gate, Vector3(x, 5.8, 0.75), Vector3(13.25, 0.31, 0.28),
				Color("454d4c"))
			brace.rotation_degrees.z = 38.0 * wing
	_update_gate()


func _build_boundary() -> void:
	for side in [-1, 1]:
		var wall := StaticBody3D.new()
		add_child(wall)
		_box(wall, Vector3(20.0 + side * 933.0, 10, 0), Vector3(2, 24, 1330),
			Color.TRANSPARENT, true)
		_box(wall, Vector3(20.0, 10, side * 663.0), Vector3(1870, 24, 2),
			Color.TRANSPARENT, true)


func _box(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color,
		collides := false) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	visual.mesh = shape
	visual.material_override = material
	visual.visible = color.a > 0.0
	parent.add_child(visual)
	visual.position = at
	if collides:
		var hit := CollisionShape3D.new()
		var solid := BoxShape3D.new()
		solid.size = dimensions
		hit.shape = solid
		parent.add_child(hit)
		hit.position = at
	return visual


func near_target(at: Vector3) -> int:
	var near := -1
	var limit := REACH * REACH
	for index in points.size():
		if not target_available(index):
			continue
		var distance := at.distance_squared_to(points[index])
		if distance < limit:
			limit = distance
			near = index
	return near


func target_available(index: int) -> bool:
	if index < 0 or index >= points.size():
		return false
	if index < MISSION_COUNT:
		return pending_mission < 0 and (missions & (1 << index)) == 0
	if index < HUB_SUPPLY:
		return (searched & (1 << (index - 3))) == 0
	return index != EXTRACTION or missions == ALL_MISSIONS


func update_prompt(at: Vector3, enabled: bool) -> void:
	var index := near_target(at) if enabled else -1
	_prompt.visible = index >= 0
	if index >= 0:
		_prompt.text = "[E]  %s" % TARGETS[index][1]
		if index == HUB_SUPPLY and pending_mission >= 0:
			_prompt.text = "[E]  미션 완료 보고"
		elif index == EXTRACTION and not extraction_guard_down:
			_prompt.text = "하프타임 그릴러를 먼저 쓰러뜨리세요"
		_prompt.global_position = points[index] + Vector3.UP * 0.85


func contains_refuge_player(at: Vector3) -> bool:
	return REFUGE_INTERIOR.has_point(to_local(at))


func progress_state() -> Vector2i:
	# The lower bits are reported missions. The next bits hold an unreported
	# mission index plus one, so zero still represents the initial state.
	return Vector2i(missions | ((pending_mission + 1) << MISSION_COUNT), searched)


func apply_state(new_progress: int, new_searched: int) -> void:
	missions = new_progress & ALL_MISSIONS
	var awaiting := (new_progress >> MISSION_COUNT) - 1
	pending_mission = awaiting if awaiting >= 0 and awaiting < MISSION_COUNT \
			and (missions & (1 << awaiting)) == 0 else -1
	searched = new_searched & ALL_MISSIONS
	_update_gate()


func set_debug_access(enabled: bool) -> void:
	_debug_access = enabled
	_update_gate()


func _update_gate() -> void:
	# Lift the whole body, including its collider. Debug inspection leaves
	# mission reports and extraction eligibility untouched.
	if not is_instance_valid(_gate):
		return
	_gate.position.y = _gate_y + (12.2 if _debug_access or missions == ALL_MISSIONS else 0.0)


func objective_text() -> String:
	if missions == ALL_MISSIONS:
		if not extraction_guard_down:
			return "코튼 볼 서비스 게이트 개방\n경기장에서 하프타임 그릴러 처치"
		return "코튼 볼 서비스 게이트 개방\n경기장 안쪽으로 이동해 구조 요청"
	if pending_mission >= 0:
		return "%s 완료\n생존 팀원 전원 중앙 대피소 복귀\n보급대에서 [E] 보고" % TARGETS[pending_mission][1]
	var open := PackedStringArray()
	if (missions & 1) == 0:
		open.append("서쪽 · 급수 설비")
	if (missions & 2) == 0:
		open.append("북쪽 · 발전기")
	if (missions & 4) == 0:
		open.append("동쪽 · 휴대 무전기")
	return "빅 텍스 광장 · 중앙 대피소\n" + "\n".join(open)
