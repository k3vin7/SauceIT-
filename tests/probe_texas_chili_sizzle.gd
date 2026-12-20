extends SceneTree

## Read the in-game SFX bus before the muted master. No microphone or speakers.
const Boil := preload("res://scripts/texas_chili_boil.gd")
const Chili := preload("res://scripts/texas_chili.gd")
var recorder := AudioEffectCapture.new()
var ear := Camera3D.new()


func _initialize() -> void:
	call_deferred("run")


func level(distance: float) -> float:
	ear.global_position = Vector3(0, 1.6, distance)
	await create_timer(.14).timeout
	recorder.clear_buffer()
	await create_timer(.24).timeout
	var n := recorder.get_frames_available()
	if n == 0:
		return -1.
	var energy := 0.
	for point in recorder.get_buffer(n):
		energy += point.length_squared()
	return sqrt(energy / n)


func run() -> void:
	AudioServer.set_bus_mute(0, true)
	var bus := AudioServer.get_bus_index("SFX")
	var effect := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, recorder)
	root.audio_listener_enable_3d = true
	root.add_child(ear)
	ear.make_current()
	var piece := Chili.PAYLOAD.instantiate()
	root.add_child(piece)
	var boil := Boil.new()
	root.add_child(boil)
	ear.global_position = Vector3(0, 1.6, 12.)
	boil.start(piece, Vector3.ZERO, 0.)
	var outside := await level(12.)
	var near := await level(1.)
	var mid := await level(5.)
	var gone := await level(9.)
	var back := await level(1.)
	print("Chili sizzle RMS at 12, 1, 5, 9, 1 m ", [outside, near, mid, gone, back])
	var ok := near > mid and mid > .0001 and back > mid and is_zero_approx(outside) and is_zero_approx(gone)
	await create_timer(1.25).timeout
	ok = ok and not boil.sizzle.playing
	AudioServer.remove_bus_effect(bus, effect)
	boil.queue_free()
	piece.queue_free()
	ear.queue_free()
	await create_timer(.14).timeout
	quit(0 if ok else 1)
