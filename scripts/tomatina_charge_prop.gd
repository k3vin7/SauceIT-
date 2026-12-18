extends Node3D

const BOUNCE_TIME := 0.85
const TIRE := Color("28282b")
## 잔해에서 떨어지는 돌: 돌무더기 그림(`Rubble`)의 갈색에 맞춘다. 맵의 RUBBLE 회색은
## 조명 아래에서 하얗게 떠 보인다.
const STONE := Color("6b5440")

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
## 무너질 때까지 남은 돌진 횟수. 보통 소품은 1, 잔해(`box.hits`)는 그 수다.
var hits_left := 1
## 한 번의 돌진은 한 번만 센다: 같은 돌진이 같은 틱에 두 번 부딪쳐도(앞서 치우기와
## 미끄러지기) 이 시각까지는 다시 세지 않는다. 권한에서만 쓴다.
var _hit_block_until := 0
var _cracks: Node3D
var _fractures: Node3D
var _slumped := {}
var _collapse: Tween
var _shake: Tween
const HIT_BLOCK_MS := 900


func _ready() -> void:
	hits_left = maxi(1, int(box.get("hits", 1)))


func smash(direction: Vector3) -> bool:
	if broken:
		return false
	if int(box.get("hits", 1)) > 1:
		# 마지막 한 번도 같은 돌진의 두 번째 충돌로 세지 않는다.
		if not world._is_authority():
			return false
		var now := Time.get_ticks_msec()
		if now < _hit_block_until:
			return false
		_hit_block_until = now + HIT_BLOCK_MS
		if hits_left > 1:
			world.crack_tomatina_prop(self, direction)
			return false
	world.break_tomatina_prop(self, direction)
	return broken


## 들이받혔지만 아직 서 있다: 남은 횟수를 `left`로 맞추고, 흔들리며 앞에 돌이 떨어진다.
## 모든 피어에서 같은 순서로 불린다. `animated`가 아니면(늦게 들어온 피어) 떨어진 돌만 놓는다.
func show_crack(left: int, direction: Vector3, animated: bool) -> void:
	var total := maxi(1, int(box.get("hits", 1)))
	left = clampi(left, 1, total)
	var first_new := total - hits_left
	hits_left = mini(hits_left, left)
	if broken:
		return
	if _cracks == null:
		_cracks = Node3D.new()
		_cracks.name = "CrackDebris"
		world.add_child(_cracks)
		_cracks.global_transform = Transform3D.IDENTITY
	var size: Vector3 = box.size
	var face := -direction
	face.y = 0.0
	if face.is_zero_approx():
		face = Vector3.LEFT
	face = face.normalized()
	var across := Vector3(face.z, 0.0, -face.x)
	for stage in range(first_new, total - hits_left):
		if TomatinaMap.is_rubble_gate(box):
			_open_seam(stage, size, animated)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7411 + index * 31 + stage
		for chunk in 6:
			var piece := MeshInstance3D.new()
			var edge := rng.randf_range(0.45, 1.05)
			var seat := _dress_stone(piece, Vector3(edge, edge * rng.randf_range(0.55, 0.9), edge * rng.randf_range(0.7, 1.1)),
				STONE.lightened(rng.randf_range(-0.15, 0.1)))
			_cracks.add_child(piece)
			var reach := 1.0 / maxf(absf(face.x) / (size.x * 0.5), absf(face.z) / (size.z * 0.5))
			var start := global_position + across * rng.randf_range(-size.z * 0.4, size.z * 0.4) \
				+ face * (reach * 0.6) + Vector3.UP * size.y * rng.randf_range(0.15, 0.45)
			var landing := start + face * rng.randf_range(0.9, 2.4) + across * rng.randf_range(-0.6, 0.6)
			landing.y = TomatinaMap.ground_height(landing) + seat
			var spin := Vector3(rng.randf_range(2.0, 5.0), rng.randf_range(-2.0, 2.0), rng.randf_range(1.0, 4.0))
			var rest := Vector3(0.0, rng.randf_range(-PI, PI), 0.0)
			if animated:
				var flight := piece.create_tween()
				_bounce(0.0, piece, start, landing, spin, rest, rng.randf_range(0.5, 1.1))
				flight.tween_method(_bounce.bind(piece, start, landing, spin, rest, rng.randf_range(0.5, 1.1)),
					0.0, 1.0, rng.randf_range(0.55, 0.85))
			else:
				piece.global_position = landing
				piece.rotation = rest
	if animated:
		_shake_once(direction)


# The gate faces west. Keep the fracture lines on the visual only, never on the nav wall.
func _open_seam(stage: int, span: Vector3, animated: bool) -> void:
	if not is_instance_valid(_fractures):
		_fractures = Node3D.new()
		_fractures.name = "RubbleFractures"
		add_child(_fractures)
	if stage == 1:
		# Lower the visible crest. The route and collision stay closed until hit three.
		if animated:
			_collapse = create_tween().set_parallel()
		for model in get_children():
			if model is not MeshInstance3D:
				continue
			_slumped[model] = model.position
			var settled: Vector3 = model.position - Vector3.UP * span.y * 0.19
			if animated:
				_collapse.tween_property(model, "position", settled, 0.46).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			else:
				model.position = settled
	var stroke := Node3D.new()
	_fractures.add_child(stroke)
	var shape := [Vector2(-0.8, 0.46), Vector2(-0.3, 0.23), Vector2(-0.53, 0.18),
		Vector2(0.14, -0.08), Vector2(-0.1, -0.19), Vector2(0.32, -0.42)]
	for i in range(1, shape.size()):
		var a: Vector2 = shape[i - 1]
		var b: Vector2 = shape[i]
		var sign_z := -1.0 if stage == 0 else 1.0
		var start := Vector3(-span.x * 0.49, a.y * span.y, sign_z * (a.x * 1.4 + stage * 1.5))
		var finish := Vector3(-span.x * 0.49, b.y * span.y, sign_z * (b.x * 1.4 + stage * 1.5))
		var line := MeshInstance3D.new()
		line.mesh = _box(Vector3(0.16, 0.09 + stage * 0.055, start.distance_to(finish) + 0.05), Color("362323"))
		stroke.add_child(line)
		line.position = start.lerp(finish, 0.5)
		line.look_at(to_global(finish), Vector3.RIGHT)
	if animated:
		stroke.scale.y = 0.05
		stroke.create_tween().tween_property(stroke, "scale:y", 1.0, 0.18)


func _shake_once(direction: Vector3) -> void:
	if _shake != null and _shake.is_valid():
		_shake.kill()
	var rest := wall.global_position
	_shake = create_tween()
	var push := direction
	push.y = 0.0
	for step in 6:
		var fade := 1.0 - float(step) / 6.0
		var jolt := push * 0.22 * fade if step % 2 == 0 else -push * 0.12 * fade
		_shake.tween_property(self, "global_position", rest + jolt + Vector3.UP * 0.05 * fade, 0.05)
	_shake.tween_property(self, "global_position", rest, 0.06)


func set_intact(intact: bool) -> void:
	broken = not intact
	visible = intact
	wall.visible = intact
	wall.collision_layer = 1 if intact else 0
	for slot in slot_fills:
		slot.visible = intact
		slot.collision_layer = wall.collision_layer
	if paint != null:
		paint.collision_layer = world.CORPSE_LAYER if intact else 0


func animate_break(direction: Vector3, animated: bool) -> void:
	if _shake != null and _shake.is_valid():
		_shake.kill()
		global_position = wall.global_position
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
	if TomatinaMap.is_rubble_gate(box):
		# 돌무더기: 판자 대신 크고 작은 돌덩이가 돌진 방향으로 쏟아진다.
		for chunk in 16:
			var edge := rng.randf_range(0.7, 1.9)
			var start := Vector3(rng.randf_range(-size.x * 0.3, size.x * 0.3),
				rng.randf_range(-size.y * 0.3, size.y * 0.3), rng.randf_range(-size.z * 0.45, size.z * 0.45))
			pieces.append([start, _box(Vector3(edge, edge * rng.randf_range(0.5, 0.85), edge * rng.randf_range(0.7, 1.15)),
				STONE.lightened(rng.randf_range(-0.18, 0.1)))])
	elif truck:
		var length := local_size.z
		var axles := [0.0] if cab else [-0.30, 0.32]
		for side in [-1.0, 1.0]:
			pieces.append([Vector3(side * local_size.x * 0.44, 0.05, -length * 0.16),
				_box(Vector3(0.14, local_size.y * 0.54, length * 0.53), color)])
			pieces.append([Vector3(side * local_size.x * 0.43, 0.22, length * 0.30),
				_box(Vector3(0.13, local_size.y * 0.39, length * 0.26), color.lightened(0.12))])
			for axle in axles:
				var wheel := CylinderMesh.new()
				wheel.top_radius = 0.48
				wheel.bottom_radius = wheel.top_radius
				wheel.height = 0.31
				wheel.radial_segments = 12
				wheel.material = _material(TIRE)
				pieces.append([Vector3(side * local_size.x * 0.44, -size.y * 0.31, length * axle),
					wheel])
		pieces.append([Vector3(0.0, size.y * 0.42, -length * 0.12),
			_box(Vector3(local_size.x * 0.89, 0.13, length * 0.60), color)])
		pieces.append([Vector3(0.0, -size.y * 0.38, 0.0),
			_box(Vector3(local_size.x * 0.76, 0.25, length * 0.68), color.darkened(0.53))])
		pieces.append([Vector3(0.0, size.y * 0.28, length * 0.28),
			_box(Vector3(local_size.x * 0.80, 0.6, 0.12), Color("476474"))])
	else:
		for row in 3:
			for side in [-1.0, 1.0]:
				pieces.append([Vector3(0.0, (float(row) - 1.0) * size.y * 0.26, side * size.z * 0.43),
					_box(Vector3(size.x * rng.randf_range(0.50, 0.95), size.y * 0.18, 0.09),
						color.lightened(rng.randf_range(-0.17, 0.12)))])
		for side in [-1.0, 1.0]:
			pieces.append([Vector3(side * size.x * 0.44, 0.0, 0.0),
				_box(Vector3(0.09, size.y * 0.58, size.z * 0.83), color.darkened(0.15))])

	for entry in pieces:
		var part := MeshInstance3D.new()
		var stone := TomatinaMap.is_rubble_gate(box)
		var seat := 0.0
		if stone:
			seat = _dress_stone(part, (entry[1] as BoxMesh).size, (entry[1] as BoxMesh).material.albedo_color)
		else:
			part.mesh = entry[1]
		_debris.add_child(part)
		var start: Vector3 = entry[0].rotated(Vector3.UP, yaw)
		var scatter := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
		var landing := start + direction * rng.randf_range(0.20, 2.5 if truck else 1.55) + scatter
		var turns := Vector3(rng.randf_range(2.3, 5.4), yaw + rng.randf_range(-2.2, 2.2), rng.randf_range(1.2, 4.8))
		var rest := Vector3(0.0, turns.y, 0.0)
		var start_rotation := Vector3(0.0, yaw, PI * 0.5 if part.mesh is CylinderMesh else 0.0)
		if stone:
			landing.y = TomatinaMap.ground_height(global_position + landing) - global_position.y + seat
		else:
			var support := _debris_support(part.mesh, global_position + landing, turns.y)
			landing = support.origin - global_position
			rest = support.basis.get_euler()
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


## Lay panels on their broad face and wheels flat. Fit the resting footprint
## to the same sloping road as the vehicles, also for late-join snapshots.
func _debris_support(mesh: Mesh, at: Vector3, yaw: float) -> Transform3D:
	var size := mesh.get_aabb().size
	var flat := Basis.IDENTITY
	if mesh is BoxMesh:
		if size.x < minf(size.y, size.z):
			flat = Basis(Vector3.BACK, PI * 0.5)
		elif size.z < size.y:
			flat = Basis(Vector3.RIGHT, PI * 0.5)
	var half := (flat * size).abs() * 0.5
	var support := TomatinaMap.vehicle_support(at, Vector3.BACK.rotated(Vector3.UP, yaw), half.x, half.z)
	support.origin += support.basis.y * half.y
	support.basis *= flat
	return support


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
	if _collapse != null and _collapse.is_valid():
		_collapse.kill()
	for model in _slumped:
		if is_instance_valid(model):
			model.position = _slumped[model]
	_slumped.clear()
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
	if _shake != null and _shake.is_valid():
		_shake.kill()
	global_position = wall.global_position
	if is_instance_valid(_cracks):
		_cracks.queue_free()
	_cracks = null
	if is_instance_valid(_fractures):
		_fractures.queue_free()
	_fractures = null
	hits_left = maxi(1, int(box.get("hits", 1)))
	_hit_block_until = 0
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


## 잔해의 돌 조각: 돌무더기와 같은 `Rubble` 모델을 줄여 쓴다. 마을 그림이 없으면
## (연습장, 헤드리스) 같은 크기의 상자다.
## 돌려주는 값은 바닥에 앉히려면 원점을 바닥에서 얼마나 띄워야 하는가(m).
func _dress_stone(piece: MeshInstance3D, size: Vector3, fallback: Color) -> float:
	var art = world.get("_tomatina_art")
	var mesh: Mesh = art.mesh_for("Rubble") if art != null else null
	if mesh == null:
		piece.mesh = _box(size, fallback)
		return size.y * 0.5
	piece.mesh = mesh
	piece.material_override = TomatinaVillageArt.finish_for("Rubble", art._prop_finishes)
	var bounds := mesh.get_aabb()
	piece.scale = size / bounds.size
	return -bounds.position.y * piece.scale.y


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
