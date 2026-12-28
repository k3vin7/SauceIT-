extends SceneTree

## Walk the shipped office with the real player capsule. No jumping or direct
## placement in either bath. The translucent surfaces must not block the body.
const HALF := MayoPlayer.CAPSULE_HEIGHT / 2.0
const BATH := "Annex/ShowerRoom/Bathhouse"
var failures: Array[String] = []
var body: MayoPlayer
var highest := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)


func _to(point: Vector2) -> bool:
	for tick in 220:
		var at := Vector2(body.position.x, body.position.z)
		var delta := point - at
		highest = maxf(highest, body.position.y - HALF)
		if delta.length() < .104:
			body.input_move = Vector2.ZERO
			body.velocity.x = 0.0
			body.velocity.z = 0.0
			return true
		body.input_move = delta.limit_length(1.0) if delta.length() > .30 else delta.normalized() * .3
		await physics_frame
	body.input_move = Vector2.ZERO
	_check(false, "Could not walk to %s from %s" % [point, body.position])
	return false


func _bath(centre: float) -> void:
	highest = 0.0
	if not await _to(Vector2(-15.45, centre)):
		return
	for frame in 18:
		await physics_frame
	_check(highest > .80 and highest < 1.06, "Missed the rim on entry at %s: %s" % [centre, highest])
	_check(body.is_on_floor() and absf(body.position.y - HALF + PracticeRange.BATH_DROP) < .035,
		"Did not reach the sunken bath floor at %s" % body.position)
	_check(PracticeRange.is_in_building(body.position), "The back of the bath is outside the office")
	body.input_move = Vector2.LEFT
	for frame in 24:
		await physics_frame
	body.input_move = Vector2.ZERO
	_check(body.position.x > -15.82 and body.position.x < -15.7, "Unexpected end wall at %s" % body.position)
	highest = 0.0
	if not await _to(Vector2(-7.97, centre)):
		return
	_check(highest > .80 and highest < 1.06, "Missed the rim on exit at %s: %s" % [centre, highest])
	print("Walked in and out at z=", centre, " without jumping")


func _bounds(booth: Node3D, part: String) -> AABB:
	var mesh := booth.get_node(part) as MeshInstance3D
	return mesh.global_transform * mesh.get_aabb()


func _waves(surface: MeshInstance3D) -> void:
	var water := OfficeLobby.BathWater.new(surface)
	var point := MayoPlayer.new()
	root.add_child(point)
	point.set_physics_process(false)
	var players := {1: {"player": point}}
	var dt := OfficeLobby.BathWater.STEP
	point.global_position = surface.global_position + Vector3.UP * (HALF + .12)
	water.update(players, dt)
	_check(water._remaining <= 0.0, "Airborne player disturbed the pool")
	point.global_position.y -= .23
	var edge_peak := 0.0
	var first := -1
	for tick in 160:
		water.update(players, dt)
		var edge := absf(water._now[floori(water._depth * .5) * water._width])
		if first < 0 and edge > .005:
			first = tick
		edge_peak = maxf(edge_peak, edge)
	_check(first > 4 and first < 32 and edge_peak > .015,
		"Entry wave did not reach the side wall: tick %s, height %s" % [first, edge_peak])
	_check(water._remaining <= 0.0 and water._now.count(0.0) == water._now.size(),
		"Standing still did not let the surface settle")
	point.global_position += surface.global_basis.z * .65
	water.update(players, dt)
	_check(water._remaining > 0.0, "Walking in the water did not start a wake")
	water.update({}, dt)
	_check(water._bathers.is_empty(), "Removed player still contributes to the water")
	print(surface.get_parent().name, " pulse reached wall at tick ", first, ", then settled")
	point.free()


func _shower(booth: Node3D) -> void:
	var side := _bounds(booth, "SideWall")
	var front := _bounds(booth, "FrontWall")
	var curtain := _bounds(booth, "Curtain")
	var rail := _bounds(booth, "CurtainRail")
	var head := _bounds(booth, "ShowerHead")
	var gap := front.position.z - side.end.z
	var clear := front.position.z - curtain.end.z
	_check(gap >= 2.10 and clear >= 2. * MayoPlayer.CAPSULE_RADIUS + .60,
		"Shower doorway too narrow: walls %s, open curtain %s" % [gap, clear])
	_check(rail.position.y > MayoPlayer.CAPSULE_HEIGHT + .45, "Curtain rail at head height")
	# Enter near the wooden panel and leave near the folded curtain.
	await _to(Vector2(-8.47, 18.46))
	await _to(Vector2(-11.19, 18.46))
	var center := head.get_center()
	await _to(Vector2(center.x, center.z))
	_check(head.position.y - (body.position.y + HALF) > .70, "Shower head too close to player")
	print("Shower gap ", gap, " clear ", clear, " head clearance ", head.position.y - body.position.y - HALF)
	await _to(Vector2(-11.19, 17.99))
	await _to(Vector2(-8.49, 17.99))


func _run() -> void:
	var room := (load(PracticeRange.OFFICE_SCENE) as PackedScene).instantiate()
	root.add_child(room)
	var bath := room.get_node(BATH) as Node3D
	for effect in ["Hot/Water", "Cold/Water", "Hot/Cascade", "Cold/Cascade", "Hot/RisingSteam1",
			"Hot/RisingSteam2", "Hot/RisingSteam3", "DawnMosaic", "Fittings/Office_Bathhouse"]:
		var mesh := bath.get_node_or_null(effect) as MeshInstance3D
		_check(mesh != null and mesh.mesh != null and mesh.material_override is ShaderMaterial
			and mesh.material_override.shader != null and mesh.is_visible_in_tree(), "Missing " + effect)
		if effect.ends_with("/Water") or effect.ends_with("/Cascade"):
			var water := mesh.material_override as ShaderMaterial
			_check(water.shader == preload("res://assets/cartoon/hose_stream.gdshader")
				and water.get_shader_parameter("flow_type") == (4 if effect.ends_with("/Water") else 5),
				"Outdated water material in the baked office: " + effect)
	_check(bath.get_node("Access").has_meta("sauce_pass_through"), "Invisible ramp blocks paint")
	for pool in ["Hot", "Cold"]:
		_waves(bath.get_node(pool + "/Water"))
	body = MayoPlayer.new()
	body.use_injected_input = true
	body.position = Vector3(-3.42, HALF + .08, 15.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = MayoPlayer.CAPSULE_RADIUS
	capsule.height = MayoPlayer.CAPSULE_HEIGHT
	shape.shape = capsule
	body.add_child(shape)
	root.add_child(body)
	for frame in 12:
		await physics_frame
	await _to(Vector2(-7.19, 14.85))
	await _bath(14.85)
	await _to(Vector2(-7.91, 11.76))
	await _bath(11.76)
	await _to(Vector2(-7.58, 15.07))
	await _shower(room.get_node("ShowerBooth"))
	await _to(Vector2(-6.6, 17.86))
	await _to(Vector2(-6.75, 15.0))
	await _to(Vector2(-3.42, 15.0))
	body.queue_free()
	room.queue_free()
	await process_frame
	if failures.is_empty():
		print("OFFICE_BATHHOUSE_OK both pools, shower, mirror and hallway")
	quit(int(not failures.is_empty()))
