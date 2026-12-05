extends MayoEnemy

enum Role { CORNDOG, PICKLE, BRISKET, POPCORN, FOAM, GRILLER, PICKLE_CHIP, CHURRO, COOKIE, TURKEY, LEMONADE }
static var _ink: ShaderMaterial

# Mesh, walk speed, health, attack distance, windup, recovery.
const ROSTER := [
	["CornDogTwin", 5.0, 61.0, 3.1, 0.52, 2.0],
	["PicklePump", 3.5, 78.0, 10.0, 0.78, 3.2],
	["BrisketCharger", 4.0, 132.0, 10.5, 0.78, 3.1],
	["PopcornCart", 3.1, 69.0, 13.5, 0.85, 3.5],
	["FoamCrawler", 4.4, 84.0, 5.8, 0.48, 3.4],
	["HalftimeGriller", 3.3, 215.0, 5.7, 1.05, 3.4],
	["FriedPickleChip", 6.1, 23.0, 2.15, 0.34, 1.4],
	["ChurroBite", 5.0, 29.0, 4.7, 0.60, 2.1],
	["FriedCookie", 4.3, 45.0, 6.0, 0.54, 2.7],
	["TurkeyDrumstick", 3.7, 118.0, 4.8, 0.89, 2.8],
	["LemonadeCup", 3.5, 72.0, 12.0, 0.73, 3.3],
]

var encounters
var role: int
var home: Vector3
var _attack_wait := 0.55
var _preparing := 0.0
var _drive_left := 0.0
var _drive := Vector3.ZERO
var _aim := Vector3.ZERO
var _previous_position := Vector3.ZERO
var _last_wall_side := 1.0
var _wall_left := 0.0
var _stride := 0.0
var _gait_amount := 0.0
var _piece: MeshInstance3D
var _emergence: Node3D


func build_fair(mesh: Mesh, shape: Shape3D, cell_size: float, brush_radius: float) -> void:
	var spec: Array = ROSTER[role]
	var bounds := mesh.get_aabb()
	height = bounds.size.y
	radius = maxf(0.19, minf(bounds.size.x, bounds.size.z) * 0.49)
	_rest_radius = bounds.size.z * 0.5
	grade = Grade.HEAVY if role in [Role.BRISKET, Role.GRILLER, Role.TURKEY] else Grade.MINION
	max_health = spec[2]
	solo_health = max_health
	health = max_health
	move_speed = spec[1]
	sauce_damage_per_hit = 0.74 if grade == Grade.MINION else 0.53
	turn_speed = 6.2
	sight_range = 34.0
	give_up_range = 56.0
	contact_damage = 0.0
	shove_needs_party = grade == Grade.HEAVY
	floor_snap_length = 0.38
	var collider := CollisionShape3D.new()
	collider.name = "Body"
	collider.shape = shape
	collider.position.y = -stand_height()
	add_child(collider)
	var visual := Node3D.new()
	visual.position.y = -stand_height()
	_emergence = Node3D.new()
	visual.add_child(_emergence)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	_piece = piece
	_emergence.add_child(piece)
	_finish_primitive_body(cell_size, brush_radius, mesh, visual, Color.WHITE)
	# The GLB always packs the shared palette in COLOR_0. Some Godot
	# importers expose that array without enabling the base material flag.
	if _ink == null:
		_ink = ShaderMaterial.new()
		_ink.shader = EnemyInk.TOON
		_ink.set_shader_parameter("vertex_pigment", true)
	piece.set_surface_override_material(0, _ink)


func emerge(from: Vector3, duration := .32, rise := 0.0) -> void:
	_emergence.global_position = from
	var flight := create_tween()
	flight.tween_method(func(t: float) -> void:
		_emergence.global_position = from.lerp(_visual_root.global_position, t) + Vector3.UP * (rise * sin(t * PI)),
		0.0, 1.0, duration)


func _step_toward(goal: Vector3, delta: float) -> Vector3:
	var step := goal - global_position
	step.y = 0.0
	if step.length_squared() < 0.04:
		return global_position
	var forward := step.normalized()
	_wall_left = maxf(0.0, _wall_left - delta)
	if not test_move(global_transform, forward * 0.72):
		return goal
	for side: float in [_last_wall_side, -_last_wall_side]:
		for angle: float in [0.85, 1.45, 2.10]:
			var bypass := forward.rotated(Vector3.UP, angle * side)
			if not test_move(global_transform, bypass * 0.72):
				if _wall_left <= 0.0:
					_last_wall_side = side
					_wall_left = 0.65
				return global_position + bypass * 2.0
	return global_position


func _advance_special(delta: float, target: MayoPlayer) -> Dictionary:
	# Fair combat supplies its own timed hits. Overlap alone never hurts.
	_contact_cooldown = 0.2
	_attack_wait = maxf(0.0, _attack_wait - delta)
	if _drive_left > 0.0:
		var step := _drive * move_speed * 2.7 * delta
		var reached_player: bool = encounters.drive_contact(self, _previous_position, global_position + step)
		if reached_player or test_move(global_transform, step):
			_drive_left = 0.0
			return {"flat": Vector3.ZERO}
		_drive_left -= delta
		_previous_position = global_position
		return {"flat": _drive, "pace": 2.7}
	if _preparing > 0.0:
		_preparing -= delta
		if _preparing <= 0.0:
			if not _special_targets.is_empty() and not is_instance_valid(bait):
				encounters.release_attack(self, _aim)
			_attack_wait = ROSTER[role][5]
		return {"flat": Vector3.ZERO}
	if target == null:
		return {}
	var gap := target.global_position - global_position
	var reach: float = ROSTER[role][3]
	if gap.length_squared() > reach * reach or not _has_clear_shot(target, global_position):
		return {}
	if _attack_wait > 0.0 or is_instance_valid(bait):
		return {"flat": Vector3.ZERO} if role in [Role.PICKLE, Role.POPCORN, Role.LEMONADE] else {}
	if attack_permission.is_valid() and not attack_permission.call(self, target):
		return {}
	_aim = target.global_position
	_preparing = ROSTER[role][4]
	var flat := Vector3(gap.x, 0.0, gap.z)
	if flat.length_squared() > 0.001:
		facing_yaw = atan2(-flat.x, -flat.z)
		_apply_pose()
	encounters.warn_attack(self, _aim, _preparing)
	return {"flat": Vector3.ZERO}


func launch_drive(direction: Vector3, seconds: float) -> void:
	_drive = direction
	_drive_left = seconds
	_previous_position = global_position


func _advance_gait(step: Vector3, walking: bool, delta: float) -> void:
	if not is_instance_valid(_piece) or not is_alive():
		return
	var covered := Vector2(step.x, step.z).length()
	var short := role in [Role.PICKLE_CHIP, Role.CHURRO, Role.COOKIE]
	_stride += covered * (11.0 if short else 5.75)
	_gait_amount = move_toward(_gait_amount, 1.0 if walking and covered > .001 else 0.0, delta * 9.0)
	var rolling := role in [Role.POPCORN, Role.GRILLER]
	var bob := .018 if rolling else .11 if short else .065
	_piece.position.y = absf(sin(_stride)) * bob * _gait_amount
	_piece.rotation.z = sin(_stride * .5) * (.028 if rolling else .07) * _gait_amount
