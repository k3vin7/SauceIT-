extends RefCounted

## A damped height field for one bath. Input is the feet of the same local and
## replicated bodies the office already draws. No physics impulses on players.
const Spray := preload("res://scripts/water_spray.gd")
const DROPLETS := preload("res://assets/cartoon/shower_water.tres")
const STEP := 1.0 / 30.0
const SPEED := 2.28 # metres per second
const STRIDE := .56
const RADIUS := .69

class Bather:
	var feet: Vector3
	var distance := 0.0
	var side := 1.0

var _surface: MeshInstance3D
var _size: Vector2
var _spacing: Vector2
var _width: int
var _depth: int
var _weights: Vector2
var _now := PackedFloat32Array()
var _prev := PackedFloat32Array()
var _image: Image
var _texture: ImageTexture
var _bathers: Dictionary[int, Bather] = {}
var _seconds := 0.0
var _remaining := 0.0
var _sprays: Array[GPUParticles3D] = []


func _init(surface: MeshInstance3D) -> void:
	_surface = surface
	var mesh := surface.mesh as PlaneMesh
	_size = mesh.size
	_width = mesh.subdivide_width + 2
	_depth = mesh.subdivide_depth + 2
	_spacing = _size / Vector2(_width - 1, _depth - 1)
	# Keep the sum of the squared Courant numbers below one on either mesh.
	var cells_per_metre := Vector2.ONE / _spacing
	var speed := minf(SPEED, .96 / (STEP * cells_per_metre.length()))
	var c := cells_per_metre * (speed * STEP)
	_weights = c * c
	_now.resize(_width * _depth)
	_prev.resize(_now.size())
	_image = Image.create_from_data(_width, _depth, false, Image.FORMAT_RF, _now.to_byte_array())
	_texture = ImageTexture.create_from_image(_image)
	# Both peers can run in the same process. Never mutate a cached room material.
	var material := surface.material_override.duplicate() as ShaderMaterial
	var spout := surface.to_local((surface.get_node("../Cascade") as Node3D).global_position)
	material.set_shader_parameter("heights", _texture)
	material.set_shader_parameter("simulated_surface", true)
	material.set_shader_parameter("pool_size", _size)
	material.set_shader_parameter("inlet", Vector2(spout.x, spout.z))
	surface.material_override = material


func update(shooters: Dictionary, delta: float) -> void:
	_seconds += delta
	if _seconds < STEP:
		return
	var ticks := floori(_seconds / STEP)
	var elapsed := ticks * STEP
	_seconds -= elapsed
	for id: int in shooters:
		var player := shooters[id].player as MayoPlayer
		if is_instance_valid(player):
			var feet := player.global_position - Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5)
			_sample(id, _surface.to_local(feet), elapsed)
	if not _bathers.is_empty():
		for id: int in _bathers.keys():
			if not shooters.has(id):
				_bathers.erase(id)
	if _remaining <= 0.0:
		return
	for tick in mini(3, ticks):
		_advance()
	_remaining -= elapsed
	if _remaining <= 0.0:
		_now.fill(0.0)
		_prev.fill(0.0)
	_image.set_data(_width, _depth, false, Image.FORMAT_RF, _now.to_byte_array())
	_texture.update(_image)


func _sample(id: int, feet: Vector3, elapsed: float) -> void:
	var p := Vector2(feet.x, feet.z)
	var half := _size * .5
	if absf(p.x) > half.x + .6 or absf(p.y) > half.y + .6 or feet.y < -1.5:
		_bathers.erase(id)
		return
	var bather := _bathers.get(id) as Bather
	if bather == null:
		bather = Bather.new()
		bather.feet = feet
		bather.feet.y = maxf(feet.y, .01)
		_bathers[id] = bather
	var last := bather.feet
	bather.feet = feet
	var was_wet := last.y <= 0.0 and absf(last.x) <= half.x and absf(last.z) <= half.y
	var wet := feet.y <= 0.0 and absf(p.x) <= half.x and absf(p.y) <= half.y
	var movement := p - Vector2(last.x, last.z)
	if wet != was_wet:
		bather.distance = 0.0
		var entry_speed := maxf(0.0, (last.y - feet.y) / elapsed)
		var impact := clampf(entry_speed / 7.0, 0.0, 1.0)
		_push(p, .055 + .070 * impact if wet else -.038)
		if wet:
			_splash(p, impact)
	elif wet and movement.length_squared() > .000001:
		bather.distance += movement.length()
		if bather.distance >= STRIDE:
			bather.distance = fmod(bather.distance, STRIDE)
			bather.side *= -1.
			var foot := p + movement.normalized().orthogonal() * (.17 * bather.side)
			_push(foot, .024 + minf(.045, movement.length() * .008 / elapsed))


# Depress the centre and raise a surrounding ring. The radial profile has
# zero integral, so footsteps do not keep adding water to a closed pool.
func _push(at: Vector2, impulse: float) -> void:
	var centre := at + _size * .5
	var low := ((centre - Vector2.ONE * RADIUS) / _spacing).ceil()
	var high := ((centre + Vector2.ONE * RADIUS) / _spacing).floor()
	for y in range(maxi(0, int(low.y)), mini(_depth, int(high.y) + 1)):
		for x in range(maxi(0, int(low.x)), mini(_width, int(high.x) + 1)):
			var r2 := (Vector2(x, y) * _spacing - centre).length_squared() / (RADIUS * RADIUS)
			if r2 < 1.0:
				_prev[y * _width + x] += impulse * (1.0 - r2) * (1.0 - 3.0 * r2)
	_remaining = 5.0


func _advance() -> void:
	# Two time levels of the wave equation. Repeating the edge sample reflects
	# waves back into this basin. Reuse the older buffer for the next step.
	for y in _depth:
		var row := y * _width
		var above := maxi(0, y - 1) * _width
		var below := mini(_depth - 1, y + 1) * _width
		for x in _width:
			var i := row + x
			var h := _now[i]
			var dx := _now[maxi(row, i - 1)] + _now[mini(row + _width - 1, i + 1)] - 2.0 * h
			var dz := _now[above + x] + _now[below + x] - 2.0 * h
			_prev[i] = .998 * h + .951 * (h - _prev[i]) + _weights.x * dx + _weights.y * dz
	var old := _prev
	_prev = _now
	_now = old


func _splash(at: Vector2, impact: float) -> void:
	# A pair of reusable one-shots is enough for simultaneous arrivals.
	var spray: GPUParticles3D
	for existing in _sprays:
		if not existing.emitting:
			spray = existing
			break
	if spray == null:
		if _sprays.size() == 2:
			return
		spray = Spray.make(26, .53, .28, Vector2(1.9, 2.7), Vector2(.65, 1.04))
		spray.material_override = DROPLETS
		spray.one_shot = true
		spray.explosiveness = .94
		spray.visibility_aabb = AABB(Vector3(-1.6, -.75, -1.6), Vector3(3.2, 2.0, 3.2))
		var material := spray.process_material as ParticleProcessMaterial
		material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		material.emission_ring_axis = Vector3.UP
		material.emission_ring_inner_radius = MayoPlayer.CAPSULE_RADIUS * .80
		material.emission_ring_radius = MayoPlayer.CAPSULE_RADIUS * 1.12
		material.emission_ring_height = .035
		material.direction = Vector3.UP
		material.spread = 37.0
		material.gravity = Vector3.DOWN * 11.
		_surface.add_child(spray)
		_sprays.append(spray)
	var motion := spray.process_material as ParticleProcessMaterial
	motion.initial_velocity_max = 2.65 + 1.3 * impact
	spray.position = Vector3(at.x, .072, at.y)
	spray.restart()
