extends Node3D

const TILE_SIZE := 24.0
const TILE_RADIUS := 2
const FADE_END := 34.0
const WIND := preload("res://assets/props/Stage3_TexasFair/texas_fair_grass.gdshader")
const GROUND_WEIGHTS := preload("res://assets/props/Stage3_TexasFair/Stage3_TexasFair_ground_weights.png")
# World coordinates after the Cotton Bowl was moved with its field.
const PITCH_CENTER := Vector2(442, -299)
const PITCH_HALF_SIZE := Vector2(70, 40)
const TINTS := [Color("829554"), Color("869958"), Color("a29e5e"), Color("889954")]
const BLADE_STEPS := [0.0, .42, .76, 1.0]
const VERTICES_PER_BLADE := 7

var sites: PackedFloat32Array
var _tiles: Dictionary[Vector2i, Array] = {}
var _visible_tiles: Dictionary[Vector2i, MultiMeshInstance3D] = {}
var _focus := Vector2i.MAX
var _pending: Array[Vector2i] = []
var _tuft: ArrayMesh
var _sprout: ArrayMesh
var _material: ShaderMaterial


func _ready() -> void:
	for i in range(0, sites.size(), 3):
		var point := Vector3(sites[i], sites[i + 1], sites[i + 2])
		var key := _tile_at(point)
		if not _tiles.has(key):
			_tiles[key] = []
		_tiles[key].push_back(point)
	sites = PackedFloat32Array()
	_tuft = _make_tuft()
	_sprout = _make_sprout()
	_material = ShaderMaterial.new()
	_material.shader = WIND
	_material.set_shader_parameter("ground_weights", GROUND_WEIGHTS)
	_material.set_shader_parameter("wind_strength", 0.67)
	_material.set_shader_parameter("coverage_distance", FADE_END)


# Prepare the authored grass during district setup. Reading a large mesh
# back and converting it as the camera crosses a tile can stall a shot.
func include_beds(art: Node3D) -> void:
	for piece: MeshInstance3D in art.find_children("GrassBlades_*", "MeshInstance3D", true, false):
		if piece.visible and not piece.name.contains("Flowers") and not piece.has_node("BedGrass"):
			_plant_bed(piece)


func _plant_bed(piece: MeshInstance3D) -> void:
	# The first triangle of each painted blade has two fixed roots (UV.x
	# zero) and one weighted middle vertex. Preserve that base, height and
	# heading without changing the source mesh shared with the editor.
	var arrays := piece.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Some saved strips span hundreds of metres. Group by local patch so
	# the renderer can skip whole groups beyond the wind shader's fade.
	var patches: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in range(0, indices.size(), 3):
		if uv[indices[i]].x < .01 and uv[indices[i + 2]].x < .01 and uv[indices[i + 1]].x > .1:
			var key := _tile_at(points[indices[i]])
			if not patches.has(key):
				patches[key] = PackedInt32Array()
			patches[key].append(i)
	if patches.is_empty():
		return
	var beds := Node3D.new()
	beds.name = "BedGrass"
	piece.add_child(beds)
	for key in patches:
		var roots := patches[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = _sprout
		batch.instance_count = roots.size()
		for slot in roots.size():
			var i := roots[slot]
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			var root := (points[a] + points[c]) * .5
			var width := points[c] - points[a]
			var height := (points[b].y - root.y) / uv[b].x
			var spread := width.length() * 4.2
			var size := Vector3(spread, height, spread)
			var basis := Basis(Vector3.UP, atan2(-width.z, width.x)).scaled_local(size)
			batch.set_instance_transform(slot, Transform3D(basis, root))
			batch.set_instance_color(slot, colors[a])
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = _material
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = _grass_range(batch.get_aabb())
		view.visibility_range_end_margin = 2.0
		view.extra_cull_margin = .6
		view.layers = piece.layers
		beds.add_child(view)
	piece.layers = 0


func _grass_range(bounds: AABB) -> float:
	# Include the nearest corner, camera height, wind and range hysteresis.
	return FADE_END + bounds.size.length() * .5 + 4.0


func _tile_at(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE_SIZE), floori(point.z / TILE_SIZE))


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var focus := _tile_at(to_local(camera.global_position))
	if focus != _focus:
		_queue_tiles(focus)
	# Budget new batches across frames after a district change or teleport.
	for i in mini(_pending.size(), 2):
		var key: Vector2i = _pending.pop_back()
		_visible_tiles[key] = _make_tile(key)


func _queue_tiles(focus: Vector2i) -> void:
	_focus = focus
	_pending.clear()
	for key in _visible_tiles.keys():
		if not _tile_in_range(key, focus):
			var batch := _visible_tiles[key]
			batch.hide()
			batch.queue_free()
			_visible_tiles.erase(key)
	for x in range(focus.x - TILE_RADIUS, focus.x + TILE_RADIUS + 1):
		for z in range(focus.y - TILE_RADIUS, focus.y + TILE_RADIUS + 1):
			var key := Vector2i(x, z)
			if _tiles.has(key) and not _visible_tiles.has(key) and _tile_in_range(key, focus):
				_pending.append(key)
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - focus).length_squared() > (b - focus).length_squared())


func _tile_in_range(key: Vector2i, focus: Vector2i) -> bool:
	var delta := (key - focus).abs() - Vector2i.ONE
	var gap := Vector2(delta.max(Vector2i.ZERO)) * TILE_SIZE
	return gap.length_squared() < (FADE_END + 2.0) ** 2


func _make_tile(key: Vector2i) -> MultiMeshInstance3D:
	var points := _tiles[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _tuft
	batch.instance_count = points.size()
	var corner := Vector3(key.x * TILE_SIZE, 0.0, key.y * TILE_SIZE)
	# Reuse the same curved leaves at every site. Stadium turf has
	# much shorter leaves so chalk, loose props and sightlines stay legible.
	for i in points.size():
		var point: Vector3 = points[i]
		var offset := (Vector2(point.x, point.z) - PITCH_CENTER).abs()
		var pitch := offset.x < PITCH_HALF_SIZE.x and offset.y < PITCH_HALF_SIZE.y
		var scale := rng.randf_range(0.75, 1.27)
		var height := scale * (.24 if pitch else rng.randf_range(.84, 1.12))
		var dimensions := Vector3(scale, height, scale)
		var pose := Transform3D(Basis.from_scale(dimensions).rotated(Vector3.UP, rng.randf() * TAU),
			point - corner)
		batch.set_instance_transform(i, pose)
		batch.set_instance_color(i, TINTS[rng.randi_range(0, TINTS.size() - 1)])
	batch.custom_aabb = AABB(Vector3(-1, -0.1, -1), Vector3(TILE_SIZE + 2, 1.5, TILE_SIZE + 2))
	var view := MultiMeshInstance3D.new()
	view.position = corner
	view.multimesh = batch
	view.material_override = _material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = _grass_range(batch.custom_aabb)
	view.visibility_range_end_margin = 2.0
	add_child(view)
	return view


func _make_sprout() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blade(mesh, 0, Vector3.ZERO, Vector3.BACK, .91, .17, .069, Color.WHITE, -.4)
	_blade(mesh, VERTICES_PER_BLADE, Vector3(.038, 0, 0), Vector3(.85, 0, .53),
			.67, .18, .061, Color("e6f5cc"), .6)
	_blade(mesh, 2 * VERTICES_PER_BLADE, Vector3(-.033, 0, 0), Vector3(-.68, 0, .73),
			.48, .20, .071, Color("d4e9cb"), -.5)
	return mesh.commit()


func _make_tuft() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7259
	# A central crown and smaller shoots growing out from the same site.
	# Retain the original planted footprint so the path edges stay clear.
	var base := 0
	for crown in 5:
		var angle := crown * 2.4
		var center := Vector3(sin(angle), 0, cos(angle)) * sqrt(float(crown)) * .30
		var scale := 1.0 - .13 * crown
		var count := 12 - crown * 2
		for leaf in count:
			var yaw := angle + leaf * 2.4 + rng.randf_range(-.31, .31)
			var forward := Vector3(sin(yaw), 0, cos(yaw))
			var fan := rng.randf_range(.05, 1.0)
			var root := center + forward * fan * scale * .17 - Vector3.UP * .022
			var height := (.69 - fan * .28) * scale * rng.randf_range(.68, 1.04)
			var reach := (.09 + fan * .41) * scale
			var width := rng.randf_range(.044, .077) * sqrt(scale)
			var tint := Color.WHITE.lerp(Color("c4d7ad"), rng.randf())
			_blade(mesh, base, root, forward, height, reach, width, tint, rng.randf_range(-.8, .8))
			base += VERTICES_PER_BLADE
	return mesh.commit()


func _blade(mesh: SurfaceTool, base: int, root: Vector3, forward: Vector3,
		height: float, reach: float, width: float, tint: Color, twist: float) -> void:
	# Three tapered segments. UV.x anchors the wind at the roots, UV.y
	# goes across the blade so its central fold follows the curve.
	for t: float in BLADE_STEPS:
		var center := root + Vector3.UP * height * t * (1.35 - .35 * t) + forward * reach * t * t
		var tangent := Vector3.UP * height * (1.35 - .7 * t) + forward * 2.0 * reach * t
		var across := Vector3.UP.cross(forward).rotated(Vector3.UP, twist * t)
		var normal := across.cross(tangent).normalized()
		var span := width * (1.0 - t * t)
		for side in (1 if t == 1.0 else 2):
			mesh.set_color(tint)
			mesh.set_normal(normal)
			mesh.set_uv(Vector2(t, .5 if t == 1.0 else float(side)))
			mesh.add_vertex(center + across * (side - .5) * span)
	for index in [0, 1, 2, 2, 1, 3, 2, 3, 4, 4, 3, 5, 4, 5, 6]:
		mesh.add_index(base + index)
