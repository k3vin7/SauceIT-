extends Node3D
## Only task confirmations are team-wide. Valves, catches, motors and running
## water belong to the parts in the world that actually make the sound.
const WaterFx := preload("res://scripts/texas_water_fx.gd")
const SEAT := preload("res://assets/audio/waterworks/wheel_seat.wav")
const DONE := preload("res://assets/audio/waterworks/task_done.wav")
const VALVE := preload("res://assets/audio/waterworks/valve_open.wav")
const START := preload("res://assets/audio/waterworks/pressure_start.wav")
const PIPE := preload("res://assets/audio/waterworks/pipe_flow.wav")
const WATER := preload("res://assets/audio/waterworks/water_run.wav")
const WAVE := preload("res://assets/audio/waterworks/bucket_wave.wav")
const BUCKET := 2
const PUMP := len(WaterFx.Works.STATIONS)
# Centre line and shell radius of the two jackets in Waterworks._pump_housings.
const PUMP_Z := 107.
const PUMP_RADIUS := 3.53
# Pipe and tank vibration is a different sound from water exposed to air.
# Each reservoir is fed by its branch, with the western pair of attractions
# sharing a tank. The two central housings start when the whole plant runs.
const RESERVOIR_FEEDS := [(1 << PUMP) - 1, 1 << 0, 1 << 0, 1 << 1, (1 << 2) | (1 << 3), 1 << 4]
const JET_HEIGHT := [2.4, 2., WaterFx.BucketSpill.PIVOT_Y, .64, 1.26]
const WAVE_REACH := 12.
# Release points in pressure_start and valve_open, before pitch adjustment.
const MOTOR_VENT := .59
const VALVE_VENT := .14
const MIX_STEP := .05

class FlowSource:
	var feeds: int
	var at: Vector3
	var clip: AudioStream
	var gain: float
	var pitch: float
	var reach: float
	var voice: AudioStreamPlayer3D

var _world
var _works: WaterFx
var _feedback := AudioStreamPlayer.new()
var _sources: Array[FlowSource] = []
var _open_at := PackedFloat32Array()
var _running := 0
var _sector := -2
var _foaming := false
var _clock := 0.
var _poll := 0.


func setup(world, works: WaterFx, layout: WaterFx.Works, drain: Vector3) -> void:
	name = "MissionAudio"
	_world = world
	_works = works
	_feedback.name = "TaskDone"
	_feedback.stream = DONE
	_feedback.bus = &"SFX"
	add_child(_feedback)
	_open_at.resize(PUMP + 1)
	for i in PUMP:
		var riser := layout.valve_frame(i) * Vector3(0, 0, -WaterFx.Works.BACK)
		_source(1 << i, riser, PIPE, -15.5, .98 + .023 * i, 7.5)
		var jet: Vector3 = layout.pose(layout.attractions[i]) * (Vector3.UP * JET_HEIGHT[i])
		_source(1 << i, jet, WATER, -17., 1.08 - .04 * i, 5.5)
	for i in layout.reservoirs.size():
		var tank := layout.reservoirs[i]
		_source(RESERVOIR_FEEDS[i], Vector3(tank.x, 2., tank.y), PIPE, -16., .78 + .026 * i, tank.z + 5.)
	for x: float in WaterFx.Works.PUMP_X:
		_source(1 << PUMP, Vector3(x, 2., PUMP_Z), PIPE, -14., .79, PUMP_RADIUS + 6.)
	_source(1 << PUMP, drain, WATER, -14., .88, 8.)
	set_process(false)


func _source(feeds: int, at: Vector3, clip: AudioStream, gain: float, pitch: float, reach: float) -> void:
	var source := FlowSource.new()
	source.feeds = feeds
	source.at = at
	source.clip = clip
	source.gain = gain
	source.pitch = pitch
	source.reach = reach
	_sources.append(source)


func confirm(quiet := false) -> void:
	_feedback.pitch_scale = .96 if quiet else 1.
	_feedback.volume_db = -13. if quiet else -8.
	_feedback.play()


func _voice(clip: AudioStream, at: Vector3, gain: float, pitch: float, reach: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = clip
	voice.bus = &"SFX"
	voice.max_distance = reach
	voice.unit_size = 4. if clip == WAVE else 6.
	voice.max_db = minf(gain + 2., -3.)
	voice.volume_db = gain
	voice.pitch_scale = pitch
	add_child(voice)
	voice.global_position = at
	return voice


func _once(clip: AudioStream, at: Vector3, gain: float, pitch: float, reach: float) -> void:
	if is_instance_valid(_world) and is_instance_valid(_world.play_support):
		gain += _world.play_support.sound_duck_db()
	var voice := _voice(clip, at, gain, pitch, reach)
	voice.finished.connect(voice.queue_free)
	voice.play()


func seated(at: Vector3) -> void:
	_once(SEAT, at, -9., 1., 18.)


func start_generator(at: Vector3) -> void:
	_once(START, at, -9., .89, 35.)


func open_valve(at: Vector3, outlet: int, main: bool) -> void:
	# The nozzle already supplies the wet impact. Start the mechanism with
	# the handwheel, then bring in the water at the clip's pressure release.
	if main:
		_once(START, at, -9., 1., 36.)
		_open_at[outlet] = _clock + MOTOR_VENT
		_open_at[PUMP] = _open_at[outlet]
	else:
		var pitch := 1. + .04 * (outlet - 2)
		_once(VALVE, at, -11., pitch, 22.)
		_open_at[outlet] = _clock + VALVE_VENT / pitch


func sync(sector: int, valves: int) -> void:
	var mask := valves if sector == 1 or sector < 0 else 0
	if mask == (1 << PUMP) - 1:
		mask |= 1 << PUMP
	if _sector != sector or _running & ~mask:
		_sector = sector
		_feedback.stop()
		for child in get_children():
			if child is AudioStreamPlayer3D and child.stream != WATER and child.stream != PIPE:
				child.stop()
				child.queue_free()
	if mask == _running:
		return
	for i in _open_at.size():
		if not mask & (1 << i):
			_open_at[i] = 0.
	for source in _sources:
		if not source.feeds & mask and source.voice != null:
			source.voice.stop()
	_running = mask
	_foaming = _works._cascade._foam.visible
	_poll = 0.
	set_process(mask != 0 and is_instance_valid(_world))


func _process(delta: float) -> void:
	_clock += delta
	var camera := get_viewport().get_camera_3d()
	var listen: bool = camera != null and not _world.muted
	var foam := _works._cascade._foam
	if _running & (1 << BUCKET) and foam.visible != _foaming:
		_foaming = foam.visible
		if _foaming and listen and camera.global_position.distance_squared_to(foam.global_position) < WAVE_REACH * WAVE_REACH:
			_once(WAVE, foam.global_position, -10.5, 1., WAVE_REACH)
	_poll -= delta
	if _poll > 0.:
		return
	var elapsed := MIX_STEP - _poll
	_poll = MIX_STEP
	var duck := 0.
	if is_instance_valid(_world.play_support):
		duck = _world.play_support.sound_duck_db()
	var ready := _running if listen else 0
	for i in _open_at.size():
		if _clock < _open_at[i]:
			ready &= ~(1 << i)
	var ear := to_local(camera.global_position) if listen else Vector3.ZERO
	for i in _sources.size():
		var source := _sources[i]
		var voice := source.voice
		if not source.feeds & ready or ear.distance_squared_to(source.at) >= source.reach * source.reach:
			if voice != null and voice.playing:
				voice.stop()
			continue
		# The bucket feed closes during a tip. Only foam contact makes a splash.
		if source.clip == WATER and source.feeds == (1 << BUCKET) and not _works._inlet.visible:
			if voice != null and voice.playing:
				voice.volume_db = move_toward(voice.volume_db, -56., 165. * elapsed)
				if voice.volume_db <= -56.:
					voice.stop()
			continue
		if voice == null:
			voice = _voice(source.clip, to_global(source.at), source.gain, source.pitch, source.reach)
			voice.unit_size = 3.2
			source.voice = voice
		if not voice.playing:
			voice.volume_db = -56.
			voice.play(fmod(.93 + i * 1.237, source.clip.get_length()))
		voice.volume_db = move_toward(voice.volume_db, source.gain + duck, 98. * elapsed)
