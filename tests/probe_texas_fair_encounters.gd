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
	var roster_indices: Array[int] = []
	for role in Encounters.Enemy.ROSTER.size():
		var index: int = world.tutorial_spawn_enemy(Encounters.FIRST_KIND + role,
			Vector3(30.0 + role * 4.0, .04, 400.0))
		roster_indices.append(index)
		ok = check(index >= 0, "Could not load fair enemy %d" % role) and ok
		if index < 0:
			continue
		var enemy: MayoEnemy = world._enemies[index]
		ok = check(enemy.contamination != null and enemy.get_node("Body").shape != null,
			"Enemy has no sauce chart or hull: %s" % enemy.name) and ok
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
	player.global_position = Vector3(31.6, MayoPlayer.CAPSULE_HEIGHT * .5 + .04, 400.9)
	player.health = 100.0
	player.damage_grace = 0.0
	var corndog: MayoEnemy = world._enemies[roster_indices[Encounters.R.CORNDOG]]
	var ground := corndog.global_position - Vector3.UP * corndog.stand_height()
	player.global_position = ground + Vector3(0.0, MayoPlayer.CAPSULE_HEIGHT * .5, -2.7)
	encounters.release_attack(corndog, player.global_position)
	ok = check(player.health < 100.0 and not encounters._hazards.is_empty(),
		"Corndog sweep did not hit and queue its follow-up") and ok
	encounters._hazards.clear()
	var popcorn: MayoEnemy = world._enemies[roster_indices[Encounters.R.POPCORN]]
	encounters.release_attack(popcorn, popcorn.global_position + Vector3.FORWARD * 7.0)
	ok = check(encounters._hazards.size() == 3, "Popcorn did not schedule three impacts") and ok
	if is_instance_valid(encounters._boss):
		encounters._boss.health = 0.0
	ok = check(encounters.can_extract(), "Defeated griller failed to unlock extraction") and ok
	ok = check(fair.missions == 0 and fair.pending_mission == -1, "Combat changed mission progress") and ok
	print("Texas Fair encounter smoke test: ", "PASS" if ok else "FAIL")
	world.free()
	quit(0 if ok else 1)


func check_encounter_density(fair, encounters, player: MayoPlayer) -> bool:
	var ok := true
	encounters._clock = 3.0
	encounters._queued.clear()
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
			for order: Dictionary in encounters._queued:
				ok = check(not fair.contains_refuge_player(order.at + Vector3.UP),
					"Route spawn entered the refuge") and ok
			encounters._queued.clear()
			encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
			ok = check(encounters._queued.is_empty(), "Revisiting the same route duplicated a pack") and ok
		print("Texas Fair route ", route, " full packs ", full_packs, "/", anchors.size())
		ok = check(full_packs >= anchors.size() - 1, "Too many clipped packs in route %d" % route) and ok
	fair.missions = 0
	for mission in fair.MISSION_COUNT:
		var objective: Vector3 = fair.points[mission]
		player.global_position = objective + Vector3(0, 0, 8)
		encounters._advance_objectives([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.size() == Encounters.OBJECTIVE_ROSTERS[mission].size(),
			"Incomplete objective wave at mission %d" % mission) and ok
		encounters._queued.clear()
		fair.pending_mission = mission
		var hub: Vector3 = fair.points[fair.HUB_SUPPLY]
		player.global_position = objective + (hub - objective).slide(Vector3.UP).normalized() * 36.0
		encounters._advance_return_pack([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.size() == Encounters.RETURN_ROSTERS[mission].size(),
			"Missing return reinforcements at mission %d" % mission) and ok
		encounters._queued.clear()
		encounters._advance_return_pack([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.is_empty(), "Return wave triggered twice") and ok
		fair.pending_mission = -1
		fair.missions |= 1 << mission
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
	for enemy: MayoEnemy in world._enemies:
		if enemy.has_meta(&"fair_standing") and enemy.is_alive() and enemy.visible:
			standing += 1
			ok = check(not fair.contains_refuge_player(enemy.global_position), "Standing enemy in refuge") and ok
	ok = check(standing == expected and world.tutorial_spawned().is_empty(),
		"Route enemies were not present before ambush activation") and ok
	var route_refills := 0
	var stalls: Node3D = fair.get_node("MissionRouteRefills")
	for child: Node3D in stalls.get_children():
		var at := child.to_global(Vector3(0, 1.30, 2.94))
		player.global_position = at
		var station: int = world.station_in_reach(player)
		ok = check(station >= 0 and world._refill_stations[station].position.distance_to(
			child.to_global(Vector3(0, 1.26, 1.28))) < .05, "Stall cannot be reached at %s" % child.name) and ok
		world._local.sauce = .13
		var refilled: bool = world.refill_for(player.peer_id, world.STATION_SAUCE_HERE)
		ok = check(refilled and world._local.sauce == 1.0, "Stall did not refill at %s" % child.name) and ok
		route_refills += 1
	var expected_refills := 0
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
			ok = check(refilled and world._local.sauce == 1.0, "Broken stall lost its refill station") and ok
			player.global_position = at + facing * 7.2 + Vector3.UP * .08
		encounters._queued.clear()
		encounters._stall_ready_at = 0.0
		encounters._advance_stalls([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.is_empty(), "Stall ambush repeated") and ok
	fair.missions = 0
	await create_timer(.48).timeout
	ok = check(is_instance_valid(charger) and charger._drive_left > 0.0,
		"Brisket did not launch its opening charge") and ok
	print("Texas Fair stall packs ", tested, " and ", members, " scheduled enemies")
	return check(tested[0] + tested[1] == Encounters.STALL_ANCHORS.size(), "Missing stall coverage") and ok
