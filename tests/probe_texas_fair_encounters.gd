extends SceneTree

const Encounters := preload("res://scripts/texas_fair_encounters.gd")


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
	return condition


func run() -> void:
	var world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.stream_texas_fair_sectors = false
	world.muted = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	var fair = world._texas_fair
	var encounters = world._texas_encounters
	if not check(is_instance_valid(encounters), "Missing fair encounter controller"):
		quit(1)
		return
	var ok := check(encounters._sites.size() == Encounters.SITES.size(), "Missing ambush row")
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	var standing_count: int = world._enemies.size()
	ok = check_standing_and_refill_routes(world, fair, player) and ok
	var site: Dictionary = encounters._sites[0]
	ok = check(not site.is_empty(), "Entrance crate is missing markers") and ok
	if not ok:
		quit(1)
		return
	var exit: Vector3 = site.exit
	player.global_position = exit + Vector3(0.0, MayoPlayer.CAPSULE_HEIGHT * .5, 6.0)
	player.velocity = Vector3.ZERO
	for i in 58:
		await physics_frame
	ok = check(site.opened and world._enemies.size() > standing_count, "Entrance ambush failed to pop") and ok
	ok = check(not encounters.can_extract(), "Extraction accepted before the griller fight") and ok
	world.set_gameplay_input_enabled(false)
	var density_ok := check_encounter_density(fair, encounters, player)
	ok = density_ok and ok
	var stalls_ok := await check_stall_ambushes(world, fair, encounters, player)
	ok = stalls_ok and ok
	var queue_ok := await check_spawn_budget(world, encounters)
	ok = queue_ok and ok
	var roster_indices: Array[int] = []
	for role in Encounters.Enemy.ROSTER.size():
		var index: int = world.tutorial_spawn_enemy(Encounters.FIRST_KIND + role,
			Vector3(-20.0 + role * 4.0, .04, 300.0))
		roster_indices.append(index)
		ok = check(index >= 0, "Could not load fair enemy %d" % role) and ok
		if index < 0:
			continue
		var enemy: MayoEnemy = world._enemies[index]
		ok = check(enemy.contamination != null and enemy.get_node("Body").shape is BoxShape3D,
			"Enemy has no sauce chart or primitive collider: %s" % enemy.name) and ok
		var piece := enemy.get("_piece") as MeshInstance3D
		ok = check(piece.mesh.get_surface_count() == 1 and piece.get_surface_override_material(0) is ShaderMaterial,
			"Missing batched toon mesh: %s" % enemy.name) and ok
		var ink := piece.get_surface_override_material(0) as ShaderMaterial
		ok = check(ink != null and ink.get_shader_parameter("vertex_pigment"),
			"Imported palette missing: %s" % enemy.name) and ok
		enemy.contamination.paint_mayo(enemy.global_position + Vector3.FORWARD * enemy.radius,
			Vector3.FORWARD)
		ok = check(enemy.contamination.painted_cell_count() > 0,
			"Sauce did not stick to %s" % enemy.name) and ok
	for prop: Dictionary in encounters._sites:
		ok = check(not prop.is_empty(), "An authored ambush prop was not connected") and ok
	for mission in Encounters.OBJECTIVE_ROSTERS.size():
		var point: Vector3 = fair.points[mission if mission < 3 else fair.EXTRACTION]
		var spawn: Vector3 = encounters._clear_spawn(point, point + Vector3(0, 1.28, 19),
			Encounters.OBJECTIVE_ROSTERS[mission][0], 12.0)
		ok = check(spawn != Vector3.INF, "No clear mission enemy spawn %d" % mission) and ok
	var attacks_ok := await check_attacks(world, encounters, player, roster_indices)
	ok = attacks_ok and ok
	var donut_ok := await check_donut(world, encounters, player)
	ok = donut_ok and ok
	var defeats_ok := await check_defeats(world, encounters, roster_indices)
	ok = defeats_ok and ok
	ok = check(fair.missions == 0 and fair.pending_mission == -1, "Combat changed mission progress") and ok
	print("Texas Fair encounter smoke test: ", "PASS" if ok else "FAIL")
	world.free()
	quit(0 if ok else 1)


func check_donut(world, encounters, player: MayoPlayer) -> bool:
	# Keep clear of the stationary pickle left by check_attacks.
	var ground: Vector3 = encounters._surface_at(Vector3(0, .04, 241)) + Vector3.UP * .02
	if not check(ground.is_finite(), "Donut lane has no usable floor"):
		return false
	var seat := ground + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5
	var ok := true
	for scenario in ["hit", "dodge", "disarm", "rolling_disarm", "cover", "splash"]:
		var slot: int = Encounters.R.DONUT
		if scenario in ["dodge", "disarm"]:
			slot = Encounters.COOKIE_ROLL
		elif scenario in ["rolling_disarm", "splash"]:
			slot = Encounters.MAPLE_ROLL
		var index: int = world.tutorial_spawn_enemy(Encounters.FIRST_KIND + slot, ground)
		var enemy := world.enemy_at(index) as Encounters.Enemy
		enemy.attack_permission = Callable()
		var base_height := enemy.height
		var base_radius := enemy.radius
		var box := (enemy.get_node("Body") as CollisionShape3D).shape as BoxShape3D
		var initial_size := box.size
		var last_pressure := 0.
		var stopped_by_sauce := false
		ok = check(is_equal_approx(box.size.y, base_height), "Shared donut collider grew") and ok
		player.global_position = seat + Vector3.BACK * 12.
		player.health = 100.
		player.damage_grace = 0.
		encounters._hazards.clear()
		await physics_frame
		enemy.advance(1./60., [player])
		ok = check(enemy._preparing > 0., "Donut did not telegraph " + scenario) and ok
		var wall: StaticBody3D
		if scenario == "cover":
			wall = StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = Vector3(5., 4., .2)
			wall.add_child(shape)
			world.add_child(wall)
			wall.global_position = seat + Vector3.BACK * 11.
		if scenario == "disarm":
			enemy.take_sauce_hit(Vector3.INF, enemy.health)
		if scenario == "dodge":
			player.global_position.x += 4.
		if scenario == "splash":
			player.global_position = seat + Vector3(2.,0.,19.)
		for tick in 125:
			await physics_frame
			encounters._clock += 1./60.
			encounters._advance_hazards([player])
			if enemy.is_alive():
				enemy.advance(1./60., [player])
				if not is_equal_approx(enemy.height, base_height) or not is_equal_approx(enemy.radius, base_radius) \
						or not box.size.is_equal_approx(initial_size) or not enemy._attack_pose.scale.is_equal_approx(Vector3.ONE):
					ok = check(false, "Blisters changed the body size or collider") and ok
					break
				var pressure := enemy._donut._pressure
				ok = check(pressure >= last_pressure and pressure <= 1., "Invalid blister progress") and ok
				last_pressure = pressure
				if scenario == "rolling_disarm" and player.global_position.z - enemy.global_position.z < 2.6:
					ok = check(pressure > .45 and enemy.is_alive(), "Expected a rolling donut") and ok
					enemy.take_sauce_hit(player.global_position, 1.)
					ok = check(enemy.is_alive(), "One nonlethal sauce hit detonated the donut") and ok
					stopped_by_sauce = enemy.take_sauce_hit(player.global_position, enemy.health)
			if tick < 40 and player.health < 100.:
				ok = check(false, "Early explosion " + scenario) and ok
				break
		if scenario == "rolling_disarm":
			ok = check(stopped_by_sauce, "Lethal sauce did not disarm a rolling donut") and ok
		if scenario in ["dodge", "splash"]:
			ok = check(absf(enemy.global_position.z - ground.z - Encounters.Enemy.DONUT_RANGE) < .025
				and is_equal_approx(last_pressure, 1.),
				"Donut did not burst fully inflated at the end of its lane") and ok
		if scenario == "dodge":
			# A late snapshot must restore blister pressure without replaying the roll.
			var replica := encounters.add_enemy(Encounters.FIRST_KIND + slot,
				ground, true) as Encounters.Enemy
			replica.authority = false
			replica.apply_network_state(enemy.global_position, 0., 32., Encounters.Enemy.DONUT_POSE_STRIDE * 1024.)
			ok = check(replica._piece.mesh == enemy._piece.mesh and is_equal_approx(replica.height, enemy.height) and is_equal_approx(
				replica._donut._ink.get_shader_parameter("pressure"), 1.), "Late snapshot lost blister pressure") and ok
			replica.queue_free()
		if scenario == "hit":
			ok = check(last_pressure > .5 and enemy.global_position.z < seat.z + 12.,
				"Contact did not stop the rolling donut") and ok
		if wall:
			ok = check(enemy.global_position.z < wall.global_position.z, "Donut passed through wall") and ok
			wall.queue_free()
		ok = check(enemy.vanished, "Donut still active " + scenario) and ok
		if not enemy.vanished:
			world.retire_tomatina_enemy(index)
			continue
		player.damage_grace = 0.
		encounters.burst_donut(enemy)
		var damage := Encounters.DONUT_DAMAGE if scenario in ["hit", "splash"] else 0.
		print("JamRoll ", scenario, " health ", player.health, " stop ", enemy.global_position)
		ok = check(is_equal_approx(player.health, 100. - damage), "Donut damage " + scenario) and ok
	return ok


func check_spawn_budget(world, encounters) -> bool:
	var saved_queue: Array = encounters._queued.duplicate()
	var saved_check: float = encounters._check_at
	encounters._queued.clear()
	encounters._check_at = INF
	await process_frame
	var count: int = world.enemy_count()
	var budget := Encounters.SPAWNS_PER_FRAME
	for i in budget + 1:
		encounters._queue_spawn(Encounters.R.PICKLE_CHIP, Vector3(i * 4.0, .04, 300.0), 0.0)
	encounters.advance(0.0, [])
	encounters.advance(0.0, [])
	var ok := check(world.enemy_count() == count + budget and encounters._queued.size() == 1,
		"Catch-up physics ticks used more than one frame's spawn budget")
	await process_frame
	encounters.advance(0.0, [])
	ok = check(world.enemy_count() == count + budget + 1 and encounters._queued.is_empty(),
		"The following frame did not drain the remaining spawn") and ok
	for index in range(count, world.enemy_count()):
		world.retire_tomatina_enemy(index)
	encounters._queued.assign(saved_queue)
	encounters._check_at = saved_check
	return ok


func check_defeats(world, encounters, indices: Array[int]) -> bool:
	var ok := true
	var index := indices[Encounters.R.PICKLE]
	var enemy: MayoEnemy = world.enemy_at(index)
	var retired := indices[Encounters.R.COOKIE]
	var debris_count: int = world._debris.size()
	var enemy_count: int = world.enemy_count()
	enemy.take_sauce_hit(Vector3.INF, enemy.health)
	world.retire_tomatina_enemy(retired)
	await process_frame
	await process_frame
	ok = check(enemy.vanished and not enemy._visual_root.visible and enemy.collision_layer == 0
		and enemy.get_node("Body").disabled and enemy.process_mode == Node.PROCESS_MODE_DISABLED,
		"Defeated body still renders, collides, or processes") and ok
	ok = check(not encounters.active_enemies.has(index) and not encounters.active_enemies.has(retired)
		and world.enemy_count() == enemy_count and world.enemy_at(index) == enemy,
		"Defeat or retirement broke the active roster or fixed enemy indices") and ok
	ok = check(world._debris.size() == debris_count + 1, "Defeat did not leave one pile, or retirement left pieces") and ok
	if world._debris.size() > debris_count:
		var remains: TomatoDebris = world._debris.back()
		ok = check(remains.piece_count() > 0, "Debris pile has no rendered pieces") and ok
	var boss: MayoEnemy = encounters._boss
	if not check(is_instance_valid(boss), "Missing extraction guard"):
		return false
	var platform := StaticBody3D.new()
	var platform_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(8.0, .5, 8.0)
	platform_shape.shape = slab
	platform.add_child(platform_shape)
	world.add_child(platform)
	platform.global_position = Vector3(0.0, 4.75, 319.0)
	boss.global_position = platform.global_position + Vector3.UP * (.25 + boss.stand_height())
	await physics_frame
	boss.take_sauce_hit(Vector3.INF, boss.health)
	await process_frame
	await process_frame
	ok = check(encounters.can_extract() and boss.vanished,
		"Defeated griller failed to disappear and unlock extraction") and ok
	var boss_debris: TomatoDebris = world._debris.back()
	ok = check(is_equal_approx(boss_debris.global_position.y, 5.0),
		"Debris fell through the elevated floor") and ok
	platform.free()
	return ok


func check_attacks(world, encounters, player: MayoPlayer, indices: Array[int]) -> bool:
	var ok := true
	var at: Vector3 = encounters._surface_at(Vector3(0.0, .04, 263.0))
	if not check(at.is_finite() and not indices.has(-1), "Attack fixture is unavailable"):
		return false
	var distances := [2.7, 6.0, 5.8, 7.0, 3.52, 2.7, 1.6, 3.5, 2.1, 3.5, 8.0, 12.0]
	var seat := at + Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5)
	for role in indices.size():
		var enemy := world._enemies[indices[role]] as Encounters.Enemy
		var original := enemy.global_position
		var start := at + Vector3.UP * (enemy.stand_height() + .02)
		enemy.global_position = start
		enemy._attack_wait = 0.0
		enemy._preparing = 0.0
		player.global_position = seat + Vector3.BACK * float(distances[role])
		player.health = 100.0
		player.damage_grace = 0.0
		player.mustard_slow = 0.0
		encounters._hazards.clear()
		await physics_frame
		enemy.advance(1.0 / 60.0, [player])
		ok = check(not encounters._hazards.is_empty(), "Role %d did not wind up" % role) and ok
		ok = check(is_equal_approx(player.health, 100.0), "Role %d hit before its warning" % role) and ok
		var drive := role in [Encounters.R.BRISKET, Encounters.R.CHURRO, Encounters.R.DONUT]
		for tick in 150:
			if drive:
				await physics_frame
			encounters._clock += 1.0 / 60.0
			encounters._advance_hazards([player])
			if drive and (enemy._preparing > 0.0 or enemy._drive_remaining > 0.0):
				enemy.advance(1.0 / 60.0, [player])
		if role == Encounters.R.FOAM:
			ok = check(player.mustard_slow > 0.0 and is_equal_approx(player.health, 100.0),
				"Foam did not slow the player inside the marked pool") and ok
		else:
			ok = check(player.health < 100.0, "Role %d did not land its marked attack" % role) and ok
		if drive:
			ok = check(enemy.global_position.distance_squared_to(start) > 1.0,
				"Role %d did not travel down its lane" % role) and ok
		enemy.global_position = original

	var pickle := world._enemies[indices[Encounters.R.PICKLE]] as Encounters.Enemy
	pickle.global_position = at + Vector3.UP * pickle.stand_height()
	encounters._hazards.clear()
	player.health = 100.0
	player.damage_grace = 0.0
	encounters.begin_attack(pickle, seat + Vector3.BACK * 5.0, 0.8)
	player.global_position = seat + Vector3(2.4, 0.0, 5.0)
	encounters._clock += .81
	encounters._advance_hazards([player])
	ok = check(is_equal_approx(player.health, 100.0), "Side step stayed inside the old aim") and ok

	player.global_position = seat + Vector3.BACK * 5.0
	encounters.begin_attack(pickle, player.global_position, .8)
	var living_health := pickle.health
	pickle.health = 0.0
	encounters._clock += .81
	encounters._advance_hazards([player])
	ok = check(is_equal_approx(player.health, 100.0), "Defeated enemy finished winding up") and ok
	pickle.health = living_health

	player.global_position = seat + Vector3.BACK * 5.0
	var cover := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 2.5, .35)
	collider.shape = box
	cover.add_child(collider)
	world.add_child(cover)
	cover.global_position = at + Vector3(0.0, 1.25, 2.5)
	await physics_frame
	encounters.begin_attack(pickle, player.global_position, .8)
	encounters._clock += .81
	encounters._advance_hazards([player])
	ok = check(is_equal_approx(player.health, 100.0), "A marked attack hit through cover") and ok
	cover.free()
	var footprint := Encounters.Footprint
	var outer_wave := Vector3(6.6, 3.6, 0.0)
	ok = check(not footprint.contains(Encounters.Shape.RING, outer_wave, Vector3.RIGHT * 3.0)
		and footprint.contains(Encounters.Shape.RING, outer_wave, Vector3.RIGHT * 5.0)
		and not footprint.contains(Encounters.Shape.RING, outer_wave, Vector3.RIGHT * 7.0),
		"Griller outer wave lost its center or outer safe zone") and ok
	encounters._hazards.clear()
	encounters._queued.clear()
	encounters._check_at = encounters._clock + 3.0
	for other: MayoEnemy in world._enemies:
		if other != pickle:
			other.set("home", at + Vector3.RIGHT * 300.0)
	pickle.home = at
	pickle._attack_wait = 0.0
	pickle._preparing = 0.0
	world._stage_input_enabled = true
	world.set_physics_process(true)
	for frame in 75:
		await physics_frame
		if player.health < 100.0:
			break
	world._stage_input_enabled = false
	world.set_physics_process(false)
	ok = check(is_equal_approx(player.health, 91.0), "Stage physics did not run the attack from AI to damage") and ok
	return ok


func check_encounter_density(fair, encounters, player: MayoPlayer) -> bool:
	var ok := true
	encounters._clock = 3.0
	encounters._queued.clear()
	for slot in 4:
		player.global_position = fair.spawn_position(slot)
		encounters._advance_stalls([player], Encounters.ALIVE_LIMIT)
		encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.is_empty(), "Entrance spawn pulled a pack before moving") and ok
	for route in Encounters.ROUTES.size():
		var stadium := route == Encounters.ROUTES.size() - 1
		var anchors: Array = Encounters.ROUTES[route][0]
		var full_packs := 0
		for i in anchors.size():
			var anchor: Vector2 = anchors[i]
			player.global_position = fair.to_global(Vector3(anchor.x, 1.3, anchor.y))
			if route == 0 and i == 0:
				encounters._advance_route_packs([player], 11)
				ok = check(encounters._queued.is_empty(), "Route pack used reserved objective slots") and ok
			if stadium and i == 0:
				encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
				ok = check(encounters._queued.is_empty(), "Closed stadium route pulled a pack") and ok
				fair.missions = fair.ALL_MISSIONS
			encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
			if encounters._queued.size() == Encounters.ROUTES[route][1].size():
				full_packs += 1
			var vendor_types := {}
			for order: Dictionary in encounters._queued:
				var index := int((int(order.kind) - Encounters.FIRST_KIND) / Encounters.KIND_STRIDE) \
					- 1 - Encounters.vendor_site_base()
				ok = check(index >= 0 and index < encounters._vendor_spawns.size(),
					"Route wave did not use a vendor window") and ok
				if index >= 0 and index < encounters._vendor_spawns.size():
					vendor_types[encounters._vendor_spawns[index].vendor_type] = true
				ok = check(not fair.contains_refuge_player(order.at + Vector3.UP),
					"Route spawn entered the refuge") and ok
			if route == 0 and i == 0:
				ok = check(vendor_types.has(&"truck") and vendor_types.has(&"cart") and vendor_types.has(&"stall"),
					"The food court wave did not use its stalls, trucks and carts") and ok
			encounters._queued.clear()
			encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
			ok = check(encounters._queued.is_empty(), "Revisiting the same route duplicated a pack") and ok
		print("Texas Fair route ", route, " full packs ", full_packs, "/", anchors.size())
		ok = check(full_packs >= anchors.size() - 1, "Too many clipped packs in route %d" % route) and ok
	fair.missions = 0
	var seeker := Encounters.Enemy.new()
	for mission in fair.MISSION_COUNT:
		var objective: Vector3 = fair.points[mission]
		player.global_position = objective + Vector3(0, 0, 8)
		encounters._advance_objectives([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.size() == Encounters.OBJECTIVE_ROSTERS[mission].size(),
			"Incomplete objective wave at mission %d" % mission) and ok
		for order: Dictionary in encounters._queued:
			seeker.home = order.at
			ok = check(not encounters.targets_for(seeker, [player]).is_empty(),
				"Objective enemy cannot target the player at mission %d" % mission) and ok
		encounters._queued.clear()
		fair.pending_mission = mission
		var hub: Vector3 = fair.points[fair.HUB_SUPPLY]
		player.global_position = objective + (hub - objective).slide(Vector3.UP).normalized() * 36.0
		encounters._advance_return_pack([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.size() == Encounters.RETURN_ROSTERS[mission].size(),
			"Missing return reinforcements at mission %d" % mission) and ok
		for order: Dictionary in encounters._queued:
			seeker.home = order.at
			ok = check(not encounters.targets_for(seeker, [player]).is_empty(),
				"Return enemy cannot target the player at mission %d" % mission) and ok
		encounters._queued.clear()
		encounters._advance_return_pack([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.is_empty(), "Return wave triggered twice") and ok
		fair.pending_mission = -1
		fair.missions |= 1 << mission
	seeker.free()
	fair.missions = fair.ALL_MISSIONS
	player.global_position = fair.points[fair.EXTRACTION]
	encounters._advance_objectives([player], Encounters.ALIVE_LIMIT)
	ok = check(encounters._queued.size() == Encounters.OBJECTIVE_ROSTERS[3].size(),
		"Incomplete stadium wave") and ok
	encounters._queued.clear()
	fair.missions = 0
	player.global_position = fair.points[fair.HUB_SUPPLY]
	encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
	ok = check(encounters._queued.is_empty(), "Player triggered a route pack from inside the refuge") and ok
	return ok


func check_standing_and_refill_routes(world, fair, player: MayoPlayer) -> bool:
	var ok := true
	var expected := 0
	for route: Array in Encounters.MissionRoutes.STANDING:
		expected += route.size()
	var standing := 0
	var donuts := [0, 0, 0]
	for enemy: MayoEnemy in world._enemies:
		if enemy.has_meta(&"fair_standing") and enemy.is_alive() and enemy.visible:
			standing += 1
			var fair_enemy := enemy as Encounters.Enemy
			if fair_enemy.role == Encounters.R.DONUT:
				var flavour := fair_enemy.donut_flavour
				donuts[flavour] += 1
				var mesh := fair_enemy._piece.mesh
				ok = check(mesh.resource_path.get_file() == Encounters.DONUT_MODELS[flavour] + ".res"
					and mesh.get_surface_count() == 1 and is_equal_approx(fair_enemy.height, 1.19108)
					and is_equal_approx(fair_enemy.max_health, 32.), "Unexpected donut mesh or stats") and ok
			ok = check(not fair.contains_refuge_player(enemy.global_position), "Standing enemy in refuge") and ok
			ok = check(fair.GARDEN_FENCE.contains(enemy.get_meta(&"fair_sector"), fair.to_local(enemy.global_position)),
				"Standing enemy outside district at %s" % enemy.global_position) and ok
	print("Standing donut variants ", donuts)
	ok = check(not donuts.has(0), "Missing standing donut variant") and ok
	ok = check(standing == expected and world.tutorial_spawned().is_empty(),
		"Route enemies were not present before ambush activation") and ok
	var route_refills := 0
	var stalls: Node3D = fair.get_node("MissionRouteRefills")
	for child: Node3D in stalls.get_children():
		var at := child.to_global(Vector3(0, 1.30, 2.94))
		var sector: int = fair.SECTORS.at_position(fair.to_local(child.global_position))
		ok = check(fair.GARDEN_FENCE.contains(sector, fair.to_local(at)),
			"Service counter outside district at %s" % child.name) and ok
		ok = check(not player.test_move(Transform3D(Basis.IDENTITY, at), Vector3.ZERO, null, .001, true),
			"Service counter obstructed at %s" % child.name) and ok
		player.global_position = at
		var station: int = world.station_in_reach(player)
		ok = check(station >= 0 and world._refill_stations[station].position.distance_to(
			child.to_global(Vector3(0, 1.26, 1.28))) < .05, "Stall cannot be reached at %s" % child.name) and ok
		world._local.sauce = .13
		var refilled: bool = world.refill_for(player.peer_id, world.STATION_SAUCE_HERE)
		ok = check(refilled and world._local.sauce == 1.0, "Stall did not refill at %s" % child.name) and ok
		if child is MeshInstance3D:
			ok = check(world.local_fair_counter().get("choice", false), "Bar has no choice") and ok
			for flavour in 3:
				var event := InputEventKey.new()
				event.pressed = true
				event.keycode = KEY_1 + flavour
				world._local.sauce = .2
				world._unhandled_input(event)
				ok = check(world.local_sauce_kind() == flavour and world._local.sauce == 1.0,
					"Number key failed at %s" % child.name) and ok
				world._local.sauce = .1
				ok = check(world.refill_for(player.peer_id, world.STATION_SAUCE_HERE)
					and world.local_sauce_kind() == flavour, "Top-up changed flavour") and ok
		route_refills += 1
	var extra := Encounters.MissionRoutes.BARS.instantiate()
	var expected_refills := extra.get_child_count()
	extra.free()
	for route: Array in Encounters.MissionRoutes.REFILLS:
		expected_refills += route.size()
	print("Texas Fair standing enemies ", standing, ", mission stalls ", route_refills)
	return check(route_refills == expected_refills, "Missing mission refill stands") and ok


func check_stall_ambushes(world, fair, encounters, player: MayoPlayer) -> bool:
	var ok := true
	var tested := [0, 0]
	var members := 0
	var charger: Encounters.Enemy
	fair.missions = fair.ALL_MISSIONS
	for stall: Dictionary in encounters._stalls:
		if stall.is_empty():
			continue
		var at: Vector3 = stall.at
		var facing: Vector3 = stall.facing
		player.global_position = at - facing * 4.8 + Vector3.UP * .08
		encounters._stall_ready_at = 0.0
		encounters._advance_stalls([player], Encounters.ALIVE_LIMIT)
		ok = check(not stall.started, "Stall triggered from its rear") and ok
		encounters._queued.clear()
		player.global_position = at + facing * 7.2 + Vector3.UP * .08
		encounters._advance_stalls([player], Encounters.ALIVE_LIMIT)
		if not stall.started:
			print("Texas Fair stall blocked at ", at)
			continue
		var variant := int(stall.heavy)
		var roster: Array = Encounters.STALL_ROSTERS[variant]
		var queue: Array = encounters._queued.duplicate()
		ok = check(queue.size() >= roster.size() - 1 and queue[0].kind % Encounters.KIND_STRIDE
			== (Encounters.FIRST_KIND + roster[0]) % Encounters.KIND_STRIDE, "Invalid stall roster at %s" % at) and ok
		members += queue.size()
		tested[variant] += 1
		if stall.heavy and tested[variant] == 1:
			player.global_position = at + facing * 1.8
			var before: int = world.local_station_sauce()
			var panel: ContaminableObject = stall.panel
			ok = check(panel.visible and panel.collision_layer == 1, "Shutter needs a solid closed state") and ok
			world._stage_input_enabled = true
			var index: int = world.tutorial_spawn_enemy(queue[0].kind, queue[0].at)
			world._stage_input_enabled = false
			ok = check(index >= 0 and stall.opened and not panel.visible, "Brisket did not break the shutter") and ok
			if index >= 0:
				charger = world._enemies[index]
			player.global_position = at + facing * 1.8
			world._local.sauce = .13
			var refilled: bool = world.refill_for(player.peer_id, world.STATION_SAUCE_HERE)
			ok = check(refilled and world._local.sauce == 1.0 and before >= 0
				and world.local_sauce_kind() == before, "Broken stall changed its sauce") and ok
			player.global_position = at + facing * 7.2 + Vector3.UP * .08
		encounters._queued.clear()
		encounters._stall_ready_at = 0.0
		encounters._advance_stalls([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.is_empty(), "Stall ambush repeated") and ok
	fair.missions = 0
	var opening: Array = encounters._hazards.filter(func(entry: Dictionary) -> bool:
		return entry.type == "drive" and entry.owner == charger)
	ok = check(opening.size() == 1, "Brisket did not telegraph its opening charge") and ok
	if opening.size() == 1:
		encounters._clock = float(opening[0].due) + .001
		encounters._advance_hazards([player])
	ok = check(is_instance_valid(charger) and charger._drive_remaining > 0.0,
		"Brisket did not launch its opening charge") and ok
	print("Texas Fair stall packs ", tested, " and ", members, " scheduled enemies")
	return check(tested[0] + tested[1] == Encounters.STALL_ANCHORS.size(), "Missing stall coverage") and ok
