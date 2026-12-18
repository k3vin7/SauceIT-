extends Node3D

const Layout := preload("res://scripts/texas_fair_layout.gd")
const Sectors := preload("res://scripts/texas_fair_sectors.gd")
const SITES := preload("res://assets/props/Stage3_TexasFair/Sectors/FairWoodland.tres")
const KIT := "res://assets/props/Stage3_TexasFair/Woodland/Stage3_FairWoodland.glb"
const TREE_SHADER := preload("res://assets/props/Stage3_TexasFair/Woodland/fair_woodland.gdshader")
const TILE_SIZE := 120.0
const FAR_TILE_SPAN := 3
const NEAR_DISTANCE := 64.0
const MIDDLE_DISTANCE := 190.0
const HYSTERESIS := 13.0
const LOD_INTERVAL := .18

class Tile:
	var view: MultiMeshInstance3D
	var placements: Array
	var far_key: Vector3i
	var area: Rect2
	var variant: int
	var lod := 2

class FarBatch:
	var mesh_batch: MultiMesh
	var tiles: Array[Tile] = []

var _tiles: Array[Tile] = []
var _models: Array = []
var _far: Dictionary[Vector3i, FarBatch] = {}
var _time_left := 0.0
var _planter_trunks: StaticBody3D


## Trees, meadows and their edging share a single planting plan. A stationary
## site is obsolete if a relocated district now occupies that part of the park.
static func planting_at(source: Vector3, lane_tiles: Dictionary) -> Vector3:
	if Layout.removed(source):
		return Vector3.INF
	var shift := Layout.shift(source)
	var at := source + shift
	if Rect2(-341, -84, 135, 86).has_point(Vector2(at.x, at.z)):
		return Vector3.INF
	# Keep the northern edge and the short original entrance bay, just as the
	# ground texture lookup in texas_fair_bake.gdshaderinc does.
	var incoming := Vector3.ZERO
	match Sectors.at_position(at):
		1:
			incoming = Layout.WEST
		3:
			if not (at.x <= 110.0 and at.z > 65.0 and at.z < 205.0):
				incoming = Layout.EAST
	if shift != incoming and (shift != Vector3.ZERO or Layout.shift(at - incoming) == incoming):
		return Vector3.INF
	# Only test individual blades and curb blocks near a lane. Include half
	# the 12 m tile diagonal so a route grazing a corner is still checked.
	var tile := Vector2i(floori(at.x / 12.0), floori(at.z / 12.0))
	if not lane_tiles.has(tile):
		lane_tiles[tile] = Layout.in_lane(Vector3(tile.x * 12 + 6, 0, tile.y * 12 + 6), 18.0)
	return Vector3.INF if lane_tiles[tile] and Layout.in_lane(at) else at


## Stage3_TexasFair_build.py exports the two tapered, seven-sided trunk
## beams as one paint mesh. Decide clearance at the foot, before any lean.
static func trunk_shift(vertices: PackedVector3Array, lane_tiles: Dictionary) -> Vector3:
	var ring: Array[Vector3] = []
	var base := Vector3.ZERO
	# Five triangles form the bottom cap.
	for i in 15:
		var p := vertices[i]
		if p not in ring:
			base += p
			ring.append(p)
	base /= ring.size()
	return planting_at(base, lane_tiles) - base


func build(finish: Material, shadows: Texture2D) -> void:
	var tree_finish := ShaderMaterial.new()
	tree_finish.shader = TREE_SHADER
	tree_finish.set_shader_parameter("fair_sun_depth", shadows)
	var setup := (load(KIT) as PackedScene).instantiate()
	for variant in 2:
		var levels: Array[Mesh] = []
		for lod in 3:
			var source := setup.get_node("FairTree%dLOD%d" % [variant, lod]) as MeshInstance3D
			levels.append(source.mesh)
		_models.append(levels)
	var planter_mesh := (setup.get_node("MidwayTreePlanter") as MeshInstance3D).mesh
	setup.free()

	var sites: PackedFloat32Array = SITES.get_meta("sites")
	var lane_tiles := {}
	var placements := {}
	var planters: Array[Transform3D] = []
	_planter_trunks = StaticBody3D.new()
	_planter_trunks.name = "MidwayTreeTrunks"
	_planter_trunks.collision_mask = 0
	add_child(_planter_trunks)
	var trunk := CylinderShape3D.new()
	trunk.radius = .48
	trunk.height = 2.8
	for entry in range(0, sites.size(), 6):
		var planted := sites[entry + 5] > .5
		var at := planting_at(Vector3(sites[entry], .17 if planted else 0.0, sites[entry + 1]), lane_tiles)
		if not at.is_finite():
			continue
		var scale_factor := sites[entry + 2]
		var yaw := sites[entry + 3]
		var basis := Basis(Vector3.UP, yaw)
		var width := scale_factor * (1.0 + .14 * sin(yaw * 3.0))
		var key := Vector3i(floori(at.x / TILE_SIZE), floori(at.z / TILE_SIZE), int(sites[entry + 4]))
		if not placements.has(key):
			placements[key] = []
		var pose := Transform3D(basis.scaled_local(Vector3(width, scale_factor, width)), at)
		placements[key].append(pose)
		if planted:
			planters.append(Transform3D(basis, Vector3(at.x, .04, at.z)))
			var collider := CollisionShape3D.new()
			collider.position = at + Vector3.UP * (trunk.height * .5)
			collider.shape = trunk
			_planter_trunks.add_child(collider)

	for key: Vector3i in placements:
		var tile := Tile.new()
		tile.variant = key.z
		tile.far_key = Vector3i(floori(float(key.x) / FAR_TILE_SPAN),
			floori(float(key.y) / FAR_TILE_SPAN), key.z)
		if not _far.has(tile.far_key):
			_far[tile.far_key] = FarBatch.new()
		_far[tile.far_key].tiles.append(tile)
		tile.placements = placements[key]
		var view := _batch(_models[tile.variant][0], tile.placements, tree_finish)
		view.hide()
		tile.view = view
		# Bounds cover every asset rank so the cell does not pop at the camera edge.
		var bounds := AABB()
		for at: Transform3D in placements[key]:
			var extent := at.basis.x.length()
			var tree_bounds := AABB(at.origin - Vector3(extent * .7, .3, extent * .7),
				Vector3(extent * 1.4, at.basis.y.length() * 2.9 + .3, extent * 1.4))
			bounds = tree_bounds if not bounds.has_volume() else bounds.merge(tree_bounds)
		view.multimesh.custom_aabb = bounds
		tile.area = Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
		_tiles.append(tile)
	for key: Vector3i in _far:
		var batch := _far[key]
		var transforms: Array = []
		var bounds := AABB()
		for tile in batch.tiles:
			transforms.append_array(tile.placements)
			var tile_bounds := tile.view.multimesh.custom_aabb
			bounds = bounds.merge(tile_bounds) if bounds.has_volume() else tile_bounds
		batch.mesh_batch = _batch(_models[key.z][2], transforms, tree_finish).multimesh
		batch.mesh_batch.custom_aabb = bounds
	if not planters.is_empty():
		var view := _batch(planter_mesh, planters, finish)
		view.name = "MidwayTreePlanters"
		view.visibility_range_end = 275.0
		view.visibility_range_end_margin = 15.0


func _batch(mesh: Mesh, transforms: Array, finish: Material) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
	var view := MultiMeshInstance3D.new()
	view.multimesh = multimesh
	view.material_override = finish
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


func set_midway_active(enabled: bool) -> void:
	_planter_trunks.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left > 0.0:
		return
	_time_left = LOD_INTERVAL
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	update_lod_at(to_local(camera.global_position))


func update_lod_at(at: Vector3) -> void:
	var eye := Vector2(at.x, at.z)
	var changed_batches := {}
	for tile in _tiles:
		var distance := eye.distance_squared_to(eye.clamp(tile.area.position, tile.area.end))
		var close_limit := NEAR_DISTANCE + HYSTERESIS if tile.lod == 0 else NEAR_DISTANCE
		var middle_limit := MIDDLE_DISTANCE + HYSTERESIS if tile.lod < 2 else MIDDLE_DISTANCE
		var lod := 2
		if distance < close_limit * close_limit:
			lod = 0
		elif distance < middle_limit * middle_limit:
			lod = 1
		if lod != tile.lod:
			if (lod == 2) != (tile.lod == 2):
				changed_batches[tile.far_key] = true
			tile.lod = lod
			tile.view.visible = lod < 2
			if lod < 2:
				tile.view.multimesh.mesh = _models[tile.variant][lod]
	# Far batches have local bounds so everything behind or beside the
	# camera can be culled. Pack only cells that changed LOD.
	for key: Vector3i in changed_batches:
		var batch := _far[key]
		var count := 0
		for tile in batch.tiles:
			if tile.lod != 2:
				continue
			for pose: Transform3D in tile.placements:
				batch.mesh_batch.set_instance_transform(count, pose)
				count += 1
		batch.mesh_batch.visible_instance_count = count
