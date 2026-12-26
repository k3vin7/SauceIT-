extends Node
## Shared sight feedback and ballistic preview for the sauce bottle and held items.

## Throw preview, after PUBG's grenade line: one thin red arc out of the hand,
## thick near and thin far. Within ARC_NEAR_DISTANCE of the hand the whole arc
## shows and ends in a red ring on the surface it meets; past it the line runs
## for ARC_SOLID_LENGTH, fades out over ARC_FADE_LENGTH, and is gone before the
## landing.
const ARC_STEPS := 48
const ARC_NEAR_DISTANCE := 8.0
const ARC_SOLID_LENGTH := 8.0
const ARC_FADE_LENGTH := 4.5
const ARC_DASH := 0.35
const ARC_MARKER_RADIUS := 0.22
const ARC_MARKER_POINTS := 24
## The line's width on screen: this many pixels at one metre from the eye,
## between these limits.
## The throw leaves from the tomato held up in view (`thrown_tomato_origin`), so
## the line is the flight from its start. This much of it, inside the tomato
## itself, is not drawn.
const ARC_START_HIDDEN := 0.22
const ARC_WIDTH_AT_METRE := 9.0
const ARC_WIDTH_MIN := 1.3
const ARC_WIDTH_MAX := 4.0
const TOMATO_PATH_REFRESH_MS := 100
## Cosine of 8 degrees. A bottle raised off a wall by more than this no longer hits what the crosshair is on.
const STILL_ON_CROSSHAIR := 0.99

var world: Node3D
var _aim_left := 0.0
var _tomato_path: Array[Vector3] = []
var _tomato_landing: Dictionary = {}
var _tomato_origin := Vector3.INF
var _tomato_velocity := Vector3.INF
var _tomato_path_until_ms := 0
var _mortar_static_path: Array[Vector3] = []
var _mortar_origin := Vector3.INF
var _mortar_velocity := Vector3.INF
var _mortar_sweep_from := Vector3.INF
var _mortar_step_seconds := 0.0
var _mortar_static_until_ms := 0

func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)


func _on_node_added(node: Node) -> void:
	if node is StaticBody3D and world.is_ancestor_of(node):
		_mortar_static_path.clear()
		_tomato_path.clear()
	elif node is PhysicsBody3D and world.is_ancestor_of(node) and node.collision_layer != 0:
		node.set_collision_layer_value(world.SauceParts.MORTAR_PREVIEW_ACTOR_LAYER, true)


func _on_node_removed(node: Node) -> void:
	if node is StaticBody3D:
		_mortar_static_path.clear()
		_tomato_path.clear()


func advance(delta: float) -> void:
	_aim_left -= delta
	if _aim_left <= 0.0:
		_aim_left = 0.05
		_update_aim_feedback()


func _update_aim_feedback() -> void:
	var shooter = world._local
	var reticle := world._crosshair as Crosshair
	if not is_instance_valid(shooter.muzzle):
		if reticle != null:
			reticle.effective_range = false
		return
	var origin: Vector3 = shooter.muzzle.global_position
	var direction: Vector3 = shooter.view_direction
	if reticle != null:
		reticle.effective_range = world._input_enabled and world.has_sauce_bottle(shooter.peer_id) and not world.is_cinematic_active() \
			and not shooter.player.is_incapacitated() and not shooter.player.is_wiping() \
			and world._refuge_shop_room < 0 and shooter.sauce > 0.0 \
			and world.selected_item_slot(shooter.peer_id) == 0 and world._hose_slot_of(shooter.peer_id) < 0 \
			and shooter.attack_direction.dot(direction) > STILL_ON_CROSSHAIR \
			and _aim_within_range(shooter, origin, direction)
	_update_arc(origin, direction)


func _aim_within_range(shooter, origin: Vector3, direction: Vector3) -> bool:
	var eye: Vector3 = shooter.aim_pivot.global_position
	var reach: float = world.stream_range * world.squeeze_pressure(shooter)
	var part: int = shooter.sauce_part
	if world.SauceParts.PROJECTILES.has(part):
		var profile: Dictionary = world.SauceParts.PROJECTILES[part]
		reach = float(profile.reach)
	elif part == world.SauceParts.Part.FOCUS:
		reach *= 1.6
	var query := PhysicsRayQueryParameters3D.create(eye, eye + direction * maxf(40.0, reach), 1)
	query.exclude = [shooter.player.get_rid()]
	var space := world.get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if hit.is_empty() or not hit.collider is MayoEnemy:
		return false
	var enemy := hit.collider as MayoEnemy
	if not enemy.is_alive() or origin.distance_to(hit.position) > reach:
		return false
	query.from = origin
	query.to = hit.position
	var first := space.intersect_ray(query)
	return first.is_empty() or first.collider == enemy

func _trace_tomato_path(origin: Vector3, velocity: Vector3, gravity: float, step_seconds: float,
		space: PhysicsDirectSpaceState3D) -> void:
	var now := Time.get_ticks_msec()
	if not _tomato_path.is_empty() and now < _tomato_path_until_ms \
			and origin.is_equal_approx(_tomato_origin) and velocity.is_equal_approx(_tomato_velocity):
		return
	_tomato_origin = origin
	_tomato_velocity = velocity
	_tomato_path_until_ms = now + TOMATO_PATH_REFRESH_MS
	_tomato_path = [origin]
	_tomato_landing = {}
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.exclude = [world._local.player.get_rid()]
	for step in ARC_STEPS:
		var time := step_seconds * float(step + 1)
		query.from = _tomato_path[-1]
		query.to = world.SauceParts.ballistic_position(origin, velocity, gravity, time)
		_tomato_landing = space.intersect_ray(query)
		if not _tomato_landing.is_empty():
			_tomato_path.push_back(_tomato_landing.position)
			return
		_tomato_path.push_back(query.to)


func _update_arc(origin: Vector3, direction: Vector3) -> void:
	var reticle := world._crosshair as Crosshair
	if reticle == null:
		return
	reticle.trajectory_segments.clear()
	reticle.trajectory_alpha.clear()
	reticle.trajectory_width.clear()
	reticle.landing_marker.clear()
	reticle.queue_redraw()
	if not world._input_enabled or world._local.player.is_incapacitated() or world._local.player.is_wiping() \
			or world.is_cinematic_active() \
			or world._refuge_shop_room >= 0:
		_mortar_static_path.clear()
		_tomato_path.clear()
		return
	var velocity := Vector3.ZERO
	var gravity := 9.8
	var life := 2.0
	var step_seconds := life / float(ARC_STEPS)
	var sweep_from := Vector3.INF
	# 박격포는 멀리 던지는 토마토처럼 앞부분 곡선만 보인다: 착탄 지점은 가까워도 표시하지 않는다.
	var shows_landing := true
	if world.local_holds_tomato():
		origin = world.thrown_tomato_origin(world._local)
		var charge: float = world.tomato_charge_fraction(world._local.peer_id)
		# 배그처럼: 들고만 있을 때는 선이 없고, 던지려고 누르고 있는 동안에만 보인다.
		if charge <= 0.0 and not world._tomato_charge_started.has(world._local.peer_id):
			_tomato_path.clear()
			return
		velocity = direction * lerpf(8.0, 25.0, charge) + Vector3.UP * lerpf(1.0, 3.0, charge)
	elif world.has_sauce_bottle(world._local.peer_id) and world._local.sauce_part == world.SauceParts.Part.ARC \
			and world.selected_item_slot(world._local.peer_id) == 0 \
			and world._hose_slot_of(world._local.peer_id) < 0:
		var profile: Dictionary = world.SauceParts.PROJECTILES[world.SauceParts.Part.ARC]
		# Drawn from where the lob really leaves, the cap's mouth.
		origin = world.part_launch_origin(world._local, world.SauceParts.Part.ARC)
		velocity = world.SauceParts.mortar_launch_velocity(world.mortar_aim_direction(world._local),
			world._local.bottle_charge)
		gravity = profile.gravity
		life = profile.life
		step_seconds = world.get_physics_process_delta_time()
		sweep_from = world._local.aim_pivot.global_position
		shows_landing = false
	else:
		return
	# The flight, cut at the first surface it meets.
	var points: Array[Vector3]
	var landing := {}
	var space := world.get_world_3d().direct_space_state
	if shows_landing:
		_trace_tomato_path(origin, velocity, gravity, step_seconds, space)
		points = _tomato_path
		landing = _tomato_landing
	else:
		points = _mortar_path(origin, velocity, sweep_from, gravity, life, step_seconds, space)
	# Near: the whole arc and a ring where it lands. Far: solid out to
	# ARC_SOLID_LENGTH, then fading out before the end, so a long throw shows
	# its line but never its landing point.
	var near := shows_landing and not landing.is_empty() \
		and origin.distance_to(landing.position) <= ARC_NEAR_DISTANCE
	var camera: Camera3D = world._camera
	var travelled := 0.0
	for index in points.size() - 1:
		var from: Vector3 = points[index]
		var to: Vector3 = points[index + 1]
		var length := from.distance_to(to)
		# Cut into short pieces so the fade and the width follow distance, not time.
		var pieces := maxi(1, ceili(length / ARC_DASH))
		for piece in pieces:
			var a := from.lerp(to, float(piece) / pieces)
			var b := from.lerp(to, float(piece + 1) / pieces)
			var at := travelled + length * (float(piece) + 0.5) / pieces
			if shows_landing and at < ARC_START_HIDDEN:
				continue
			var alpha := 1.0
			if not near and at > ARC_SOLID_LENGTH:
				var into := at - ARC_SOLID_LENGTH
				if into >= ARC_FADE_LENGTH:
					break
				alpha = 1.0 - into / ARC_FADE_LENGTH
			if camera.is_position_behind(a) or camera.is_position_behind(b):
				continue
			reticle.trajectory_segments.append(camera.unproject_position(a))
			reticle.trajectory_segments.append(camera.unproject_position(b))
			reticle.trajectory_alpha.append(alpha)
			var away := camera.global_position.distance_to((a + b) * 0.5)
			reticle.trajectory_width.append(clampf(ARC_WIDTH_AT_METRE / maxf(away, 0.1),
				ARC_WIDTH_MIN, ARC_WIDTH_MAX))
		travelled += length
		if not near and travelled - ARC_SOLID_LENGTH >= ARC_FADE_LENGTH:
			break
	if near:
		_mark_landing(reticle, camera, landing.position, landing.normal)


## Stage geometry is static during play. Reuse its visible curve for a steady
## aim, but sweep against the current player and enemy bodies every refresh.
func _mortar_path(origin: Vector3, velocity: Vector3, sweep_from: Vector3, gravity: float,
		life: float, step_seconds: float, space: PhysicsDirectSpaceState3D) -> Array[Vector3]:
	var now := Time.get_ticks_msec()
	if now >= _mortar_static_until_ms or _mortar_static_path.is_empty() \
			or not _mortar_origin.is_equal_approx(origin) or not _mortar_velocity.is_equal_approx(velocity) \
			or not _mortar_sweep_from.is_equal_approx(sweep_from) \
			or not is_equal_approx(_mortar_step_seconds, step_seconds):
		_mortar_origin = origin
		_mortar_velocity = velocity
		_mortar_sweep_from = sweep_from
		_mortar_step_seconds = step_seconds
		_mortar_static_until_ms = now + 250
		_mortar_static_path = [origin]
		var traced_length := 0.0
		for step in ceili(life / step_seconds):
			var time := minf(life, step_seconds * float(step + 1))
			var next: Vector3 = world.SauceParts.ballistic_position(origin, velocity, gravity, time)
			var from := sweep_from if step == 0 else _mortar_static_path[-1]
			var hit: Dictionary = world._tomatina_static_hit(from, next, 0xffffffff)
			if not hit.is_empty():
				_mortar_static_path.append(hit.position)
				break
			traced_length += _mortar_static_path[-1].distance_to(next)
			_mortar_static_path.append(next)
			if traced_length >= ARC_SOLID_LENGTH + ARC_FADE_LENGTH:
				break
	var points: Array[Vector3] = [origin]
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = world.SauceParts.MORTAR_PREVIEW_ACTOR_MASK
	query.exclude = [world._local.player.get_rid()]
	for index in range(1, _mortar_static_path.size()):
		query.from = sweep_from if index == 1 else points[-1]
		query.to = _mortar_static_path[index]
		var hit := space.intersect_ray(query)
		var end: Vector3 = _mortar_static_path[index] if hit.is_empty() else hit.position
		# A first sweep blocked between the eye and muzzle has no visible flight.
		if index == 1 and (end - origin).dot(velocity) <= 0.0:
			break
		points.append(end)
		if not hit.is_empty():
			break
	return points


## A ring lying flat on the surface the throw lands on: traced round the
## landing point in that surface's plane and projected, so it sits on the
## floor or wall in perspective instead of floating as a screen icon.
func _mark_landing(reticle: Crosshair, camera: Camera3D, at: Vector3, normal: Vector3) -> void:
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.y) > 0.9 else Vector3.UP).normalized()
	var ahead := side.cross(up)
	var lift := at + up * 0.03
	var ring := PackedVector2Array()
	for index in ARC_MARKER_POINTS:
		var angle := TAU * float(index) / ARC_MARKER_POINTS
		var point := lift + (side * cos(angle) + ahead * sin(angle)) * ARC_MARKER_RADIUS
		if camera.is_position_behind(point):
			return
		ring.append(camera.unproject_position(point))
	reticle.landing_marker = ring
