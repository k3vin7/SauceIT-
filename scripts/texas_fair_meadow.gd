extends Node3D

const TILE_SIZE := 24.0
const TILE_RADIUS := 2
const FADE_END := 34.0
const WIND := preload("res://assets/props/Stage3_TexasFair/texas_fair_grass.gdshader")
const GROUND_WEIGHTS := preload("res://assets/props/Stage3_TexasFair/Stage3_TexasFair_ground_weights.png")
const TINTS := [Color("#687951"), Color("#748457"), Color("#8b825c"), Color("#93a060")]

var sites: PackedFloat32Array
var _tiles: Dictionary[Vector2i, Array] = {}
var _visible_tiles: Dictionary[Vector2i, MultiMeshInstance3D] = {}
var _focus := Vector2i.MAX
var _pending: Array[Vector2i] = []
var _tuft: ArrayMesh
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
	_material = ShaderMaterial.new()
	_material.shader = WIND
	_material.set_shader_parameter("ground_weights", GROUND_WEIGHTS)
	_material.set_shader_parameter("wind_strength", 0.67)
	_material.set_shader_parameter("coverage_distance", FADE_END)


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
	# Each turf clump shares the same crossed blades. Stadium turf has
	# much shorter leaves so chalk, loose props and sightlines stay legible.
	for i in points.size():
		var point: Vector3 = points[i]
		var pitch := absf(point.x - 497) < 70 and absf(point.z + 444) < 40
		var scale := rng.randf_range(0.75, 1.27)
		var dimensions := Vector3(scale, scale * (0.24 if pitch else 1.0), scale)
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
	add_child(view)
	return view


func _make_tuft() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 5:
		# Sample the full clump footprint with fewer blades.
		var i := roundi(blade * 7.0 / 4.0)
		var angle := blade * TAU / 5.0
		var forward := Vector3(sin(angle), 0.0, cos(angle))
		var across := Vector3(forward.z, 0.0, -forward.x)
		var root := forward * (0.12 + 0.073 * i)
		var tip := root + forward * (0.19 + 0.017 * i) + Vector3.UP * (0.43 + 0.042 * (i % 5))
		for point in [root - across * 0.17, root + across * 0.17, tip]:
			mesh.set_color(Color(1.0, 1.0, 1.0, 1.0 / 255.0))
			mesh.set_uv(Vector2(1.0 if point == tip else 0.0, 0.0))
			mesh.add_vertex(point)
	mesh.generate_normals()
	return mesh.commit()
