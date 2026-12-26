extends SceneTree

## 카프레제 크롤러: 벽이나 차에 겹쳐 태어나 바닥 밑으로 떨어지지 않고, 머리가 닿으면 문다.

var failures := 0


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func touching(world, enemy: MayoEnemy) -> Array:
	var names := []
	for part: CollisionShape3D in enemy.find_children("*", "CollisionShape3D", true, false):
		if part.get_parent() != enemy:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = part.shape
		query.transform = part.global_transform
		query.collision_mask = 1
		query.exclude = [enemy.get_rid(), world._floor.get_rid()]
		for hit in world.get_world_3d().direct_space_state.intersect_shape(query, 16):
			if hit.collider is StaticBody3D:
				names.append(hit.collider.name)
	return names


func run() -> void:
	var world = load(StageRegistry.scene_path("stage_2")).instantiate()
	world.muted = true
	world.staged_loading = true
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	world._spawner.process_mode = Node.PROCESS_MODE_DISABLED
	world.set_gameplay_input_enabled(true)
	for _i in 5:
		await physics_frame
	var crawlers: Array = world._enemies.filter(func(enemy): return enemy.kind == MayoEnemy.EnemyKind.CAPRESE_CRAWLER)
	check(crawlers.any(func(enemy): return enemy.has_meta(&"truck_siege")), "no crawler guards a van")
	for enemy: MayoEnemy in world._enemies:
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL or enemy.hidden_in_breakout or enemy.vanished:
			continue
		var inside := touching(world, enemy)
		if not inside.is_empty():
			print("starts against ", enemy.name, " ", inside)
		if enemy in crawlers:
			check(inside.is_empty(), "%s starts inside %s" % [enemy.name, inside])
	var player: MayoPlayer = world._local.player
	for crawler: MayoEnemy in crawlers:
		if crawler.hidden_in_breakout:
			continue
		world._tomatina_sectors._activate(TomatinaMap.sector_at(crawler.global_position))
		var suspended := {}
		for enemy: MayoEnemy in world._enemies:
			suspended[enemy] = enemy.get_meta(&"tomatina_suspended", false)
			enemy.set_meta(&"tomatina_suspended", enemy != crawler)
		# On the walkable side with the clearest way to it.
		var stand := Vector3.INF
		for turn in 16:
			var at := crawler.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 16.0) * 5.5
			if world._nav.is_walkable(StreetMap.cell_at(at)) and world._nav.line_is_walkable(crawler.global_position, at) \
					and TomatinaMap.encounter_at(StreetMap.cell_at(at)) == int(crawler.get_meta("encounter", 3)):
				stand = at
				break
		check(stand != Vector3.INF, "%s has no open ground round it" % crawler.name)
		if stand == Vector3.INF:
			continue
		stand.y = TomatinaMap.ground_height(stand) + 1.28
		player.finish_respawn(stand)
		var hurt := 0
		var lowest := INF
		for _tick in 480:
			player.health = player.max_health
			await physics_frame
			hurt += int(player.health < player.max_health)
			lowest = minf(lowest, crawler.global_position.y - crawler.stand_height() - TomatinaMap.ground_height(crawler.global_position))
		print(crawler.name, " bites ", hurt, " lowest %.2f" % lowest)
		check(lowest > -0.5, "%s fell through the street: %.2f" % [crawler.name, lowest])
		check(hurt >= 2, "%s reached the player and never bit" % crawler.name)
		# The same distance behind it is its tail.
		var ahead := -crawler.global_basis.z
		player.global_position = crawler.global_position + ahead * 3.1
		check(crawler._contact_gap(player).length() < 1.3, "the head is out of its own reach")
		player.global_position = crawler.global_position - ahead * 3.1
		check(crawler._contact_gap(player).length() > 3.0, "the tail bites")
		for enemy: MayoEnemy in world._enemies:
			enemy.set_meta(&"tomatina_suspended", suspended.get(enemy, false))
	if failures == 0:
		print("TOMATINA_CRAWLERS_OK")
	quit(int(failures > 0))
