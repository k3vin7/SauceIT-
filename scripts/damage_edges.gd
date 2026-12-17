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
var _alarm := AudioStreamPlayer.new()
var _alarm_delay := 0.0


func _ready() -> void:
	name = "DamageEdges"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader.shader = preload("res://scripts/damage_edges.gdshader")
	material = _shader
	_alarm.name = "LowHealthAlert"
	_alarm.bus = &"SFX"
	_alarm.stream = _alert_sound()
	add_child(_alarm)
	hide()


# Two short chip tones with soft edges and a quieter, lower reply.
static func _alert_sound() -> AudioStreamWAV:
	const RATE := 24000
	var pcm := PackedByteArray()
	pcm.resize(int(RATE * 0.28) * 2)
	for i in range(int(RATE * 0.28)):
		var t := float(i) / RATE
		var reply := t >= 0.15
		if reply:
			t -= 0.15
		var phase := TAU * (740.0 if reply else 988.0) * t
		var tone := sin(phase) + 0.24 * sin(phase * 3.0) + 0.09 * sin(phase * 5.0)
		var envelope := smoothstep(0.0, 0.005, t) * (1.0 - smoothstep(0.045, 0.11, t))
		pcm.encode_s16(i * 2, roundi(tone * envelope * (19000 if reply else 25000)))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	return clip


func _stop_alarm() -> void:
	if _alarm.playing:
		_alarm.stop()
	_alarm_delay = 0.0


func _process(delta: float) -> void:
	var player: MayoPlayer = world._local.player if world._local != null else null
	if not is_instance_valid(player) or world.is_cinematic_active():
		_stop_alarm()
		_player = null
		hide()
		return

	# Both local simulation and server snapshots update this player's health.
	if player != _player:
		_stop_alarm()
		_player = player
		_previous_hp = player.health
		_flash = 0.0
		_warning = 0.0
		_phase = 0.0
	_flash = 1.0 if player.health < _previous_hp else maxf(0.0, _flash - delta / FLASH_SECONDS)
	_previous_hp = player.health

	var hp := player.health_fraction()
	var danger := maxf(0.0, 1.0 - hp / HealthHud.LOW_AT)
	var target := lerpf(0.55, 1.0, danger) if hp < HealthHud.LOW_AT else 0.0
	if hp > 0.0 and hp < HealthHud.LOW_AT and world._input_enabled and not world._stage_clear_emitted:
		_alarm_delay -= delta
		if _alarm_delay <= 0.0:
			_alarm.volume_db = lerpf(-18.0, -12.0, danger)
			_alarm.play()
			_alarm_delay = lerpf(2.0, 0.92, danger)
	else:
		_stop_alarm()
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
