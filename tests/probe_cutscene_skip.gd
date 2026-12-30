extends SceneTree
## Exercise app input dispatch with actual Tomatina film controllers. Only the
## simulation clock advances manually, no system keyboard or pointer events.
const Briefing := preload("res://scripts/tomatina_plaza_briefing.gd")
const Districts := preload("res://scripts/tomatina_sectors.gd")
const Skip := preload("res://scripts/cutscene_skip.gd")
var view := SubViewport.new()
var app: SauceApp
var world
var issues: Array[String] = []
var finished: Array[StringName] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		issues.append(message)


func _key(key: Key, down: bool, repeated := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	event.echo = repeated
	view.push_input(event)


func _hold(film: StringName, key: Key) -> void:
	app._process(0.)
	_check(app._active_film() == film and app._hint_film == film, "Wrong film ID for " + film)
	if app._intro_hint_layer == null:
		_check(false, "No hint for " + film)
		return
	var hint: Skip = app._intro_hint_layer.get_node("HoldToSkip")
	var before := finished.size()
	app._on_intro_skipped(app._active_transition + 1, film)
	app._on_intro_skipped(app._active_transition, &"obsolete")
	_key(key, true, true)
	hint._process(2.4)
	_check(hint._seconds == 0. and app._active_film() == film, "Echo skipped " + film)
	_key(key, true)
	hint._process(.96)
	_key(key, true, true)
	hint._process(1.03)
	_check(hint._seconds > 1.98 and app._active_film() == film and not paused, "Early skip or pause in " + film)
	_key(key, false)
	_check(hint._seconds == 0. and finished.size() == before, "Cancelled hold advanced " + film)
	_key(key, true)
	hint._process(1.)
	hint._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	hint._process(1.1)
	_check(hint._seconds == 0. and app._active_film() == film, "Blur kept a hold in " + film)
	_key(key, false)
	_key(key, true)
	hint._process(2.)
	_key(key, false)
	_check(finished.size() == before + 1 and finished.back() == film and app._active_film() != film,
		"Did not finish exactly one film " + film)
	app._process(0.)
	_check(app._intro_hint_layer == null and app._options_layer == null, "HUD or pause remained after " + film)


func _run() -> void:
	view.own_world_3d = true
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	app = preload("res://app.tscn").instantiate()
	var file := "res://tmp/film_%d.cfg" % Time.get_ticks_usec()
	app.save_path_override = file
	view.add_child(app)
	await process_frame
	app._clear_all_ui()
	app.session.lobby_flow = true
	app.session.session_phase = MayoNet.SessionPhase.STAGE
	app.session.intro_skipped.connect(func(_id: int, film: StringName): finished.append(film))
	world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	app.current_space = world
	app.add_child(world)
	await process_frame
	world.set_physics_process(false)
	world.set_process(false)
	world.set_gameplay_input_enabled(false)
	await world.prepare_stage_intro()
	app.flow = SauceApp.Flow.LOADING
	app._on_play_authorized(app._active_transition)
	_hold(&"intro", KEY_ESCAPE)
	_check(world.gameplay_input_enabled() and world.tomatina_supply_intro_pending(), "Cold open did not restore control")
	await process_frame
	world.receive_tomatina_supply_intro(-1, TomatinaMap.at_cell(Vector2(29.25, 222.25)) + Vector3.UP)
	var supply = world._tomatina_supply_intro
	supply.set_process(false)
	supply._advance.mark_text_complete()
	await process_frame
	app._process(0.)
	_key(KEY_E, true)
	_check(supply._advance_votes.is_empty(), "Hold started by changing page")
	_key(KEY_E, false)
	_check(supply._advance_votes.size() == 1 and supply.active, "Short E did not advance just the visible page")
	_hold(&"supply", KEY_E)
	_check(world._camera.current and not supply.active and world._hud_layer.visible, "Supply camera remained")
	await process_frame
	var sectors := Districts.new()
	world._tomatina_sectors = sectors
	sectors.world = world
	world.add_child(sectors)
	var plaza := Briefing.new()
	sectors.briefing = plaza
	sectors.add_child(plaza)
	plaza.begin(world)
	plaza.finished.connect(func(): sectors.briefing = null)
	_hold(&"plaza", KEY_SPACE)
	_check(world._camera.current and world._hud_layer.visible, "Briefing did not restore camera")
	world._tomatina_sectors = null
	sectors.queue_free()
	await process_frame
	world._boss_entrance.start(world._boss_entrance.spawn_point())
	_hold(&"boss", KEY_ENTER)
	_check(not world._local.player.frozen and world._hud_layer.visible, "Boss film left the player frozen")
	world._truck_arrival.start(world._truck_arrival.final_at)
	_hold(&"truck", KEY_KP_ENTER)
	_check(world._truck_arrival.arrived and not world._local.player.frozen, "Fire engine did not arrive")
	world._truck_arrival.start_escape()
	_hold(&"escape", KEY_ESCAPE)
	_check(world._truck_arrival.escape_finished and world._truck_results_ready, "No results after escape")
	print("Held to skip ", finished)
	view.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for issue in issues:
		push_error(issue)
	if issues.is_empty():
		print("CUTSCENE_SKIP_OK")
	quit(int(not issues.is_empty()))
