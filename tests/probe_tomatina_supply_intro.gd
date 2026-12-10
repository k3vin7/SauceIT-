extends SceneTree

## 토마토 보급 안내 컷신(`tomatina_supply_intro.gd`): E를 누르고 있지 않아도, 장마다 한 번씩만
## 누르면 끊김 없이 끝난다. 말줄임표를 기다리는 장도 바로 넘어가고, 안 누르면 예전 길이 그대로다.
const Intro := preload("res://scripts/tomatina_supply_intro.gd")
const STEP := 1.0 / 60.0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	await process_frame
	world._stage_input_enabled = true

	var untouched := await _play(world, false)
	_check(absf(untouched.seconds - (Intro.RETURN_START + Intro.RETURN_DURATION)) < 0.2,
		"left alone it ran %.2f s, not %.2f" % [untouched.seconds, Intro.RETURN_START + Intro.RETURN_DURATION])
	_check(untouched.pages == [0, 1, 2, 3, 4, 5, 6], "left alone it showed pages %s" % [untouched.pages])

	var skipped := await _play(world, true)
	_check(skipped.pages == [0, 1, 2, 3, 4, 5, 6], "skipping showed pages %s" % [skipped.pages])
	_check(skipped.seconds < 3.0, "skipping still took %.2f s" % skipped.seconds)
	for page: int in skipped.held:
		_check(skipped.held[page] < 0.6, "page %s held for %.2f s" % [Intro.Page.keys()[page], skipped.held[page]])
	_check(not world.tomatina_supply_intro_active(), "the cutscene did not end")
	print("supply intro: %.2f s untouched, %.2f s skipped, pages held %s" % [untouched.seconds, skipped.seconds, skipped.held])

	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_SUPPLY_INTRO_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


## Plays it on its own clock: how long it ran, the pages in order, and how long each was up.
## With `pressing`, E is tapped as soon as a page takes it.
func _play(world, pressing: bool) -> Dictionary:
	var intro := Intro.new()
	intro.world = world
	world.add_child(intro)
	world._tomatina_supply_intro = intro
	intro.begin(-1, TomatinaMap.at_cell(Vector2(29.25, 222.25)) + Vector3.UP)
	intro.set_process(false)
	_check(intro.active, "the cutscene did not begin")
	var seconds := 0.0
	var pages: Array[int] = []
	var held := {}
	while intro.active and seconds < 40.0:
		# The dialogue's fade-in runs on the tree's clock; match it to this one.
		if is_instance_valid(intro._radio._reveal) and intro._radio._reveal.is_valid():
			intro._radio._reveal.pause()
			intro._radio._reveal.custom_step(STEP)
		if not pages.has(intro._page):
			pages.push_back(intro._page)
		held[intro._page] = float(held.get(intro._page, 0.0)) + STEP
		if pressing and intro._advance.can_advance():
			var key := InputEventKey.new()
			key.physical_keycode = KEY_E
			key.pressed = true
			intro._advance._input(key)
		intro._process(STEP)
		seconds += STEP
		await process_frame
	intro.queue_free()
	await process_frame
	return {"seconds": seconds, "pages": pages, "held": held}
