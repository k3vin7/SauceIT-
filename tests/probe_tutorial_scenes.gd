extends SceneTree

# Which scenes run the opening sequence, and which do not.
#
# The scale-comparison scenes embed `main.tscn` to get a real street and a real
# player to measure against. That also brought the tutorial with them: run either
# `.command` and the rushers charged the body being measured, the doctor talked
# over the stopwatch, and the floor got painted by something the measurement knew
# nothing about.
#
# **This file deliberately does not touch `MayoTutorial.disabled`.** That flag is
# process-wide and is what the headless probes use; if this file set it, it would
# prove nothing about what happens when somebody double-clicks the `.command`.
# What is under test is the per-world switch stored in the scene file, so the
# scenes are loaded exactly as the `.command` loads them.
#
# What is checked here:
#   * neither scale scene builds a tutorial, and neither grows one over time
#   * no bodies, no captions, no training yard and no tutorial spill in those scenes
#   * the scale test's own fixtures still exist: the player, the dummies, the
#     stopwatch and the reset
#   * and only `tutorial_world.tscn` starts the sequence; `main.tscn` is now the
#     preserved festival combat stage used by legacy development harnesses
#   * in the real app, the title's button opens it, leaving early is not saved as
#     graduating, and closing the certificate saves and returns to the title

const SCALE_SCENES := [
	["res://test_scale_227.tscn", 2.27],
	["res://test_scale_180.tscn", 1.80],
]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _wait(frames: int) -> void:
	for _f in frames:
		await process_frame
		await physics_frame


func _run() -> void:
	# The process-wide switch must be off for this whole file, or the scale scenes
	# would be quiet for the wrong reason and `main.tscn` below would not start.
	_check(not MayoTutorial.disabled,
		"this probe must run with the process-wide switch off or it tests nothing")

	for entry in SCALE_SCENES:
		var path: String = entry[0]
		var expected_scale: float = entry[1]
		var packed := load(path) as PackedScene
		_check(packed != null, "%s did not load" % path)
		if packed == null:
			continue
		var scene := packed.instantiate() as ScaleTestBase
		root.add_child(scene)
		await process_frame
		await physics_frame
		# Long enough that the sequence would have introduced itself and placed
		# its opening roster had it been running at all.
		await _wait(420)

		var game = scene.game
		_check(game != null, "%s has no embedded game" % path)
		if game == null:
			continue
		var run_tutorial = game.tutorial()
		print("%s: scale %.2f, tutorial=%s, enemies=%d, player=%s, dummies=%d" % [
			path, expected_scale, str(run_tutorial),
			game.enemy_count(),
			str(scene.player != null and is_instance_valid(scene.player)),
			scene.get_node("EnemyDummies").get_child_count()
				if scene.has_node("EnemyDummies") else -1])

		# --- nothing of the sequence is here ---------------------------------
		_check(run_tutorial == null,
			"%s built a tutorial despite the scene switching it off" % path)
		_check(not game.tutorial_enabled,
			"%s did not carry the scene's tutorial_enabled override" % path)
		# No bodies of its own, and no captions or yard to go with them. The
		# scale scenes place their own dummies; what must not appear is the
		# sequence's roster, which would be walking at the body being measured.
		_check(game.enemy_count() == 0,
			"%s has %d enemies: the sequence placed its roster" % [
				path, game.enemy_count()])
		_check(game.tutorial_spawned().is_empty(),
			"%s recorded tutorial spawns" % path)
		_check(game.get_node_or_null("Tutorial") == null,
			"%s still has a Tutorial node" % path)
		_check(game.get_node_or_null("TutorialCourse") == null,
			"%s has the training yard blocking its measurements" % path)
		# And nothing painted the road behind the measurement's back. The scale
		# scenes never fire, so any thickness at all here came from the spill.
		var painted: int = game._floor.grid.painted_cell_count()
		_check(painted == 0,
			"%s has %d painted floor cells: something spilled sauce in it" % [
				path, painted])

		# --- and the measurement's own fixtures are untouched ----------------
		_check(scene.player != null and is_instance_valid(scene.player),
			"%s lost its player" % path)
		_check(is_equal_approx(scene.map_scale, expected_scale),
			"%s came up at scale %.2f rather than %.2f" % [
				path, scene.map_scale, expected_scale])
		_check(scene.has_node("EnemyDummies")
			and scene.get_node("EnemyDummies").get_child_count() > 0,
			"%s built no enemy dummies" % path)
		_check(scene.has_node("HUD/Stopwatch"), "%s lost its stopwatch" % path)
		# The reset is the one behaviour worth exercising rather than looking at:
		# it is what a person uses between runs.
		scene.player.global_position += Vector3(3.0, 0.0, 3.0)
		await physics_frame
		var moved_to: Vector3 = scene.player.global_position
		scene.reset_to_spawn()
		await physics_frame
		print("  reset: %.1v -> %.1v" % [moved_to, scene.player.global_position])
		_check(moved_to.distance_to(scene.player.global_position) > 1.0,
			"%s: reset did not put the player back" % path)

		scene.free()
		await process_frame

	# --- and the dedicated tutorial scene still runs it -------------------
	var world = load("res://tutorial_world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await physics_frame
	world.set_process_unhandled_input(false)
	var tutorial: MayoTutorial = world.tutorial()
	_check(world.tutorial_enabled, "tutorial_world.tscn has the sequence switched off")
	_check(tutorial != null, "tutorial_world.tscn built no tutorial")
	if tutorial != null:
		await _wait(180)
		_check(tutorial.stage == MayoTutorial.Stage.WALK, "the tutorial did not start by itself")
		_check(tutorial.marker_position() != Vector3.INF, "the doctor has no marker")
		_check(world.has_node("TutorialCourse"), "tutorial has no training yard")
		_check(world.has_node("TutorialSauceStation"), "tutorial has no starting station")
		_check(world.enemy_count() == 0, "enemies appeared before sauce pickup")
		_check(not tutorial.has_bottle(1), "the tutorial started with a bottle")
	world.free()
	await process_frame

	await _check_app_route()
	_finish()


## The way in and out, through the shipped `app.tscn`. The lessons themselves are
## `probe_tutorial.gd`'s business, so this one is moved straight to the last yard.
func _check_app_route() -> void:
	var save := "user://probe_tutorial_route_%d.cfg" % Time.get_ticks_usec()
	var app = load("res://app.tscn").instantiate()
	app.save_path_override = save
	root.add_child(app)
	await _wait(2)

	var world = await _open_from_title(app)
	if world != null:
		await _press(KEY_ESCAPE)
		_check(paused, "Esc did not pause the tutorial")
		await _press(KEY_ESCAPE)
		_check(not paused, "a second Esc did not resume the tutorial")
		app._open_pause()
		_button(app._pause_layer, "타이틀로").pressed.emit()
		await _wait(2)
		_check(app.flow == SauceApp.Flow.TITLE, "the pause menu did not leave the tutorial")
		_check(not _graduated(save), "leaving early was saved as graduating")

	world = await _open_from_title(app)
	if world != null:
		var tutorial: MayoTutorial = world.tutorial()
		tutorial._enter(MayoTutorial.Stage.OUTRO)
		world._player.global_position = Vector3(TutorialCourse.EXIT_DOOR.x, 1.28, TutorialCourse.FINISH_Z - 0.5)
		await _wait(90)
		_check(tutorial.certificate_open, "the exit door gave no certificate")
		_check(app.flow == SauceApp.Flow.TUTORIAL and not _graduated(save),
			"the tutorial ended before its certificate was read")
		await _press(KEY_SPACE)
		await _wait(2)
		_check(app.flow == SauceApp.Flow.TITLE, "closing the certificate did not return to the title")
		_check(_graduated(save), "graduating was not saved")
		_check(_button(app, "튜토리얼") != null, "the title cannot replay the tutorial")
	app.free()
	DirAccess.remove_absolute(save)
	await process_frame


func _open_from_title(app: Node) -> Node:
	var start := _button(app, "튜토리얼")
	_check(start != null, "the title has no tutorial button")
	if start == null:
		return null
	start.pressed.emit()
	await _wait(60)
	var world: Node = app.current_space
	_check(app.flow == SauceApp.Flow.TUTORIAL and world != null and world.tutorial() != null,
		"the title's button did not open the tutorial")
	return world


func _button(node: Node, text: String) -> Button:
	for child in node.find_children("*", "Button", true, false):
		if (child as Button).text == text:
			return child
	return null


func _press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event)
		await _wait(1)


func _graduated(save: String) -> bool:
	var store := SauceSaveStore.new(save)
	store.load_data()
	return store.tutorial_completed


func _finish() -> void:
	if failures.is_empty():
		print("MAYO_TUTORIAL_SCENES_OK")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)
