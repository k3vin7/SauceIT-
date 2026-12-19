class_name TomatoDebris
extends Node3D

## What is left of a tomato that burst: the body, in pieces, on the road.
##
## A corpse that stays whole is a wall -- see `MayoPrototype.CORPSE_LAYER` for
## the toast that taught that lesson -- and a tomato that went off with a bang
## and is then still standing there is a lie. So the body vanishes (see
## `MayoEnemy.vanish`) and this is drawn in its place: a handful of pieces of
## skin thrown outwards, dropping under gravity, settling where they land.
##
## Pure scenery. No collision, no sauce, nothing on the wire: every peer builds
## its own the moment it sees the body die, from the same position and radius,
## and the throw is random because nothing reads it back. The world caps how
## many of these it keeps -- see `MayoPrototype._debris`.

const GRAVITY := 9.8
## Pieces bounce once, losing most of their lift, then lie still.
const BOUNCE := 0.25
const SETTLE_SPEED := 0.4

const MAX_PIECES := 12
var _batch: MultiMeshInstance3D
var _positions: Array[Vector3] = []
var _rotations: Array[Vector3] = []
var _scales: Array[Vector3] = []
var _velocities: Array[Vector3] = []
var _spins: Array[Vector3] = []
var _rest_heights: Array[float] = []
var _removed := PackedByteArray()
var _removed_count := 0
var _piece_bounds := AABB()
var _piece_bounds_dirty := true
var _settled := 0
var _active_count := 0
var terrain_height: Callable
## On Tomatina streets, the floor paint already represents the burst after impact.
var dissolve_on_landing := false
static var _shared_mesh: SphereMesh
static var _skin_materials := {}


static func piece_mesh() -> SphereMesh:
	if _shared_mesh == null:
		_shared_mesh = SphereMesh.new()
		_shared_mesh.radius = 1.0
		_shared_mesh.height = 2.0
		_shared_mesh.radial_segments = 12
		_shared_mesh.rings = 6
	return _shared_mesh


static func piece_material(skin: Color) -> StandardMaterial3D:
	if not _skin_materials.has(skin):
		var material := StandardMaterial3D.new()
		material.albedo_color = skin
		material.roughness = 0.55
		_skin_materials[skin] = material
	return _skin_materials[skin]


## `radius` is the body that burst; `skin` is its colour. The pieces are a
## few flattened chunks of it, so a big tomato leaves big pieces.
func setup(centre: Vector3, radius: float, skin: Color, floor_y := 0.0) -> void:
	global_position = Vector3(centre.x, floor_y, centre.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i((centre * 8.0).round()))
	var scatter := rng.randf_range(0.76, 1.25)
	var count := 5 if dissolve_on_landing else clampi(int(round(5.0 + radius * 4.0 * scatter)), 5, MAX_PIECES)
	if _batch == null:
		_batch = MultiMeshInstance3D.new()
		_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_batch.visibility_range_end = 55.0
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = piece_mesh()
		multimesh.instance_count = MAX_PIECES
		_batch.multimesh = multimesh
		add_child(_batch)
	_batch.material_override = piece_material(skin)
	_batch.multimesh.visible_instance_count = count
	_batch.show()
	_active_count = count
	_settled = 0
	_removed_count = 0
	_removed.resize(count)
	_removed.fill(0)
	_positions.resize(count)
	_rotations.resize(count)
	_scales.resize(count)
	_velocities.resize(count)
	_spins.resize(count)
	_rest_heights.resize(count)
	for index in count:
		var piece_radius := radius * rng.randf_range(0.28, 0.5)
		if dissolve_on_landing:
			piece_radius *= 0.65
		# Flattened: a piece of skin lying on the road, not a marble.
		var squash := rng.randf_range(0.35, 0.55)
		_scales[index] = Vector3(rng.randf_range(0.8, 1.3), squash, rng.randf_range(0.8, 1.3)) * piece_radius
		var angle := rng.randf_range(0.0, TAU)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		_positions[index] = out * radius * 0.4 + Vector3.UP * maxf(centre.y - floor_y, radius * 0.5)
		_rotations[index] = Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)
		_velocities[index] = out * scatter * rng.randf_range(2.0, 4.5 + radius) \
			+ Vector3.UP * rng.randf_range(2.0, 4.0)
		_spins[index] = Vector3(rng.randf_range(-6.0, 6.0), 0.0, rng.randf_range(-6.0, 6.0))
		_rest_heights[index] = piece_radius * squash * 0.8
		_write_piece_transform(index)
	_piece_bounds_dirty = true
	set_process(true)


func _process(delta: float) -> void:
	for index in _active_count:
		var velocity := _velocities[index]
		if velocity == Vector3.ZERO:
			continue
		velocity.y -= GRAVITY * delta
		var at := _positions[index] + velocity * delta
		var ground := 0.0
		if terrain_height.is_valid():
			ground = float(terrain_height.call(global_position + at)) - global_position.y
		var height := 1.0
		if dissolve_on_landing:
			# Flatten along world Y even while the skin is spinning. Follow the
			# street down to its surface and leave the existing sauce mask intact.
			if at.y <= ground:
				_remove_piece(index)
				continue
			if velocity.y < 0.0:
				height = smoothstep(0.0, 0.45, at.y - ground)
		elif at.y <= ground + _rest_heights[index]:
			at.y = ground + _rest_heights[index]
			if absf(velocity.y) < SETTLE_SPEED * 4.0 or velocity.length() < SETTLE_SPEED:
				velocity = Vector3.ZERO
				_rotations[index] = Vector3(0.0, _rotations[index].y, 0.0)
				_settled += 1
			else:
				velocity.y = -velocity.y * BOUNCE
				velocity.x *= 0.6
				velocity.z *= 0.6
		_positions[index] = at
		if velocity != Vector3.ZERO:
			_rotations[index] += _spins[index] * delta
		_velocities[index] = velocity
		_write_piece_transform(index, height)
	_piece_bounds_dirty = true
	if settled():
		set_process(false)


func _write_piece_transform(index: int, height := 1.0) -> void:
	var basis := Basis.from_euler(_rotations[index]).scaled_local(_scales[index])
	if height < 1.0:
		basis = basis.scaled(Vector3(1.0, height, 1.0))
	_batch.multimesh.set_instance_transform(index, Transform3D(basis, _positions[index]))


func piece_count() -> int:
	return _active_count - _removed_count


func _update_piece_bounds() -> void:
	_piece_bounds_dirty = false
	var first := true
	var origin := global_position
	for index in _active_count:
		if _removed[index] != 0:
			continue
		var centre := origin + _positions[index]
		var size := _scales[index].abs()
		var radius := maxf(size.x, maxf(size.y, size.z))
		var bounds := AABB(centre - Vector3.ONE * radius, Vector3.ONE * radius * 2.0)
		_piece_bounds = bounds if first else _piece_bounds.merge(bounds)
		first = false


func wash_in_jet(points: PackedVector3Array, jet_bounds: AABB, segments: Array[AABB], radius: float,
		impact: Vector3, splash_radius: float, static_hit: Callable) -> void:
	if piece_count() == 0:
		return
	if _piece_bounds_dirty:
		_update_piece_bounds()
	if not _piece_bounds.intersects(jet_bounds):
		return
	var before := _removed_count
	var origin := global_position
	for index in _active_count:
		if _removed[index] != 0:
			continue
		var centre := origin + _positions[index]
		var piece_radius := maxf(_scales[index].x, _scales[index].z)
		var padding := Vector3.ONE * piece_radius
		var piece_bounds := AABB(centre - padding, padding * 2.0)
		if not jet_bounds.intersects(piece_bounds):
			continue
		var splash := impact.is_finite() and centre.distance_squared_to(impact) <= (splash_radius + piece_radius) ** 2
		if splash and static_hit.call(impact + Vector3.UP * 0.05, centre).is_empty():
			_remove_piece(index)
			continue
		var reach_sq := (radius + piece_radius) ** 2
		for step in segments.size():
			if not segments[step].intersects(piece_bounds):
				continue
			var start := points[step]
			var nearest := Geometry3D.get_closest_point_to_segment(centre, start, points[step + 1])
			if centre.distance_squared_to(nearest) <= reach_sq \
					and static_hit.call(nearest.move_toward(start, 0.02), centre).is_empty():
				_remove_piece(index)
				break
	if _removed_count != before:
		_piece_bounds_dirty = true
		if settled():
			set_process(false)


func _remove_piece(index: int) -> void:
	_removed[index] = 1
	_removed_count += 1
	if piece_count() == 0:
		_batch.hide()
	if not _velocities[index].is_zero_approx():
		_settled += 1
	_velocities[index] = Vector3.ZERO
	_batch.multimesh.set_instance_transform(index, Transform3D(Basis().scaled(Vector3.ZERO), _positions[index]))


func settled() -> bool:
	return _settled >= _active_count
