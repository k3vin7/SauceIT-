extends SceneTree
## Exercise the HUD's target and the interact action in the streamed stage.
## Do not drive the keyboard, mouse, or a player's desktop.
const Fair := preload("res://scripts/texas_fair.gd")
const Hall := Fair.FAIR_REFUGE
const Doors := Fair.SECTORS
const Task := Fair.Objectives
const Language := preload("res://scripts/i18n/language.gd")
const Y := MayoPlayer.CAPSULE_HEIGHT * .5 + .04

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


func _conversations() -> void:
	var hall := fair._refuge_interior
	var panel := hall._talk
	_check(panel.get_parent() == world._hud_layer and not panel.visible, "Unbound or visible dialogue")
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
			for pos in [near, point + offset * 2.15]:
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
		for label in fair._portal_labels:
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
		var near := Vector3(point.x, Y, Hall.SERVING_EDGE + .9)
		var action := _face(near, point)
		_check(action.get("kind") == "survivor" and action.id == staff, "No service across the counter")
		_use()
		_check(hall.is_talking_to(staff), "Wrong kitchen speaker")
		hall.dismiss()
		_check(_face(near + Vector3.BACK, point).get("id") != staff, "Staff spoke too early")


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
	_workbench()
	_conversations()
	_task(Fair.HUB_SUPPLY, Vector3.FORWARD, 2.12)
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
