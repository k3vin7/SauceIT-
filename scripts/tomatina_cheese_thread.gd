extends Node3D
## A low strand across the road. It has no body collider, so players can
## choose to cross it and sauce continues through it after cutting it.

const HEIGHT := 0.64
const WINDUP := 0.75
const LIFE := 5.0
const CUT_RADIUS := 0.18
const SNAG_RADIUS := 0.46

var from := Vector3.ZERO
var to := Vector3.ZERO
var bounds: AABB
var left := WINDUP + LIFE
var tripped: Dictionary = {}
var _strand: MeshInstance3D
var _material: StandardMaterial3D
var _anchors: Array[MeshInstance3D] = []
var caster: MayoEnemy
var _caster_link: MeshInstance3D


func configure(start: Vector3, finish: Vector3) -> void:
	from = start
	to = finish
	bounds = AABB(from, Vector3.ZERO).expand(to)
	var span := to - from
	_strand = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.135, 0.135, span.length())
	_strand.mesh = mesh
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_strand.material_override = _material
	_strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strand)
	_strand.global_transform = Transform3D(Basis.looking_at(span), (from + to) * 0.5)
	_caster_link = MeshInstance3D.new()
	var link := BoxMesh.new()
	link.size = Vector3(0.085, 0.085, 1.0)
	_caster_link.mesh = link
	_caster_link.material_override = _material
	_caster_link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_caster_link)
	for end in [from, to]:
		var anchor := MeshInstance3D.new()
		var bead := SphereMesh.new()
		bead.radius = 0.25
		bead.height = 0.5
		anchor.mesh = bead
		anchor.material_override = _material
		add_child(anchor)
		anchor.global_position = end
		_anchors.append(anchor)
		var peg := MeshInstance3D.new()
		var post := CylinderMesh.new()
		post.height = HEIGHT
		post.top_radius = 0.05
		post.bottom_radius = 0.11
		peg.mesh = post
		peg.material_override = _material
		add_child(peg)
		peg.global_position = end - Vector3.UP * HEIGHT * 0.5
	update_visual()


func armed() -> bool:
	return left > 0.0 and left <= LIFE


func update_visual() -> void:
	var glow := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.031)
	_material.albedo_color = Color("fff4cc") if armed() else Color("e9a94e").lerp(Color("ffecc6"), glow)
	var thickness := (1.0 + 0.22 * glow) if armed() else lerpf(0.35, 0.72, glow)
	_strand.scale = Vector3(thickness, thickness, 1.0)
	for anchor in _anchors:
		anchor.scale = Vector3.ONE * (0.7 if armed() else lerpf(0.8, 1.3, glow))
	_caster_link.hide()
	if is_instance_valid(caster) and caster.is_alive():
		var middle := (from + to) * 0.5
		var span := caster.global_position - middle
		var length := span.length()
		if length > 0.2 and length < 24.0 and absf(span.normalized().dot(Vector3.UP)) < 0.99:
			var basis := Basis.looking_at(span).scaled_local(Vector3(1.0, 1.0, length))
			_caster_link.global_transform = Transform3D(basis, middle + span * 0.5)
			_caster_link.show()


func hit_by_stream(start: Vector3, finish: Vector3) -> bool:
	if not armed() or start.is_equal_approx(finish):
		return false
	if not bounds.grow(CUT_RADIUS + 0.001).intersects(AABB(start, Vector3.ZERO).expand(finish)):
		return false
	var nearest := Geometry3D.get_closest_points_between_segments(start, finish, from, to)
	return nearest[0].distance_squared_to(nearest[1]) <= CUT_RADIUS * CUT_RADIUS


func snagged(player: MayoPlayer) -> bool:
	if not armed() or player.state != MayoPlayer.State.NORMAL:
		return false
	var feet := player.global_position - Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * 0.5)
	var at := Vector3(feet.x, 0.0, feet.z)
	var movement := Vector3(player.frame_movement.x, 0.0, player.frame_movement.z)
	if movement.is_zero_approx():
		return false
	var flat_from := Vector3(from.x, 0.0, from.z)
	var flat_to := Vector3(to.x, 0.0, to.z)
	var nearest := Geometry3D.get_closest_points_between_segments(at - movement, at, flat_from, flat_to)
	var weight := flat_from.distance_to(nearest[1]) / maxf(flat_from.distance_to(flat_to), 0.001)
	var thread_y := lerpf(from.y, to.y, weight)
	return nearest[0].distance_squared_to(nearest[1]) <= SNAG_RADIUS * SNAG_RADIUS \
		and feet.y <= thread_y + 0.15 and feet.y + MayoPlayer.CAPSULE_HEIGHT >= thread_y

