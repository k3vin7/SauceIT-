extends SceneTree
## Capture the game's SFX bus before the muted Master, using the real Texas
## state transitions, bucket animation and 3D listener. No system audio.
const Fair := preload("res://scripts/texas_fair.gd")
const Task := Fair.Objectives
const Sound := Task.MissionAudio
const Grid := preload("res://scripts/contamination_grid.gd")
var world
var fair: Fair
var task: Task
var sound: Sound
var ear := Camera3D.new()
var capture := AudioEffectCapture.new()
var errors: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)


func count(clip: AudioStream) -> int:
	var voices := 0
	for child in sound.get_children():
		if child is AudioStreamPlayer3D and child.stream == clip and not child.is_queued_for_deletion():
			check(child.bus == &"SFX", "Spatial sound bypassed SFX volume")
			voices += 1
	return voices


## The nozzle already produces the splat. Count all mission one-shots,
## including any extra effect that might be layered over a valve opening.
func only_cue(expected: AudioStream = null) -> bool:
	if sound._feedback.playing:
		return false
	var found := false
	for child in sound.get_children():
		if child is AudioStreamPlayer3D and not child.is_queued_for_deletion() and child.stream not in [Sound.WATER, Sound.PIPE]:
			if child.stream != expected or found or child.bus != &"SFX":
				return false
			found = true
	return found == (expected != null)


func playing(clip: AudioStream) -> int:
	var active := 0
	for source in sound._sources:
		if source.clip == clip and source.voice != null and source.voice.playing:
			check(source.voice.bus == &"SFX", "Loop bypassed SFX bus")
			active += 1
	return active


func sector(index: int) -> void:
	fair.active_sector = index
	task.refresh()


func apply(steps: int, pending := -1, reports := 0, restoring := false) -> void:
	world.apply_texas_fair_state(Task.snapshot(reports, pending, 0, steps), restoring)


func rms(frames: PackedVector2Array, start: float, end: float) -> float:
	var lo := int(start * AudioServer.get_mix_rate())
	var hi := mini(frames.size(), int(end * AudioServer.get_mix_rate()))
	if hi <= lo:
		return 0.
	var energy := 0.
	for i in range(lo, hi):
		energy += frames[i].length_squared()
	return sqrt(energy / (hi - lo))


func check_water() -> void:
	var spray := OS.get_cmdline_user_args().has("spray")
	var works := task._props._works
	var wheel := task.targets[Task.SOCKET]
	var missing := Task.VALVES & ~(1 << Task.SOCKET)
	sector(1)
	ear.global_position = wheel.global_position + wheel.global_basis.z * 2.4
	ear.look_at(wheel.global_position)
	apply(missing | Task.CARRIED, -1, 0, true)
	check(only_cue(), "Joining replayed four repairs")
	await create_timer(.2).timeout
	capture.clear_buffer()
	await create_timer(.12).timeout
	task.interact(world, Task.FIT_WHEEL)
	check(count(Sound.SEAT) == 1, "Missing handwheel lock")
	task.hit(world, wheel, Grid.KIND_MUSTARD)
	# Keep the isolated capture for regressions, and audition the same repair
	# with the actual nozzle and wall-hit players when balancing the mix.
	if spray:
		await create_timer(.48).timeout
		world._begin_spray_feel(world._local)
		world._update_spray_loop(world._local)
		await create_timer(.09).timeout
	for i in Task.Waterworks.COATS - 1:
		if spray:
			world._play_contact_accent(world.splat_sounds[i % world.splat_sounds.size()],
				wheel.global_position, 1.18, -8.)
		task.hit(world, wheel, Grid.KIND_MAYO)
		task.advance(.21, world)
		await create_timer(.24).timeout
	check(only_cue(), "Started before the fourth coat")
	if spray:
		world._play_contact_accent(world.splat_sounds[0], wheel.global_position, 1.18, -8.)
	task.hit(world, wheel, Grid.KIND_MAYO)
	check(fair.pending_mission == 0 and only_cue(Sound.START),
		"The last coat should start only the pump, with no extra surface cue")
	for child in sound.get_children():
		if child is AudioStreamPlayer3D and child.stream == Sound.START:
			check(child.global_position.is_equal_approx(wheel.global_position)
				and child.playing, "Motor did not start with the wheel")
	world.apply_texas_fair_state(fair.progress_state())
	task.hit(world, wheel, Grid.KIND_MAYO)
	check(only_cue(Sound.START), "Repeated state retriggered repair")
	if spray:
		await create_timer(.07).timeout
		world._end_spray_feel(world._local)
	await create_timer(.28 if spray else .35).timeout
	check(only_cue(Sound.START), "Unexpected sound during pump start")
	check(playing(Sound.PIPE) == 0, "Water jumped ahead of the pressure release")
	await create_timer(1.59).timeout
	check(playing(Sound.PIPE) == 1 and playing(Sound.WATER) == 0, "Valve should have only quiet pipe vibration")
	check(count(Sound.WAVE) == 0, "Splash before the stream hit the pool")
	await create_timer(1.44).timeout
	check(works._cascade._foam.visible and count(Sound.WAVE) == 1, "Missing impact or repeated splash")
	await create_timer(2.95).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var offset := .57 if spray else 0.
	var wheel_lock := rms(frames, .1, .57)
	var spin := rms(frames, 1.09 + offset, 1.41 + offset)
	var vent := rms(frames, 1.5 + offset, 1.99 + offset)
	var wave := rms(frames, 3.95 + offset, 5.38 + offset)
	var refill := rms(frames, 6.3 + offset, 7. + offset)
	print("SFX wheel, spin, vent, wave, refill RMS ", [wheel_lock, spin, vent, wave, refill])
	for value in [wheel_lock, spin, vent, wave, refill]:
		check(value > .0003, "Missing sound in bucket sequence")
	var steady := rms(frames, 3.1 + offset, 3.5 + offset)
	check(steady > .0003 and steady < .009, "Pipe hum should be quiet before the pool impact")
	check(refill < .009, "Bucket refill drowned out the valve")
	if spray:
		var nozzle := rms(frames, .7, 1.36)
		print("Nozzle with surface hits RMS ", nozzle, " pipe dB relative to spraying ", linear_to_db(refill / nozzle))
		check(nozzle > .01 and spin < nozzle and vent < nozzle,
			"Pump or vent masked the nozzle at normal range")
		check(refill < nozzle * .13 and wave < nozzle * .23, "Water is too loud beside the handwheel")
		save_mix(frames, "Spraying.wav")
	check(wave > refill, "Filling the bucket was louder than emptying it")
	var peak := 0.
	for frame in frames:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	check(peak < .99, "Clipped mission mix")
	if OS.get_cmdline_user_args().has("save") and not spray:
		save_mix(frames)
	check(only_cue(), "Finished one-shots left behind")
	if OS.get_cmdline_user_args().has("save"):
		await check_pool(wave)
	ear.global_position = task.to_global(Task.Props.DRAIN) + Vector3.UP * 2.
	await create_timer(.55).timeout
	check(playing(Sound.WATER) == 1 and playing(Sound.PIPE) == 0, "Completed circuit did not feed the main drain")
	ear.global_position += Vector3.UP * 80.
	await create_timer(.25).timeout
	check(playing(Sound.PIPE) == 0 and playing(Sound.WATER) == 0, "Distant flow still running")
	sector(0)
	check(not sound.is_processing() and sound._running == 0, "Water running outside district")
	ear.global_position = task.to_global(Task.Props.DRAIN) + Vector3.UP * 2.
	sector(1)
	await create_timer(.4).timeout
	check(playing(Sound.WATER) == 1 and only_cue(),
		"Reentry must resume water without a new success or startup")
	var tank := task.to_global(Vector3(Task.Waterworks.PUMP_X[0], 1.7, Sound.PUMP_Z))
	ear.global_position = tank + Vector3.BACK * (Sound.PUMP_RADIUS + .6)
	ear.look_at(tank)
	await create_timer(.55).timeout
	check(playing(Sound.PIPE) == 1 and playing(Sound.WATER) == 0, "Main tank should not sound like an open jet")
	if OS.get_cmdline_user_args().has("save"):
		capture.clear_buffer()
		await create_timer(3.15).timeout
		var resonance := capture.get_buffer(capture.get_frames_available())
		save_mix(resonance, "ByTank.wav")
		var level := rms(resonance, .12, 2.91)
		print("RMS beside main tank ", level)
		check(level > .0005 and level < .009, "Unbalanced tank resonance")
	sector(0)
	check(playing(Sound.PIPE) == 0 and playing(Sound.WATER) == 0, "Flow audible from shelter")
	apply(task.bits, -1, 1)
	check(only_cue(), "Shelter report duplicated the field cue")


func check_pool(at_wheel: float) -> void:
	var works := task._props._works
	sector(0)
	ear.global_position = works._water[Sound.BUCKET].to_global(Vector3(0., 1.7, 1.75))
	ear.look_at(works._pail.global_position)
	sector(1)
	capture.clear_buffer()
	await create_timer(.73).timeout
	check(works._inlet.visible and playing(Sound.WATER) == 1, "Missing bucket inlet")
	await create_timer(1.73).timeout
	check(not works._inlet.visible and playing(Sound.WATER) == 0 and count(Sound.WAVE) == 0,
		"Filling sound continued after the inlet closed")
	await create_timer(3.45).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	save_mix(frames, "ByPool.wav")
	var impact := rms(frames, 3.1, 4.54)
	print("RMS at wheel vs at pool ", at_wheel, " / ", impact)
	check(impact > at_wheel * 1.4, "Impact should be local to the pool")
	check(playing(Sound.WATER) == 1, "Inlet did not resume on refill")


func check_missions() -> void:
	sector(2)
	var powered := Task.VALVES | Task.OPEN | Task.BELL | Task.CLEAR
	apply(powered, -1, 1, true)
	ear.global_position = fair.points[1] + Vector3.BACK * 2.
	ear.look_at(fair.points[1])
	apply(powered, 1, 1)
	apply(powered, 1, 1)
	check(only_cue(Sound.START) and not sound.is_processing(),
		"Generator is a pending-only transition and must not start water")
	await create_timer(.88).timeout
	capture.clear_buffer()
	await create_timer(.4).timeout
	var spin := capture.get_buffer(capture.get_frames_available())
	check(rms(spin, 0., .36) > .002, "No motor after the generator objective")
	sector(0)
	apply(powered, -1, 3)
	sector(3)
	var ducks := powered | Task.DUCKS
	apply(ducks, -1, 3, true)
	apply(ducks, 2, 3)
	check(sound._feedback.playing and sound._feedback.stream == Sound.DONE
		and sound._feedback.bus == &"SFX" and count(Sound.START) == 0, "Radio retrieval feedback")
	sector(0)
	apply(ducks, -1, 7)
	sector(4)
	apply(ducks | Task.RADIO | (2 * Task.BAR), -1, 7, true)
	apply(ducks | Task.RADIO | (3 * Task.BAR), -1, 7)
	check(sound._feedback.playing and sound._feedback.stream == Sound.DONE, "Last transmission confirmation")
	sector(1)
	apply(0, -1, 0, true)
	ear.global_position = task.targets[0].global_position + task.targets[0].global_basis.z * 2.4
	ear.look_at(task.targets[0].global_position)
	await create_timer(.15).timeout
	capture.clear_buffer()
	apply(1)
	check(only_cue(Sound.VALVE), "Single branch should only release pressure")
	await create_timer(.72).timeout
	check(playing(Sound.PIPE) == 1 and playing(Sound.WATER) == 0 and count(Sound.START) == 0,
		"First handwheel should have only local pipe resonance")
	await create_timer(.95).timeout
	var branch := capture.get_buffer(capture.get_frames_available())
	check(rms(branch, .15, .42) > .005, "Silent branch release")
	if OS.get_cmdline_user_args().has("save"):
		save_mix(branch, "Branch.wav")
	check(only_cue(), "Orphaned branch sounds")
	world.muted = true
	apply(3)
	check(only_cue(), "Muted repair queued a sound")
	world.muted = false
	AudioServer.set_bus_mute(0, true)
	apply(7)
	check(only_cue(Sound.VALVE), "Expected a valve release")
	sector(0)
	await process_frame
	check(only_cue(), "Leaving the sector kept a playing valve")


func save_mix(frames: PackedVector2Array, file := "Waterworks.wav") -> void:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = int(AudioServer.get_mix_rate())
	wave.stereo = true
	var raw := PackedByteArray()
	raw.resize(frames.size() * 4)
	for i in frames.size():
		raw.encode_s16(i * 4, roundi(clampf(frames[i].x, -1., 1.) * 32767.))
		raw.encode_s16(i * 4 + 2, roundi(clampf(frames[i].y, -1., 1.) * 32767.))
	wave.data = raw
	var folder := ProjectSettings.globalize_path("res://../outputs/TexasSound")
	DirAccess.make_dir_recursive_absolute(folder)
	check(wave.save_to_wav(folder.path_join(file)) == OK, "Saving preview failed")


func run() -> void:
	root.audio_listener_enable_3d = true
	world = preload("res://stage_3_texas_fair.tscn").instantiate()
	world.muted = true
	world.debug_set_input(Vector2.ZERO, false, false)
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	await physics_frame
	world.set_physics_process(false)
	world.set_process(false)
	world._local.player.set_physics_process(false)
	fair = world._texas_fair
	task = fair.objectives
	sound = task._audio
	world.muted = false
	AudioServer.set_bus_mute(0, true)
	root.add_child(ear)
	ear.make_current()
	var bus := AudioServer.get_bus_index(&"SFX")
	var slot := AudioServer.get_bus_effect_count(bus)
	capture.buffer_length = 10.
	AudioServer.add_bus_effect(bus, capture)
	for clip in [Sound.PIPE, Sound.WATER]:
		check(clip.loop_mode == AudioStreamWAV.LOOP_FORWARD and clip.loop_end > 0,
			"Missing loop in " + clip.resource_path)
	await check_water()
	await check_missions()
	AudioServer.remove_bus_effect(bus, slot)
	world.queue_free()
	ear.queue_free()
	await process_frame
	for issue in errors:
		push_error(issue)
	if errors.is_empty():
		print("TEXAS_MISSION_AUDIO_OK")
	quit(int(not errors.is_empty()))
