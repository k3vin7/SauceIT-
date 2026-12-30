extends CharacterBody3D
## Only loose props get a moving hull. A separate receiver keeps sauce
## on the model (and lets a shot go clean through the hole of a life ring).
const Works := preload("res://scripts/texas_waterworks.gd")
const Paving := preload("res://scripts/texas_fair_paving.gd")
const Plaza := preload("res://scripts/texas_fair_plaza_props.gd")
const Boundary := preload("res://scripts/stage_boundary.gd")
const MOTION_LAYER := 1 << 24
const STATE_WIDTH := 8 # index, centre and unit quaternion
enum Kind { BALL, DUCK, RING, CUP, CARTON }
const CONTACT := preload("res://assets/props/Stage3_WaterPlant/float_contact.gdshader")

class Coat extends "res://scripts/texas_fair_paint_mesh.gd":
	signal struck(at: Vector3, direction: Vector3, ground: FloorContamination)
	var ball_radius := 0.

	func _prepare_paint_faces() -> void:
		if ball_radius <= 0.:
			super._prepare_paint_faces()
			return
		if not _paint_triangles.is_empty():
			return
		# Extend each projection around the curved edge. Lift shared vertices
		# radially so a close-up never shows cracks between the ball panels.
		_paint_triangles.resize(FACE_BASIS.size())
		for i in range(0, triangles.size(), 3):
			var center := (triangles[i] + triangles[i + 1] + triangles[i + 2]).normalized()
			for face in FACE_BASIS.size():
				if center.dot(FACE_BASIS[face][0]) < .19:
					continue
				var scale_up := 1. + (.0025 + face * .00024) / ball_radius
				for k in 3:
					_paint_triangles[face].append(triangles[i + k] * scale_up)

	func _build_collision_shape() -> Shape3D:
		if ball_radius <= 0.:
			return super._build_collision_shape()
		var sphere := SphereShape3D.new()
		sphere.radius = ball_radius
		return sphere

var kind: Kind
var coat: Coat
var pivot := Node3D.new()
var _swell := Node3D.new()
var _turning_hull: CollisionShape3D
var _batch: MultiMesh
var _slot: int
var _contact: MultiMesh
var _shadow_slot: int
var _mesh_frame: Transform3D
var _shade_at := Vector3.INF
var radius: float
var _half_height: float
var _float_y: float
var _mass: float
var _yaw_speed := 0.
var _ground: FloorContamination
var _rest_frame: Transform3D
var _displaced := false
var _end_pending := false
var _remote := Transform3D.IDENTITY


func build(view: MeshInstance3D, type: Kind) -> void:
	name = view.name
	_setup(type, view.global_transform, view.mesh)
	view.reparent(pivot, false)
	view.transform = _mesh_frame


func build_plaza(type: Kind, frame: Transform3D, batch: MultiMesh, slot: int, contact: MultiMesh, shadow_slot: int) -> void:
	_batch = batch
	_slot = slot
	_contact = contact
	_shadow_slot = shadow_slot
	_setup(type, frame, batch.mesh)
	_present_litter()


func _setup(type: Kind, frame: Transform3D, mesh: Mesh) -> void:
	kind = type
	var bounds := mesh.get_aabb()
	var factor := frame.basis.get_scale()
	# A straw takes spray but shouldn't shift the centre of mass or catch feet.
	var center := Vector3.ZERO if type == Kind.CUP else bounds.get_center()
	var offset := center * factor
	global_position = frame * center
	_rest_frame = transform
	_float_y = position.y
	radius = bounds.size.x * factor.x * .5
	_half_height = bounds.size.y * factor.y * .5
	_mass = [0.39 * radius / .5, .61, .85, .24, .32][kind]
	collision_layer = MOTION_LAYER
	collision_mask = 1 | Boundary.GUARD_MASK | MOTION_LAYER
	max_slides = 3
	floor_snap_length = .055
	safe_margin = .002
	var hull := CollisionShape3D.new()
	if kind == Kind.CUP:
		var cup := CapsuleShape3D.new()
		radius = .166
		_half_height = radius
		cup.radius = radius
		cup.height = .49
		hull.shape = cup
		_turning_hull = hull
	elif kind == Kind.CARTON:
		var box := BoxShape3D.new()
		box.size = bounds.size * Vector3(.94, 1., .92)
		hull.shape = box
		_turning_hull = hull
	elif kind == Kind.RING:
		var disc := CylinderShape3D.new()
		disc.radius = radius * .94
		disc.height = 2. * _half_height
		hull.shape = disc
	else:
		var sphere := SphereShape3D.new()
		sphere.radius = radius
		hull.shape = sphere
		_half_height = radius
	add_child(hull)
	add_child(_swell)
	_swell.add_child(pivot)
	pivot.global_basis = frame.basis.orthonormalized()
	if _turning_hull:
		_turning_hull.basis = pivot.basis
	_mesh_frame = Transform3D(Basis.from_scale(factor), -offset)
	set_physics_process(false)
	set_process(false)
	coat = Coat.new()
	coat.struck.connect(push)
	coat.size = bounds.size * factor
	if kind == Kind.CUP:
		coat.size = bounds.position.abs().max(bounds.end.abs()) * 2.0
	if kind == Kind.BALL:
		coat.ball_radius = radius
	coat.triangles = _mesh_frame * mesh.get_faces()
	coat.face_lift = 0. if kind == Kind.BALL else .003


func register_paint(fair: Node3D, sector: int) -> void:
	fair._register_paint_target(pivot, coat, false)
	coat.set_meta(&"fair_sector", sector)
	fair.loose_props.append(self)


func push(at: Vector3, direction: Vector3, ground: FloorContamination) -> void:
	_ground = ground
	var impulse := direction.normalized() * .73
	var flat := Vector3(impulse.x, 0., impulse.z)
	var speed := Vector3(velocity.x, 0., velocity.z) + flat / _mass
	speed = speed.limit_length(8.4 if kind == Kind.BALL else 5.8)
	velocity.x = speed.x
	velocity.z = speed.z
	# A floating ball skips over the coping under a sustained jet.
	if kind == Kind.BALL and _in_pool() and position.y < _float_y + .27:
		velocity.y = minf(3.75, velocity.y + flat.length() * 2.1)
	else:
		velocity.y = clampf(velocity.y + impulse.y / _mass, -3., 3.75)
	var lever := at - global_position
	_yaw_speed = clampf(_yaw_speed + lever.cross(impulse).y / (_mass * radius), -5., 5.)
	_displaced = true
	set_physics_process(true)


func _in_pool() -> bool:
	if _batch:
		return false
	var xz := Vector2(position.x, position.z)
	return Works.EAST_POOL.has_point(xz) or Works.WEST_POOL.has_point(xz)


static func contact_layer(parent: Node3D, count: int) -> MultiMesh:
	var shadow := ShaderMaterial.new()
	shadow.shader = CONTACT
	shadow.render_priority = 1
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = PlaneMesh.new()
	batch.instance_count = count
	var layer := MultiMeshInstance3D.new()
	layer.multimesh = batch
	layer.material_override = shadow
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(layer)
	return batch


# A single draw per colour and one contact layer for the whole plaza.
# Only a moving prop ever needs to write either transform again.
func _present_litter() -> void:
	var y := Plaza.HEIGHT
	if _rest_frame.origin.y > .6 and position.y > .7 and position.distance_squared_to(_rest_frame.origin) < .12:
		y = .625 # seat slats
	_swell.position.y = maxf(0., y + _half_height - position.y)
	_batch.set_instance_transform(_slot, Transform3D(pivot.basis, position + _swell.position) * _mesh_frame)
	var size := Vector3(radius * 1.36, 1., .35 if kind == Kind.CUP else coat.size.z * .66)
	var yaw := pivot.basis.y if kind == Kind.CUP else pivot.basis.z
	var basis := Basis(Vector3.UP, atan2(yaw.x, yaw.z)).scaled_local(size)
	var foot := Vector3(position.x + radius * .15, y + .007, position.z - radius * .20)
	_contact.set_instance_transform(_shadow_slot, Transform3D(basis, foot))
	var shade := .39 * (1. - smoothstep(.0, .8, position.y - y - _half_height))
	_contact.set_instance_custom_data(_shadow_slot, Color(shade, 0., 0.))


## Texas uses baked shade. Draw contact for the moving pieces without
## turning on another light or casting a ground ray per float.
func place_shade(batch: MultiMesh, slot: int) -> void:
	if position == _shade_at:
		return
	_shade_at = position
	var wet := _in_pool()
	var y := Works.WATERLINE if wet else Paving.COURT_HEIGHT
	var height := maxf(0., position.y - _half_height - y)
	var size := radius * (1.09 + .27 * minf(height, 1.))
	var foot := Vector3(position.x + .12 * size, y + .014, position.z - .16 * size)
	batch.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3(size, 1., size)), foot))
	var shade := (.24 if wet else .34) * (1. - smoothstep(0., 1.6, height))
	batch.set_instance_custom_data(slot, Color(shade, 1. if kind == Kind.RING else 0., 0.))


## Gentle water motion on the mesh and attached paint, independent of the
## replicated spin. The sleeping hull needs no physics ticks for this.
func float_on_water(eye: Vector3, phase: float) -> void:
	var range_sq := global_position.distance_squared_to(eye)
	if range_sq >= 900. or not _in_pool() or position.y > _float_y + .24:
		if _swell.transform != Transform3D.IDENTITY:
			_swell.transform = Transform3D.IDENTITY
		return
	var strength := (1. - smoothstep(324., 900., range_sq)) * (1. - smoothstep(.04, .24, position.y - _float_y))
	_swell.transform = Transform3D(Basis(Vector3.BACK, .068 * strength * sin(phase * 1.87)),
		Vector3.UP * (.034 * strength * sin(phase * 2.63)))


func _physics_process(delta: float) -> void:
	var afloat := _in_pool() and position.y < _float_y + .04
	if afloat:
		var lift := (_float_y - position.y) * 64. - velocity.y * 10.
		velocity.y += clampf(lift, -9.8, 28.) * delta
	else:
		velocity.y -= 9.8 * delta
	var before := position
	var incoming := velocity
	# Sweep the hull, with a short ground snap so a rolling ball doesn't
	# repeatedly lose traction over coplanar floor triangle edges.
	move_and_slide()
	var contact := is_on_floor()
	for index in get_slide_collision_count():
		var hit := get_slide_collision(index)
		for contact_index in hit.get_collision_count():
			var n := hit.get_normal(contact_index)
			var closing := -incoming.dot(n)
			if closing <= 0.:
				continue
			var bounce := .42 if kind == Kind.BALL else .17
			if n.y > .66 and closing < 1.3:
				bounce = 0.
			var other = hit.get_collider(contact_index)
			if other is CharacterBody3D and other.collision_layer == MOTION_LAYER and closing > .35:
				other.nudge(-n * closing * _mass / (_mass + other._mass), _ground)
				bounce = .07
			velocity += n * maxf(0., closing * bounce - velocity.dot(n))
			incoming = incoming.slide(n)
	var flat := Vector3(velocity.x, 0., velocity.z)
	if contact or afloat:
		var drag := 1.25 if kind == Kind.BALL else 4.1
		if kind == Kind.CUP:
			# Sideways the cup rolls. Along its axis the rim scrapes the ground.
			drag = lerpf(1.9, 4.8, absf(flat.normalized().dot(pivot.basis.y)))
		if afloat:
			drag = .22 + flat.length() * (1.2 if kind == Kind.BALL else 1.8)
		elif is_instance_valid(_ground):
			var foot := global_position - Vector3.UP * _half_height
			var sauce := _ground.sauce_at(foot)
			if sauce.x > 0:
				if sauce.y == ContaminationGrid.KIND_MUSTARD:
					drag = lerpf(drag, 7.2 + flat.length() * 2.5, minf(1., float(sauce.x) / _ground.slow_thickness))
				elif sauce.y == ContaminationGrid.KIND_MAYO:
					drag *= lerpf(1., .16, minf(1., float(sauce.x) / _ground.slip_thickness))
		flat = flat.move_toward(Vector3.ZERO, drag * delta)
		velocity.x = flat.x
		velocity.z = flat.z
	var step := position - before
	step.y = 0.
	var roll := Vector3.UP.cross(step)
	if kind == Kind.BALL and roll.length_squared() > .00000001:
		pivot.rotate(roll.normalized(), roll.length() * (.62 if afloat else 1.) / radius)
	elif kind == Kind.CUP and contact:
		pivot.rotate_object_local(Vector3.UP, roll.dot(pivot.basis.y) / radius)
	pivot.rotate_y(_yaw_speed * delta)
	if _turning_hull and _yaw_speed != 0.:
		_turning_hull.basis = pivot.basis
	_yaw_speed = move_toward(_yaw_speed, 0., 3.5 * delta)
	if position.y < -3.:
		transform = _rest_frame
		velocity = Vector3.ZERO
	if (afloat or contact) and velocity.length_squared() < .0008 and absf(_yaw_speed) < .01:
		velocity = Vector3.ZERO
		if afloat:
			position.y = _float_y
		set_physics_process(false)
		_end_pending = true
	if _batch:
		_present_litter()


## Player movement is integrated before the authoritative world tick.
## Reuse those contacts instead of polling every prop for nearby players.
static func bump_from(player: MayoPlayer, ground: FloorContamination) -> void:
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		# On level pavement the floor is often the first of two contacts.
		for j in hit.get_collision_count():
			var toy := hit.get_collider(j) as CharacterBody3D
			if toy == null or toy.collision_layer != MOTION_LAYER:
				continue
			var outward := toy.global_position - player.global_position
			outward.y = 0.
			outward = outward.normalized()
			var approach := player.get_real_velocity().dot(outward)
			if hit.get_remainder().dot(outward) <= .0001 and approach <= .01:
				continue
			var kick := minf(6., 2.4 + approach * .65) - toy.velocity.dot(outward)
			if kick > 0.:
				toy.nudge(outward * kick, ground)


func nudge(amount: Vector3, ground: FloorContamination) -> void:
	_ground = ground
	_displaced = true
	velocity = (velocity + amount).limit_length(8.4)
	set_physics_process(true)


func write_pose(packet: PackedFloat32Array, index: int, refresh: bool) -> void:
	if not _displaced or (not refresh and not is_physics_processing() and not _end_pending):
		return
	_end_pending = false
	var q := pivot.quaternion
	packet.append_array(PackedFloat32Array([index, position.x, position.y, position.z, q.x, q.y, q.z, q.w]))


func read_pose(data: PackedFloat32Array, offset: int) -> void:
	var q := Quaternion(data[offset + 4], data[offset + 5], data[offset + 6], data[offset + 7])
	var at := Vector3(data[offset + 1], data[offset + 2], data[offset + 3])
	_remote = Transform3D(Basis(q.normalized()), at)
	if position.distance_squared_to(at) > 4.:
		position = at
		pivot.basis = _remote.basis
		if _batch:
			_turning_hull.basis = pivot.basis
			_present_litter()
	set_process(not position.is_equal_approx(at) or not pivot.basis.is_equal_approx(_remote.basis))


func _process(delta: float) -> void:
	var weight := 1. - exp(-24. * delta)
	position = position.lerp(_remote.origin, weight)
	pivot.basis = pivot.basis.slerp(_remote.basis, weight)
	if position.distance_squared_to(_remote.origin) < .000004 and pivot.basis.is_equal_approx(_remote.basis):
		position = _remote.origin
		pivot.basis = _remote.basis
		set_process(false)
	if _batch:
		_turning_hull.basis = pivot.basis
		_present_litter()
