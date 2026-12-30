extends SceneTree
## Exercise the HUD's target and the interact action in the streamed stage.
## Do not drive the keyboard, mouse, or a player's desktop.
const Fair := preload("res://scripts/texas_fair.gd")
const Hall := Fair.FAIR_REFUGE
const FacilityHud := preload("res://scripts/texas_refuge_labels.gd")
const Doors := Fair.SECTORS
const Task := Fair.Objectives
const Board := preload("res://scripts/texas_mission_board.gd")
const Atlas := preload("res://scripts/texas_mission_atlas.gd")
const Baker := preload("res://tools/bake_texas_mission_board.gd")
const Paving := preload("res://scripts/texas_fair_paving.gd")
const Language := preload("res://scripts/i18n/language.gd")
const Y := MayoPlayer.CAPSULE_HEIGHT * .5 + .04
# Away from the pins. The wheel visually covers part of the stadium.
const MAP_SITES := [Vector3(-138, 0, 134), Vector3(-92, 0, 10),
	Vector3(100, 30, 87), Vector3(128, 0, -5)]

var world
var fair: Fair
var player: MayoPlayer
var errors: Array[String] = []
var checks := 0
var stations := 0


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors.append(message + " @ " + str(player.global_position))


func _face(place: Vector3, point: Vector3) -> Dictionary:
	place.y = Y
	player.global_position = place
	var delta := point - place
	world._local.aim_yaw = atan2(-delta.x, -delta.z)
	world._local.aim_pitch = -.18
	return world.texas_fair_context()


func _use() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	world._unhandled_input(event)


func _clear(place: Vector3) -> bool:
	place.y = Y
	return not player.test_move(Transform3D(Basis.IDENTITY, place), Vector3.ZERO, null, .001, true)


## Route a virtual click through the viewport so a transparent overlay,
## bad scaling or a misplaced button cannot silently break the map.
func _click(control: Control) -> void:
	_click_at(control.get_global_rect().get_center())


func _click_at(pos: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)


func _tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _aim_at_board(point: Vector3, expected: int) -> void:
	var aim: Vector3 = world.player_eye_position(world._local).direction_to(point)
	world.debug_set_aim(rad_to_deg(atan2(-aim.x, -aim.z)), rad_to_deg(asin(aim.y)))
	var target: Dictionary = world.texas_fair_context()
	_check(target.get("kind") == "fair_board" and target.id == expected,
		"Aiming at %s selected %s instead of %d" % [point, target, expected])
	if target.get("kind") == "fair_board":
		_tap(KEY_E)
		var board: Control = world._fair_board
		_check(is_instance_valid(board) and board.visible and board.selected == maxi(1, expected),
			"Wrong first page at " + str(point))
		world._close_fair_board()


## Independently check the projection against the current game markers. A
## street/target edit without an atlas rebuild must fail this probe.
func _project(at: Vector3) -> Vector2:
	var offset := (at - Atlas.FOCUS).rotated(Vector3.RIGHT, deg_to_rad(Atlas.PITCH))
	return Board.Chart.SIZE * .5 + Vector2(offset.x, -offset.y) * Board.Chart.SIZE.x / Atlas.WIDTH


func _check_projection(uv: PackedVector2Array, xz: PackedVector2Array, name: String,
		height := 0., target := Vector3.INF) -> void:
	if uv.size() != xz.size() + int(target.is_finite()):
		_check(false, "Stale map point count for " + name)
		return
	for j in uv.size():
		var at := target if j == xz.size() else Vector3(xz[j].x, height, xz[j].y)
		_check((uv[j] * Board.Chart.SIZE).distance_to(_project(at)) < .25, "%s missed %s" % [name, at])


func _check_wheel(map: Atlas) -> void:
	# The rim spans several metres between vertices. Test across the
	# spokes and check the visible stands just above them as well.
	for x in range(82, 119):
		for y in [19., 27., 35.]:
			var uv := _project(Vector3(x, y, 87)) / Board.Chart.SIZE
			_check(map.sector_at(uv) == 3, "Midway wheel hit the stadium at %s" % uv)
		var stands := _project(Vector3(x, 0, -25)) / Board.Chart.SIZE
		_check(map.sector_at(stands) == 4, "Wheel blocked stadium seats at %s" % stands)


func _map_clicks(board: Board) -> void:
	var chart := board.chart
	var map := chart.atlas
	var print_map := load(Atlas.PRINT_PATH) as Atlas
	var current := Baker.source_versions()
	_check(not current.is_empty(), "Cannot verify Texas map sources")
	for atlas: Atlas in [map, print_map]:
		var changed := Baker.stale_sources(atlas, current)
		_check(changed.is_empty(), "Outdated %s (%s). Rebuild both maps with ./tools/Invoke-GodotCheck.ps1 -Render -Script res://tools/bake_texas_mission_board.gd -ScriptArgs save" %
			[atlas.resource_path.get_file(), ", ".join(changed.slice(0, 5))])
	_check(map.map.get_size().aspect() == chart.size.aspect() and map.pins == print_map.pins
		and map.water_main == print_map.water_main and map.valve_taps == print_map.valve_taps
		and map.districts == print_map.districts and map.skylines == print_map.skylines
		and map.hub == print_map.hub and map.entrance == print_map.entrance
		and map.photos.size() == 4 and print_map.photos.is_empty(), "Texas board resources out of sync")
	var works := fair._details.get_node("EsplanadeDetails") as Task.Waterworks
	_check(map.valve_taps.size() == Task.VALVE_COUNT and map.water_main.size() == works.pipeline().size(),
		"The water main or one of its five taps is missing")
	for i in map.valve_taps.size():
		_check((map.valve_taps[i] * chart.size).distance_to(_project(works._junction(i))) < .25
			and map.water_main.has(map.valve_taps[i]) and map.sector_at(map.valve_taps[i]) == 1,
			"Outdated water pipe marker %d" % i)
	_check((map.hub * chart.size).distance_to(_project(Fair.REFUGE_INTERIOR.get_center())) < 1., "Shelter moved")
	var arch := fair.art.get_node("FoodStreetArch") as Node3D
	var gate := arch.to_global(Vector3(0, 0, arch.entrance_z))
	_check((map.entrance * chart.size).distance_to(_project(gate)) < .25, "Map missed the entrance arch")
	var page := Rect2(Vector2.ZERO, chart.size).grow(-8.)
	for at in [gate, fair.spawn_position(0), fair.art.get_node("BigTexCrown").global_position]:
		_check(page.has_point(_project(at)), "Map cropped the approach at " + str(at))
		_check(map.sector_at(_project(at) / chart.size) == 0, "Entrance picked a mission at " + str(at))
	_check_wheel(map)
	var transform := chart.get_global_transform()
	for i in 4:
		var target: Vector3 = fair.points[Fair.EXTRACTION if i == 3 else i]
		var road := chart.route(i)
		_check(chart.pin(i).distance_to(_project(target)) < 1. and
			road.get_point_position(road.point_count - 1).distance_to(chart.pin(i)) < 1., "Map target %d moved" % i)
		_check(road.get_point_position(0).distance_to(_project(Doors.DOORS[i + 1])) < 1., "Map door %d moved" % i)
		var street := fair._streets.get_child(i + 1)
		_check_projection(map.districts[i], Fair.GARDEN_FENCE.playable_outline(i + 1), "perimeter %d" % i)
		_check_projection(map.routes[i], street.paved_outbound, "street %d" % i, Paving.COURT_HEIGHT, target)
		if i < Fair.MISSION_COUNT:
			_check_projection(map.shortcuts[i], street.paved_shortcut, "return %d" % i, Paving.COURT_HEIGHT, target)
			var shutter := fair._shortcuts.get_child(i) as Node3D
			var back := chart._returns[i]
			var lock_at := _project(shutter.global_position)
			_check(back.get_closest_point(lock_at).distance_to(lock_at) < 1., "Return misses gate %d" % i)
		else:
			var lock_at := _project(fair._gate.global_position)
			_check(road.get_closest_point(lock_at).distance_to(lock_at) < 1., "Route missed stadium tunnel")
			_check(map.shortcuts[i].is_empty(), "Unexpected stadium shortcut")
		board.select((i + 1) % 4 + 1)
		_click_at(transform * (chart.pin(i) - Vector2(0, 35)))
		_check(board.selected == i + 1, "Cannot select pin %d" % i)
		board.select((i + 1) % 4 + 1)
		_click_at(transform * _project(MAP_SITES[i]))
		_check(board.selected == i + 1, "Cannot select landmark %d" % i)
		board.select((i + 1) % 4 + 1)
		_click(board.zones[i])
		_check(board.selected == i + 1, "Cannot select sector label %d" % i)
	board.select(1)
	_click_at(transform * (map.hub * chart.size))
	_check(board.selected == 1 and fair.tracked_sector == 0, "Shelter clicked through to a mission")


## Apply the same state packets as the game while the player keeps the
## desk open. Inspect the actual HUD and check marks, not just the model.
func _live_objectives(board: Board) -> void:
	var initial := fair.progress_state()
	var pen := Task.OPEN | Task.BELL
	var one_duck := 1 << (Task.VALVE_COUNT + 1)
	var two_ducks := one_duck | (one_duck << 1)
	# The pig's order: hot dog and coleslaw. Then one plate, then both.
	var ordered := (1 << Task.MENU_SHIFT) | (5 << (Task.MENU_SHIFT + 4))
	var half_fed := ordered | (2 << Task.PLATE_SHIFT)
	var fed := half_fed | (1 << (Task.PLATE_SHIFT + 2))
	# The hen's chicks: asked for, one home and one on its way, all home.
	var asked := Task.TALKED | (1 << Task.SPOT_SHIFT) | (4 << (Task.SPOT_SHIFT + 3)) | (7 << (Task.SPOT_SHIFT + 6))
	var led := Task.with_chick(Task.with_chick(asked, 0, Task.CHICK_HOME), 1, 1)
	var home := asked
	for chick in 3:
		home = Task.with_chick(home, chick, Task.CHICK_HOME)
	var none := [false, false, false, false]
	for sample in [
			[1, 0, [false, false, false, false, false], "0/5"],
			[1, 2, [false, true, false, false, false], "1/5"],
			[1, 2 | (2 * Task.OIL_UNIT << 8), [false, true, false, false, false], "1/5"],
			[2, 0, none, Language.t("돼지 대표와 닭 대표의 요구 들어주기")],
			[2, ordered, none, "0/2"],
			[2, half_fed, none, "1/2"],
			[2, fed, [true, false, false, false], Language.t("광장 옆 닭장에서 닭 대표에게 말 걸기")],
			[2, fed, [true, false, false, false], "0/3", asked],
			[2, ordered, none, "1/3", led],
			[2, fed, [true, true, false, false], Language.t("소 우리 문 열기"), home],
			[2, fed | Task.OPEN, [true, true, false, false], Language.t("여물 종 울리기"), home],
			[2, fed | pen, [true, true, true, false], Language.t("소들이 여물통에 들어갈 때까지 버티기"), home],
			[2, fed | pen | Task.CLEAR, [true, true, true, false], Language.t(Fair.mission_title(2)), home],
			[3, one_duck, [true, false, false], "1/3"],
			[3, two_ducks, [true, false, false], "2/3"],
			[3, Task.DUCKS, [true, true, false], Language.t(Fair.mission_title(3))],
			[4, Task.RADIO, [true, false, false], "0/3"],
			[4, Task.RADIO | Task.TRANSMITTING | Task.BAR, [true, false, false], "1/3"],
			[4, Task.RADIO | 2 * Task.BAR, [true, false, false], "2/3"],
			[4, Task.RADIO | 3 * Task.BAR, [true, true, false], Language.t("송신기 주변에 전원 집결")]]:
		var sector: int = sample[0]
		var reported := Fair.ALL_MISSIONS if sector == 4 else 0
		if board.selected != sector or fair.tracked_sector != sector:
			world.apply_texas_fair_state(Vector3i(reported, 0, 0))
			fair.track_sector(sector)
			board.select(sector)
		var stock: int = sample[4] if sample.size() > 4 else 0
		world.apply_texas_fair_state(Task.snapshot(reported, -1, 0, sample[1], stock))
		var hud: String = world._stage_objective.text
		_check(board.visible and board.selected == sector and board._finished == sample[2]
			and board.task.text == Language.t(Fair.mission_title(sector)), "Stale checklist " + str(sample))
		_check(hud.ends_with(sample[3]) and hud.contains(board.sector_name.text), "Stale tracked HUD " + hud)
		if sector == 1 and sample[1] & Task.OIL_MASK:
			_check(hud.contains(board.steps[4].text) and board.steps[4].text.contains("50")
				and board._coats == PackedInt32Array([0, 4, -1, 0, 2]),
				"Partly greased valve missing from board or HUD")
		if sector >= 3 and not board._finished[1]:
			_check(hud.ends_with(board.steps[1].text), "Different progress on board and HUD " + hud)
		if sector == 4:
			_check(board.report_hint.text == hud.replace("\n", "  ·  "), "Stale stadium footer")
	fair.track_sector(0)
	_check(fair.objective_text().ends_with(Language.t("송신기 주변에 전원 집결")), "Untracked radio progress lost")
	# An older progress snapshot can report completion without hit bits.
	board.select(3)
	for reported in [3 << Fair.MISSION_COUNT, 4]:
		world.apply_texas_fair_state(Vector3i(reported, 0, 0))
		_check(board.steps[1].text.ends_with("3/3") and board._finished == [true, true, true]
			and board.action.disabled, "Report reset the Midway score")
	world.apply_texas_fair_state(initial)
	fair.track_sector(0)
	board.select(1)


func _board_pose(near: Vector3) -> void:
	var shooter = world._local
	var first: bool = world._first_person
	world.set_first_person(true)
	_face(near, near + Vector3.BACK)
	world._advance_board_pose(.25)
	world._sync_camera_viewmodel()
	var rest: Vector3 = shooter.camera_viewmodel.position
	_face(near, Hall.BOARD_CENTER)
	var launch: Vector3 = world.part_launch_origin(shooter, shooter.sauce_part)
	world._advance_board_pose(.25)
	world._sync_camera_viewmodel()
	_check(shooter.camera_viewmodel.position.y < rest.y - .2, "Bottle obscures the map notes")
	_check(launch.is_equal_approx(world.part_launch_origin(shooter, shooter.sauce_part)),
		"Reading the map moved the simulated nozzle")
	shooter.firing = true
	world._advance_board_pose(.25)
	_check(is_zero_approx(world._fair_board_lower), "Firing did not raise the bottle")
	shooter.firing = false
	world._advance_board_pose(.25)
	_face(near + Vector3.BACK * 2., Hall.BOARD_CENTER)
	world._advance_board_pose(.25)
	_check(is_zero_approx(world._fair_board_lower), "Bottle stayed lowered away from the board")
	world.set_first_person(first)


func _facility_names() -> void:
	var names := world._hud_layer.get_node("ShelterFacilities") as FacilityHud
	var hall := fair._refuge_interior
	for sign: Label3D in hall.find_children("*", "Label3D", true, false):
		_check(not Hall.FACILITIES.has(sign.text), "Physical nameplate survived " + sign.text)
	var first: bool = world._first_person
	world.set_first_person(true)
	for view in [
			[Vector3(0, Y, 131), Vector3(0, 2.5, 111), ["식수 · 배식", "텍사스 작전판"]],
			[Vector3(0, Y, 109), Vector3(0, 2.5, 130), ["소스 파츠 작업대", "응급 처치 · 휴식"]],
			[Vector3(7, Y, Hall.BOARD_EDGE + .82), Hall.FACILITIES["텍사스 작전판"], []],
			# From the end of the counter the board is still visible beyond the serving area.
			[Vector3(-12.55, Y, 112.73), Hall.FACILITIES["식수 · 배식"], ["텍사스 작전판"]],
			[Vector3(-12.55, Y, 112.73), Hall.STEW_AT, []],
			[Vector3(0, Y, 139), Vector3(0, 3, 111), []]]:
		player.teleport_to(view[0])
		var aim: Vector3 = world.player_eye_position(world._local).direction_to(view[1])
		world.debug_set_aim(rad_to_deg(atan2(-aim.x, -aim.z)), rad_to_deg(asin(aim.y)))
		for frame in 4:
			await physics_frame
		# process_frame fires before the HUD updates its screen positions.
		await process_frame
		await process_frame
		var shown := []
		for line in names.labels:
			if not line.is_visible_in_tree():
				continue
			shown.append(line.source)
			var screen: Vector2 = world._camera.unproject_position(hall.to_global(line.anchor))
			_check(absf(line.get_rect().get_center().x - screen.x) <= 1. and line.get_rect().end.y < screen.y
				and line.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Unanchored facility " + line.source)
		_check(shown == view[2], "Wrong floating names " + str(shown))
	world.set_first_person(first)


func _board() -> void:
	var front := Vector3(Hall.BOARD_DESK.x, Y, Hall.BOARD_EDGE)
	var near := front + Vector3.BACK * .85
	for x: float in [-2.55, 0., 2.3]:
		for gap: float in [.72, 1.30, 1.45, 2.9]:
			var at := front + Vector3(x, 0, gap)
			var target := _face(at, Hall.BOARD_CENTER + Vector3.RIGHT * x)
			_check((target.get("kind") == "fair_board") == (gap < Hall.SHOP_REACH),
				"Map desk range, got " + str(target))
	_check(_face(Hall.BOARD_CENTER + Vector3.FORWARD, Hall.BOARD_CENTER).get("kind") != "fair_board",
		"Map available from behind")
	var right := near + Vector3.RIGHT * 2.1
	var npc := _face(right, Hall.PEOPLE[9][3])
	_check(npc.get("kind") == "survivor" and npc.id == 9, "Desk stole focus from visitor")
	_face(right, Hall.BOARD_CENTER + Vector3.RIGHT * 1.88)
	world._local.aim_pitch = .12
	_check(world.texas_fair_context().get("kind") == "fair_board", "Cannot read the notes")
	world._local.aim_pitch = 1.2
	_check(world.texas_fair_context().get("kind") != "fair_board", "Board prompt on ceiling")
	_face(near, near + Vector3.BACK)
	_use()
	_check(world._fair_board == null, "Stale prompt opened the board")
	_check(_clear(near), "Map not reachable on foot")
	_board_pose(near)
	_face(near, Hall.BOARD_CENTER)
	world._local.aim_pitch = -.025
	var context: Dictionary = world.texas_fair_context()
	_check(context.get("kind") == "fair_board" and world.texas_fair_hint(context) ==
		Fair._interact_text("[E]  작전판 보기"), "Map prompt missing")
	var initial := fair.progress_state()
	var votes: Dictionary = world._fair_door_votes.duplicate()
	_use()
	var board: Control = world._fair_board
	if not is_instance_valid(board) or not board.visible:
		_check(false, "E failed at map desk")
		return
	await process_frame
	_check(board.selected == 1 and not board.action.disabled and player.frozen and not world.gameplay_input_enabled()
		and world.texas_fair_context().is_empty(), "Map did not take input")
	_map_clicks(board)
	_click(board.zones[3])
	_check(board.selected == 4 and board.action.disabled, "Locked Cotton Bowl cannot be previewed")
	_click(board.action)
	_check(board.visible and fair.tracked_sector == 0, "Bypassed Cotton Bowl lock")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_3
	key.pressed = true
	world._unhandled_input(key)
	_check(board.selected == 3 and board.task.text == Language.t(Fair.TARGETS[2][1]), "Map number key failed")
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_LEFT_X
	axis.axis_value = 1.
	world._unhandled_input(axis)
	key.physical_keycode = KEY_1
	key.pressed = false
	world._unhandled_input(key)
	world.debug_set_input(Vector2.RIGHT, true, true, true)
	for frame in 4:
		await physics_frame
	_check(board.selected == 3 and not world._local.firing and player.input_move == Vector2.ZERO
		and not player.input_jump and not player.input_run, "Input leaked into or out of briefing")
	world.debug_set_input(Vector2.ZERO, false, false)
	_click(board.zones[1])
	_check(board.selected == 2, "Map click failed")
	_click(board.action)
	_check(not board.visible and fair.tracked_sector == 2 and world.gameplay_input_enabled() and not player.frozen,
		"Tracking did not return control")
	_check(world._stage_objective.text.contains(Language.t("돼지 대표와 닭 대표의 요구 들어주기"))
		and fair.progress_state() == initial
		and world._fair_door_votes == votes, "Tracking changed mission state, votes or missed HUD")
	_use()
	_check(board.visible and board.selected == 2, "Did not reopen at tracked mission")
	_click(board.action)
	_check(not board.visible and fair.tracked_sector == 0, "Untrack failed")
	_use()
	_use()
	_check(not board.visible and world.gameplay_input_enabled(), "Second E did not close board")
	_use()
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	world._unhandled_input(cancel)
	_check(not board.visible and world.gameplay_input_enabled(), "Cancel did not close board")
	var pins := fair._refuge_interior.board_pins
	_check(pins.size() == 4, "Missing pins on the printed Texas map")
	for i in pins.size():
		var pin: Vector2 = pins[i]
		var uv := _project(MAP_SITES[i]) / Board.Chart.SIZE
		var site := Hall.BOARD_MAP.position + Vector2(uv.x, 1. - uv.y) * Hall.BOARD_MAP.size
		_check(site.distance_to(pin) > Hall.PIN_WIDTH, "Landmark covered by pin %d" % i)
		_aim_at_board(Hall.BOARD_DESK + Vector3(site.x, site.y, Hall.PRINT_Z), i + 1)
		_aim_at_board(Hall.BOARD_DESK + Vector3(pin.x, pin.y, Hall.PIN_FACE_Z), i + 1)
		_face(near + Vector3.RIGHT * (2.45 if pin.x < 0 else -2.45), Hall.BOARD_CENTER)
		_aim_at_board(Hall.BOARD_DESK + Vector3(site.x, site.y, Hall.PRINT_Z), i + 1)
		_aim_at_board(Hall.BOARD_DESK + Vector3(pin.x, pin.y, Hall.PIN_FACE_Z), i + 1)
		_face(near, Hall.BOARD_CENTER)
	var rim := _project(Vector3(88, 27, 87)) / Board.Chart.SIZE
	var wheel := Hall.BOARD_MAP.position + Vector2(rim.x, 1. - rim.y) * Hall.BOARD_MAP.size
	_aim_at_board(Hall.BOARD_DESK + Vector3(wheel.x, wheel.y, Hall.PRINT_Z), 3)
	for i in Hall.BOARD_NOTES.size():
		var note: Vector2 = Hall.BOARD_NOTES[i]
		_aim_at_board(Hall.BOARD_DESK + Vector3(note.x, note.y, -1.27), i + 1)
	var old_title := Hall.BOARD_DESK + Vector3(0., 4.29, -.19)
	var sight: Vector3 = world.player_eye_position(world._local).direction_to(old_title)
	_check(not fair._refuge_interior.board_point(world.player_eye_position(world._local), sight).is_finite(),
		"Old sign above map still takes input")
	_aim_at_board(Hall.BOARD_DESK + Vector3(0, 1.05, 0), 0)
	world.debug_set_aim(0., 0.)
	# This input map belongs only to the headless scene. No user config is saved.
	var original := InputMap.action_get_events("interact")
	var remap := InputEventKey.new()
	remap.physical_keycode = KEY_G
	InputMap.action_erase_events("interact")
	InputMap.action_add_event("interact", remap)
	_check(world.texas_fair_hint(world.texas_fair_context()).begins_with("[G]"), "Rebound prompt ignored")
	_tap(KEY_E)
	_check(not board.visible, "Old interaction key still active")
	_tap(KEY_G)
	_check(board.visible and board.close_button.text.contains("G"), "Rebound key failed to open map")
	_tap(KEY_3)
	_check(board.selected == 3, "Viewport did not deliver sector shortcut")
	_tap(KEY_G)
	_check(not board.visible, "Rebound key failed to close map")
	var desk := player.global_position
	var hp := player.health
	player.health = 47.
	var meal := _face(Hall.STEW_AT + Vector3.BACK * 1.8, Hall.STEW_AT)
	_check(meal.get("kind") == "fair_stew" and world.texas_fair_hint(meal).begins_with("[G]")
		and fair.action_prompt("fair_report", 0).begins_with("[G]"), "Rebound shelter prompts ignored")
	_tap(KEY_E)
	_check(player.health == 47., "Old interaction key served stew")
	_tap(KEY_G)
	_check(player.health == player.max_health, "Rebound key did not serve stew")
	player.health = hp
	player.global_position = desk
	world.debug_set_aim(0., 0.)
	InputMap.action_erase_events("interact")
	for binding in original:
		InputMap.action_add_event("interact", binding)
	_use()
	_live_objectives(board)
	world.apply_texas_fair_state(Vector3i(0, 1 << 3, 0))
	_check(board._finished == [true, false, false, false, false], "Stale valve progress")
	var outbound: float = board.chart.route(0).get_baked_length()
	world.apply_texas_fair_state(Vector3i(1 << Fair.MISSION_COUNT, Task.VALVES << 3, 0))
	_check(board.chart.route(0).get_baked_length() < outbound, "Map missed the newly opened shortcut")
	_check(board.visible and board.action.disabled and board._finished.all(func(value): return value),
		"Map ignored pending report")
	_click(board.zones[1])
	_check(board.action.disabled and fair.missions == 0 and fair.pending_mission == 0,
		"Board submitted report or skipped return")
	_click(board.zones[3])
	world.apply_texas_fair_state(Vector3i(3, 0, 0))
	_check(board.action.disabled, "Third report not required")
	world.apply_texas_fair_state(Vector3i(Fair.ALL_MISSIONS, 0, 0))
	_check(not board.action.disabled and board.selected == 4, "Third report failed to unlock Cotton Bowl")
	_click(board.close_button)
	_check(not board.visible and fair.tracked_sector == 0, "Close button failed")
	world.apply_texas_fair_state(initial)
	_use()
	player.global_position += Vector3.BACK * 3.
	world._read_local_input()
	_check(not board.visible and world.gameplay_input_enabled(), "Map remained after leaving desk")
	_face(near, Hall.BOARD_CENTER)
	_use()
	world.set_gameplay_input_enabled(false)
	_check(not board.visible and not world.gameplay_input_enabled(), "Map overrode stage input lock")
	world.set_gameplay_input_enabled(true)


func _workbench() -> void:
	var edge := Vector3(Hall.SHOP.x, Y, Hall.SHOP_EDGE)
	for side: float in [-4.1, 0, 4.1]:
		var front := edge + Vector3.RIGHT * side
		for gap: float in [4.15, 2.0, 1.40, 1.30, .8, .65]:
			var place := front + Vector3.FORWARD * gap
			var kind: String = _face(place, front).get("kind", "")
			_check((kind == "shop") == (gap <= Hall.SHOP_REACH), "Unexpected workbench range: " + kind)
			_check(_face(place, place + Vector3.FORWARD).get("kind") != "shop", "Workbench behind player")
	_check(_face(edge + Vector3.BACK * 2.9, edge).get("kind") != "shop", "Workbench open from back")
	_check(_face(Vector3(-19.3, Y, 127.96), Hall.PEOPLE[0][3]).get("kind") == "survivor",
		"Bench stole focus from mechanic")
	_check(_face(Vector3(-19.3, Y, 127.96), edge - Vector3.RIGHT * 4.3).get("kind") == "shop",
		"Mechanic stole focus from bench")
	_face(Hall.SHOP_FRONT, edge)
	world._local.aim_pitch = 1.25
	_check(world.texas_fair_context().is_empty(), "Bench prompt while looking at the ceiling")
	world._local.aim_yaw = 0
	world._local.aim_pitch = 0
	_use()
	_check(not world._refuge_shop.visible, "Stale prompt opened shop after turning away")


func _shelter_service() -> void:
	var before := fair.progress_state()
	var pot := Hall.STEW_AT
	var near := pot + Vector3.BACK * 1.85
	var peer := player.peer_id
	var old := Vector3(5.5, Y, 125.5)
	world._local.sauce_kind = world.STATION_SAUCES[2]
	world._local.sauce = .23
	player.health = 31.
	var pending := Vector3i(2 << Fair.MISSION_COUNT, (Task.OPEN | Task.BELL | Task.CLEAR) << 3, 0)
	world.apply_texas_fair_state(pending)
	_check(_clear(old) and _face(old, Hall.BOARD_CENTER).is_empty(), "Ghost desk or prompt")
	world.perform_context_action(peer, "fair_report", 1)
	world.perform_context_action(peer, "texas_fair", Fair.HUB_SUPPLY)
	_check(fair.progress_state() == pending and player.health == 31. and world._local.sauce < .3,
		"Old desk still supplies or reports")
	_check(_face(near + Vector3.BACK, pot).get("kind") != "fair_stew", "Distant stew prompt")
	world.perform_context_action(peer, "fair_stew", 0)
	_check(player.health == 31., "Host allowed distant healing")
	_check(_face(near, near + Vector3.BACK).is_empty(), "Stew behind player")
	_use()
	_check(player.health == 31., "Stale stew prompt healed")
	_face(near, pot)
	world._local.aim_pitch = 1.1
	_check(world.texas_fair_context().is_empty(), "Stew on the ceiling")
	var wall := StaticBody3D.new()
	world.add_child(wall)
	fair._box(wall, Vector3(pot.x, 1.5, pot.z + 1.1), Vector3(2, 3, .06), Color.TRANSPARENT, true)
	await physics_frame
	_check(_face(near, pot).is_empty(), "Stew prompt through wall")
	world.perform_context_action(peer, "fair_stew", 0)
	_check(player.health == 31., "Host healed through wall")
	wall.free()
	await physics_frame
	var character: int = world._local.character_index
	for index in world.PLAYER_CHARACTER_SIZE_MULTIPLIERS.size():
		world._local.character_index = index
		var at := pot + Vector3.BACK.rotated(Vector3.UP, -index * .52) * 1.75
		var target := _face(at, pot)
		_check(_clear(at) and target.get("kind") == "fair_stew" and world.texas_fair_hint(target)
			== Fair._interact_text("[E]  스튜 먹기 · 체력 모두 회복"), "Missing pot prompt %d" % index)
		_use()
		_check(player.health == player.max_health and world._local.sauce_kind == world.STATION_SAUCES[2]
			and is_equal_approx(world._local.sauce, .23) and fair.progress_state() == pending,
			"Stew changed bottle or quest, or did not heal %d" % index)
		var full: Dictionary = world.texas_fair_context()
		_check(full.get("kind") == "stew_full" and world.texas_fair_hint(full) == Language.t("체력이 가득 찼어요"),
			"Full health still offers a meal")
		_use()
		player.health = 31.
	world._local.character_index = character
	_face(near, pot)
	player.state = MayoPlayer.State.DEAD
	world.perform_context_action(peer, "fair_stew", 0)
	_check(player.health == 31. and world.texas_fair_context().is_empty(), "Stew revived a dead player")
	player.state = MayoPlayer.State.NORMAL
	var tins := fair.points[Fair.HUB_SUPPLY]
	var corner := Vector3(-11.24, Y, Hall.SERVING_EDGE + .80)
	_check(_face(corner, pot).get("kind") == "fair_stew", "Cannot use pot from the counter corner")
	var left_tin := tins + Vector3.LEFT * .98
	_face(corner, left_tin)
	world._local.aim_pitch = asin(world.player_eye_position(world._local).direction_to(left_tin).y)
	_check(world.texas_fair_context().get("id") == Fair.HUB_SUPPLY, "Pot stole a direct hit on the tins")
	_face(Vector3(tins.x, Y, Hall.SERVING_EDGE + .85), tins)
	world._local.aim_pitch = asin(world.player_eye_position(world._local).direction_to(tins).y)
	_check(world.texas_fair_context().get("id") == Fair.HUB_SUPPLY, "Cannot select tins beside pot")
	_use()
	_check(world._local.sauce == 1. and world._local.sauce_kind == world.STATION_SAUCES[0]
		and player.health == 31. and fair.progress_state() == pending, "Refill reported or healed")
	var desk := Vector3(Hall.BOARD_DESK.x, Y, Hall.BOARD_EDGE + .85)
	var report := _face(desk, Hall.BOARD_CENTER)
	_check(report.get("kind") == "fair_report" and world.texas_fair_hint(report)
		== Fair._interact_text("[E]  미션 완료 보고"), "Board does not take reports")
	world.perform_context_action(peer, "fair_report", 2)
	_check(fair.progress_state() == pending, "Accepted a stale report ID")
	_use()
	_check(fair.progress_state() == Vector3i(2, pending.y, 0) and player.health == 31.
		and world.texas_fair_context().get("kind") == "fair_board", "Board report did not restore map access")
	_use()
	_check(world._fair_board.visible and world._fair_board.count.text.ends_with("1/3"), "Report not on map")
	world._close_fair_board()
	world.apply_texas_fair_state(before)
	player.heal_to_full()


func _conversations() -> void:
	var hall := fair._refuge_interior
	var panel := hall._talk
	_check(panel.get_parent() == world._hud_layer and not panel.visible, "Unbound or visible dialogue")
	var vendor := hall.talk_point(15)
	var aisle := vendor + Vector3.RIGHT * 2.4
	var prompt := _face(aisle, vendor)
	_check(_clear(aisle) and prompt.get("kind") == "survivor" and prompt.id == 15, "Seated vendor at 2.4 m")
	_use()
	_check(hall.is_talking_to(15), "Prompt visible but vendor refused to talk at 2.4 m")
	hall.dismiss()
	for i in Hall.PEOPLE.size():
		var point := hall.talk_point(i)
		var reached := false
		for j in 16:
			var offset := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(Hall.PEOPLE[i][4]) + j * TAU / 16.0)
			var near := point + offset * 1.5
			if not _clear(near):
				continue
			var target := _face(near, point)
			if target.get("kind") != "survivor" or target.id != i:
				continue
			_use()
			_check(hall.is_talking_to(i) and panel.visible and panel.speaker.text == tr(Hall.PEOPLE[i][0])
				and panel.line.text == tr(Hall.PEOPLE[i][5]), "Wrong dialogue %d" % i)
			_check(world.texas_fair_context().is_empty(), "Repeated interact prompt during dialogue")
			_check(hall._performers[i].current_animation == ("SeatedTalk" if i in Hall.SEATED else "Talk"),
				"Missing speaking animation")
			hall.update_listener(point + offset * 5., true)
			_check(not panel.visible and not hall.is_visible_dialogue(), "Caption left behind")
			for pos in [near, point + offset * (Hall.TALK_REACH + .35)]:
				target = _face(pos, pos + offset if pos == near else point)
				_check(target.get("kind") != "survivor" or target.id != i, "Distant or rear NPC")
			reached = true
			break
		_check(reached, "No conversation spot for NPC %d" % i)
	hall.talk(1)
	for code in Language.NAMES:
		Language.apply(code)
		_check(world._stage_objective.text == fair.objective_text()
			and panel.line.text == Language.t(Hall.PEOPLE[1][5]), "Stale mission or dialogue in " + code)
		for index in fair._portal_labels.size():
			var label := fair._portal_labels[index]
			var emblem := label.get_node_or_null("FairMedallion") as Sprite3D
			_check(emblem != null and emblem.texture == Fair.SignArt.icon(Fair.SignArt.DISTRICT + index + 1)
				and emblem.position.x + emblem.pixel_size * emblem.texture.get_width() * .5 < label.get_aabb().position.x,
				"Missing or overlapping door emblem in " + code)
			var size := label.get_aabb().size
			_check(size.x > 0. and size.x <= Fair.PORTAL_AREA.x + .03 and size.y <= Fair.PORTAL_AREA.y + .03,
				"Door lettering exceeds the frame in %s: %s" % [code, size])
	Language.apply("ko")
	hall._process(9.)
	_check(not panel.visible, "Timed caption never ended")
	hall.talk(1)
	hall.update_listener(hall.talk_point(1), false)
	_check(not panel.visible, "Hidden gameplay still shows dialogue")
	for staff: int in Hall.SERVING_STAFF:
		var point := hall.talk_point(staff)
		var near := Vector3(point.x, Y, Hall.SERVING_EDGE + 1.72)
		var action := _face(near, point)
		_check(action.get("kind") == "survivor" and action.id == staff, "No service across the counter")
		_use()
		_check(hall.is_talking_to(staff), "Wrong kitchen speaker")
		hall.dismiss()
		_check(_face(near + Vector3.BACK, point).get("id") != staff, "Staff spoke too early")


func _speaker_turns() -> void:
	var hall := fair._refuge_interior
	# Approach the child by the workbench from behind, then move to one side.
	var child := hall._turns[17]
	var home := child.actor.transform
	var point := hall.talk_point(17)
	var behind := -home.basis.z.normalized()
	var target := _face(point + behind * 1.65, point)
	_check(target.get("kind") == "survivor" and target.id == 17, "Cannot speak from behind")
	_use()
	_check(hall.is_talking_to(17) and hall._talk.visible and child.actor.transform == home,
		"Reply delayed or speaker snapped on interact")
	await physics_frame
	await physics_frame
	_check(child.active, "Game did not pass the local listener to the speaker")
	child._process(.1)
	var during := child.actor.basis.z.normalized().dot(behind)
	_check(during > -.999 and during < .99 and hall._talk.visible, "No intermediate turn during reply")
	for frame in 45:
		child._process(1. / 60.)
	_check(child.actor.basis.z.normalized().dot(behind) > .999 and child._tilt < 0.,
		"Child did not turn and look up at the listener")
	var side := behind.rotated(Vector3.UP, -PI * .45)
	hall.update_listener(point + side * 1.5, true)
	for frame in 30:
		child._process(1. / 60.)
	_check(child.actor.basis.z.normalized().dot(side) > .999, "Lost the moving listener")
	_check(child.actor.position == home.origin and child.actor.scale.is_equal_approx(home.basis.get_scale()),
		"Turning changed the child's position or size")

	# Interrupt the first speaker with a bench conversation. Only the upper
	# body should turn; the hips must keep their original seat and direction.
	var elder := hall._turns[13]
	var seat := elder.actor.transform
	hall.talk(13)
	hall.update_listener(hall.talk_point(13) + Vector3(1., 0, -1.2), true)
	for frame in 60:
		child._process(1. / 60.)
		elder._process(1. / 60.)
	_check(not child.active and child.actor.transform.is_equal_approx(home), "Interrupted speaker did not settle")
	_check(elder.actor.transform == seat and elder._chest > .2 and elder._neck > .2,
		"Seated listener turn moved the legs or left the upper body still")
	hall.dismiss()
	elder._process(.5)
	_check(not elder.active and elder.actor.transform == seat, "Seated speaker did not settle")
	hall.talk(17)
	hall.update_listener(point + behind, true)
	child._process(.15)
	hall.leave_sector()
	_check(not child.active and child.actor.transform.is_equal_approx(home) and not hall._talk.visible,
		"Shelter paused with a turn in progress")


func _counters() -> void:
	for bar: Dictionary in world._refill_stations:
		var face: Vector3 = bar.facing
		var tangent := face.cross(Vector3.UP)
		var center: Vector3 = bar.position
		world._local.sauce = .12
		for x: float in [-1., 0., 1.]:
			var point := center + tangent * x
			var at := point + face * 1.1
			if not _clear(at):
				_check(x != 0., "No standing space at " + str(center))
				continue
			var target := _face(at, point)
			_check(target.get("kind") == "refill" and target.counter == bar, "No service at " + str(center))
			_check(_face(at, at + face).get("counter", {}).is_empty(), "Behind player at " + str(center))
			_check(_face(point + face * 1.75, point).get("counter", {}).is_empty(), "Counter reached early")
		_check(not world.refill_for(player.peer_id, -1), "Remote refill outside service range")
		_face(center + face * 1.1, center)
		_use()
		_check(world._local.sauce == 1., "E did not refill at " + str(center))
		if bar.get("vendor_type") == &"cart":
			var back := center - face * 1.78
			world._local.sauce = .1
			_check(_face(back - face * 1.2, back).get("kind") == "refill", "Cart back unreachable")
			_check(_face(back - face * 1.8, back).get("kind") != "refill", "Cart back early")
		stations += 1


func _search_body() -> void:
	var victims: TomatinaVictims = world._victims
	for i in victims.bodies.size():
		if not is_instance_valid(victims.bodies[i]):
			continue
		var point := victims.positions[i]
		for side in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
			var near: Vector3 = point + side * 1.18
			if not _clear(near):
				continue
			var target := _face(near, point)
			if target.get("kind") != "loot" or target.id != i:
				continue
			_use()
			_check(world._local_loot_hold.get("body") == i and world.texas_fair_context().is_empty(),
				"Search did not start or displayed a duplicate key")
			world._end_local_loot_hold("loot_cancel")
			target = _face(near, near + side)
			_check(target.get("kind") != "loot" or target.id != i, "Body behind player")
			target = _face(near + side * .6, point)
			_check(not world._can_search_body(world._local, i)
				and (target.get("kind") != "loot" or target.id != i), "Distant body offered for search")
			return
	_check(false, "No reachable body in district %d" % fair.active_sector)


func _door(other: int) -> void:
	var center := Doors.door(fair.active_sector, other)
	var inside := Doors.inside(fair.active_sector, other)
	var at := center + inside * 1.8
	var action := _face(at, center)
	_check(action.get("kind") == "fair_sector" and action.id == other, "Door unavailable")
	_check(_face(at, at + inside).get("kind") != "fair_sector", "Door behind arrival")
	_check(_face(center + inside * 3.1, center).get("kind") != "fair_sector", "Door too far")
	var side := at + inside.cross(Vector3.UP) * 2.5
	_check(_face(side, center).get("kind") != "fair_sector", "Prompt through door jamb")


func _task(id: int, side: Vector3, distance: float) -> void:
	var point := fair.objectives.action_point(id)
	var near := point + side * distance
	world._local.sauce = .16
	_check(_clear(near), "Obstructed test position for task %d" % id)
	var before := fair.progress_state()
	if id == Task.PEN_ACTION:
		_check(_face(Vector3(-43, Y, 22.8), point).get("id") == id, "North face of pen unavailable")
	_check(_face(near + side, point).get("kind") != "texas_fair", "Early prompt for task %d" % id)
	world.perform_context_action(player.peer_id, "texas_fair", id)
	_check(before == fair.progress_state() and world._local.sauce < .2, "Distant use of task %d" % id)
	_check(_face(near, near + side).get("kind") != "texas_fair", "Task behind player %d" % id)
	var action := _face(near, point)
	_check(action.get("kind") == "texas_fair" and action.id == id,
		"No close prompt for task %d, got %s" % [id, action.get("kind", "-")])
	_use()
	_check(before != fair.progress_state() or world._local.sauce == 1., "E did not apply task %d" % id)


## Each chick answers E from beside its hiding spot, follows its caller and
## hops home at the fence. The first is walked there; the rest are sent home.
func _chicks() -> void:
	var task: Task = fair.objectives
	_check(task.stock & Task.TALKED, "The hen did not ask for her chicks")
	for chick in Task.Chicks.COUNT:
		var spot := task.call_point(chick)
		_check(spot.is_finite(), "Chick %d cannot be called" % chick)
		var side := Vector3.ZERO
		for edge in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
			if _clear(spot + edge * 2.) and _clear(spot + edge * 3.):
				side = edge
				break
		_check(side != Vector3.ZERO, "No room beside chick %d at %s" % [chick, spot])
		if side == Vector3.ZERO:
			continue
		_task(Task.CHICK_ACTION + chick, side, 2.)
		_check(task._follow_peers[chick] == player.peer_id, "Chick %d did not follow" % chick)
		if chick == 0:
			_face(task.to_global(Task.Chicks.FENCE_POINT) + Vector3.BACK, task.to_global(Task.Chicks.REP_HEAD))
			task.advance(.1, world)
			_check(Task.chick_state(task.stock, 0) == Task.CHICK_HOME, "The chick did not go home at the fence")
	var home := task.stock
	for chick in Task.Chicks.COUNT:
		home = Task.with_chick(home, chick, Task.CHICK_HOME)
	task._commit_stock(world, home)
	_check(Task.cows_listen(task.bits, task.stock), "The cows still strike with the chicks home")


func _clear_enemies(at: Vector3, radius: float) -> void:
	for index in world._enemies.size():
		var enemy = world._enemies[index]
		if enemy is Task.Encounters.Enemy and not enemy.vanished \
				and enemy.global_position.distance_to(at) < radius:
			world._texas_encounters.hide_enemy(enemy, index, false)


## The pig's plates stand behind the paddock rail. Sauce from the aisle has to
## reach both of them; a wrong sauce is refused, a suitable one is eaten.
func _plates() -> void:
	var task: Task = fair.objectives
	var menu := task.dishes(task.bits)
	_check(menu.x >= 0 and menu.y >= 0 and menu.x != menu.y, "The pig gave no order")
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var kind: int = world._local.sauce_kind
	for plate in 2:
		if plate == 1:
			# One course at a time: the second plate opens after the first is eaten.
			_check(task.targets[task.FIRST_PLATE + 1].collision_layer == 0, "Plate 2 opened with the first")
			await create_timer(Task.Order.NEXT_COURSE_MSEC / 1000. + .3).timeout
		var target: StaticBody3D = task.targets[task.FIRST_PLATE + plate]
		var at := target.global_position
		# The pig's aisle has its own guards, and each dish draws a pack by its
		# smell (2026-12-29). This checks the aim, not the fight.
		_clear_enemies(at, 30.)
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.RIGHT * 3.4, at, world.GAMEPLAY_RAY_MASK)
		ray.exclude = world.sauce_self_exclusions(world._local)
		var contact: Dictionary = world.cast_sauce_ray(space, ray)
		_check(contact.get("collider") == target, "Sauce from the aisle missed plate %d: %s" % [plate, contact])
		if contact.get("collider") != target:
			continue
		var wrong := -1
		var right := -1
		for sauce in 3:
			if Task.Order.accepts(menu[plate], sauce):
				right = sauce if right < 0 else right
			elif wrong < 0:
				wrong = sauce
		task._complain_at = 0
		var complaints := (task.bits >> task.COMPLAINT_SHIFT) & 3
		world._local.sauce_kind = wrong
		world._record_splat(target, contact.position, contact.normal, world._local)
		_check(task.served_kinds(task.bits)[plate] < 0 and (task.bits >> task.COMPLAINT_SHIFT) & 3 != complaints,
			"The pig took or ignored the wrong sauce on plate %d" % plate)
		world._local.sauce_kind = right
		world._record_splat(target, contact.position, contact.normal, world._local)
		_check(task.served_kinds(task.bits)[plate] == right, "The pig refused plate %d" % plate)
	world._local.sauce_kind = kind
	_check(task.pig_fed(task.bits) and task.targets[task.FIRST_PLATE].collision_layer == 0,
		"The plates stayed open after the pig ate")


func _run() -> void:
	world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.muted = true
	world.debug_set_input(Vector2.ZERO, false, false)
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	await physics_frame
	await physics_frame
	fair = world._texas_fair
	player = world._local.player
	player.debug_invincible = true
	player.set_physics_process(false)
	await _facility_names()
	await _board()
	_workbench()
	_conversations()
	await _speaker_turns()
	await _shelter_service()
	_counters()
	_search_body()
	for sector in range(1, 5):
		_door(sector)
	for sector in range(1, 5):
		world._detach_fair_guests()
		fair.change_sector(sector, await fair.prepare_sector(sector))
		world._attach_fair_guests()
		world._refresh_fair_stations()
		world._texas_encounters.refresh_sector()
		await physics_frame
		await physics_frame
		_door(0)
		_counters()
		_search_body()
		match sector:
			2:
				# From across the aisle, a few metres off the pig; a metre further
				# is out of reach.
				_task(Task.PIG_ACTION, Vector3.RIGHT, Task.Order.TALK_REACH - .7)
				await _plates()
				# The hen at the yard fence, from the plaza; then her chicks.
				_task(Task.CHICKEN_ACTION, Vector3.BACK, Task.Order.TALK_REACH - .7)
				_chicks()
				_task(Task.PEN_ACTION, Vector3.BACK, 1.2)
				_task(Task.BELL_ACTION, Vector3.BACK, 1.7)
				fair.objectives.apply(Task.OPEN | Task.BELL | Task.CLEAR)
				_task(1, Vector3.BACK, 1.2)
			3:
				fair.apply_state(0, Task.DUCKS << 3)
				_task(2, Vector3.BACK, 1.2)
			4:
				fair.apply_state(Fair.ALL_MISSIONS, 0)
				for i in range(3, 6):
					_task(i, Vector3.FORWARD, 1.63)
				_task(Fair.EXTRACTION, Vector3.BACK, 2.)
	_check(stations == fair.refill_stations.size(), "Missed stations")
	print("Texas interactions: ", checks, " checks, ", stations, " service counters, ",
		Hall.PEOPLE.size(), " survivors, ", errors.size(), " failures")
	for error in errors.slice(0, 20):
		push_error(error)
	world.queue_free()
	await process_frame
	await process_frame
	quit(0 if errors.is_empty() else 1)
