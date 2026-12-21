extends RefCounted
## One reliable launch, one authoritative contact. No per-frame projectile
## packets and no guest-side guesses about which side of a wall got wet.
const Drink := preload("res://scripts/office_drink.gd")
const SPEED := 16.5
const GRAVITY := Vector3(0,-12,0)
const MAX_AGE := 4.0
var office
var world
var _serial := 0
var bottles: Dictionary = {}
var _sprays: Array[Dictionary] = []


func setup(lobby, range_world) -> void:
	office = lobby
	world = range_world


func _ray(start: Vector3, end: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, end, world.GAMEPLAY_RAY_MASK, exclude)
	query.collide_with_areas = true
	var hit: Dictionary = world.cast_sauce_ray(world.get_world_3d().direct_space_state, query)
	if not hit.is_empty() and (hit.normal as Vector3).is_zero_approx():
		hit.normal = (start - end).normalized()
	return hit


func launch(shooter, forward: Vector3) -> Array:
	_serial += 1
	var eye: Vector3 = shooter.aim_pivot.global_position
	var excluded: Array[RID] = world.sauce_self_exclusions(shooter)
	var origin: Vector3 = world.thrown_tomato_origin(shooter)
	# Don't start a throw on the far side of a thin display, prop or teammate.
	var obstruction := _ray(eye, origin, excluded)
	if not obstruction.is_empty():
		origin = eye.lerp(obstruction.position, .7)
	# Converge the right-hand release with the crosshair at short range.
	# Farther throws keep their arc and fall under gravity.
	var target := eye + forward * 12.0
	var sight := _ray(eye, target, excluded)
	if not sight.is_empty():
		target = sight.position
	if (target - origin).dot(forward) <= .05:
		origin = eye.lerp(target, .3)
	var offset := target - origin
	var travel := clampf(offset.length() / SPEED, .015, .72)
	var velocity := (offset - .5 * GRAVITY * travel * travel).normalized() * SPEED
	return [origin, velocity, _serial]


func start(serial: int, id: int, value: int, origin: Vector3, velocity: Vector3) -> void:
	var model := Drink.model(Drink.flavor(value), Drink.sips(value))
	world.add_child(model)
	model.global_position = origin
	model.hide()
	bottles[serial] = {"id": id, "value": value, "model": model, "velocity": velocity,
		"age": -world.TOMATO_HAND_RELEASE, "at": origin}


func advance(delta: float) -> void:
	if not _sprays.is_empty():
		_update_sprays(delta)
	if bottles.is_empty():
		return
	for serial: int in bottles.keys():
		var b: Dictionary = bottles[serial]
		b.age += delta
		var model := b.model as Node3D
		var owner = world._shooters.get(b.id)
		if b.age < 0.0:
			# The bottle follows the throwing wrist until the release frame.
			if owner != null and is_instance_valid(owner.procedural_motion):
				var elapsed: float = world.TOMATO_HAND_RELEASE + b.age
				if world._holds_in_view(owner):
					var wrist: Vector3 = owner.procedural_motion.pitch_wrist(elapsed, true)
					model.global_transform = world._camera.global_transform * Transform3D(
						Basis(Vector3.RIGHT, -elapsed * 7.0), wrist + Vector3(-.12,.12,-.15))
				else:
					model.global_position = world._swinging_tomato_position(owner, elapsed)
				model.show()
			continue
		if b.age > MAX_AGE:
			_remove(serial)
			continue
		var dt := minf(delta, b.age)
		var start_at: Vector3 = b.at
		var next: Vector3 = start_at + b.velocity * dt + .5 * GRAVITY * dt * dt
		b.velocity += GRAVITY * dt
		if office.session.is_server() and dt > 0.0:
			var exclude: Array[RID] = []
			if owner != null:
				exclude = world.sauce_self_exclusions(owner)
			var hit := _ray(start_at, next, exclude)
			if not hit.is_empty():
				_impact(serial, b, hit)
				continue
		b.at = next
		model.show()
		model.global_position = next
		model.rotation = Vector3(b.age * 11.0, b.age * 3.3, b.age * 4.7)


func _remove(serial: int) -> void:
	if bottles.has(serial):
		bottles[serial].model.queue_free()
		bottles.erase(serial)


func _impact(serial: int, b: Dictionary, hit: Dictionary) -> void:
	var at: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var value := int(b.value)
	var owner = world._shooters.get(b.id, world._local)
	var from: int = world._pending_splats.size()
	_splash(hit, owner, value, b.velocity)
	var stamps: PackedInt32Array = world._pending_splats.slice(from)
	world._pending_splats.resize(from)
	# World indices are shared, but embedded players use per-client IDs.
	for i in range(0, stamps.size(), world.SPLAT_STRIDE):
		var surface: int = stamps[i] & world.SPLAT_SURFACE_MASK
		if surface == world.SPLAT_BODY or surface == world.SPLAT_VISOR:
			stamps[i + 1] = office._local_id() if stamps[i + 1] == 1 else stamps[i + 1] - world.EMBEDDED_PEER_BASE
	office.session.send_drink_impact(serial, at, normal, value, stamps)
	_remove(serial)
	_spray(at, normal, value)


func receive_impact(serial: int, at: Vector3, normal: Vector3, value: int, stamps: PackedInt32Array) -> void:
	if not world.load_complete:
		return
	_remove(serial)
	for i in range(0, stamps.size(), world.SPLAT_STRIDE):
		var surface: int = stamps[i] & world.SPLAT_SURFACE_MASK
		if surface == world.SPLAT_BODY or surface == world.SPLAT_VISOR:
			stamps[i + 1] = office.vending.range_id(stamps[i + 1])
	world.apply_splats(stamps)
	_spray(at, normal, value)


func _splash(hit: Dictionary, owner, value: int, velocity: Vector3) -> void:
	var kind := ContaminationGrid.KIND_DRINK + Drink.flavor(value)
	var sips := Drink.sips(value)
	var radius := .7 + sips * .37
	var at: Vector3 = hit.position
	var n: Vector3 = hit.normal
	var centre := at + n * .135
	_stamp(hit, kind, owner, velocity, ContaminationGrid.BRUSH_POOL)
	var side := n.cross(Vector3.RIGHT if absf(n.y) > .9 else Vector3.UP).normalized()
	var across := n.cross(side)
	# Cast back onto the struck face and out into the room. Every droplet
	# stops at its first contact, including furniture and the sides of tubs.
	for j in 9 + sips * 5:
		var angle := float(j) * 2.399963
		var tangent := side * cos(angle) + across * sin(angle)
		var spread := (.12 + .72 * fmod((j+1)*.357, 1.0)) * radius
		var travel := tangent * spread - n * .21
		var brush := ContaminationGrid.BRUSH_BEAD
		if j % 4 == 0:
			brush = ContaminationGrid.BRUSH_POOL
		elif j % 3 == 0:
			brush = ContaminationGrid.BRUSH_FLECK
		_stamp(_ray(centre, centre + travel), kind, owner, travel, brush)
		var spray := (tangent + n * (.18 + .64 * fmod(j*.61, 1.0)) + Vector3.DOWN * .78).normalized()
		_stamp(_ray(centre, centre + spray * radius), kind, owner, spray, brush)
	# A narrow target between rays must still get a splash, with line of sight.
	for shooter in world._shooters.values():
		var body := shooter.player as MayoPlayer
		if body == hit.collider:
			continue
		var target := body.global_position
		target.y += clampf(centre.y - target.y, -.8, .8)
		if target.distance_to(centre) > radius + .38:
			continue
		var splash := _ray(centre, target)
		if splash.get("collider") == body:
			_stamp(splash, kind, owner, target - centre, ContaminationGrid.BRUSH_POOL)


func _stamp(hit: Dictionary, kind: int, owner, travel: Vector3, brush: int) -> void:
	if hit.is_empty():
		return
	var surface := hit.collider as Node
	var at: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	if surface.is_in_group("mayo_floor"):
		var mark: Vector3i = world._floor.paint_impact(at, -1, kind, brush)
		if mark.x >= 0:
			world._pending_splats.append_array(PackedInt32Array([
				world._splat_code(world.SPLAT_FLOOR, kind, mark.z), -1, mark.x, mark.y]))
	elif surface is MayoPlayer:
		# The host sends the body and lens cells with the rest of this burst.
		# Never also forward them through the regular shooter's echo path.
		world._record_body_splat(surface, at, normal, kind, brush)
		world._record_visor_splat(surface, at, kind, travel, brush)
	elif surface.is_in_group("mayo_contaminable"):
		world._record_splat(surface, at, normal, owner, false, kind, -1.0, travel, brush)


func _spray(at: Vector3, normal: Vector3, value: int) -> void:
	if not world.muted and not world.splat_sounds.is_empty():
		world._play_contact_accent(world.splat_sounds[0], at, 1.12, -5.0)
	if DisplayServer.get_name() == "headless":
		return
	var flavor := Drink.flavor(value)
	var count := 12 + Drink.sips(value) * 6
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 7
	ball.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	ball.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = ball
	batch.instance_count = count
	var drops := MultiMeshInstance3D.new()
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.multimesh = batch
	world.add_child(drops)
	drops.global_position = at + normal * .05
	var velocities := PackedVector3Array()
	for j in count:
		var a := j * 2.399963
		var v := Vector3(cos(a), sin(a * .63) * .85, sin(a))
		if v.dot(normal) < 0:
			v = v.bounce(normal)
		velocities.append((v + normal * .38) * (1.35 + fmod(j * .73, 2.35)) + Vector3.UP)
		var foil := j == 0 and Drink.sips(value) == Drink.SIPS
		var tint: Color = Drink.CAPS[flavor] if foil else Drink.COLORS[flavor].lightened(.12 * (j%3))
		batch.set_instance_color(j, tint)
		batch.set_instance_transform(j, Transform3D(Basis.from_scale(Vector3.ONE * .12), Vector3.ZERO))
	_sprays.append({"node": drops, "velocities": velocities, "age": 0.0, "sealed": Drink.sips(value) == Drink.SIPS})


func _update_sprays(delta: float) -> void:
	for i in range(_sprays.size()-1, -1, -1):
		var spray := _sprays[i]
		spray.age += delta
		var t := float(spray.age)
		if t >= .49:
			spray.node.queue_free()
			_sprays.remove_at(i)
			continue
		var batch := (spray.node as MultiMeshInstance3D).multimesh
		for j in batch.instance_count:
			var v: Vector3 = spray.velocities[j]
			var at := v * t + GRAVITY * t * t * .72
			var r := (.04 + .018 * (j % 4)) * (1.0 - smoothstep(.12, .49, t))
			var basis := Basis.looking_at(v.normalized(), Vector3.UP).scaled_local(Vector3(r,r,1.7*r))
			if j == 0 and spray.sealed:
				# The coloured foil lid separates and spins away from the burst.
				basis = Basis(Vector3.RIGHT, t * 24.0).scaled_local(Vector3(2*r,.38*r,2*r))
			batch.set_instance_transform(j, Transform3D(basis, at))
