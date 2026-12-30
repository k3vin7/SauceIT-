extends "res://tests/probe_network.gd"

const Sectors := preload("res://scripts/texas_fair_sectors.gd")
const Fair := preload("res://scripts/texas_fair.gd")
const GardenFence := preload("res://scripts/texas_fair_garden_fence.gd")
const Refuge := preload("res://scripts/texas_fair_refuge.gd")
const Parts := preload("res://scripts/sauce_parts.gd")
const Task := Fair.Objectives
const SECTOR_PORT := 24805
const SHARED_LANDMARKS := [&"Refuge", &"Entrance", &"BigTex", &"BigTexPlaza", &"FoodStreetArch"]


func _make_world(view_name: String, world_name: String):
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	viewport.size = Vector2i(64, 64)
	root.add_child(viewport)
	var world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.name = world_name
	world.muted = true
	viewport.add_child(world)
	return world


func _run() -> void:
	if OS.get_cmdline_user_args().has("network"):
		await _exercise_network()
	elif OS.get_cmdline_user_args().has("debug"):
		await _exercise_debug_missions()
	else:
		await _exercise_quests()
	_finish()


func _exercise_debug_missions() -> void:
	var world = _make_world("FairView", "World")
	await physics_frame
	var fair: Fair = world._texas_fair
	var net: MayoNet = world._net
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	if not await _travel(world, 2):
		return
	var file := "res://tmp/texas_debug_%d.cfg" % Time.get_ticks_usec()
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.save_path_override = file
	root.add_child(app)
	app.session = net
	app.current_space = world
	app.flow = SauceApp.Flow.STAGE
	app._open_options_from_game()
	var tabs := app._options_layer.find_child("OptionPages", true, false) as TabContainer
	tabs.current_tab = tabs.get_tab_count() - 1
	var buttons := tabs.find_children("DebugTexasMission*", "CheckButton", true, false)
	_check(buttons.size() == 3 and buttons[0].disabled, "Missing or enabled Texas toggles without debug")
	world.perform_context_action(1, "debug_fair_on", 1)
	_check(not net.request_debug_texas_mission(1, true) and fair.missions == 0, "Debug-off report accepted")
	net.set_debug_mode(true)
	_check(not net.request_debug_texas_mission(-1, true) and not net.request_debug_texas_mission(3, true)
		and not world.debug_set_texas_mission(999, 1, true), "Invalid debug mission or peer accepted")
	var task := fair.objectives
	var lock := fair._refuge_doors.find_child("FinalSectorLock", true, false) as Node3D
	var shutter := fair.get_node("MissionShortcuts/PowerGate/Shutter") as Node3D
	fair.track_sector(2)
	buttons[1].button_pressed = true
	_check(fair.missions == 2 and fair.tracked_sector == 0 and not shutter.visible
		and task._props._barrier.collision_layer == 0 and task._props._power.visible
		and task.bits == (task.OPEN | task.BELL | task.CLEAR), "Power toggle did not open the stockyard")
	buttons[1].button_pressed = false
	_check(fair.missions == 0 and shutter.visible and task.bits == 0 and is_inf(fair._livestock._feed_at)
		and task._props._barrier.collision_layer != 0, "Reset did not restore the pen, cows and shortcut")
	# A partial order and a complaint about the second plate use the high
	# bits. Neither district's debug toggle may erase the other one's work.
	var unfinished := (3 * task.OIL_UNIT << 8) | (2 * task.OIL_UNIT)
	var order := (1 << task.MENU_SHIFT) | (5 << (task.MENU_SHIFT + 4)) | (2 << task.PLATE_SHIFT) \
		| (3 << task.COMPLAINT_SHIFT) | task.WRONG_PLATE
	var combined := task.snapshot(0, -1, 1, unfinished | order)
	world.apply_texas_fair_state(combined)
	_check(task.bits == (unfinished | order) and fair.pending_mission == -1
		and task.served_count(task.bits) == 1, "Snapshot mixed the pig's meal with the waterworks")
	buttons[0].button_pressed = true
	buttons[0].button_pressed = false
	_check(task.bits == order and fair.searched == 1, "Water toggle erased the pig's order or loot")
	world.apply_texas_fair_state(combined)
	buttons[1].button_pressed = true
	buttons[1].button_pressed = false
	_check(task.bits == unfinished and task.bars() == 0 and task.dishes(task.bits).x == -1,
		"Power reset kept a meal or erased partial valve progress")
	buttons[0].button_pressed = true
	_check(task.bits == task.VALVES and task._props._works._pump.visible, "Water override retained old oil")
	buttons[0].button_pressed = false
	_check(task.bits == 0 and not task._props._works._pump.visible and fair.searched == 1,
		"Water reset retained a repaired valve or erased loot")
	# A pending water report, one duck hit and a searched stand.
	var duck := 1 << task.VALVE_COUNT
	world.apply_texas_fair_state(Vector3i(1 << Fair.MISSION_COUNT, 1 | ((task.VALVES | duck) << 3), 0))
	buttons[1].button_pressed = true
	_check(fair.pending_mission == 0 and task.bits & duck and fair.searched == 1,
		"Completing power discarded another report, target or loot")
	buttons[2].button_pressed = true
	_check(fair.missions == 6 and lock.visible and fair._gate.position.y == fair._gate_y
		and world._fair_pending_sector < 0, "Two debug reports opened the stadium")
	buttons[0].button_pressed = true
	_check(fair.missions == Fair.ALL_MISSIONS and fair.pending_mission == -1 and not lock.visible
		and world._fair_pending_sector == 4 and not paused and app._options_layer == null,
		"Last debug toggle did not resume play and start Cotton Bowl travel")
	_check(not net.request_debug_texas_mission(0, false), "Report changed in transit")
	var arrived := await _until(func(): return fair.active_sector == 4 and world._fair_pending_sector < 0, 240)
	_check(arrived and fair.target_available(Fair.EXTRACTION) and fair._gate.position.y > fair._gate_y
		and not world._stage_clear_emitted and not task.bits & task.RADIO, "Stadium not ready for rescue")
	if arrived:
		_check_passage_route(fair, player, 4)
		await _interact(world, Fair.EXTRACTION)
		task.advance(3.1, world)
		_check(task.bars() == 1, "Could not start a real rescue after debug reports")
		app._open_pause()
		app._open_options()
		tabs = app._options_layer.find_child("OptionPages", true, false)
		tabs.current_tab = tabs.get_tab_count() - 1
		var reset := tabs.find_child("DebugTexasMission3", true, false) as CheckButton
		_check(reset.button_pressed, "Reopening options lost a completed report")
		reset.button_pressed = false
		_check(not paused and await _until(func(): return fair.active_sector == 0 and world._fair_pending_sector < 0, 240),
			"Undo in the stadium did not return to the shelter")
		_check(fair.missions == 3 and fair.searched == 1 and lock.visible and task.bars() == 0
			and not task.bits & (task.DUCKS | task.RADIO | task.TRANSMITTING)
			and fair._gate.position.y == fair._gate_y, "Undo did not reset just Midway and the rescue")
	app.free()
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _exercise_quests() -> void:
	var world = _make_world("FairView", "World")
	await physics_frame
	await physics_frame
	var fair: Fair = world._texas_fair
	_check(fair != null and fair.active_sector == 0 and fair._portal_labels.size() == 4,
		"Expected four exits inside the shelter")
	for first in range(1, Sectors.NAMES.size()):
		_check(fair.contains_refuge_player(Sectors.arrival(0, first, 0)),
			"The shelter-side approach must be inside the building")
		_check_approach_bake(fair, first)
		for second in range(first + 1, Sectors.NAMES.size()):
			_check(Sectors.door(0, first).distance_to(Sectors.door(0, second)) > 12.0,
				"District doors share the same entrance bay")
	_check(not ResourceLoader.has_cached(Fair.ART_PATH), "The full fair asset was loaded in sector mode")
	for sector in range(1, Sectors.NAMES.size()):
		_check(not ResourceLoader.has_cached(Sectors.SCENES + "Court%d.res" % sector),
			"Hub loaded full district %d" % sector)
	_check_overview(fair)
	var overview := fair.get_node("FairOverview")
	_check(overview.find_children("*", "CollisionObject3D").is_empty(),
		"Overview scenery added live physics to an unloaded district")
	var old_art: WeakRef = weakref(fair._sector_art)
	var original_curbs := fair._sector_entries.get_node("PlantingCurbs") as MeshInstance3D
	var original_mesh := original_curbs.mesh
	var original_shape := _curb_shape(original_curbs)
	await _check_entrance_curb(fair)
	var guest_slot := -1
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	_cross_entrance_curb(player)
	_check_debug_player(world)
	_check_refuge_workbench(world, fair, player)
	player.global_position = Sectors.arrival(0, 4, 0)
	world.perform_context_action(1, "fair_sector", 4)
	_check(world._fair_pending_sector < 0 and fair.active_sector == 0, "Cotton Bowl was unlocked too early")
	await _check_garden_fence(world)
	_check_barricade_sauce(world, fair)
	await _check_barricade_health_bar(world)
	_check_court(fair)
	_check_woodland(fair)
	for sector in range(1, 4):
		if not await _travel(world, sector):
			return
		await _check_garden_fence(world)
		_check_court(fair)
		var mission := sector - 1
		_check(fair.target_available(mission), "Mission unavailable in sector %d" % sector)
		_check(fair.art.find_children("FairGuest_*", "MeshInstance3D").size() < fair.guest_slots,
			"The active scene contains the whole fair")
		if sector == 1:
			_check(not fair.get_node("CentralRefugeInterior").visible
				and world._refuge_shop_in_reach(Refuge.SHOP_FRONT) < 0,
				"Shelter dressing or workbench was enabled outside the hub")
			await _walk_onto_west_approach(player)
			_check(old_art.get_ref() == null, "The previous region scene was not freed")
			for i in world._victims.bodies.size():
				var body: TomatinaVictimCorpse = world._victims.bodies[i]
				if is_instance_valid(body):
					body.paint_mayo_cell(0, Vector2i.ZERO)
					if body.painted_cell_count() > 0:
						guest_slot = i
						world._victims.set_looted([i])
						break
			_check(guest_slot >= 0, "No paintable guest was available in sector 1")
		await _complete_mission(world, mission)
		_check(fair.pending_mission == mission, "Mission completion did not survive the normal interaction")
		var field_art := weakref(fair._sector_art) as WeakRef
		var field_fence := weakref(fair._sector_entries.get_node("GardenFenceBoundary")) as WeakRef
		var field_body := weakref(fair._sector_art.get_node("CourtCollision")) as WeakRef
		if not await _travel(world, 0):
			return
		_check(field_art.get_ref() == null and field_fence.get_ref() == null and field_body.get_ref() == null,
			"Returning to the shelter left the previous sector art or collision in the world")
		_check(fair.pending_mission == mission, "Mission completion was lost on return")
		var revisited_curbs := fair._sector_entries.get_node("PlantingCurbs") as MeshInstance3D
		_check(revisited_curbs.mesh == original_mesh and _curb_shape(revisited_curbs) == original_shape,
			"Returning to a sector rebuilt the curb resources")
		player.global_position = Vector3(Refuge.BOARD_DESK.x, Refuge.SHOP_FRONT.y, Refuge.BOARD_EDGE + .85)
		await physics_frame
		world.debug_set_aim(0., 0.)
		_check(world.texas_fair_context().get("kind") == "fair_report", "Board did not offer a report")
		var interact := InputEventAction.new()
		interact.action = &"interact"
		interact.pressed = true
		world._unhandled_input(interact)
		_check(fair.pending_mission < 0 and fair.missions == (1 << sector) - 1, "Report did not advance quest bits")
		if sector == 1 and guest_slot >= 0:
			if not await _travel(world, 1):
				return
			var guest: TomatinaVictimCorpse = world._victims.bodies[guest_slot]
			_check(is_instance_valid(guest) and guest.painted_cell_count() > 0
				and world._victims.is_looted(guest_slot), "Guest paint or loot was lost on revisit")
			if not await _travel(world, 0):
				return
	var lock: Node3D = fair._refuge_doors.find_child("FinalSectorLock", true, false)
	_check(not lock.visible, "Cotton Bowl door remained locked after all three reports")
	if await _travel(world, 4):
		_check_court(fair)
		await _check_garden_fence(world)
		var panel := fair._gate.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D
		var lift := fair._gate.position.y - fair._gate_y
		_check(fair.target_available(Fair.EXTRACTION) and lift >= (panel.shape as BoxShape3D).size.y,
			"Cotton Bowl extraction or stadium gate did not inherit the reports")
		await _travel(world, 0)
	_check(fair.missions == Fair.ALL_MISSIONS, "Final unlock did not survive the return trip")
	if await _travel(world, 4):
		await _interact(world, Fair.EXTRACTION)
		var mechanisms := fair.objectives
		mechanisms.advance(3.1, world)
		_check(mechanisms.bars() == 1 and not world._stage_clear_emitted, "Rescue skipped transmission")
		player.global_position += Vector3.RIGHT * 13.
		mechanisms.advance(10., world)
		_check(mechanisms.bars() == 1 and not world._stage_clear_emitted, "Unattended rescue advanced or reset")
		player.global_position -= Vector3.RIGHT * 13.
		mechanisms.advance(6., world)
		_check(mechanisms.bars() == 3 and world._stage_clear_emitted, "Rescue did not resume")


func _recover_wheel(world) -> void:
	var task: Fair.Objectives = world._texas_fair.objectives
	var works := task._props._works
	var socket := task.targets[task.SOCKET]
	_check(socket.collision_layer == 0 and not works._valves[task.SOCKET].wheel.visible and works._socket.visible,
		"Empty stem has a wheel or accepts sauce")
	var before := task.bits
	world._record_splat(socket, socket.global_position, Vector3.RIGHT, world._local)
	world.perform_context_action(1, "texas_fair", task.FIT_WHEEL)
	_check(before == task.bits, "Greased or installed an absent wheel")
	task._loot_rng.seed = 34
	var kills := 0
	for id: int in world._texas_encounters.active_enemies.duplicate():
		var enemy: MayoEnemy = world.enemy_at(id)
		if not enemy.is_alive() or enemy.get_meta(&"fair_sector", 0) != 1:
			continue
		enemy.global_position = Vector3(-97, 1, 131)
		# A still-buried PopLote ignores damage and is not a kill.
		if not enemy.take_sauce_hit(Vector3.INF, enemy.health):
			continue
		kills += 1
		await process_frame
		await physics_frame
		if task.drop_position(task.bits).is_finite() or kills == task.GUARANTEE_AT:
			break
	var drop := task.drop_position(task.bits)
	_check(drop.is_finite() and works._spare.visible and kills <= task.GUARANTEE_AT,
		"Real waterworks kills did not drop a valve")
	if not drop.is_finite():
		return
	var held := task.bits
	task.enemy_defeated(world, Vector3(-110, 1, 130))
	_check(task.bits == held and drop.distance_to(Vector3(-97, 1, 131)) < 2., "Duplicate or misplaced loot")
	await _interact(world, task.TAKE_WHEEL)
	_check((task.bits & task.WHEEL_MASK) == task.CARRIED and not works._spare.visible, "Cannot pick up valve")
	await _interact(world, task.FIT_WHEEL)
	_check(task.fitted(task.bits) and works._valves[task.SOCKET].wheel.visible and not works._socket.visible
		and socket.collision_layer == task.SAUCE_LAYER, "Fitted wheel did not accept oil")


func _complete_mission(world, mission: int) -> void:
	var fair: Fair = world._texas_fair
	var mechanisms := fair.objectives
	await _interact(world, mission)
	_check(fair.pending_mission == -1, "Interaction skipped the mission mechanism")
	if mission == 1:
		_check_pen_gate(fair, false)
		world.perform_context_action(1, "texas_fair", mechanisms.BELL_ACTION)
		_check(not mechanisms.bits & mechanisms.BELL, "Rang the bell through a closed pen")
		var host: MayoPlayer = world._local.player
		host.global_position = mechanisms.action_point(mechanisms.PEN_ACTION) + Vector3.BACK * 1.2
		host.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		world.perform_context_action(1, "texas_fair", mechanisms.PEN_ACTION)
		_check(not mechanisms.bits & mechanisms.OPEN, "Opened the pen before the pig was fed")
		await _feed_pig(world)
		host.global_position = mechanisms.action_point(mechanisms.PEN_ACTION) + Vector3.BACK * 1.2
		host.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		world.perform_context_action(1, "texas_fair", mechanisms.PEN_ACTION)
		_check(not mechanisms.bits & mechanisms.OPEN, "Opened the pen before the chicks were home")
		await _return_chicks(world)
		for index in [mechanisms.PEN_ACTION, mechanisms.BELL_ACTION]:
			if world == server_world and is_instance_valid(client_world):
				var guest: MayoPlayer = world._shooters[client_world._local.peer_id].player
				guest.global_position = mechanisms.action_point(index) + Vector3.BACK * _approach(index)
				guest.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
				await physics_frame
				var before := mechanisms.bits
				client_world._net.request_context_action("texas_fair", index)
				_check(await _until(func(): return mechanisms.bits != before and \
						client_world._texas_fair.objectives.bits == mechanisms.bits, 240),
					"Guest could not synchronize pen action %d" % index)
			else:
				await _interact(world, index)
			if index == mechanisms.PEN_ACTION:
				await _until(func(): return mechanisms._props._pen.position.x < -60.93, 120)
				_check_pen_gate(fair, true)
				if world == server_world and is_instance_valid(client_world):
					var peer: Fair = client_world._texas_fair
					await _until(func(): return peer.objectives._props._pen.position.x < -60.93, 120)
					_check_pen_gate(peer, true)
		_check(not mechanisms.can_use(1), "Generator started before cows moved")
		mechanisms.advance(Fair.Objectives.Herd.HERD_SECONDS + 1., world)
		# The bell's waves were queued all at once; this checks the mission.
		world._texas_encounters._queued.clear()
	else:
		var offset := mechanisms.VALVE_COUNT
		if mission == 0:
			await _recover_wheel(world)
		# Actual firing positions on the path. Testing just in front of each
		# wheel can miss a lamp or locker in the player's line of sight.
		var firing_line := [Vector2(-57., 146.8), Vector2(-80.97, 146.38), Vector2(-115.5, 132.),
			Vector2(-115.4, 117.45), Vector2(-124.2, 93.15)]
		for index: int in ([3, 1, 4, 0, 2] if mission == 0 else [offset + 2, offset, offset + 1]):
			var target: StaticBody3D = mechanisms.targets[index]
			var at := target.global_position
			var from := at + target.global_basis.z * 7.
			if mission == 0:
				var point: Vector2 = firing_line[index]
				from = Vector3(point.x, 2.24, point.y)
			var ray := PhysicsRayQueryParameters3D.create(from, at, world.GAMEPLAY_RAY_MASK)
			ray.exclude = world.sauce_self_exclusions(world._local)
			var contact: Dictionary = world.cast_sauce_ray(world.get_world_3d().direct_space_state, ray)
			_check(contact.get("collider") == target, "Sauce could not hit %s: %s" % [target.name, contact])
			if contact.get("collider") != target:
				continue
			if mission == 0:
				var before := mechanisms.bits
				world._record_splat(target, contact.position, contact.normal, world._local, true, ContaminationGrid.KIND_MUSTARD)
				world._record_splat(target, contact.position, contact.normal, world._local, false, ContaminationGrid.KIND_MAYO)
				_check(mechanisms.bits == before, "Mustard or cosmetic spray greased a valve")
				for coat in range(1, mechanisms.Waterworks.COATS):
					for duplicate in 2:
						world._record_splat(target, contact.position, contact.normal, world._local, true, ContaminationGrid.KIND_MAYO)
					_check(mechanisms.valve_level(mechanisms.bits, index) == coat
						and target.collision_layer != 0 and not mechanisms._props._works._water[index].visible,
						"Invalid uptake at valve %d coat %d" % [index, coat])
					mechanisms.advance(mechanisms.OIL_INTERVAL + .01, world)
			world._record_splat(target, contact.position, contact.normal, world._local, true, ContaminationGrid.KIND_MAYO)
			var after := mechanisms.bits
			world._record_splat(target, contact.position, contact.normal, world._local)
			_check(after == mechanisms.bits and after & (1 << index), "Missing or duplicate hit")
			if mission == 0:
				_check(mechanisms._props._works._water[index].visible and target.collision_layer == 0
					and mechanisms._props._works._pump.visible == ((after & mechanisms.VALVES) == mechanisms.VALVES),
					"Attraction or pump failed at valve %d" % index)
	if mission != 0:
		await _interact(world, mission)


## Zone 2 starts with the gourmet pig (2026-12-28): the guest asks for the
## order when there is one, then sauce from the aisle serves both plates.
func _feed_pig(world) -> void:
	var fair: Fair = world._texas_fair
	var mechanisms := fair.objectives
	var talk := mechanisms.PIG_ACTION
	if world == server_world and is_instance_valid(client_world):
		var guest: MayoPlayer = world._shooters[client_world._local.peer_id].player
		guest.global_position = mechanisms.action_point(talk) + Vector3.RIGHT * 3.
		guest.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		var before := mechanisms.bits
		client_world._net.request_context_action("texas_fair", talk)
		_check(await _until(func(): return mechanisms.bits != before and \
				client_world._texas_fair.objectives.bits == mechanisms.bits, 240),
			"Guest could not ask the pig for its order")
	else:
		await _interact(world, talk)
	var menu := mechanisms.dishes(mechanisms.bits)
	_check(menu.x >= 0 and menu.y >= 0, "The pig gave no order")
	var kind: int = world._local.sauce_kind
	for plate in 2:
		if plate == 1:
			# One course at a time: the second plate opens after the first is eaten.
			await create_timer(Fair.Objectives.Order.NEXT_COURSE_MSEC / 1000. + .3).timeout
		var target: StaticBody3D = mechanisms.targets[mechanisms.FIRST_PLATE + plate]
		var at := target.global_position
		# Since the hall's west door (2026-12-29) the aisle fills quickly; a
		# monster at the rail is not what this checks.
		_clear_enemies(world, at, 8.)
		await physics_frame
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.RIGHT * 3.4, at, world.GAMEPLAY_RAY_MASK)
		ray.exclude = world.sauce_self_exclusions(world._local)
		var contact: Dictionary = world.cast_sauce_ray(world.get_world_3d().direct_space_state, ray)
		_check(contact.get("collider") == target, "Sauce could not reach plate %d: %s" % [plate, contact])
		if contact.get("collider") != target:
			continue
		for sauce in 3:
			if Fair.Objectives.Order.accepts(menu[plate], sauce):
				world._local.sauce_kind = sauce
				break
		world._record_splat(target, contact.position, contact.normal, world._local)
	world._local.sauce_kind = kind
	_check(mechanisms.pig_fed(mechanisms.bits), "The pig did not eat both plates")
	if is_instance_valid(client_world) and world == server_world:
		_check(await _until(func(): return client_world._texas_fair.objectives.bits == mechanisms.bits, 240),
			"Guest did not see the pig eat")


## The hen's three lost chicks (2026-12-29). Online the guest asks the hen,
## calls every chick from its spot and walks it to the fence; the host brings
## it home and the guest sees the same word.
func _return_chicks(world) -> void:
	var fair: Fair = world._texas_fair
	var mechanisms := fair.objectives
	var online: bool = world == server_world and is_instance_valid(client_world)
	var walker: MayoPlayer = world._local.player
	if online:
		walker = world._shooters[client_world._local.peer_id].player
	var steps: Array = [Task.CHICKEN_ACTION]
	for chick in Task.Chicks.COUNT:
		steps.append(Task.CHICK_ACTION + chick)
	for index: int in steps:
		var before := fair.progress_state()
		for edge in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
			var reach: float = 3. if index == Task.CHICKEN_ACTION else 1.2
			var at: Vector3 = mechanisms.action_point(index) + edge * reach
			at.y = MayoPlayer.CAPSULE_HEIGHT * .5
			_place_walker(world, walker, at)
			await physics_frame
			if online:
				client_world._net.request_context_action("texas_fair", index)
				await _until(func(): return fair.progress_state() != before, 30)
			else:
				world.perform_context_action(1, "texas_fair", index)
			if fair.progress_state() != before:
				break
		_check(fair.progress_state() != before, "Task %d of the hen's request did nothing" % index)
		if index == Task.CHICKEN_ACTION:
			_check(mechanisms.stock & Task.TALKED, "The hen did not ask for her chicks")
			var groups := []
			for chick in Task.Chicks.COUNT:
				var spot := Task.chick_spot(mechanisms.stock, chick)
				groups.append(0 if spot < 3 else 1 if spot < 6 else 2)
			_check(groups == [0, 1, 2], "The chicks did not hide one in each part: %s" % [groups])
			continue
		var chick := index - Task.CHICK_ACTION
		var state := Task.chick_state(mechanisms.stock, chick)
		var caller: int = client_world._local.peer_id if online else world._local.peer_id
		_check(state >= 1 and state <= 4 and mechanisms._follow_peers[chick] == caller,
			"Chick %d did not follow its caller" % chick)
		var fence := mechanisms.to_global(Task.Chicks.FENCE_POINT) + Vector3.BACK * 1.5
		fence.y = MayoPlayer.CAPSULE_HEIGHT * .5
		_place_walker(world, walker, fence)
		_check(await _until(func(): return Task.chick_state(mechanisms.stock, chick) == Task.CHICK_HOME, 120),
			"Chick %d did not go home at the fence" % chick)
	_check(Task.chicken_done(mechanisms.bits, mechanisms.stock), "The hen's chicks are not all home")
	if online:
		_check(await _until(func(): return client_world._texas_fair.objectives.stock == mechanisms.stock, 240),
			"Guest did not see the chicks come home")


func _clear_enemies(world, at: Vector3, radius: float) -> void:
	for index in world._enemies.size():
		var enemy = world._enemies[index]
		if enemy is Fair.Objectives.Encounters.Enemy and not enemy.vanished \
				and enemy.global_position.distance_to(at) < radius:
			world._texas_encounters.hide_enemy(enemy, index, false)


## Online, put the guest's own body there too, so its next snapshot agrees.
func _place_walker(world, walker: MayoPlayer, at: Vector3) -> void:
	walker.global_position = at
	if world == server_world and is_instance_valid(client_world) and walker != world._local.player:
		client_world._local.player.global_position = at


func _check_pen_gate(fair: Fair, opened: bool) -> void:
	var props := fair.objectives._props
	var guard := props._barrier
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-43, 1, 26), Vector3(-43, 1, 22),
		StageBoundary.GUARD_MASK)
	var hit := fair.get_world_3d().direct_space_state.intersect_ray(ray)
	_check((hit.get("collider") == guard) == not opened, "Pen collision and latch disagree")
	if not opened:
		return
	# A swung-open leaf used to cross the rear route at (-49.15, 18.25)
	# even after disabling its collision. Keep the entire panel at the fence.
	for piece: MeshInstance3D in props._pen.get_children():
		var box := piece.global_transform * piece.get_aabb()
		_check(box.end.x < -49.0 and box.position.z > 24.11 and box.end.z < 24.56,
			"Pen gate outside the fixed fence strip at %s" % box)


func _check_barricade_sauce(world, fair: Fair) -> ContaminableObject:
	var paint := fair.get_node("BarricadePaint")
	var space := fair.get_world_3d().direct_space_state
	for x in range(-60, -42):
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 1.4, 174),
			Vector3(x, 1.4, 153), world.GAMEPLAY_RAY_MASK)
		var hit: Dictionary = world.cast_sauce_ray(space, query)
		var surface := hit.get("collider") as ContaminableObject
		if not is_instance_valid(surface) or surface.get_parent() != paint:
			continue
		var index: int = world._walls.find(surface)
		world._record_splat(surface, hit.position, hit.normal, world._local, false,
			ContaminationGrid.KIND_KETCHUP)
		_check(index >= 0 and surface.painted_cell_count() > 0, "Fair rail missed the sauce stain")
		return surface
	_check(false, "No plaza rail intercepted a sauce ray")
	return null


func _approach_points(fair: Fair, sector: int) -> PackedVector3Array:
	var points := PackedVector3Array([Sectors.door(sector, 0)])
	if sector == 4:
		points.append(Vector3(15, 0, 83))
		points.append(fair._marker("StadiumGate").position)
		return points
	var road := fair._streets.get_child(sector)
	for xy: Vector2 in road.outbound.slice(0, 3):
		points.append(Vector3(xy.x, 0, xy.y))
	return points


func _check_court(fair: Fair) -> void:
	var sector := fair.active_sector
	for i in fair.objectives.targets.size():
		# The pig's plates (zone 2) only take sauce between its order and its meal.
		var enabled := (1 if i < Fair.Objectives.VALVE_COUNT else 3 if i < fair.objectives.FIRST_PLATE else -1) == sector
		if i == Fair.Objectives.SOCKET and not Fair.Objectives.fitted(fair.objectives.bits):
			enabled = false
		_check((fair.objectives.targets[i].collision_layer != 0) == enabled,
			"Sauce target enabled in the wrong district")
	if sector == 0:
		return
	var court := fair._sector_art.get_node("Court") as MeshInstance3D
	var solid := fair._sector_art.get_node("CourtCollision/Shape") as CollisionShape3D
	_check(court.is_visible_in_tree() and court.mesh.resource_path == Sectors.SCENES + "Court%d.res" % sector
		and not solid.disabled and solid.shape.resource_path.ends_with("CourtSolid%d.res" % sector),
		"District model and collision did not switch together")
	_check(not fair._sector_entries.has_node("PlantingCurbs"), "Legacy curb collision overlaps the new district")
	if sector == 3:
		_check(court.get_aabb().size.y > 12., "Midway wheel is missing from the compact fair")


func _check_woodland(fair: Fair) -> void:
	var forest = fair.get_node("FairWoodland")
	forest.update_lod_at(Vector3(274, 2, 180))
	var instances := 0
	var levels := {}
	var quadrants := [0, 0, 0, 0]
	var midway_backdrop := 0
	var backdrop := Rect2(74, 350, 580, 218)
	var planted := {}
	for tile in forest._tiles:
		levels[tile.lod] = true
		instances += tile.view.multimesh.instance_count
		for pose: Transform3D in tile.placements:
			var at := pose.origin
			var quadrant := int(at.x >= 0.0) + 2 * int(at.z >= 0.0)
			quadrants[quadrant] += 1
			if at.y > 0.0:
				planted[Vector2(at.x, at.z)] = true
			_check(not Fair.Layout.in_lane(at), "A tree is planted in a mission route at %s" % at)
			if backdrop.has_point(Vector2(at.x, at.z)):
				midway_backdrop += 1
	_check(levels.size() == 3 and instances > 3000 and forest._tiles.size() < instances / 5.0,
		"Fair woodland must batch dense planting with all three LODs")
	_check(quadrants.min() >= 500 and midway_backdrop >= 240,
		"Fair woodland needs continuous coverage across the map and behind the Midway")
	for variant: Array in forest._models:
		_check(variant[0].surface_get_array_index_len(0) > variant[1].surface_get_array_index_len(0)
			and variant[1].surface_get_array_index_len(0) > variant[2].surface_get_array_index_len(0),
			"Each tree LOD must reduce geometry at a distance")
	var planters: MultiMesh = forest.get_node("MidwayTreePlanters").multimesh
	var trunks := forest.get_node("MidwayTreeTrunks") as StaticBody3D
	_check(planters.instance_count >= 12 and trunks.get_child_count() == planters.instance_count
		and planted.size() == planters.instance_count,
		"Midway planters and trunk collision disagree")
	# The headless renderer does not retain MultiMesh transform readbacks.
	for trunk: CollisionShape3D in trunks.get_children():
		_check(planted.erase(Vector2(trunk.position.x, trunk.position.z)), "Midway trunk moved away from its tree")
	_check(forest._far.size() > 2 and forest._far.size() < forest._tiles.size(),
		"Far foliage needs spatial bounds while retaining batched draws")
	for camera_at in [Vector3(404, 3, 278), Vector3(-430, 3, -266), Vector3(0, 3, 170)]:
		forest.update_lod_at(camera_at)
		var drawn := 0
		for tile in forest._tiles:
			if tile.view.visible:
				drawn += tile.view.multimesh.instance_count
		for batch in forest._far.values():
			var bounds: AABB = batch.mesh_batch.custom_aabb
			_check(bounds.size.x < 420 and bounds.size.z < 420,
				"Far foliage should be culled in local cells")
			drawn += batch.mesh_batch.visible_instance_count if batch.mesh_batch.visible_instance_count >= 0 \
				else batch.mesh_batch.instance_count
		_check(drawn == instances, "Camera movement dropped or duplicated woodland LOD instances")


func _check_approach_bake(fair: Fair, sector: int) -> void:
	var points := _approach_points(fair, sector)
	var paving := load(Sectors.SCENES + "CourtPaving%d.res" % sector) as Mesh
	var faces := paving.get_faces()
	if sector < 4:
		faces.append_array(fair._streets.get_child(sector)._floor)
		_check(points[1].is_equal_approx(points[0] + Sectors.inside(sector, 0) * Sectors.ARRIVAL_DEPTH),
			"Road missed the door threshold in district %d" % sector)
	for section in range(1, points.size() - 1):
		var from := points[section]
		var to := points[section + 1]
		var across := (to - from).normalized().cross(Vector3.UP)
		for metre in ceili(from.distance_to(to)):
			var center := from.move_toward(to, metre)
			for lane: float in [-2.0, 0.0, 2.0]:
				var at := center + across * lane
				var covered := false
				for i in range(0, faces.size(), 3):
					if Geometry3D.segment_intersects_triangle(at + Vector3.UP, at - Vector3.UP,
							faces[i], faces[i + 1], faces[i + 2]) != null:
						covered = true
						break
				if not covered:
					_check(false, "Approach %d has an unpaved gap at %s" % [sector, at])
					return


func _walk_onto_west_approach(player: MayoPlayer) -> void:
	var previous := player.global_position
	var old_velocity := player.velocity
	var old_injection := player.use_injected_input
	var old_move := player.input_move
	player.use_injected_input = true
	for side: float in [-1.0, 1.0]:
		player.global_position = Vector3(-34, MayoPlayer.CAPSULE_HEIGHT * .5 + .10, 120 + side * 4.8)
		player.velocity = Vector3.ZERO
		for tick in 100:
			await physics_frame
			var drive := player.global_basis.inverse() * (Vector3.FORWARD * side)
			player.input_move = Vector2(drive.x, drive.z)
			player._simulate_movement(1.0 / Engine.physics_ticks_per_second)
			if absf(player.global_position.z - 120.0) <= .5:
				break
		var reached := absf(player.global_position.z - 120.0) <= .5
		var last_hit := player.get_last_slide_collision()
		var blocker: Object = last_hit.get_collider() if last_hit != null else null
		_check(reached and absf(player.global_position.y - MayoPlayer.CAPSULE_HEIGHT * .5) < .16,
			"Walking onto the west approach from side %s was blocked at %s by %s"
			% [side, player.global_position, blocker])
	player.global_position = previous
	player.velocity = old_velocity
	player.use_injected_input = old_injection
	player.input_move = old_move


func _curb_shape(curbs: MeshInstance3D) -> ConcavePolygonShape3D:
	var collider := curbs.get_child(0).get_child(0) as CollisionShape3D
	return collider.shape as ConcavePolygonShape3D


func _check_entrance_curb(fair: Fair) -> void:
	await physics_frame
	await physics_frame
	var curbs := fair._sector_entries.get_node("PlantingCurbs") as MeshInstance3D
	var shape := _curb_shape(curbs)
	var collision_triangles := shape.get_faces().size() / 3
	var render_triangles := curbs.mesh.get_faces().size() / 3
	_check(collision_triangles > 0 and collision_triangles < render_triangles,
		"Curb collision retained the visual subdivisions")
	print("Texas Fair entrance curb triangles: %d collision / %d visual" % [collision_triangles, render_triangles])
	# The old gate is scenery now. Sample the long planting strip inside the new entrance.
	for z in [303.0, 307.0, 311.0, 315.0, 319.0, 323.0, 327.0]:
		var query := PhysicsRayQueryParameters3D.create(Vector3(32, 1, z),
			Vector3(32, -.3, z), GardenFence.ACTOR_MASK)
		var hit := fair.get_world_3d().direct_space_state.intersect_ray(query)
		_check(hit.get("collider") == curbs.get_child(0) and hit.position.y >= .12,
			"Curb collision did not cover the visible top at Z = %s" % z)
	_check(curbs.get_aabb().end.z < 348.0, "Entrance curbs continued past the new fence")


# The food truck verge used to stop the capsule when starting close to
# the curb. Check from both sides with the actual player and map colliders.
func _cross_entrance_curb(player: MayoPlayer) -> void:
	var original := player.global_position
	var injection := player.use_injected_input
	var motion := player.input_move
	var sprint := player.input_run
	player.use_injected_input = true
	var delta := 1.0 / Engine.physics_ticks_per_second
	for x: float in [-32, 32]:
		var center := Vector3(x, MayoPlayer.CAPSULE_HEIGHT * .5 + .005, 305.94)
		for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
			for run in [false, true]:
				player.teleport_to(center - direction * .72)
				player.input_move = Vector2.ZERO
				for tick in 4:
					player._simulate_movement(delta)
				player.input_run = run
				var drive := player.global_basis.inverse() * direction
				player.input_move = Vector2(drive.x, drive.z)
				for tick in 60:
					player._simulate_movement(delta)
					if not player.is_on_floor():
						_check(false, "Lost floor contact at %s" % player.global_position)
						break
					if (player.global_position - center).dot(direction) > 1.05:
						break
				_check((player.global_position - center).dot(direction) > 1.05,
					"Blocked while crossing the truck verge at %s" % player.global_position)
	player.teleport_to(original)
	player.use_injected_input = injection
	player.input_move = motion
	player.input_run = sprint


func _check_garden_fence(world) -> void:
	await physics_frame
	await physics_frame
	var fair: Fair = world._texas_fair
	var region := fair.active_sector
	var boundary: StaticBody3D = fair._sector_entries.get_node("GardenFenceBoundary")
	var outline: Array = GardenFence.OUTLINES[region]
	var barricade := fair._sector_entries.get_node_or_null("SurvivorBarricade")
	if region in [0, 1, 3]:
		_check(barricade != null and barricade.get_child_count() >= 4
			and barricade.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"Fair rails should follow the existing actor boundary with no extra blockers")
	var space := fair.get_world_3d().direct_space_state
	var player: MayoPlayer = world._local.player
	var enemy: MayoEnemy = world._enemies[world._texas_encounters.active_enemies[0]]
	var jump_rise := player.jump_speed ** 2 / (2.0 * player.fall_gravity)
	var player_stopped := false
	var enemy_stopped := false
	var sauce_crossed := false
	_check(boundary.get_child_count() == outline.size() and boundary.collision_mask == 0
		and boundary.collision_layer == GardenFence.ACTOR_MASK, "Incorrect fence collision geometry")
	for index in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		var center := (a + b) * 0.5
		var normal := (b - a).orthogonal().normalized()
		var origin := Vector3(center.x + normal.x * 3.5, jump_rise, center.y + normal.y * 3.5)
		var travel := Vector3(-normal.x, 0, -normal.y) * 7.0
		if not GardenFence.contains(region, origin):
			origin += travel
			travel = -travel
		var eye := origin + Vector3.UP
		var wall_ray := PhysicsRayQueryParameters3D.create(eye, eye + travel, GardenFence.ACTOR_MASK)
		_check(space.intersect_ray(wall_ray).get("collider") == boundary,
			"Fence segment %d in region %d left a gap" % [index, region])
		var sauce_ray := PhysicsRayQueryParameters3D.create(eye, eye + travel, world.GAMEPLAY_RAY_MASK)
		var shot: Dictionary = world.cast_sauce_ray(space, sauce_ray)
		_check(shot.get("collider") != boundary, "A sauce ray struck the garden fence")
		if not shot.is_empty():
			continue
		sauce_crossed = true
		player_stopped = player_stopped or _actor_hits_fence(player, origin, travel,
			MayoPlayer.CAPSULE_HEIGHT * .5, boundary)
		enemy_stopped = enemy_stopped or _actor_hits_fence(enemy, origin, travel, enemy.stand_height(), boundary)
	_check(player_stopped and enemy_stopped and sauce_crossed,
		"Region %d must block jumping actors while still allowing sauce casts" % region)


func _actor_hits_fence(actor: CharacterBody3D, origin: Vector3, travel: Vector3, height: float,
		boundary: StaticBody3D) -> bool:
	var hit := KinematicCollision3D.new()
	var from := Transform3D(actor.global_basis, origin + Vector3.UP * height)
	return actor.test_move(from, travel, hit) and hit.get_collider() == boundary


func _check_barricade_health_bar(world) -> void:
	var player: MayoPlayer = world._local.player
	var enemy: MayoEnemy = world._enemies[world._texas_encounters.active_enemies[0]]
	var player_start := player.global_position
	var enemy_start := enemy.global_position
	var enemy_processing := enemy.is_physics_processing()
	enemy.set_physics_process(false)
	player.global_position = Vector3(-51, 2, 174)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.global_position = player.global_position
	camera.look_at(camera.global_position + Vector3.FORWARD)
	var hud := HealthHud.new()
	hud.world = world
	hud.frame = Rect2(Vector2.ZERO, camera.get_viewport().get_visible_rect().size)
	enemy.global_position = Vector3(-51, 2, 168)
	await physics_frame
	_check(hud.enemy_bar_rect(enemy, camera).has_area(), "Enemy on the near side lost its health bar")
	enemy.global_position = Vector3(-51, 2, 155)
	for tick in HealthHud.ENEMY_SIGHT_REFRESH_TICKS + 1:
		await physics_frame
	_check(not hud.enemy_bar_rect(enemy, camera).has_area(), "Health bar leaked across the plaza barricade")
	enemy.global_position = enemy_start
	enemy.set_physics_process(enemy_processing)
	player.global_position = player_start
	hud.free()
	camera.queue_free()


func _approach(target: int) -> float:
	if target == Fair.EXTRACTION:
		return 2.1
	return 1.7 if target in [3, 4, 5, Fair.Objectives.BELL_ACTION] else 1.2


func _interact(world, target: int) -> void:
	var player: MayoPlayer = world._local.player
	var fair: Fair = world._texas_fair
	for edge in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
		player.global_position = fair.objectives.action_point(target) + edge * _approach(target)
		player.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		var before := fair.progress_state()
		world.perform_context_action(1, "texas_fair", target)
		if fair.progress_state() != before:
			return


func _travel(world, sector: int) -> bool:
	var fair: Fair = world._texas_fair
	var player: MayoPlayer = world._local.player
	var from := fair.active_sector
	var door := Sectors.door(from, sector)
	var facing := Sectors.inside(sector, from)
	var doors := fair._refuge_doors
	_check(door.is_equal_approx(Sectors.door(sector, from))
		and facing.is_equal_approx(-Sectors.inside(from, sector)),
		"The two sides of a door must share one threshold and face opposite ways")
	player.global_position = Sectors.arrival(from, sector, 0)
	_check(fair.sector_door_near(player.global_position) == sector,
		"The door cannot be used from its approach")
	world.perform_context_action(1, "fair_sector", sector)
	var arrived := await _until(func(): return fair.active_sector == sector and world._fair_pending_sector < 0, 240)
	_check(arrived, "Did not arrive in sector %d" % sector)
	if arrived:
		_check_overview(fair)
		_check(doors == fair._refuge_doors, "The shared doors were replaced on transition")
		for slot in 4:
			var position := Sectors.arrival(sector, from, slot)
			_check(GardenFence.contains(sector, position) and fair.sector_door_near(position) == from,
				"Arrival slot %d is outside the playable side of the matching door" % slot)
			var pose := Transform3D(Basis.IDENTITY, position)
			_check(not player.test_move(pose, facing * .7),
				"Arrival slot %d is blocked in sector %d" % [slot, sector])
		var arrival := player.global_position - door
		_check(arrival.dot(facing) > 0.0
			and (-player.global_basis.z).dot(facing) > .99,
			"The player did not arrive facing away from the same threshold")
		if sector != 0:
			await physics_frame
			_check_passage_route(fair, player, sector)
	return arrived


func _check_passage_route(fair: Fair, player: MayoPlayer, sector: int) -> void:
	var point := Sectors.door(sector, 0) + Sectors.inside(sector, 0) * Sectors.ARRIVAL_DEPTH
	var clearance := Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5 + .08)
	var points := _approach_points(fair, sector)
	# Check the permanent walkway all the way to the first bend. The shortened
	# routes put the first patrols on that bend, beyond the doorway checks.
	var patrols: Array[MayoEnemy] = []
	for finish: Vector3 in points.slice(1):
		var hit := KinematicCollision3D.new()
		var motion := finish - point
		while player.test_move(Transform3D(Basis.IDENTITY, point + clearance), motion, hit, .001, false):
			var guard := hit.get_collider() as MayoEnemy
			if guard != null and guard not in patrols:
				patrols.append(guard)
				player.add_collision_exception_with(guard)
				continue
			_check(false, "Passage %d blocked near %s by %s" % [sector, hit.get_position(), hit.get_collider()])
			break
		point = finish
	for guard in patrols:
		player.remove_collision_exception_with(guard)


func _check_overview(fair: Fair) -> void:
	var material: ShaderMaterial = fair._paint["fair_palette"]
	_check(material.get_shader_parameter("in_side_court") == (fair.active_sector in [1, 3]),
		"Courtyard kept the previous district's ground shadow")
	for landmark in SHARED_LANDMARKS:
		var shared_mesh := fair.art.get_node_or_null(NodePath(String(landmark))) as Node3D
		_check(is_instance_valid(shared_mesh) and shared_mesh.is_visible_in_tree(),
			"Landmark %s disappeared while visiting sector %d" % [landmark, fair.active_sector])
		_check(fair._sector_art.find_child(landmark, true, false) == null,
			"Landmark %s is duplicated in the active district" % landmark)
	_check(fair._overview_districts.size() == Sectors.NAMES.size(), "Missing baked district scenery")
	for sector in fair._overview_districts.size():
		var district := fair._overview_districts[sector]
		if sector == 0:
			_check(district.get_child_count() == 0, "Hub scenery duplicated the shared hall")
			continue
		_check(district.visible == (sector != fair.active_sector) and district.get_child_count() == 1,
			"District %d has missing or overlapping overview scenery" % sector)
		var piece := district.get_node("FarCourt") as MeshInstance3D
		if sector == fair.active_sector:
			_check(piece.mesh == null, "Active district %d retained its overview mesh" % sector)
		else:
			_check(piece.mesh != null and piece.mesh.resource_path == Sectors.OVERVIEW % sector
				and piece.material_override == fair._paint["fair_palette"],
				"Missing district %d overview mesh or material" % sector)


func _check_refuge_workbench(world, fair: Fair, player: MayoPlayer) -> void:
	var original := player.global_position
	var owned: int = world._local.owned_parts
	var equipped: int = world._local.sauce_part
	var coins: int = world._local.coins
	var interior := fair.get_node("CentralRefugeInterior")
	_check(interior.find_children("ShelterSurvivor*", "Node3D", false, false).size() == 18,
		"All shelter survivors should be present in the hub")
	var rations := interior.get_node("ShelterFurniture/RationStation")
	var stew := rations.get_node("StewSurface") as MeshInstance3D
	var steam := rations.get_node("StewSteam") as CPUParticles3D
	_check(stew.material_override is ShaderMaterial and steam.emitting
		and rations.has_node("CannedRations") and rations.has_node("ServingTrays"),
		"The kitchen should have canned supplies and a simmering stockpot")
	var cylinder := interior.get_node("ShelterFurniture/StockpotCollision") as CollisionShape3D
	var shape := cylinder.shape as CylinderShape3D
	var broth := stew.to_global(stew.get_aabb().get_center())
	_check(broth.distance_to(Refuge.STEW_AT) < .01 and absf(steam.global_position.y - broth.y - .10) < .01
		and absf(cylinder.global_position.y + shape.height * .5 - broth.y - .195) < .01
		and shape.height <= 1.51, "Stockpot, stew, steam and collision do not agree")
	for district in range(1, 5):
		var arrival := Sectors.arrival(0, district, 0)
		var crossing := Vector3(arrival.x, arrival.y, Sectors.SIDE_DOOR_Z)
		var middle := Vector3(0, arrival.y, Sectors.SIDE_DOOR_Z)
		_check(not player.test_move(Transform3D(Basis.IDENTITY, arrival), crossing - arrival)
			and not player.test_move(Transform3D(Basis.IDENTITY, crossing), middle - crossing),
			"Shelter furniture blocked passage toward district %d" % district)
	_check(not world.buy_or_equip_sauce_part(player.peer_id, Parts.Part.FAN),
		"Workstation allowed a remote purchase")
	var yaw: float = world._local.aim_yaw
	world._local.aim_yaw = PI
	player.global_position = Vector3(Refuge.SHOP.x, Refuge.SHOP_FRONT.y, 124.8)
	# 값은 달러 경제(luxury-economy)의 것이다: 가격표에서 읽는다.
	var fan_price := int(Parts.CATALOG[Parts.Part.FAN][3])
	world._local.coins = fan_price + 11
	var key := InputEventAction.new()
	key.action = &"interact"
	key.pressed = true
	world._unhandled_input(key)
	_check(world.texas_fair_context().is_empty() and not world._refuge_shop.visible
		and not world.buy_or_equip_sauce_part(player.peer_id, Parts.Part.FAN),
		"The parts menu or purchase is available in the aisle")
	player.global_position = Refuge.SHOP_FRONT
	world._unhandled_input(key)
	_check(world._refuge_shop.visible and player.frozen, "Shelter interact did not open the parts menu")
	_check(world.buy_or_equip_sauce_part(player.peer_id, Parts.Part.FAN)
		and world._local.sauce_part == Parts.Part.FAN and world._local.coins == 11,
		"Workstation failed to buy and equip a part")
	_check(world.buy_or_equip_sauce_part(player.peer_id, Parts.Part.STANDARD)
		and world.buy_or_equip_sauce_part(player.peer_id, Parts.Part.FAN)
		and world._local.coins == 11, "Re-equipping an owned part charged the party")
	world._close_refuge_shop()
	var guest_at: Vector3 = Refuge.PEOPLE[1][3]
	player.global_position = guest_at + Vector3(0, 1.28, -2.85)
	world._unhandled_input(key)
	_check(not interior.is_visible_dialogue(), "Shelter NPC started talking across the aisle")
	player.global_position.z = guest_at.z - 2.4
	world._unhandled_input(key)
	_check(fair.get_node("CentralRefugeInterior").is_talking_to(1), "Shelter NPC did not respond")
	world._equip_sauce_part(world._local, equipped)
	world._local.owned_parts = owned
	world._local.coins = coins
	world._local.aim_yaw = yaw
	player.global_position = original


func _check_debug_player(world) -> void:
	var net: MayoNet = world._net
	var shooter = world._local
	var player: MayoPlayer = shooter.player
	var health := player.health
	var sauce: float = shooter.sauce
	var option := SauceDebug.PlayerOption
	_check(not net.request_debug_player_option(option.INVINCIBLE, true),
		"Player options worked with debug mode disabled")
	net.set_debug_mode(true)
	for id in SauceDebug.PLAYER_OPTIONS.size():
		_check(net.request_debug_player_option(id, true), "Could not enable debug option %d" % id)
	player.take_damage(10)
	_check(player.health == health and player.debug_speed_multiplier == 2.0,
		"Invincibility or movement multiplier was not applied")
	shooter.sauce = 1.0
	world._advance_sauce(shooter, .5, true)
	_check(shooter.sauce == 1.0, "Debug sauce drained during a stream")
	net.set_debug_mode(false)
	player.take_damage(10)
	world._advance_sauce(shooter, .5, true)
	_check(player.health < health and player.debug_speed_multiplier == 1.0 and shooter.sauce < 1.0,
		"Disabling debug mode did not restore regular player rules")
	player.health = health
	shooter.sauce = sauce


func _check_guest_counters(id: int, host: MayoPlayer, guest: MayoPlayer) -> void:
	var stations: Array = server_world._refill_stations
	var truck: Dictionary = stations[stations.find_custom(func(s): return s.get("vendor_type") == &"truck")]
	var bar: Dictionary = stations[stations.find_custom(func(s): return s.get("choice", false))]
	var other: int = (truck.sauce + 1) % 3
	host.global_position = truck.position + truck.facing * 1.2
	guest.global_position = host.global_position + truck.facing.cross(Vector3.UP)
	var shooter = server_world._shooters[id]
	for attempt in 2:
		server_world._local.sauce = .1
		_check(server_world.refill_for(1, -1) and server_world.local_sauce_kind() == truck.sauce,
			"A truck rerolled on repeat use")
	shooter.sauce = .12
	_check(not server_world.refill_for(id, other) and shooter.sauce < .2,
		"Guest bypassed a single-flavour counter")
	client_world._net.request_refill(-1)
	_check(await _until(func(): return shooter.sauce == 1.0 and shooter.sauce_kind == truck.sauce \
		and client_world.local_sauce_kind() == truck.sauce, 180), "Guest did not get the host's sauce")
	guest.global_position = bar.position + bar.facing * 1.4
	client_world._net.request_refill(other)
	_check(await _until(func(): return shooter.sauce_kind == other and client_world.local_sauce_kind() == other,
		180), "Explicit bar choice did not reach the host")
	_check(server_world.local_sauce_kind() == truck.sauce, "Guest changed host bottle")
	_check(not server_world.refill_for(id, 3), "Bar accepted an invalid choice")


func _check_station_healing(guest_id: int, guest: MayoPlayer) -> void:
	var previous := guest.global_position
	var shooter = server_world._shooters[guest_id]
	var station: Dictionary = server_world._refill_stations[0]
	guest.global_position = station.position + station.facing * 1.2
	shooter.sauce = 1.0
	shooter.sauce_kind = server_world.STATION_SAUCES[station.sauce]
	var client_player: MayoPlayer = client_world._local.player
	for fraction in [.35, .62]:
		guest.health = guest.max_health * fraction
		_check(await _until(func(): return client_player.health < client_player.max_health, 120),
			"Guest did not receive the damaged health state")
		client_world._net.request_refill(-1)
		_check(await _until(func(): return guest.health == guest.max_health \
			and client_player.health == client_player.max_health, 180),
			"Fair stall did not restore the guest's health with a full bottle")
	guest.global_position = previous


func _check_guest_movement(guest: MayoPlayer) -> void:
	var local: MayoPlayer = client_world._local.player
	_check(local.predict_local and not local.authority and not guest.predict_local
		and not client_world._shooters[1].player.predict_local, "Only the guest's own body should predict")
	client_world.debug_input_override = true
	await _until(func(): return local._last_ack > 0 and local.is_on_floor(), 120)
	# Withhold the host's replies for a few inputs. A snapshot-driven client
	# would remain fixed here even while the host was moving its body.
	server_world.set_physics_process(false)
	await _wait(3)
	var initial := local.global_position
	var ack := local._last_ack
	client_world.debug_input_move = Vector2.RIGHT
	await _wait(8)
	client_world.debug_input_move = Vector2.ZERO
	_check(local._last_ack == ack and local.global_position.x > initial.x + .1,
		"Guest movement waited for the next host snapshot")
	var moved := local.prediction_sequence
	server_world.set_physics_process(true)
	_check(await _until(func(): return local._last_ack > moved and guest.velocity.is_zero_approx() \
		and local.global_position.distance_to(guest.global_position) < .1, 180),
		"Guest did not reconcile after host snapshots resumed")
	client_world.debug_input_override = false
	local.use_injected_input = false


func _check_fair_snapshot_rows() -> void:
	var codec := MayoNet.new()
	codec.bind(server_world)
	var active: Array[int] = server_world._texas_encounters.active_enemies
	var stride: int = server_world.ENEMY_STATE_STRIDE + 1
	var full := codec._collect_fair_enemy_state(true)
	_check(active.size() < server_world.enemy_count() and full.size() == active.size() * stride,
		"Snapshot should cover only loaded fair enemies")
	for row in active.size():
		_check(int(full[row * stride]) == active[row], "Snapshot renumbered an enemy")
	# A full baseline is guaranteed once. Choose a tick without a refresh.
	codec._collect_fair_enemy_state(false)
	for tick in MayoNet.ENEMY_SNAPSHOT_REFRESH_PERIOD:
		if active.all(func(i): return (tick + 1 + i) % MayoNet.ENEMY_SNAPSHOT_REFRESH_PERIOD != 0):
			codec._enemy_snapshot_number = tick
			break
	var id := active.back() as int
	var enemy: MayoEnemy = server_world.enemy_at(id)
	var original := enemy.facing_yaw
	enemy.facing_yaw += .2
	var change := codec._collect_fair_enemy_state(false)
	_check(change.size() == stride and int(change[0]) == id
		and change.slice(1) == server_world.enemy_state(id, 1), "One turn should send exactly one enemy")
	var repeat := codec._collect_fair_enemy_state(false)
	_check(repeat.slice(-stride) == change, "Lost final enemy pose could not be recovered")
	enemy.facing_yaw = original
	# A continuous jet still uses the normal movement packets. Once it stops,
	# retransmit only the last sample. Movement may be ongoing during that tick.
	var hp := enemy.health
	var settled := PackedFloat32Array()
	for i in 3:
		enemy.health -= .125
		var live := codec._collect_fair_enemy_state(false, settled)
		_check(settled.is_empty() and live.slice(-stride + 1) == server_world.enemy_state(id, 1),
			"Damage queued a guaranteed update before the end of the jet")
	enemy.facing_yaw += .1
	codec._collect_fair_enemy_state(false, settled)
	_check(settled.size() == stride and int(settled[0]) == id and settled.slice(1) == server_world.enemy_state(id, 1),
		"Final HP of a moving enemy not confirmed")
	settled.clear()
	codec._collect_fair_enemy_state(false, settled)
	_check(settled.is_empty(), "Final HP was confirmed twice")
	enemy.facing_yaw = original
	enemy.health = hp
	codec.free()


func _check_prop_replication() -> void:
	# The individual rail parts are separate network walls, unlike the baked
	# workbench below. The same wall index must identify the same part.
	var rail := _check_barricade_sauce(server_world, server_world._texas_fair)
	if rail:
		var index: int = server_world._walls.find(rail)
		if index < 0 or index >= client_world._walls.size():
			_check(false, "Missing network wall for the plaza rail")
			return
		var peer_rail: ContaminableObject = client_world._walls[index]
		var stain := rail.cells_md5()
		_check(peer_rail.get_parent() == client_world._texas_fair.get_node("BarricadePaint")
			and peer_rail.position.is_equal_approx(rail.position)
			and await _until(func(): return peer_rail.cells_md5() == stain, 240),
			"Plaza rail stain landed on a different part on the guest")
	var at := Vector3(-15., 1.08, 128.95)
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.FORWARD * .6,
		at + Vector3.BACK * .15, server_world.GAMEPLAY_RAY_MASK)
	var hit: Dictionary = server_world.cast_sauce_ray(server_world.get_world_3d().direct_space_state, ray)
	var host: Fair.PropPaint = server_world._texas_fair._prop_paint[0]
	var guest: Fair.PropPaint = client_world._texas_fair._prop_paint[0]
	if hit.get("collider") != host:
		_check(false, "Workbench did not intercept the host's sauce")
		return
	server_world._record_splat(host, hit.position, hit.normal, server_world._local, false,
		ContaminationGrid.KIND_KETCHUP)
	var cells := host.snapshot_cells(5)
	_check(not cells.is_empty() and await _until(func(): return guest.snapshot_cells(5) == cells, 240),
		"Workbench stain did not arrive on the guest")
	# Fire from the guest's bottle at the neighbouring panel using the real
	# input packet, stream trajectory, host collision and splat broadcast.
	var remote: MayoPlayer = server_world._shooters[client_world._local.peer_id].player
	var local: MayoPlayer = client_world._local.player
	var origin := Vector3(-13., 1.28, 125.8)
	remote.teleport_to(origin)
	local.teleport_to(origin)
	client_world.debug_set_input(Vector2.ZERO, false, false)
	await _wait(6)
	client_world.debug_aim_at(Vector3(-13., 1.08, 128.95))
	client_world.debug_input_firing = true
	var initial := host.painted_face_cell_count(5)
	var landed := await _until(func(): return host.painted_face_cell_count(5) > initial, 90)
	client_world.debug_clear_input_override()
	_check(landed, "Guest firing failed to paint the workbench panel on the host")
	await _wait(45)
	_check(await _until(func(): return host.snapshot_cells(5) == guest.snapshot_cells(5) \
		and guest._dirty.is_empty(), 180), "The guest's bottle left different stains on the two peers")


func _check_guest_board(guest: MayoPlayer) -> void:
	var here := Vector3(Refuge.BOARD_DESK.x, Refuge.SHOP_FRONT.y, Refuge.BOARD_EDGE + .85)
	var host_fair: Fair = server_world._texas_fair
	var local_fair: Fair = client_world._texas_fair
	var before := host_fair.progress_state()
	guest.teleport_to(here)
	if not await _until(func(): return local_fair.board_in_reach(client_world._local.player.global_position), 180):
		_check(false, "Guest never reached briefing desk")
		return
	client_world._local.aim_yaw = 0.
	client_world._local.aim_pitch = 0.
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	client_world._unhandled_input(event)
	var board: Control = client_world._fair_board
	if board == null or not board.visible:
		_check(false, "Guest cannot open board")
		return
	var packets: int = client_world._net.debug_state_packets
	_check(await _until(func(): return client_world._net.debug_state_packets > packets, 120)
		and board.visible and server_world.gameplay_input_enabled(), "Briefing paused the host or closed on sync")
	# Receiving an objective packet must update the open card without
	# changing the guest's selection or persisting a test hit.
	board.zones[0].pressed.emit()
	var oil := (3 * Fair.Objectives.OIL_UNIT << 8) | (Fair.Objectives.OIL_UNIT << 2) | 1
	var order := (1 << Fair.Objectives.MENU_SHIFT) | (5 << (Fair.Objectives.MENU_SHIFT + 4)) \
		| (2 << Fair.Objectives.PLATE_SHIFT) | (1 << Fair.Objectives.COMPLAINT_SHIFT) | Fair.Objectives.WRONG_PLATE
	var drop := host_fair.objectives._drop_cell(Vector3(-97, 1, 131))
	var chicks := Fair.Objectives.TALKED | (1 << Fair.Objectives.SPOT_SHIFT) \
		| (4 << (Fair.Objectives.SPOT_SHIFT + 3)) | (7 << (Fair.Objectives.SPOT_SHIFT + 6))
	chicks = Fair.Objectives.with_chick(chicks, 2, Fair.Objectives.CHICK_HOME)
	var oiled := Fair.Objectives.snapshot(host_fair.missions, host_fair.pending_mission,
		host_fair.searched, host_fair.objectives.bits | oil | order | drop, chicks)
	server_world._commit_fair_state(oiled)
	_check(await _until(func(): return local_fair.progress_state() == oiled, 180)
		and board._finished == [true, false, false, false, false] and board.steps[4].text.contains("75")
		and board.steps[1].text.contains("25") and board.chart._valves == 1
		and local_fair.objectives.bars() == 0 and (local_fair.objectives.bits & Fair.Objectives.PIG_MASK) == order
		and (local_fair.objectives.bits & Fair.Objectives.WHEEL_MASK) == drop and local_fair.objectives.stock == chicks,
		"Remote valve progress collided with the radio, pig order or chicks")
	server_world._commit_fair_state(before)
	_check(await _until(func(): return local_fair.progress_state() == before, 180)
		and board._finished == [false, false, false, false, false] and board.chart._valves == 0,
		"The guest kept stale water repair markers")
	board.zones[2].pressed.emit()
	var hit := before
	hit.y |= (1 << Fair.Objectives.VALVE_COUNT) << 3
	server_world._commit_fair_state(hit)
	_check(await _until(func(): return local_fair.progress_state() == hit, 180)
		and board.visible and board.selected == 3 and board.steps[1].text.ends_with("1/3")
		and board._finished == [true, false, false], "Guest card missed live host progress")
	server_world._commit_fair_state(before)
	_check(await _until(func(): return local_fair.progress_state() == before, 180)
		and board.steps[1].text.ends_with("0/3"), "Guest card retained a stale count")
	board.zones[1].pressed.emit()
	board.action.pressed.emit()
	await _wait(5)
	_check(local_fair.tracked_sector == 2 and host_fair.tracked_sector == 0 and not board.visible
		and host_fair.progress_state() == before and local_fair.progress_state() == before
		and server_world._fair_door_votes.is_empty() and client_world._fair_door_votes.is_empty(),
		"Guest selection altered host objectives, votes or progress")


func _check_guest_shelter(id: int, host: MayoPlayer, guest: MayoPlayer) -> void:
	var fair: Fair = server_world._texas_fair
	var remote: Fair = client_world._texas_fair
	var pending := fair.progress_state()
	var hp := host.health
	var shooter = server_world._shooters[id]
	host.teleport_to(Vector3(0, Refuge.SHOP_FRONT.y, 140))
	host.health = 71.
	guest.health = 33.
	shooter.sauce = .37
	var flavour: int = shooter.sauce_kind
	var here := Vector3(Refuge.STOCKPOT_AT.x, Refuge.SHOP_FRONT.y, Refuge.STOCKPOT_AT.z + 1.8)
	guest.teleport_to(here)
	var local: MayoPlayer = client_world._local.player
	_check(await _until(func(): return local.global_position.distance_to(here) < .2 and local.health == 33. \
		and remote.pending_mission == 1, 240), "Guest never received the kitchen position and health")
	client_world.debug_set_aim(0., -26.)
	_check(client_world.texas_fair_context().get("kind") == "fair_stew", "No meal for guest before reporting")
	var use := InputEventAction.new()
	use.action = &"interact"
	use.pressed = true
	client_world._unhandled_input(use)
	_check(await _until(func(): return guest.health == guest.max_health and local.health == local.max_health,
		180), "Guest meal not replicated")
	_check(host.health == 71. and is_equal_approx(shooter.sauce, .37) and shooter.sauce_kind == flavour
		and fair.progress_state() == pending and remote.progress_state() == pending,
		"Guest meal affected another player, sauce or mission")
	var desk := Vector3(Refuge.BOARD_DESK.x, Refuge.SHOP_FRONT.y, Refuge.BOARD_EDGE + .88)
	guest.teleport_to(desk)
	_check(await _until(func(): return remote.board_in_reach(local.global_position) \
		and not client_world._fair_team_in_shelter(), 180), "Missing guest check-in position")
	client_world.debug_set_aim(0., 0.)
	_check(client_world.texas_fair_context().get("kind") == "fair_wait", "Report offered before host returned")
	client_world._net.request_context_action("fair_report", 1)
	await _wait(15)
	_check(fair.progress_state() == pending, "Client bypassed living party requirement")
	host.teleport_to(Vector3(0, Refuge.SHOP_FRONT.y, 120))
	host.health = hp
	_check(await _until(func(): return client_world.texas_fair_context().get("kind") == "fair_report", 180),
		"Guest could not report after host returned")
	client_world._unhandled_input(use)
	_check(await _until(func(): return fair.missions == 2 and fair.pending_mission < 0 \
		and remote.progress_state() == fair.progress_state(), 240), "Guest report was not replicated")
	_check(client_world.texas_fair_context().get("kind") == "fair_board",
		"Guest did not regain map access after reporting")


func _check_shared_waterworks(host: MayoPlayer, guest: MayoPlayer) -> void:
	var fair: Fair = server_world._texas_fair
	var remote: Fair = client_world._texas_fair
	var cup := fair.loose_props[0]
	for item in fair.loose_props:
		if item.position.distance_to(Vector3(-3.4, .2, 222.9)) < .2:
			cup = item
	var guest_cup := remote.loose_props[fair.loose_props.find(cup)]
	var initial := cup.global_position
	_check(cup.kind == Fair.LooseProp.Kind.CUP, "Plaza cups were not registered")
	server_world._record_splat(cup.coat, initial + Vector3.UP * .16, Vector3.UP, server_world._local,
		true, ContaminationGrid.KIND_KETCHUP, -1., -cup.pivot.basis.x)
	_check(await _until(func(): return guest_cup.global_position.distance_to(initial) > .35 \
		and guest_cup.coat.painted_cell_count() > 0 and cup.coat.cells_md5() == guest_cup.coat.cells_md5(), 240),
		"Guest did not receive the stained cup")
	for sector in [1, 0]:
		host.global_position = Sectors.arrival(fair.active_sector, sector, 0)
		guest.global_position = Sectors.arrival(fair.active_sector, sector, 1)
		await physics_frame
		server_world.perform_context_action(1, "fair_sector", sector)
		client_world._net.request_context_action("fair_sector", sector)
		if not await _until(func(): return fair.active_sector == sector and remote.active_sector == sector \
				and server_world._fair_pending_sector < 0 and client_world._fair_pending_sector < 0, 480):
			_check(false, "Failed waterworks round trip at district %d" % sector)
			return
		if sector == 0:
			break
		var task := fair.objectives
		var peer := remote.objectives
		var ball := task._props._works.toys[1]
		var replica := peer._props._works.toys[1]
		var home := ball.global_position
		server_world._record_splat(ball.coat, home + Vector3.BACK * ball.radius, Vector3.BACK,
			server_world._local, true, ContaminationGrid.KIND_MUSTARD, -1., Vector3.FORWARD)
		_check(await _until(func(): return replica.global_position.distance_to(home) > .35 \
			and replica.coat.painted_cell_count() > 0 and ball.coat.cells_md5() == replica.coat.cells_md5(), 300),
			"Guest did not receive the moving ball and matching sauce")
		_check(not replica.is_physics_processing(), "Guest simulated its own impact")
		for i in task.GUARANTEE_AT:
			task.enemy_defeated(server_world, Vector3(-97., 1., 131.))
		_check(await _until(func(): return peer.bits == task.bits and peer._props._works._spare.visible, 240),
			"Guest did not receive the valve drop")
		if not task.drop_position(task.bits).is_finite():
			continue
		guest.global_position = task.action_point(task.TAKE_WHEEL) + Vector3.BACK * 1.2
		guest.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		client_world._net.request_context_action("texas_fair", task.TAKE_WHEEL)
		_check(await _until(func(): return (task.bits & task.WHEEL_MASK) == task.CARRIED and peer.bits == task.bits \
			and not peer._props._works._spare.visible, 240), "Guest could not take the shared valve")
		await _interact(server_world, task.FIT_WHEEL)
		_check(await _until(func(): return peer.fitted(peer.bits) and peer.bits == task.bits \
			and peer._props._works._valves[task.SOCKET].wheel.visible, 240),
			"Host could not fit the guest's valve")
		_check(await _until(func(): return not ball.is_physics_processing() \
			and ball.global_position.distance_to(replica.global_position) < .025 \
			and ball.pivot.quaternion.angle_to(replica.pivot.quaternion) < .05, 360),
			"Guest did not converge on the ball's resting pose")


func _exercise_network() -> void:
	server_world = _make_world("ServerView", "World")
	client_world = _make_world("ClientView", "World")
	await physics_frame
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ServerView/World")
	set_multiplayer(SceneMultiplayer.new(), ^"/root/ClientView/World")
	var offers: PackedByteArray = server_world.fair_refill_offers()
	var different := offers.duplicate()
	for i in different.size():
		different[i] = (different[i] + 1) % 3
	client_world.apply_fair_refill_offers(different)
	var host_props: Fair.PropPaint = server_world._texas_fair._prop_paint[0]
	var guest_props: Fair.PropPaint = client_world._texas_fair._prop_paint[0]
	server_world._fair_sector_ticket = 2 # Host has already been out and back.
	host_props.paint_mayo(Vector3(13.5, .905, 130.1), Vector3.UP, ContaminationGrid.KIND_MUSTARD)
	guest_props.paint_mayo(Vector3(-15., 1.08, 128.95), Vector3.FORWARD)
	var authored := host_props.snapshot_cells(2)
	_check(not authored.is_empty() and not guest_props.snapshot_cells(5).is_empty(), "Bad pre-join marks")
	_check(server_world._net.host(SECTOR_PORT, true), "Could not start fair host")
	_check(client_world._net.join("127.0.0.1", SECTOR_PORT), "Could not start fair guest")
	if not await _until(func(): return server_world._shooters.size() == 2 and client_world._shooters.size() == 2 \
			and client_world._net.debug_state_packets > 0, 720):
		_check(false, "Peers did not join")
		return
	_check(await _until(func(): return guest_props.snapshot_cells(2) == authored, 480)
		and guest_props.snapshot_cells(5).is_empty(), "Host history did not replace offline prop paint")
	_check(client_world._fair_sector_ticket == 2, "Guest missed the returning party's district ticket")
	var guest_id: int = client_world._local.peer_id
	var host: MayoPlayer = server_world._shooters[1].player
	var guest: MayoPlayer = server_world._shooters[guest_id].player
	await _check_guest_movement(guest)
	_check_fair_snapshot_rows()
	await _check_prop_replication()
	host.set_physics_process(false)
	guest.set_physics_process(false)
	_check(not offers.is_empty() and client_world.fair_refill_offers() == offers,
		"Joining guest did not receive the host's fair offers")
	await _check_guest_counters(guest_id, host, guest)
	await _check_guest_board(guest)
	guest.global_position = Refuge.SHOP_FRONT
	var fan_price := int(Parts.CATALOG[Parts.Part.FAN][3])
	for shooter in server_world._shooters.values():
		shooter.coins = fan_price + 15
	# Catch-up movement can fill this guest's input allowance on the same
	# frame as the workbench request. The reliable click must still arrive.
	server_world._net._input_this_tick[guest_id] = server_world._net.INPUT_PACKETS_PER_TICK
	client_world._net.request_sauce_part(Parts.Part.FAN)
	var equipped := await _until(func(): return client_world._local.sauce_part == Parts.Part.FAN, 480)
	_check(equipped, "Guest's workbench equipment did not synchronize (host %s, client %s)"
		% [server_world.sauce_shop_state(), client_world.sauce_shop_state()])
	_check(server_world._shooters[guest_id].coins == 15 and server_world._shooters[1].coins == 15,
		"Guest's workbench purchase did not update the shared wallet")
	var host_at := Sectors.arrival(0, 2, 0)
	var guest_at := Sectors.arrival(0, 2, 1)
	host.global_position = host_at
	guest.global_position = guest_at + Vector3.BACK * 9.0
	await physics_frame
	server_world.perform_context_action(1, "fair_sector", 2)
	var host_confirmed := await _until(func(): return client_world._fair_door_votes.get(1, -1) == 2, 480)
	_check(host_confirmed, "Host confirmation did not reach the guest (host %s, guest %s)"
		% [server_world._fair_door_votes, client_world._fair_door_votes])
	if not host_confirmed:
		return
	server_world.perform_context_action(guest_id, "fair_sector", 2)
	_check(not server_world._fair_door_votes.has(guest_id) and server_world._fair_pending_sector < 0,
		"A player outside interaction range confirmed the gate")
	guest.global_position = guest_at
	await physics_frame
	_check(server_world._fair_pending_sector < 0, "Standing together moved the party without both confirmations")
	host.global_position = host_at + Vector3.BACK * 9.0
	_check(await _until(func(): return not server_world._fair_door_votes.has(1) \
		and not client_world._fair_door_votes.has(1), 240),
		"Walking away did not clear the host confirmation")
	host.global_position = host_at
	client_world._net.request_context_action("fair_sector", 2)
	_check(await _until(func(): return client_world._fair_door_votes.get(guest_id, -1) == 2, 240),
		"Guest confirmation did not reach the party")
	_check(server_world._fair_pending_sector < 0 and client_world._fair_pending_sector < 0,
		"The guest moved the party using the host's expired confirmation")
	server_world.perform_context_action(1, "fair_sector", 2)
	var arrived := await _until(func(): return server_world._texas_fair.active_sector == 2 \
		and client_world._texas_fair.active_sector == 2 and server_world._fair_pending_sector < 0 \
		and client_world._fair_pending_sector < 0, 480)
	_check(arrived, "Peers failed to commit to the same field scene: host %s/%s, guest %s/%s" % [
		server_world._texas_fair.active_sector, server_world._fair_pending_sector,
		client_world._texas_fair.active_sector, client_world._fair_pending_sector])
	if not arrived:
		return
	_check_fair_snapshot_rows()
	_check(client_world._local.player.predict_local
		and client_world._local.player.render_position().distance_to(guest.global_position) < 1.,
		"Door transition retained movement from the previous district")
	await _check_station_healing(guest_id, guest)
	var client_gate := client_world._texas_fair.get_node("MissionShortcuts/PowerGate/Shutter") as Node3D
	_check(client_gate.is_visible_in_tree(), "Guest entered the stockyard with an open shortcut")
	await _complete_mission(server_world, 1)
	_check(await _until(func(): return client_world._texas_fair.pending_mission == 1 \
		and not client_gate.visible and client_gate.process_mode == Node.PROCESS_MODE_DISABLED, 180),
		"Guest did not receive the open stockyard shortcut before returning to report")
	_check(client_world._texas_fair.tracked_sector == 0, "Guest retained target after shared completion")
	for id in server_world._shooters:
		var player: MayoPlayer = server_world._shooters[id].player
		player.global_position = Sectors.arrival(2, 0, int(id != 1))
	await physics_frame
	client_world._net.request_context_action("fair_sector", 0)
	_check(await _until(func(): return client_world._fair_door_votes.get(guest_id, -1) == 0, 240),
		"The guest could not confirm the return gate")
	_check(server_world._fair_pending_sector < 0, "The return gate accepted a single player")
	server_world.perform_context_action(1, "fair_sector", 0)
	_check(await _until(func(): return server_world._texas_fair.active_sector == 0 \
		and client_world._texas_fair.active_sector == 0 and server_world._fair_pending_sector < 0 \
		and client_world._fair_pending_sector < 0, 480), "Client-requested return did not synchronize")
	_check(server_world.fair_refill_offers() == offers and client_world.fair_refill_offers() == offers,
		"Returning to the shelter changed the offers")
	var shelf: PackedByteArray = server_world._texas_fair._prop_paint[0].snapshot_cells(5)
	_check(not shelf.is_empty() and client_world._texas_fair._prop_paint[0].snapshot_cells(5) == shelf,
		"Changing districts lost the shared prop stain")
	await _check_guest_shelter(guest_id, host, guest)
	await _check_shared_waterworks(host, guest)
	server_world._net.set_debug_mode(true)
	if not await _until(func(): return client_world._net.debug_active(), 240):
		_check(false, "The guest did not receive debug access")
		return
	var speed_option := SauceDebug.PlayerOption.DOUBLE_SPEED
	_check(client_world._net.request_debug_player_option(speed_option, true),
		"The guest could not request double movement speed")
	_check(await _until(func(): return guest.debug_speed_multiplier == 2.0 \
		and client_world._local.player.debug_speed_multiplier == 2.0, 240),
		"The host and local prediction did not agree on the guest speed")
	_check(host.debug_speed_multiplier == 1.0, "Guest debug option changed the host player")
	var fair: Fair = server_world._texas_fair
	var remote: Fair = client_world._texas_fair
	_check(client_world._net.request_debug_texas_mission(2, true), "Guest could not request a Midway report")
	_check(await _until(func(): return fair.missions == 6 and remote.progress_state() == fair.progress_state(), 240),
		"Guest debug report did not preserve the normal power report")
	server_world._net.request_debug_texas_mission(2, true)
	_check(fair.missions == 6, "Duplicate report toggled a mission off")
	client_world._net.request_debug_texas_mission(0, true)
	_check(await _until(func(): return fair.active_sector == 4 and remote.active_sector == 4 \
		and server_world._fair_pending_sector < 0 and client_world._fair_pending_sector < 0, 480),
		"Last guest report did not take both players to the stadium")
	_check(fair.target_available(Fair.EXTRACTION) and remote.target_available(Fair.EXTRACTION)
		and remote.progress_state() == fair.progress_state(), "Guest and host disagree on rescue access")
	server_world._net.set_debug_mode(false)
	_check(await _until(func(): return guest.debug_speed_multiplier == 1.0 \
		and client_world._local.player.debug_speed_multiplier == 1.0, 240),
		"Turning off debug mode left the guest speed modifier active")
	client_world._net.request_context_action("debug_fair_off", 0)
	await _wait(15)
	_check(fair.missions == Fair.ALL_MISSIONS and fair.active_sector == 4 and remote.active_sector == 4 and server_world._fair_pending_sector < 0,
		"Disabling debug or sending a disabled guest request removed a report")
