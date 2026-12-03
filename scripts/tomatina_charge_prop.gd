extends Node3D

const BOUNCE_TIME := 0.85
const TIRE := Color("28282b")

var world
var index: int
var wall: StaticBody3D
var box: Dictionary
var truck: bool
var station := -1
var drop_stations: Array[int] = []
var slot_fills: Array[StaticBody3D] = []
## The stain on the prop's art (`_paint_tomatina_prop_art`); gone with the prop.
var paint: StaticBody3D
var nav_cells: Array[Vector2i] = []
var broken := false
var drop_points := PackedVector3Array()
var spent := 0
var _debris: Node3D
var _tomatoes: Dictionary[int, MeshInstance3D] = {}
var _flight: Tween


func smash(direction: Vector3) -> bool:
	if broken:
		return false
	world.break_tomatina_prop(self, direction)
	return broken


func set_intact(intact: bool) -> void:
	broken = not intact
	visible = intact
	wall.visible = intact
	wall.collision_layer = 1 if intact else 0
	for slot in slot_fills:
		slot.collision_layer = wall.collision_layer
	if paint != null:
		paint.collision_layer = world.CORPSE_LAYER if intact else 0


func animate_break(direction: Vector3, animated: bool) -> void:
	_debris = Node3D.new()
	world.add_child(_debris)
	_debris.global_position = global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = 3817 + index
	_flight = _debris.create_tween().set_parallel()
	var size: Vector3 = box.size
	var color: Color = box.color
	var cab := String(box.name).ends_with("WreckCab")
	var along_x := size.z > size.x if cab else size.x > size.z
	var facing: Vector3 = box.get("facing", Vector3.RIGHT if along_x else Vector3.BACK)
	var yaw := atan2(facing.x, facing.z) if truck else 0.0
	var local_size := Vector3(size.z, size.y, size.x) if truck and absf(facing.x) > 0.5 else size
	var pieces: Array[Array] = []
	if truck:
		var length := local_size.z
		var axles := [0.0] if cab else [-0.30, 0.32]
		for side in [-1.0, 1.0]:
			pieces.append([Vector3(side * local_size.x * 0.44, 0.05, -length * 0.16),
				_box(Vector3(0.14, local_size.y * 0.54, length * 0.53), color), 0.2])
			pieces.append([Vector3(side * local_size.x * 0.43, 0.22, length * 0.30),
				_box(Vector3(0.13, local_size.y * 0.39, length * 0.26), color.lightened(0.12)), 0.15])
			for axle in axles:
				var wheel := CylinderMesh.new()
				wheel.top_radius = 0.48
				wheel.bottom_radius = wheel.top_radius
				wheel.height = 0.31
				wheel.radial_segments = 12
				wheel.material = _material(TIRE)
				pieces.append([Vector3(side * local_size.x * 0.44, -size.y * 0.31, length * axle),
					wheel, 0.21])
		pieces.append([Vector3(0.0, size.y * 0.42, -length * 0.12),
			_box(Vector3(local_size.x * 0.89, 0.13, length * 0.60), color), 0.10])
		pieces.append([Vector3(0.0, -size.y * 0.38, 0.0),
			_box(Vector3(local_size.x * 0.76, 0.25, length * 0.68), color.darkened(0.53)), 0.09])
		pieces.append([Vector3(0.0, size.y * 0.28, length * 0.28),
			_box(Vector3(local_size.x * 0.80, 0.6, 0.12), Color("476474")), 0.09])
	else:
		for row in 3:
			for side in [-1.0, 1.0]:
				pieces.append([Vector3(0.0, (float(row) - 1.0) * size.y * 0.26, side * size.z * 0.43),
					_box(Vector3(size.x * rng.randf_range(0.50, 0.95), size.y * 0.18, 0.09),
						color.lightened(rng.randf_range(-0.17, 0.12))), 0.07])
		for side in [-1.0, 1.0]:
			pieces.append([Vector3(side * size.x * 0.44, 0.0, 0.0),
				_box(Vector3(0.09, size.y * 0.58, size.z * 0.83), color.darkened(0.15)), 0.08])

	for entry in pieces:
		var part := MeshInstance3D.new()
		part.mesh = entry[1]
		_debris.add_child(part)
		var start: Vector3 = entry[0].rotated(Vector3.UP, yaw)
		var scatter := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
		var landing := start + direction * rng.randf_range(0.20, 2.5 if truck else 1.55) + scatter
		landing.y = TomatinaMap.ground_height(global_position + landing) - global_position.y + entry[2]
		var turns := Vector3(rng.randf_range(2.3, 5.4), yaw + rng.randf_range(-2.2, 2.2), rng.randf_range(1.2, 4.8))
		var rest := Vector3(PI * (0.5 if part.mesh is CylinderMesh else 1.0), turns.y, 0.0)
		var start_rotation := Vector3(0.0, yaw, PI * 0.5 if part.mesh is CylinderMesh else 0.0)
		if part.mesh is BoxMesh and part.mesh.size.z < part.mesh.size.y:
			rest.x = PI * 0.5
		elif part.mesh is BoxMesh and part.mesh.size.x < part.mesh.size.y:
			rest.z = PI * 0.5
		var lift := rng.randf_range(0.6, 1.7)
		var duration := rng.randf_range(0.62, 0.96)
		if animated:
			_bounce(0.0, part, start, landing, turns, rest, lift, start_rotation)
			_flight.tween_method(_bounce.bind(part, start, landing, turns, rest, lift, start_rotation),
				0.0, 1.0, duration)
		else:
			part.position = landing
			part.rotation = rest

	for drop in drop_points.size():
		if spent & (1 << drop):
			continue
		var landing := drop_points[drop]
		var tomato: MeshInstance3D = world._make_healing_tomato(landing)
		tomato.scale = Vector3.ONE * 0.68
		_tomatoes[drop] = tomato
		if animated:
			var start := global_position + Vector3.UP * size.y * 0.36
			start += Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
			_bounce(0.0, tomato, start, landing, Vector3(4.0, 6.0, 2.0), Vector3.ZERO, 1.15)
			_flight.tween_method(_bounce.bind(tomato, start, landing,
				Vector3(4.0, 6.0, 2.0), Vector3.ZERO, 1.15), 0.0, 1.0, BOUNCE_TIME)
		else:
			world.set_tomatina_tomato_pickup_visual(tomato, true)
			world._refill_stations[drop_stations[drop]].active = true
	if animated:
		_flight.chain().tween_callback(_enable_drops)
	else:
		_flight.kill()


func _enable_drops() -> void:
	for drop in _tomatoes:
		if not spent & (1 << drop):
			world.set_tomatina_tomato_pickup_visual(_tomatoes[drop], true)
			world._refill_stations[drop_stations[drop]].active = true


func consume(drop: int) -> void:
	if drop < 0 or drop >= drop_points.size() or spent & (1 << drop):
		return
	spent |= 1 << drop
	world._refill_stations[drop_stations[drop]].active = false
	if _tomatoes.has(drop):
		_tomatoes[drop].hide()


func reset() -> void:
	if _flight != null and _flight.is_valid():
		_flight.kill()
	if is_instance_valid(_debris):
		_debris.queue_free()
	for drop in _tomatoes:
		_tomatoes[drop].queue_free()
		world._refill_stations[drop_stations[drop]].active = false
	_tomatoes.clear()
	drop_points = PackedVector3Array()
	spent = 0
	set_intact(true)


func _bounce(t: float, piece: MeshInstance3D, start: Vector3, landing: Vector3,
		spin: Vector3, rest: Vector3, lift: float, start_rotation := Vector3.ZERO) -> void:
	if not is_instance_valid(piece):
		return
	var first := minf(t / 0.74, 1.0)
	var bounce := clampf((t - 0.74) / 0.26, 0.0, 1.0)
	var middle := start.lerp(landing, 0.8)
	middle.y = landing.y
	piece.position = start.lerp(middle, first) + Vector3.UP * (4.0 * lift * first * (1.0 - first))
	if t > 0.74:
		piece.position = middle.lerp(landing, bounce) + Vector3.UP * (0.72 * lift * bounce * (1.0 - bounce))
	piece.rotation = (start_rotation + spin * t).lerp(rest, smoothstep(0.76, 1.0, t))


func _box(size: Vector3, color: Color) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	return mesh


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
