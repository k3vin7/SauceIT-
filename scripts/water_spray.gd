extends RefCounted

const DROPLET_MESH := preload("res://assets/cartoon/water_droplet.tres")
const FLOW_MESH := preload("res://assets/cartoon/hose_flow.tres")
const STREAM := preload("res://assets/cartoon/hose_stream.gdshader")
const IMPACT := preload("res://assets/cartoon/hose_impact_foam.gdshader")
const GRAVITY := 9.8
const DRAG := 1.0


static func make_flow(effect_name: String, start_radius: float, end_radius: float,
		spread_distance: float, fan_widening: float, mist := false) -> MeshInstance3D:
	var water := ShaderMaterial.new()
	water.shader = STREAM
	water.set_shader_parameter("flow_type", 2 if mist else 1)
	water.set_shader_parameter("start_radius", start_radius)
	water.set_shader_parameter("end_radius", end_radius)
	water.set_shader_parameter("spread_distance", spread_distance)
	water.set_shader_parameter("fan_widening", fan_widening)
	water.set_shader_parameter("flow_gravity", GRAVITY)
	water.set_shader_parameter("flow_drag", DRAG)
	water.render_priority = -1 if mist else 0
	var flow := MeshInstance3D.new()
	flow.name = effect_name
	flow.mesh = FLOW_MESH
	flow.material_override = water
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flow.hide()
	return flow


## Use the same trajectory as the handheld hose. The stationary nozzle knows
## the landing point, so solve for its initial velocity from the flight time.
static func aim(flow: MeshInstance3D, source: Vector3, end: Vector3, rise: float) -> void:
	var span := end - source
	var flat := Vector3(span.x, 0., span.z)
	var forward := flat.normalized() if flat.length_squared() > .0001 else Vector3.FORWARD
	flow.transform = Transform3D(Basis(Vector3.UP.cross(forward), Vector3.UP, forward), source)
	var duration := sqrt(8. * maxf(rise, .008) / GRAVITY)
	var settling := Vector3.DOWN * (GRAVITY / DRAG)
	var carry := (1. - exp(-DRAG * duration)) / DRAG
	var target := Vector3(0., span.y, flat.length())
	var velocity := (target - settling * duration) / carry + settling
	var water := flow.material_override as ShaderMaterial
	water.set_shader_parameter("flow_velocity", velocity)
	water.set_shader_parameter("flow_duration", duration)
	flow.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).expand(target).grow(1. + rise * 2.)


static func jet(parent: Node3D, source: Vector3, end: Vector3, rise: float,
		radius: float, splash := 0.) -> MeshInstance3D:
	var flow := make_flow("WaterJet", radius, radius * 1.65, source.distance_to(end), 0.)
	aim(flow, source, end, rise)
	parent.add_child(flow)
	flow.show()
	if splash > 0.:
		var foam := MeshInstance3D.new()
		var patch := PlaneMesh.new()
		patch.size = Vector2.ONE * splash
		foam.mesh = patch
		var froth := ShaderMaterial.new()
		froth.shader = IMPACT
		froth.render_priority = 1
		froth.set_shader_parameter("strength", 1.)
		foam.material_override = froth
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		foam.position = end + Vector3.UP * .024
		parent.add_child(foam)
	return flow


static func pool(parent: Node3D, at: Vector3, size: Vector2, round_pool := false) -> MeshInstance3D:
	var mesh: Mesh
	if round_pool:
		var circle := CylinderMesh.new()
		circle.top_radius = size.x * .5
		circle.bottom_radius = size.x * .5
		circle.height = .02
		circle.radial_segments = 24
		circle.cap_bottom = false
		mesh = circle
	else:
		var sheet := PlaneMesh.new()
		sheet.size = size
		sheet.subdivide_width = ceili(size.x * 1.5)
		sheet.subdivide_depth = ceili(size.y * 1.5)
		mesh = sheet
	return surface(parent, at, mesh, size, round_pool)


static func surface(parent: Node3D, at: Vector3, mesh: Mesh, size: Vector2, round_pool := false) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = STREAM
	material.set_shader_parameter("flow_type", 4)
	material.set_shader_parameter("pool_size", size)
	material.set_shader_parameter("round_pool", round_pool)
	material.render_priority = -1
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = at
	parent.add_child(view)
	return view


## Visual-only spray. Omitting GPU collision keeps the same emitter usable in
## Compatibility. The hose and shower call sites still own contact and washing.
static func make(amount: int, lifetime: float, radius: float, speed: Vector2,
		scale_range: Vector2) -> GPUParticles3D:
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.DOWN
	motion.initial_velocity_min = speed.x
	motion.initial_velocity_max = speed.y
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	motion.emission_sphere_radius = radius
	motion.particle_flag_align_y = true
	motion.scale_min = scale_range.x
	motion.scale_max = scale_range.y

	var spray := GPUParticles3D.new()
	spray.emitting = false
	spray.amount = amount
	spray.lifetime = lifetime
	spray.fixed_fps = 60
	spray.local_coords = false
	spray.visibility_aabb = AABB(Vector3(-1.0, -5.0, -1.0), Vector3(2.0, 5.5, 2.0))
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.draw_pass_1 = DROPLET_MESH
	spray.process_material = motion
	return spray
