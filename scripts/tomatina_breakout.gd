extends Node3D

const SHUTTER_SIZE := Vector3(4.14, 3.52, 0.22)
const TIMBER := [Color("684336"), Color("7c5140"), Color("725045")]
const TRUCK_PAINT := Color("879475")
const CAB_PAINT := Color("b6c3a0")
const STEEL := Color("3c423d")
const HUB := Color("969d94")

var solid: ContaminableObject
var enemy: MayoEnemy
var tag: StringName
var leg: int
var windup := 0.0
var charge := Vector3.ZERO
var parking_cells: Array[Vector2i] = []
var opened := false
var played_break := false
var _home := Vector3.ZERO
var _enemy_layer := 0
var _truck := false
var _boards := Node3D.new()
var _pieces: Array[MeshInstance3D] = []
var _dust: CPUParticles3D
var _rattle: Tween
var _fragments: Node3D
var _truck_finishes := {}


func build(body: MayoEnemy, wall: ContaminableObject, cab: ContaminableObject,
		art: TomatinaVillageArt) -> void:
	solid = wall
	enemy = body
	_home = body.global_position
	_enemy_layer = body.collision_layer
	global_position = wall.global_position
	_truck = cab != null
	if _truck:
		var support := TomatinaMap.vehicle_support(wall.global_position + Vector3.BACK * 0.8,
			Vector3.BACK, 1.48, 1.83)
		global_transform = support.translated_local(Vector3.FORWARD * 0.8 + Vector3.UP * wall.size.y * 0.5)
	add_child(_boards)
	if _truck:
		_build_truck(cab, art)
	else:
		_build_shutter()
	_build_dust()
	reset()


func _build_shutter() -> void:
	var plank_width := SHUTTER_SIZE.x / 8.0
	for column in 8:
		var x := -SHUTTER_SIZE.x * 0.5 + plank_width * (float(column) + 0.5)
		var split := 0.14 * float(column % 3 - 1)
		for row in 2:
			var low := -SHUTTER_SIZE.y * 0.5 if row == 0 else split
			var high := split if row == 0 else SHUTTER_SIZE.y * 0.5
			_pieces.append(_box(_boards, Vector3(x, (low + high) * 0.5, 0.0),
				Vector3(plank_width - 0.022, high - low - 0.01, SHUTTER_SIZE.z), TIMBER[column % TIMBER.size()]))
	for y in [-0.91, 0.92]:
		for x in [-SHUTTER_SIZE.x * 0.25, SHUTTER_SIZE.x * 0.25]:
			_pieces.append(_box(_boards, Vector3(x, y, -0.14),
				Vector3(SHUTTER_SIZE.x * 0.5 - 0.045, 0.20, 0.10), Color("48352c")))
	_box(self, Vector3(0.0, SHUTTER_SIZE.y * 0.5 - 0.08, -0.17),
		Vector3(SHUTTER_SIZE.x + 0.16, 0.22, 0.25), Color("534039"))
	for side in [-1.0, 1.0]:
		_box(self, Vector3(side * (SHUTTER_SIZE.x * 0.5 - 0.04), 0.0, -0.17),
			Vector3(0.12, SHUTTER_SIZE.y, 0.20), Color("534039"))


func _build_truck(cab: ContaminableObject, art: TomatinaVillageArt) -> void:
	var half := solid.size * 0.5
	var cargo_height := solid.size.y - 0.63
	var panel_y := half.y - cargo_height * 0.5
	for side: float in [-1.0, 1.0]:
		# Split the sheet metal into sections so the roof and doors buckle outwards.
		for depth: float in [-0.5, 0.5]:
			var x := side * (half.x - 0.07)
			var z := depth * half.z
			_pieces.append(_box(_boards, Vector3(x, panel_y, z),
				Vector3(0.14, cargo_height, half.z - 0.018), TRUCK_PAINT))
			_pieces.append(_box(_boards, Vector3(x + side * 0.06, panel_y + 0.38, z),
				Vector3(0.04, 0.18, half.z - 0.025), Color("d3c6a1")))
		_pieces.append(_box(_boards, Vector3(side * half.x * 0.5, half.y - 0.07, 0.0),
			Vector3(half.x - 0.025, 0.14, solid.size.z), TRUCK_PAINT.lightened(0.17)))
		_pieces.append(_box(_boards, Vector3(side * half.x * 0.5, panel_y, -half.z + 0.055),
			Vector3(half.x - 0.04, cargo_height, 0.11), TRUCK_PAINT.darkened(0.22)))
		_pieces.append(_box(_boards, Vector3(side * 0.22, panel_y - 0.22, -half.z - 0.045),
			Vector3(0.09, 0.34, 0.09), STEEL))
	_box(_boards, Vector3(0.0, panel_y, half.z - 0.06),
		Vector3(solid.size.x, cargo_height, 0.12), TRUCK_PAINT)
	_box(self, Vector3(0.0, -half.y + 0.73, 1.08), Vector3(2.71, 0.28, 6.0), STEEL)
	var nose := Vector3(0.0, (cab.size.y - solid.size.y) * 0.5, cab.global_position.z - solid.global_position.z)
	if art != null and art.mesh_for("AmbushTruckCab") != null:
		var mesh: Mesh = art.mesh_for("AmbushTruckCab")
		var bounds := mesh.get_aabb()
		var fitted := minf(cab.size.x / bounds.size.x, cab.size.z / bounds.size.z)
		art.film_prop("AmbushTruckCab", self, nose - Vector3.UP * cab.size.y * 0.5, bounds.size * fitted)
	else:
		_box(self, nose, cab.size, CAB_PAINT)
		_box(self, nose + Vector3(0.0, 0.44, cab.size.z * 0.5),
			Vector3(2.72, 0.92, 0.065), Color("283d43"))
	var tire := CylinderMesh.new()
	tire.top_radius = 0.53
	tire.bottom_radius = 0.53
	tire.height = 0.33
	tire.radial_segments = 12
	tire.material = _material(Color("242724"))
	var hub := CylinderMesh.new()
	hub.top_radius = 0.24
	hub.bottom_radius = 0.24
	hub.height = 0.025
	hub.radial_segments = 10
	hub.material = _material(HUB)
	for side: float in [-1.0, 1.0]:
		_box(self, Vector3(side * 1.30, -half.y + 0.36, -half.z - 0.025),
			Vector3(0.36, 0.18, 0.10), Color("993930"))
		var wheel := MeshInstance3D.new()
		wheel.mesh = tire
		wheel.position = Vector3(side * 1.55, -half.y + 0.53, -1.03)
		wheel.rotation.z = PI * 0.5
		add_child(wheel)
		var cap := MeshInstance3D.new()
		cap.mesh = hub
		cap.position = wheel.position + Vector3.RIGHT * (side * 0.17)
		cap.rotation.z = wheel.rotation.z
		add_child(cap)


func _build_dust() -> void:

	var puff := SphereMesh.new()
	puff.radius = 0.17
	puff.height = 0.34
	puff.radial_segments = 6
	puff.rings = 3
	puff.material = _material(Color("ac9474"))
	_dust = CPUParticles3D.new()
	_dust.emitting = false
	_dust.one_shot = true
	_dust.explosiveness = 0.9
	_dust.amount = 26
	_dust.lifetime = 0.52
	_dust.spread = 55.0
	_dust.initial_velocity_min = 2.5
	_dust.initial_velocity_max = 7.0
	_dust.gravity = Vector3.DOWN * 5.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(1.5, 0.85, 0.10)
	_dust.mesh = puff
	if _truck:
		_dust.position.z = -solid.size.z * 0.47
	add_child(_dust)


func rattle(seconds: float) -> void:
	if opened:
		return
	_rattle = _boards.create_tween()
	_rattle.tween_property(_boards, "position:z", -0.14, seconds * 0.2)
	_rattle.tween_property(_boards, "position:z", 0.0, seconds * 0.3)
	_rattle.tween_property(_boards, "position:z", -0.10, seconds * 0.2)
	_rattle.tween_property(_boards, "position:z", 0.0, seconds * 0.3)


func set_open(value: bool) -> void:
	opened = value
	solid.collision_layer = 0 if value else 1
	solid.visible = not value
	if _rattle != null:
		_rattle.kill()
		_rattle = null
	_boards.position = Vector3.ZERO
	_boards.visible = not value
	enemy.hidden_in_breakout = not value
	enemy.visible = value
	if enemy.is_alive():
		enemy.collision_layer = _enemy_layer if value else 0
	for cell in parking_cells:
		enemy.nav.grid.set_point_solid(cell, not value)
	if not value:
		played_break = false
		_dust.emitting = false
		if is_instance_valid(_fragments):
			_fragments.queue_free()


func reset() -> void:
	windup = 0.0
	enemy.apply_network_state(_home, 0.0, enemy.max_health, 0.0, enemy.max_health)
	enemy.velocity = Vector3.ZERO
	enemy._charge_left = 0.0
	enemy._windup = 0.0
	enemy._attack_lock_left = 0.0
	enemy._shove = Vector3.ZERO
	enemy._blast_push = Vector3.ZERO
	enemy.mustard_slow = 0.0
	enemy.vanished = false
	enemy._visual_root.show()
	enemy.get_node("Body").set_deferred("disabled", false)
	set_open(false)


func burst(direction: Vector3) -> void:
	played_break = true
	_dust.direction = direction + Vector3.UP * 0.24
	_dust.restart()
	_fragments = Node3D.new()
	add_child(_fragments)
	var flight := _fragments.create_tween().set_parallel()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12491
	for source in _pieces:
		# A board also owns paint collisions. Flying splinters only need its surface.
		var piece := MeshInstance3D.new()
		piece.mesh = source.mesh
		piece.material_override = source.material_override
		piece.material_overlay = source.material_overlay
		piece.transform = source.transform
		_fragments.add_child(piece)
		var speed := direction * rng.randf_range(3.0, 7.0) + Vector3(
			piece.position.x * 1.8, rng.randf_range(1.4, 4.7), 0.0)
		var spin := Vector3(rng.randf_range(4.0, 9.0), rng.randf_range(-5.0, 5.0),
			rng.randf_range(-5.0, 5.0))
		flight.tween_method(_throw_piece.bind(piece, piece.position, speed, spin), 0.0, 1.05, 1.05)
	flight.chain().tween_callback(_fragments.queue_free)


func _throw_piece(time: float, piece: MeshInstance3D, start: Vector3,
		speed: Vector3, spin: Vector3) -> void:
	piece.position = start + speed * time + Vector3.DOWN * (6.0 * time * time)
	piece.position.y = maxf(piece.position.y, -solid.size.y * 0.5 + 0.08)
	piece.rotation = spin * time
	piece.scale = Vector3.ONE * maxf(0.01, 1.0 - smoothstep(0.66, 1.05, time))


func _box(parent: Node3D, at: Vector3, extent: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = extent
	mesh.material = _material(color)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


func _material(color: Color) -> Material:
	if _truck:
		if _truck_finishes.has(color):
			return _truck_finishes[color]
		var paint: ShaderMaterial
		if color in [STEEL, HUB]:
			paint = preload("res://scripts/prop_metal.gd").solid(color)
		elif color in [TRUCK_PAINT, TRUCK_PAINT.lightened(0.17), TRUCK_PAINT.darkened(0.22), CAB_PAINT]:
			paint = preload("res://scripts/prop_metal.gd").solid(color, 0.58)
		else:
			paint = ShaderMaterial.new()
			paint.shader = TomatinaVillageArt.TOON_SHADER
			paint.set_shader_parameter("paint_tint", color)
		_truck_finishes[color] = paint
		return paint
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material
