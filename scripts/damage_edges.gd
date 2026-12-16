extends ColorRect

const FLASH_SECONDS := 0.32
const RECOVERY_SECONDS := 1.1

var world: Node
var _player: MayoPlayer
var _previous_hp := 0.0
var _flash := 0.0
var _warning := 0.0
var _phase := 0.0
var _shader := ShaderMaterial.new()


func _ready() -> void:
	name = "DamageEdges"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader.shader = preload("res://scripts/damage_edges.gdshader")
	material = _shader
	hide()


func _process(delta: float) -> void:
	var player: MayoPlayer = world._local.player if world._local != null else null
	if not is_instance_valid(player) or world.is_cinematic_active():
		_player = null
		hide()
		return

	# Both local simulation and server snapshots update this player's health.
	if player != _player:
		_player = player
		_previous_hp = player.health
		_flash = 0.0
		_warning = 0.0
		_phase = 0.0
	_flash = 1.0 if player.health < _previous_hp else maxf(0.0, _flash - delta / FLASH_SECONDS)
	_previous_hp = player.health

	var hp := player.health_fraction()
	var danger := maxf(0.0, 1.0 - hp / HealthHud.LOW_AT)
	var target := lerpf(0.44, 1.0, danger) if hp < HealthHud.LOW_AT else 0.0
	if target > _warning:
		_warning = move_toward(_warning, target, delta * 5.0)
	else:
		_warning = move_toward(_warning, target, delta / RECOVERY_SECONDS)
	visible = _flash > 0.0 or _warning > 0.0
	if not visible:
		return

	_phase = fmod(_phase + delta * lerpf(0.8, 1.45, danger) * TAU, TAU)
	var pulse := 0.5 - 0.5 * cos(_phase)
	_shader.set_shader_parameter("pulse", pulse)
	_shader.set_shader_parameter("warning", _warning)
	_shader.set_shader_parameter("hit", _flash * _flash)
