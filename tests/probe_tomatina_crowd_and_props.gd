extends SceneTree

## 토마티나 최적화가 지키는 것. 세는 검사이고 시간은 재지 않는다.
## - 첫 분사 전에 소스가 사라질 높이를 이미 구해 둔다.
## - 먼 구역의 틈막이·소품·대피소 사람은 그리지 않고, 그 구역에 가면 원래대로 그린다.
## - 거리의 토마토는 비탈에서도 땅에 붙어 걷고, 벽과 차에 파고들지 않는다.
## - 폭발이 몸에 묻히는 소스는 나눠 칠하되 살아 있는 몸에는 빠짐없이 묻는다.
## - 광장에 몰린 토마토는 서로 올라타지 않고 바닥에서 걷는다.

var failures := 0


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func layers_of(prop: Node) -> Array:
	return prop.find_children("*", "GeometryInstance3D", true, false).map(func(view): return view.layers)


func run() -> void:
	var world = load(StageRegistry.scene_path("stage_2")).instantiate()
	world.muted = true
	world.staged_loading = true
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	check(not is_nan(world._strand_floor), "the first squirt still has to walk the whole floor")
	check_props(world)
	check_stains(world)
	await check_street(world)
	await check_crowd(world)
	if failures == 0:
		print("TOMATINA_CROWD_AND_PROPS_OK")
	quit(int(failures > 0))


func check_props(world) -> void:
	var sectors = world._tomatina_sectors
	check(sectors._props.size() > 100, "the street props were not collected")
	sectors.draw_everything(true)
	var original := {}
	for prop in sectors._props:
		original[prop] = layers_of(prop)
	sectors.draw_everything(false)
	for sector: int in [0, 3, 1, 2, 0]:
		sectors._activate(sector)
		var left_out := 0
		for prop: Node3D in sectors._props:
			if sector in sectors._props[prop]:
				check(layers_of(prop) == original[prop], "%s is not drawn as before in sector %d" % [prop.name, sector])
			else:
				left_out += 1
				check(layers_of(prop).all(func(layers): return layers == 0), "%s is still drawn from sector %d" % [prop.name, sector])
				check(prop.get_parent() == world._refuge_survivors or TomatinaMap.sector_at(prop.global_position) != sector,
					"%s vanished from its own sector" % prop.name)
		check(left_out > 20, "sector %d draws the whole town" % sector)


func check_street(world) -> void:
	world.set_gameplay_input_enabled(true)
	var player: MayoPlayer = world._local.player
	player.debug_invincible = true
	var not_ground: Array[RID] = []
	for body in world.find_children("*", "PhysicsBody3D", true, false):
		if body != world._floor:
			not_ground.append(body.get_rid())
	var grunts: Array = world._enemies.filter(func(enemy): return enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT and not enemy.hidden_in_breakout)
	# Up against a player who stands still, a grunt stops and hits. It does not circle.
	var pressing := 0
	var circling := 0
	var chaser: MayoEnemy = grunts[0]
	world._tomatina_sectors._activate(TomatinaMap.sector_at(chaser.global_position))
	var suspended := {}
	for enemy: MayoEnemy in world._enemies:
		suspended[enemy] = enemy.get_meta(&"tomatina_suspended", false)
		enemy.set_meta(&"tomatina_suspended", enemy != chaser)
	var stand := chaser.global_position + Vector3(0, 0, 5)
	stand.y = TomatinaMap.ground_height(stand) + 1.28
	player.finish_respawn(stand)
	for tick in 480:
		var was := chaser.global_position
		player.health = player.max_health
		await physics_frame
		if tick > 180 and chaser.global_position.distance_to(player.global_position) < chaser.radius + 1.6:
			pressing += 1
			circling += int(was.distance_to(chaser.global_position) > 0.05)
	for enemy: MayoEnemy in world._enemies:
		enemy.set_meta(&"tomatina_suspended", suspended.get(enemy, false))
	print("pressing ", pressing, " circling ", circling)
	check(pressing > 60 and circling < pressing / 3, "a grunt circles the player it has reached: %d of %d" % [circling, pressing])
	var light := 0
	var native := 0
	for pick: int in [0, grunts.size() / 3, grunts.size() - 1]:
		var from: Vector3 = grunts[pick].global_position
		world._tomatina_sectors._activate(TomatinaMap.sector_at(from))
		var at := from + Vector3(0, 0, 5)
		at.y = TomatinaMap.ground_height(at) + 1.28
		player.finish_respawn(at)
		for tick in 240:
			await physics_frame
			for enemy: MayoEnemy in grunts:
				if not enemy.is_alive() or enemy.velocity.is_zero_approx() or enemy.get_meta(&"tomatina_suspended", false):
					continue
				if not enemy._plaza_supported:
					native += 1
					continue
				light += 1
				if tick % 10 != 0:
					continue
				var fall := PhysicsTestMotionParameters3D.new()
				fall.from = enemy.global_transform.translated(Vector3.UP * 0.25)
				fall.motion = Vector3.DOWN * 0.5
				fall.exclude_bodies = not_ground.filter(func(rid): return rid != enemy.get_rid())
				var landing := PhysicsTestMotionResult3D.new()
				check(PhysicsServer3D.body_test_motion(enemy.get_rid(), fall, landing) \
					and absf(landing.get_travel().length() - 0.25) < 0.06, "%s left the ground at %s" % [enemy.name, enemy.global_position])
				for wall: ContaminableObject in world._walls:
					if is_instance_valid(wall) and wall.collision_layer == 1 and wall.collision_corner_cut == 0.0:
						var offset: Vector3 = (enemy.global_position - wall.global_position).abs() - wall.size * 0.5
						check(offset.y > 0.0 or Vector2(maxf(offset.x, 0.0), maxf(offset.z, 0.0)).length() > enemy.radius * 0.9,
							"%s walked into %s" % [enemy.name, wall.name])
	print("street light ", light, " native ", native)
	check(light > 500 and native < light / 4, "the street fell back to native slides: %d of %d" % [native, light + native])


func check_stains(world) -> void:
	world._burst_body_stains.clear()
	var bodies: Array = world._enemies.filter(func(enemy): return enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT \
		and enemy.is_alive() and enemy.contamination.painted_cell_count() == 0).slice(0, 12)
	check(bodies.size() == 12, "too few clean grunts to stain")
	for enemy: MayoEnemy in bodies:
		world._burst_body_stains.append([enemy, enemy.global_position + Vector3.RIGHT * 3.0, ContaminationGrid.KIND_KETCHUP])
	world._flush_burst_body_stains()
	check(world._burst_body_stains.size() == 12 - world.BODY_STAINS_PER_TICK, "one tick painted every body")
	for _i in 3:
		world._flush_burst_body_stains()
	check(bodies.all(func(enemy): return enemy.contamination.painted_cell_count() > 0), "a body the blast reached stayed clean")


func check_crowd(world) -> void:
	world.set_gameplay_input_enabled(true)
	var centre := TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL)
	world._tomatina_sectors._activate(TomatinaMap.sector_at(centre))
	world._local.player.debug_invincible = true
	world._local.player.finish_respawn(centre + Vector3(0, 1.28, 12))
	world._horde_spawned = true
	for _i in 120:
		await physics_frame
	for i in world.active_grunt_limit():
		world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, centre + Vector3((i % 8 - 3.5) * 1.6, 0, -(i / 8) * 1.6))
	var walked := 0
	var slid := 0
	var most_near := 0
	for tick in 600:
		await physics_frame
		var near := 0
		for enemy: MayoEnemy in world._enemies:
			if enemy.kind != MayoEnemy.EnemyKind.TOMATO_GRUNT or not enemy.is_alive() or enemy.plaza_floor == null:
				continue
			near += int(enemy.global_position.distance_to(world._local.player.global_position) < 4.0)
			if enemy._plaza_supported:
				walked += 1
			else:
				slid += 1
		most_near = maxi(most_near, near)
	print("walked ", walked, " slid ", slid, " most near ", most_near)
	check(most_near >= 6, "the crowd never reached the player, so this tests nothing")
	check(slid < walked / 5, "the crowd fell back to native slides: %d of %d" % [slid, slid + walked])
