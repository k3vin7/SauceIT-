class_name SpawnPoof
extends Node3D
## 몬스터가 나타나는 자리에 터지는 작은 연기와 '퐁' 소리. 연기 몇 개를 만들어 돌려 쓴다.
## 토마티나(`TomatinaSpawner`)와 텍사스(`texas_fair_encounters.gd`)가 같이 쓴다.
## 2026-12-14 `TomatinaSpawner`에서 떼어 냄.

const POOL := 10
## 토마토가 땅에서 튀어나올 때 나는 소리.
const POP_SOUND := preload("res://assets/audio/combat/spawn_pop.wav")

## 소리를 내는 세계(`muted`, `_feel_rng`, `_play_contact_accent`).
var world
var _poofs: Array[CPUParticles3D] = []
var _cursor := 0
var _smoke_mesh: SphereMesh
var _smoke_grow: Curve
var _smoke_fade: Gradient


## The pop: a small, thin puff of smoke where the grunt appeared.
func show_at(at: Vector3) -> void:
	var poof: CPUParticles3D
	if _poofs.size() < POOL:
		poof = _make()
		_poofs.push_back(poof)
	else:
		poof = _poofs[_cursor]
		_cursor = (_cursor + 1) % _poofs.size()
	poof.global_position = at
	poof.restart()
	poof.emitting = true
	if not world.muted:
		world._play_contact_accent(POP_SOUND, at, world._feel_rng.randf_range(0.92, 1.08), -9.0)


## Fills the pool and leaves one puff going under `parent`, so the shader is
## compiled before the first real one.
func warm(parent: Node) -> void:
	while _poofs.size() < POOL:
		_poofs.append(_make())
	var sample := _make(parent)
	sample.position = Vector3(.75, .1, 0.0)
	sample.emitting = true


func _make(parent: Node = null) -> CPUParticles3D:
	var poof := CPUParticles3D.new()
	poof.name = "SpawnPoof"
	poof.emitting = false
	poof.one_shot = true
	poof.amount = 16
	poof.lifetime = 0.6
	poof.explosiveness = 1.0
	poof.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	poof.emission_sphere_radius = 0.5
	poof.direction = Vector3.UP
	poof.spread = 180.0
	poof.initial_velocity_min = 1.1
	poof.initial_velocity_max = 2.4
	poof.gravity = Vector3(0.0, 1.1, 0.0)
	poof.damping_min = 2.5
	poof.damping_max = 3.5
	poof.scale_amount_min = 0.7
	poof.scale_amount_max = 1.3
	if _smoke_mesh == null:
		_smoke_grow = Curve.new()
		_smoke_grow.add_point(Vector2(0.0, 0.45))
		_smoke_grow.add_point(Vector2(0.35, 1.0))
		_smoke_grow.add_point(Vector2(1.0, 0.7))
		_smoke_fade = Gradient.new()
		_smoke_fade.set_color(0, Color(1.0, 0.97, 0.93, 0.6))
		_smoke_fade.set_color(1, Color(1.0, 0.97, 0.93, 0.0))
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.vertex_color_use_as_albedo = true
		_smoke_mesh = SphereMesh.new()
		_smoke_mesh.radius = 0.4
		_smoke_mesh.height = 0.8
		_smoke_mesh.radial_segments = 8
		_smoke_mesh.rings = 4
		_smoke_mesh.material = material
	poof.scale_amount_curve = _smoke_grow
	poof.color_ramp = _smoke_fade
	poof.mesh = _smoke_mesh
	poof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(poof)
	return poof
