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
	world.healing_tomato_chance = 1.0
	root.add_child(world)
	await physics_frame
	await physics_frame
	var fair = world._texas_fair
	var encounters = world._texas_encounters
	if not check(is_instance_valid(encounters), "Missing fair encounter controller"):
		quit(1)
		return
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	var ok := check_standing_and_refill_routes(world, fair, player)
	ok = check(not fair.target_available(fair.EXTRACTION), "Extraction opened before the reports") and ok
	var initial: int = world.enemy_count()
	for slot in Encounters.R.DONUT:
		for source in [0, 1, Encounters.VENDOR_BASE + 1]:
			if slot == Encounters.R.POPLOTE and source == 0:
				continue
			var kind: int = Encounters.FIRST_KIND + source * Encounters.KIND_STRIDE + slot
			ok = check(world.tutorial_spawn_enemy(kind, Vector3.ZERO) == -1, "Retired spawn accepted %d" % kind) and ok
	ok = check(world.enemy_count() == initial and world.tutorial_spawned().is_empty(),
		"Rejected spawns changed replication order") and ok
	world.set_gameplay_input_enabled(false)
	ok = check_routes(fair, encounters, player) and ok
	ok = check_mission_hordes(world, fair, encounters, player) and ok
	var queue_ok := await check_spawn_budget(world, encounters)
	ok = queue_ok and ok
	var roster_indices: Array[int] = []
	for role in [Encounters.R.DONUT, Encounters.COOKIE_ROLL, Encounters.MAPLE_ROLL]:
		var index: int = world.tutorial_spawn_enemy(Encounters.FIRST_KIND + role,
			Vector3(-20.0 + roster_indices.size() * 4.0, .04, 300.0))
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
	var donut_ok := await check_donut(world, encounters, player)
	ok = donut_ok and ok
	ok = await check_burger(world, encounters, player) and ok
	ok = await check_chili(world, encounters, player) and ok
	var defeats_ok := await check_defeats(world, encounters, roster_indices)
	ok = defeats_ok and ok
	world._advance_healing_tomatoes(.01)
	ok = check(world.healing_tomato_state().is_empty(),
		"Texas Fair defeats dropped a healing tomato") and ok
	ok = check(fair.missions == 0 and fair.pending_mission == -1, "Combat changed mission progress") and ok
	fair.apply_state(fair.ALL_MISSIONS, 0)
	world.set_gameplay_input_enabled(true)
	for edge in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
		player.global_position = fair.points[fair.EXTRACTION] + edge * 2.6
		player.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5
		await physics_frame
		world.perform_context_action(1, "texas_fair", fair.EXTRACTION)
		fair.objectives.advance(10., world)
		if world._stage_clear_emitted:
			break
	ok = check(world._stage_clear_emitted, "Reported missions did not permit stadium rescue") and ok
	print("Texas Fair encounter smoke test: ", "PASS" if ok else "FAIL")
	world.free()
	quit(0 if ok else 1)


func check_chili(world, encounters, player: MayoPlayer) -> bool:
	var ground: Vector3 = encounters._surface_at(Vector3(0, .04, 241)) + Vector3.UP * .02
	var ok := true
	for scenario in ["cancel", "near", "far"]:
		var index: int = world.tutorial_spawn_enemy(Encounters.FIRST_KIND + Encounters.R.CHILI, ground)
		var dog := world.enemy_at(index) as Encounters.Enemy
		dog.attack_permission = Callable()
		player.health = 100.
		player.damage_grace = 0.
		player.global_position = ground + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5 + Vector3.BACK * 16.1
		await physics_frame
		dog.advance(1./60., [player])
		ok = check(dog._preparing <= 0. and encounters._hazards.is_empty(), "Chili fired beyond 16 m") and ok
		# Measure after the first chase tick. The far shot must start without closing to 9.2 m.
		var aim_z := dog.global_position.z + (15.95 if scenario == "far" else 8.)
		player.global_position.z = aim_z
		await physics_frame
		dog.advance(1./60., [player])
		ok = check(dog._chili.current_animation == &"ChiliLob" and dog._preparing > 6.,
			"Chili did not wind up: " + scenario) and ok
		if scenario == "cancel":
			dog.take_sauce_hit(Vector3.INF, dog.health)
		player.global_position.x += 3.
		encounters._clock += Encounters.Enemy.CHILI_RELEASE - .01
		encounters._advance_hazards()
		ok = check(encounters.chili_shots.is_empty(), "Early chili launch") and ok
		encounters._clock += .02
		encounters._advance_hazards()
		if scenario == "cancel":
			ok = check(encounters.chili_shots.is_empty(), "Dead chili dog fired") and ok
			continue
		if not check(encounters.chili_shots.size() == 1, "Missing chili projectile: " + scenario):
			return false
		var shot := encounters.chili_shots[0] as Encounters.Chili
		ok = check(absf(shot.landing.x - ground.x) < .01 and absf(shot.landing.z - aim_z) < .01
			and shot.origin.y > 2.2 and dog._drive_remaining == 0., "Chili aim changed: " + scenario) and ok
		dog.advance(.1, [player])
		ok = check(encounters._hazards.is_empty(), "Fired while empty") and ok
		dog.take_sauce_hit(Vector3.INF, dog.health)
		shot.advance(shot.flight + .01)
		ok = check(player.health == 100., "Dodge did not clear the splash") and ok
		player.global_position.x -= 3.
		shot.advance(Encounters.Chili.INTERVAL)
		ok = check(player.health == 100. - Encounters.Chili.DAMAGE, "No damage on entering chili") and ok
		player.damage_grace = 0.
		shot.advance(Encounters.Chili.INTERVAL)
		ok = check(player.health == 100. - 2. * Encounters.Chili.DAMAGE, "Missing second puddle tick") and ok
		shot.advance(Encounters.Chili.LIFETIME)
		ok = check(encounters.chili_shots.is_empty(), "Puddle did not expire") and ok
		await process_frame
	return ok


func check_burger(world, encounters, player: MayoPlayer) -> bool:
	var ground: Vector3 = encounters._surface_at(Vector3(0, .04, 241)) + Vector3.UP * .02
	var ok := true
	for dodge in [false, true]:
		var index: int = world.tutorial_spawn_enemy(Encounters.FIRST_KIND + Encounters.R.BURGER, ground)
		var burger := world.enemy_at(index) as Encounters.Enemy
		burger.attack_permission = Callable()
		player.global_position = ground + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5 + Vector3.BACK * 4.
		player.health = 100.
		player.damage_grace = 0.
		await physics_frame
		burger.advance(1./60., [player])
		ok = check(burger._preparing > 0., "Burger did not telegraph") and ok
		if dodge:
			player.global_position.x += 4.
		var rushed := false
		var late_poses := {}
		for tick in 83:
			await physics_frame
			encounters._clock += 1./60.
			encounters._advance_hazards()
			burger.advance(1./60., [player])
			rushed = rushed or burger._burger.current_animation == &"SnapRush"
			if burger._drive_remaining > 0. and burger._flight_time > .33:
				late_poses[roundi(burger._snap_frame * 10.)] = true
				ok = check(burger._attack_pose.position.y > .12, "Rush stayed on the ground") and ok
		if dodge:
			ok = check(late_poses.size() >= 7, "Frozen jaw in second half of flight") and ok
		ok = check(burger._attack_pose.transform.is_equal_approx(Transform3D.IDENTITY),
			"Burger remained airborne after bite") and ok
		print("Burger dodge ", dodge, " health ", player.health, " at ", burger.global_position)
		ok = check(rushed and burger.is_alive() and burger._drive_remaining <= 0.,
			"Burger failed to finish rush alive") and ok
		ok = check(is_equal_approx(player.health, 100. if dodge else 100. - Encounters.BURGER_DAMAGE),
			"Burger bite or dodge") and ok
		burger.take_sauce_hit(Vector3.INF, burger.health)
		await process_frame
		await process_frame
		ok = check(burger.vanished, "Burger could not be defeated") and ok
	return ok


func check_donut(world, encounters, player: MayoPlayer) -> bool:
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
			encounters._advance_hazards()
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
			var origin := replica.global_position
			var spin := replica._donut._spin
			replica.apply_network_state(origin + Vector3.RIGHT * .84, 0., 32., 0., 32., true)
			ok = check(replica.global_position == origin and replica._donut._spin == spin,
				"Donut jumped on packet arrival") and ok
			for step in 3:
				replica._process(1./60.)
				var travel := .28 * (step + 1)
				ok = check(absf(replica.global_position.x - origin.x - travel) < .0001 and
					absf(replica._donut._spin - travel / Encounters.Enemy.DonutFX.RADIUS) < .0001,
					"Remote donut motion did not match its roll") and ok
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


## The pig's dishes and the dinner bell call monsters from spots out of sight
## of the task (2026-12-29). Every spawn lands on the stockyard's floor, well
## away from the party; the bell's four waves bring 18, two of them chili dogs,
## from both sides of the plaza while the cows walk in.
func check_mission_hordes(world, fair, encounters, player: MayoPlayer) -> bool:
	var ok := true
	var task = fair.objectives
	var saved: Vector3i = fair.progress_state()
	encounters._queued.clear()
	player.global_position = fair.to_global(Vector3(-65.5, 1.3, 66.7))
	var count: int = encounters.summon(task.PIG_SPOTS, task.PIG_PACK, 0.)
	ok = check(count == task.PIG_PACK.size() and encounters._queued.size() == count,
		"A dish drew %d of %d monsters" % [count, task.PIG_PACK.size()]) and ok
	for order: Dictionary in encounters._queued:
		var local: Vector3 = fair.to_local(order.at)
		ok = check(fair.SECTORS.at_position(local) == 2 and fair.GARDEN_FENCE.contains(2, local)
			and order.at.distance_to(player.global_position) > 10., "Pig pack spawned at %s" % local) and ok
	encounters._queued.clear()
	player.global_position = fair.to_global(Vector3(-35, 1.3, 30))
	task.apply(task.bits | task.OPEN | task.BELL)
	var west := 0
	var east := 0
	var chili := 0
	var seconds := 0.
	# In the game the queue drains two spawns a frame. Take each wave off it
	# here, so its reserved spots do not crowd out the next.
	var orders: Array[Dictionary] = []
	while seconds < task.Herd.HERD_SECONDS + 1. and not task.bits & task.CLEAR:
		task.advance(.25, world)
		seconds += .25
		orders.append_array(encounters._queued)
		encounters._queued.clear()
		if is_equal_approx(seconds, 1.):
			ok = check(orders.size() == task.BELL_WAVES[0][1].size(),
				"The first wave did not come with the bell") and ok
	var total := 0
	for wave: Array in task.BELL_WAVES:
		total += wave[1].size()
	for order: Dictionary in orders:
		var local: Vector3 = fair.to_local(order.at)
		ok = check(fair.GARDEN_FENCE.contains(2, local) and order.at.distance_to(player.global_position) > 10.,
			"Bell wave spawned at %s" % local) and ok
		west += int(local.x < -45.)
		east += int(local.x > -25.)
		chili += int(order.kind - Encounters.FIRST_KIND == Encounters.R.CHILI)
	print("Dinner bell waves: ", orders.size(), " monsters, ", west, " west, ", east, " east, ",
		chili, " chili, clear after ", seconds, " s")
	ok = check(orders.size() == total and total >= 15 and chili == 2,
		"The dinner bell brought %d monsters, %d chili" % [orders.size(), chili]) and ok
	ok = check(west >= 6 and east >= 6, "The bell's waves came from one side") and ok
	ok = check(task.bits & task.CLEAR and absf(seconds - task.Herd.HERD_SECONDS) <= .5,
		"The cows were clear after %s s" % seconds) and ok
	encounters._queued.clear()
	fair.apply_state(saved.x, saved.y, saved.z)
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
		encounters._queue_spawn(Encounters.R.DONUT, Vector3(i * 4.0, .04, 300.0), 0.0)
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
	var index := indices[0]
	var enemy: MayoEnemy = world.enemy_at(index)
	var retired := indices[1]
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
	var donut: MayoEnemy = world.enemy_at(indices[2])
	var platform := StaticBody3D.new()
	var platform_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(8.0, .5, 8.0)
	platform_shape.shape = slab
	platform.add_child(platform_shape)
	world.add_child(platform)
	platform.global_position = Vector3(0.0, 4.75, 319.0)
	donut.global_position = platform.global_position + Vector3.UP * (.25 + donut.stand_height())
	await physics_frame
	donut.take_sauce_hit(Vector3.INF, donut.health)
	await process_frame
	await process_frame
	ok = check(donut.vanished,
		"Defeated donut failed to disappear") and ok
	var donut_debris: TomatoDebris = world._debris.back()
	ok = check(is_equal_approx(donut_debris.global_position.y, 5.0),
		"Debris fell through the elevated floor") and ok
	platform.free()
	return ok


func check_routes(fair, encounters, player: MayoPlayer) -> bool:
	var ok := true
	encounters._clock = 3.0
	encounters._queued.clear()
	for slot in 4:
		player.global_position = fair.spawn_position(slot)
		encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
		ok = check(encounters._queued.is_empty(), "Entrance spawn pulled a pack before moving") and ok
	for route in Encounters.ROUTES.size():
		var stadium := route == Encounters.ROUTES.size() - 1
		var anchors: Array = Encounters.ROUTES[route][0]
		ok = check(anchors.size() == [2, 1, 4, 1, 2][route], "Unexpected vendor density in %d" % route) and ok
		if route > 0:
			fair.missions = fair.ALL_MISSIONS if stadium else 0
			for slot in 4:
				player.global_position = fair.to_global(fair.SECTORS.arrival(route, 0, slot))
				encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
				ok = check(encounters._queued.is_empty(), "Ambush at entry door %d" % route) and ok
			fair.missions = 0
		var full_packs := 0
		for i in anchors.size():
			var anchor: Vector2 = anchors[i]
			player.global_position = fair.to_global(Vector3(anchor.x, 1.3, anchor.y))
			encounters._advance_route_packs([player], 0)
			ok = check(encounters._queued.is_empty(), "Spawned despite a full sector") and ok
			if stadium and i == 0:
				encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
				ok = check(encounters._queued.is_empty(), "Closed stadium route pulled a pack") and ok
				fair.missions = fair.ALL_MISSIONS
			elif route > 0 and not stadium:
				fair.pending_mission = route - 1
				encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
				ok = check(encounters._queued.is_empty(), "Missed encounter triggered on return") and ok
				fair.pending_mission = -1
				fair.missions = 1 << (route - 1)
				encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
				ok = check(encounters._queued.is_empty(), "Reported district pulled a new pack") and ok
				fair.missions = 0
			encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
			# The entrance arch and the livestock street send a pair.
			if encounters._queued.size() == (2 if (route == 0 and i == 0) or (route == 2 and i > 0) else 1):
				full_packs += 1
			var expected_slot: int = Encounters.ROUTES[route][1]
			for order: Dictionary in encounters._queued:
				var slot: int = (order.kind - Encounters.FIRST_KIND) % Encounters.KIND_STRIDE
				ok = check(slot == expected_slot and Encounters.is_fair_kind(order.kind),
					"Unexpected route variant") and ok
				expected_slot = Encounters.R.BURGER
				var index := int((int(order.kind) - Encounters.FIRST_KIND) / Encounters.KIND_STRIDE) \
					- 1 - Encounters.VENDOR_BASE
				ok = check(index >= 0 and index < encounters._vendor_spawns.size(),
					"Route wave did not use a vendor window") and ok
				if index >= 0 and index < encounters._vendor_spawns.size():
					ok = check(encounters._vendor_spawns[index].sector == route,
						"Vendor window belongs to a different district") and ok
				ok = check(fair.GARDEN_FENCE.contains(route, fair.to_local(order.at)),
					"Queued guard outside district %d" % route) and ok
				ok = check(not fair.contains_refuge_player(order.at + Vector3.UP),
					"Route spawn entered the refuge") and ok
			encounters._queued.clear()
			encounters._advance_route_packs([player], Encounters.ALIVE_LIMIT)
			ok = check(encounters._queued.is_empty(), "Revisiting the same route duplicated a pack") and ok
		print("Texas Fair route ", route, " full packs ", full_packs, "/", anchors.size())
		ok = check(full_packs == anchors.size(), "Missing route spawn in route %d" % route) and ok
	ok = check(fair.target_available(fair.EXTRACTION) and fair.objective_text().contains("구조 요청"),
		"The stadium still requires an enemy after all reports") and ok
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
	for route: Array in Encounters.MissionRoutes.BURGERS:
		expected += route.size()
	for route: Array in Encounters.MissionRoutes.CHILI_DOGS:
		expected += route.size()
	for route: Array in Encounters.MissionRoutes.POPLOTES:
		expected += route.size()
	expected += Encounters.MissionRoutes.STREET_MIX.size() * 3
	var corn_sectors: Array[int] = []
	var chili_sectors: Array[int] = []
	var burgers := [0,0,0]
	var standing := 0
	var district_counts := [0, 0, 0, 0, 0]
	var donuts := [0, 0, 0]
	for enemy: MayoEnemy in world._enemies:
		if enemy.has_meta(&"fair_standing") and enemy.is_alive() and enemy.visible:
			standing += 1
			var fair_enemy := enemy as Encounters.Enemy
			var district: int = enemy.get_meta(&"fair_sector")
			district_counts[district] += 1
			ok = check(fair.SECTORS.at_position(fair.to_local(fair_enemy.home)) == district,
				"Guard assigned to wrong district at %s" % fair_enemy.home) and ok
			if district > 0 and not (fair_enemy is Encounters.PopLote):
				for slot in 4:
					var spawn: Vector3 = fair.to_global(fair.SECTORS.arrival(district, 0, slot))
					ok = check(spawn.distance_to(fair_enemy.global_position) > fair_enemy.sight_range,
						"Arrival already inside guard sight at %s" % fair_enemy.home) and ok
			if fair_enemy is Encounters.PopLote:
				corn_sectors.append(enemy.get_meta(&"fair_sector"))
				ok = check(enemy.get_node("Body").disabled, "Buried cob blocking players") and ok
			if fair_enemy.role == Encounters.R.DONUT:
				var flavour := fair_enemy.donut_flavour
				donuts[flavour] += 1
				var mesh := fair_enemy._piece.mesh
				ok = check(mesh.resource_path.get_file() == Encounters.DONUT_MODELS[flavour] + ".res"
					and mesh.get_surface_count() == 1 and is_equal_approx(fair_enemy.height, 1.19108)
					and is_equal_approx(fair_enemy.max_health, 32.), "Unexpected donut mesh or stats") and ok
			if fair_enemy.role == Encounters.R.CHILI:
				chili_sectors.append(enemy.get_meta(&"fair_sector"))
				ok = check(fair_enemy._chili.current_animation == &"Waddle"
					and fair_enemy._chili.has_animation(&"ChiliLob"), "Chili rig missing") and ok
			if fair_enemy.role == Encounters.R.BURGER:
				var variant := Encounters.BURGER_MODELS.find(String(fair_enemy._burger.get_parent().name))
				ok = check(variant >= 0 and fair_enemy._burger.has_animation(&"SnapRush")
					and fair_enemy._burger.current_animation == &"Flutter", "Burger rig missing") and ok
				burgers[variant] += 1
			if not (fair_enemy is Encounters.PopLote):
				var ray := PhysicsRayQueryParameters3D.create(fair_enemy.home + Vector3.UP,
					fair_enemy.home + Vector3.DOWN, 1, [enemy.get_rid()])
				var floor_hit := enemy.get_world_3d().direct_space_state.intersect_ray(ray)
				ok = check(not floor_hit.is_empty() and floor_hit.collider.is_in_group("mayo_floor")
					and not enemy.test_move(enemy.global_transform, Vector3.UP * .01, null, .001, true),
					"Blocked guard at %s" % fair_enemy.home) and ok
			ok = check(not fair.contains_refuge_player(enemy.global_position), "Standing enemy in refuge") and ok
			ok = check(fair.GARDEN_FENCE.contains(enemy.get_meta(&"fair_sector"), fair.to_local(enemy.global_position)),
				"Standing enemy outside district at %s" % enemy.global_position) and ok
	print("Standing donut variants ", donuts)
	print("Standing burger variants ", burgers)
	ok = check(district_counts == [11, 5, 13, 7, 9], "Unexpected district sizes %s" % [district_counts]) and ok
	ok = check(burgers == [5, 6, 4], "Unexpected burger roster") and ok
	for sector in Encounters.ROUTES.size():
		ok = check(chili_sectors.count(sector) == [2, 1, 2, 1, 2][sector], "Chili mix missing in %d" % sector) and ok
		ok = check(corn_sectors.count(sector) == [4, 1, 1, 2, 2][sector], "Missing ambush in %d" % sector) and ok
	ok = check(donuts == [3, 4, 5], "Unexpected standing donut count") and ok
	ok = check(standing == expected and world.tutorial_spawned().is_empty(),
		"Route enemies were not present before ambush activation") and ok
	var route_refills := 0
	var choices := [0, 0, 0, 0, 0]
	var windows := [0, 0, 0, 0, 0]
	var food_stalls := [0, 0, 0, 0, 0]
	var stalls: Node3D = fair.get_node("MissionRouteRefills")
	for child: Node3D in stalls.get_children():
		world._local.aim_yaw = atan2(child.global_basis.z.x, child.global_basis.z.z)
		player.global_position = child.to_global(Vector3(0, 1.30, 2.94))
		ok = check(world.station_in_reach(player) < 0, "Distant refill at %s" % child.name) and ok
		var at := child.to_global(Vector3(0, 1.30, 2.48))
		var sector: int = fair.SECTORS.at_position(fair.to_local(child.global_position))
		ok = check(fair.GARDEN_FENCE.contains(sector, fair.to_local(at)),
			"Service counter outside district at %s" % child.name) and ok
		ok = check(not player.test_move(Transform3D(Basis.IDENTITY, at), Vector3.ZERO, null, .001, true),
			"Service counter obstructed at %s" % child.name) and ok
		player.global_position = at
		if child.name.begins_with("FoodStall_"):
			# A food stall sends a vendor but serves no sauce.
			food_stalls[sector] += 1
			ok = check(world.station_in_reach(player) < 0, "Food stall refills at %s" % child.name) and ok
			ok = check(fair.vendor_windows.any(func(window: Dictionary) -> bool:
				return window.spawn_window.distance_to(child.to_global(Encounters.MissionRoutes.SPAWN_WINDOW)) < .05),
				"Food stall sends no vendor at %s" % child.name) and ok
			continue
		var station: int = world.station_in_reach(player)
		ok = check(station >= 0 and world._refill_stations[station].position.distance_to(
			child.to_global(Vector3(0, 1.26, 1.28))) < .05, "Stall cannot be reached at %s" % child.name) and ok
		world._local.sauce = .13
		var refilled: bool = world.refill_for(player.peer_id, world.STATION_SAUCE_HERE)
		ok = check(refilled and world._local.sauce == 1.0, "Stall did not refill at %s" % child.name) and ok
		if child is MeshInstance3D:
			choices[sector] += 1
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
		else:
			windows[sector] += 1
		route_refills += 1
	# The livestock street spreads its sauces over single windows, with
	# food stalls between them, instead of a self-serve bar.
	ok = check(choices == [2, 1, 0, 1, 2] and windows == [0, 1, 4, 1, 2],
		"Missing choice bar or encounter window %s / %s" % [choices, windows]) and ok
	ok = check(food_stalls == [0, 0, 7, 0, 0], "Unexpected food stalls %s" % [food_stalls]) and ok
	# The two street windows and the one past the hall share one shuffled
	# order, so the three sauces are all in the district and never repeat.
	var ranked := {}
	for station: Dictionary in fair.refill_stations:
		if station.has("sauce_rank"):
			ranked[station.sauce_rank] = station.sauce
	var sauces := ranked.values()
	sauces.sort()
	ok = check(ranked.keys().size() == 3 and sauces == [0, 1, 2], "Ranked windows repeat a sauce %s" % [ranked]) and ok
	var extra := Encounters.MissionRoutes.BARS.instantiate()
	var expected_refills := extra.get_child_count()
	extra.free()
	for route: Array in Encounters.MissionRoutes.REFILLS:
		expected_refills += route.size()
	print("Texas Fair standing enemies ", standing, ", mission stalls ", route_refills)
	return check(route_refills == expected_refills, "Missing mission refill stands") and ok
