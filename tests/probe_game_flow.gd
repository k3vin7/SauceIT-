extends SceneTree

var failures: Array[String] = []
var test_save := "user://probe_game_flow_%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _frames(count: int) -> void:
	for _index in count:
		await process_frame
		await physics_frame


func _find_button(node: Node, text: String) -> Button:
	for child in node.find_children("*", "Button", true, false):
		var button := child as Button
		if button != null and button.text == text:
			return button
	return null


func _run() -> void:
	# A file of its own: the player's real progress file is never touched.
	var store := SauceSaveStore.new(test_save)
	store.load_data()
	_check(not store.tutorial_completed, "a missing save did not default to tutorial incomplete")
	_check(is_equal_approx(store.master_volume, 0.8), "default volume changed")
	_check(store.save_options(0.37, 0.14) == OK, "test options could not be saved")
	var reloaded := SauceSaveStore.new(test_save)
	reloaded.load_data()
	_check(not reloaded.tutorial_completed, "saving options incorrectly completed the tutorial")
	_check(is_equal_approx(reloaded.master_volume, 0.37), "volume did not persist")
	_check(is_equal_approx(reloaded.mouse_sensitivity, 0.14), "sensitivity did not persist")
	_check(reloaded.save_progress_complete() == OK, "tutorial completion could not be saved")
	var completed := SauceSaveStore.new(test_save)
	completed.load_data()
	_check(completed.tutorial_completed, "tutorial completion did not persist")

	_check(StageRegistry.available_ids() == ["stage_1", "stage_2", "stage_3"],
		"stage list does not expose exactly the three implemented stages")
	_check(StageRegistry.scene_path("stage_3") == "res://stage_3_texas_fair.tscn",
		"stage 3 registry path is wrong")
	_check(StageRegistry.scene_path("stage_2") == "res://stage_2_tomatina.tscn",
		"stage 2 registry path is wrong")
	_check(StageRegistry.scene_path("stage_1") == "res://stage_1_festival.tscn",
		"stage 1 registry path is wrong")

	var tutorial = load("res://tutorial_world.tscn").instantiate()
	root.add_child(tutorial)
	await _frames(2)
	_check(tutorial.map_kind == tutorial.MapKind.TUTORIAL_RECTANGLE,
		"tutorial scene did not select the rectangle map")
	_check(tutorial.tutorial() != null, "tutorial scene did not build progression")
	_check(tutorial.has_node("TutorialCourse"), "tutorial course was not built")
	_check(tutorial.refill_stations().size() == TutorialCourse.STATIONS.size(),
		"tutorial does not have its sauce stations")
	_check(TutorialCourse.yard_at(tutorial.spawn_position_for(0)) == TutorialCourse.Yard.WARMUP,
		"tutorial does not spawn in its first yard")
	tutorial.free()
	await process_frame

	var stage = load("res://stage_1_festival.tscn").instantiate()
	root.add_child(stage)
	await _frames(2)
	_check(not stage.tutorial_enabled and stage.tutorial() == null,
		"festival stage still runs tutorial progression")
	_check(stage.stage_mode, "festival scene is not registered as a combat stage")
	_check(stage.enemy_count() > 0, "festival stage has no target enemies")
	_check(stage._local != null and stage._local.sauce > 0.99,
		"festival stage inherited the tutorial's empty bottle")
	_check(stage._stage_roster_initialized, "stage clear armed before/without enemy initialization")
	stage.free()
	await process_frame

	# Seat allocation keeps existing seats and fills the lowest released one.
	var net := MayoNet.new()
	root.add_child(net)
	net._slots = {1: 0, 20: 1, 30: 3}
	_check(net._free_slot() == 2, "released lobby seat was not reused")
	net.lobby_flow = true
	net.session_phase = MayoNet.SessionPhase.TRUCK
	net._lobby_ready = {1: true, 20: true, 30: true}
	_check(net.all_lobby_ready(), "ready barrier rejected an initialized roster")
	net._lobby_ready.erase(20)
	_check(not net.all_lobby_ready(), "ready barrier allowed an uninitialized participant")
	_check(not net.request_stage_start(), "offline/client context was allowed to start a room")
	net.free()

	var app_scene := load("res://app.tscn") as PackedScene
	_check(app_scene != null, "app entry scene does not load")
	if app_scene != null:
		# The way through the tutorial and back is `probe_tutorial_scenes.gd`'s.
		var app_save := "user://probe_game_flow_app_%d.cfg" % Time.get_ticks_usec()
		var app = app_scene.instantiate()
		app.save_path_override = app_save
		root.add_child(app)
		await _frames(2)
		_check(app.flow == SauceApp.Flow.TITLE, "app did not begin at title")
		for text in ["혼자하기", "같이하기", "튜토리얼", "환경 설정", "종료"]:
			_check(_find_button(app, text) != null, "the title has no %s button" % text)
		_find_button(app, "혼자하기").pressed.emit()
		await _frames(2)
		_check(app.flow == SauceApp.Flow.OFFICE and app.current_space is OfficeLobby,
			"playing alone did not open the office")
		_check(app._character_layer != null and app.current_space.input_locked,
			"a player could walk the office before picking a character")
		app._on_character_chosen(0)
		await _frames(2)
		_check(app._character_layer == null and not app.current_space.input_locked,
			"picking a character did not let the player into the office")
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		app._unhandled_input(cancel)
		_check(app._options_layer != null
			and app._pause_layer != null
			and not app._pause_layer.visible,
			"ESC did not open options directly over a hidden gameplay pause")
		app._volume_slider.value = 0.23
		app._bgm_slider.value = 0.45
		app._sfx_slider.value = 0.67
		var resolution_draft := app.save_store.game_options._controls["resolution"] as OptionButton
		resolution_draft.select(2)
		app._unhandled_input(cancel)
		_check(app._options_layer == null and app._pause_layer == null,
			"second ESC did not close options and resume gameplay")
		_check(not paused, "closing ESC options left the scene tree paused")
		var audio_save := SauceSaveStore.new(app_save)
		audio_save.load_data()
		_check(is_equal_approx(audio_save.master_volume, 0.23)
			and is_equal_approx(audio_save.bgm_volume, 0.45)
			and is_equal_approx(audio_save.sfx_volume, 0.67),
			"closing options with ESC did not save audio changes")
		_check(int(audio_save.game_options.settings.resolution) == 0,
			"closing options with ESC committed an unconfirmed graphics change")
		app._open_pause()
		_check(app._pause_layer != null and paused,
			"the pause menu did not open and stop the office")
		app._open_options()
		_check(app._options_layer != null,
			"options did not open on top of the pause menu")
		app._close_options()
		_check(app._mouse_should_be_visible(),
			"closing pause-menu options would capture the cursor behind the pause menu")
		app._close_pause()
		_check(not app._mouse_should_be_visible(),
			"closing the pause menu did not restore gameplay cursor capture")
		app._open_pause()
		_find_button(app._pause_layer, "타이틀로").pressed.emit()
		await _frames(2)
		_check(app.flow == SauceApp.Flow.TITLE and app.current_space == null and not paused,
			"the pause menu did not lead back to the title")
		app.free()
		DirAccess.remove_absolute(app_save)

	DirAccess.remove_absolute(test_save)
	if failures.is_empty():
		print("SAUCE_GAME_FLOW_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
