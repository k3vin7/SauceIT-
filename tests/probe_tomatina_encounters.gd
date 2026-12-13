extends SceneTree

func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("run")


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	world.set_physics_process(false)
	world.set_gameplay_input_enabled(false)
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	var sectors = world._tomatina_sectors
	if not is_instance_valid(sectors):
		sectors = preload("res://scripts/tomatina_sectors.gd").new()
		world._tomatina_sectors = sectors
		sectors.world = world
		world.add_child(sectors)
		sectors.configure()
	var guide := Minimap.new()
	guide.world = world
	var start: Vector3 = world.spawn_position_for(0)
	for leg in 4:
		sectors._activate(leg)
		if leg > 0:
			for door in world._refuge_doors:
				if door.room_index == leg - 1 and not door.is_entrance:
					start = sectors._outside(door, 0)
		guide._refresh_guide(start)
		print("CHECK_ROUTE ", leg, " ", start, " ", guide._guide_goal, " ", guide._guide.size())
		assert(guide._guide_goal.is_finite() and not guide._guide.is_empty())
		if leg == 0:
			assert(guide._guide_blocked)
			world._rubble_gate._open_passage(false)
			guide._guide_left = 0.0
			guide._refresh_guide(start)
			print("CHECK_OPEN ", guide._guide.size(), " ", guide._guide_blocked)
		assert(not guide._guide_blocked and not guide._guide.is_empty())
		for point in guide._guide:
			assert(world._nav.is_walkable(StreetMap.cell_at(point)))
	guide.free()
	var spawner = world._spawner
	world.set_gameplay_input_enabled(true)
	spawner._rng.seed = 442

	for section in 3:
		sectors._activate(section)
		var sources := 0
		for point in spawner.points:
			if point.sector != section:
				continue
			sources += 1
			for cell in point.land:
				assert(TomatinaMap.safe_room_at(cell) < 0)
		assert(sources > 0)
		var landed := false
		for fraction in [0.3, 0.52, 0.7]:
			var pose := TomatinaMap._route_pose(section, fraction)
			player.global_position = TomatinaMap.at_cell(pose[0]) + Vector3.UP * 1.28
			var pick: int = spawner._pick_point([player])
			if pick < 0:
				continue
			var point: Dictionary = spawner.points[pick]
			for cell in point.land:
				var ground := TomatinaMap.at_cell(Vector2(cell) + Vector2.ONE * 0.5)
				if world._nav.route(ground, player.global_position).is_empty():
					continue
				var before: int = spawner.alive_count()
				spawner._pending.append({"sector":section, "origin":point.origin, "landing":ground, "left":0.1})
				spawner._advance_pending(0.05, [player])
				assert(spawner.alive_count() == before)
				spawner._advance_pending(0.07, [player])
				if spawner.alive_count() > before:
					spawner._advance_jumps(1.1)
					landed = true
					break
			if landed:
				break
		print("CHECK_SPAWNS ", section, " ", sources, " ", landed)
		assert(landed)
		assert(spawner.alive_count(1) == 1)
	world.set_gameplay_input_enabled(false)
	sectors._activate(3)
	var at := TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL)
	var spitter := MayoEnemy.new()
	world.add_child(spitter)
	spitter.build_ketchup_spitter(0.04, 0.1)
	spitter.global_position = at + Vector3.UP * 60
	player.global_position = spitter.global_position + Vector3.RIGHT * 8
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4, 6, 5)
	collider.shape = shape
	wall.add_child(collider)
	world.add_child(wall)
	wall.global_position = spitter.global_position + Vector3.RIGHT * 4
	await physics_frame
	await physics_frame
	spitter._spit_cooldown = 0
	spitter._advance_spitter(0.8, player)
	assert(spitter.take_spit_request() == null and spitter._spit_target == null)
	wall.queue_free()
	await physics_frame
	await physics_frame
	spitter._advance_spitter(0.1, player)
	assert(spitter._spit_windup > 0 and spitter.take_spit_request() == null)
	spitter._advance_spitter(0.6, player)
	assert(spitter.take_spit_request() == player)
	assert(spitter._advance_spitter(0.5, player).get("pace", -1) == 0)
	print("CHECK_COVER_OK")
	player.global_position = at + Vector3.UP * 1.28
	var caster: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_CAPRESE_CRAWLER, at)
	var line = world._add_cheese_thread(caster, at - Vector3.RIGHT * 3 + Vector3.UP * 0.64, at + Vector3.RIGHT * 3 + Vector3.UP * 0.64)
	line.left = 4.0
	player.frame_movement = Vector3.FORWARD * 1.5
	world._advance_cheese_threads(0.01)
	assert(player.cheese_snag_left > 0)
	world._cut_cheese_by_stream(at + Vector3.UP * 0.64 + Vector3.BACK, at + Vector3.UP * 0.64 + Vector3.FORWARD)
	assert(player.cheese_snag_left == 0 and world._cheese_threads.is_empty())
	print("CHECK_CHEESE_OK")
	# Feed the same sampled jet that both live and released hoses use.
	var centre := at + Vector3.UP * 42.0
	var cord = world._add_cheese_thread(caster, centre - Vector3.RIGHT * 2, centre + Vector3.RIGHT * 2)
	cord.left = 4.0
	var path := {"points":PackedVector3Array([centre + Vector3.BACK * 5, centre, centre + Vector3.FORWARD * 2]), "hit":{}}
	var heavy: MayoEnemy = world._enemies[world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_BRUTE, at)]
	heavy.global_position = centre
	heavy.begin_breach_charge(Vector3.FORWARD, 10.0)
	world._apply_hose_water(world._local, path, Vector3.FORWARD, 0.01)
	assert(world._cheese_threads.is_empty())
	assert(heavy._charge_left > 0, "a jet from behind cancelled the charge")
	heavy.begin_breach_charge(Vector3.BACK, 10.0)
	world._apply_hose_water(world._local, path, Vector3.FORWARD, 0.01)
	assert(heavy._charge_left == 0 and heavy._attack_lock_left > 0)
	# The diagonal, multi-stream grid query must still find a body in the core.
	var diagonal := Vector3(1, 0, -1).normalized()
	var slant := PackedVector3Array([centre - diagonal * 8, centre, centre + diagonal * 8])
	world._blast_grid_in_tick = true
	world._blast_grid_built = false
	world._blast_candidates(centre, 1.0)
	var before_jet := heavy.health
	world._apply_hose_water(world._local, {"points": slant, "hit": {}}, diagonal, 0.01)
	assert(heavy.health < before_jet)
	var after_jet := heavy.health
	heavy.global_position = centre + Vector3(4, 0, 4)
	world._apply_hose_water(world._local, {"points": slant, "hit": {}}, diagonal, 0.01)
	assert(heavy.health == after_jet)
	world._blast_grid_in_tick = false
	world._blast_grid_built = false
	heavy.global_position = centre
	print("CHECK_WATER_SAVE_OK")
	var index: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_PRESS_KING, at)
	var boss = world._enemies[index]
	boss.act = boss.Act.IDLE
	var weak: Vector3 = boss.to_global(Vector3(0, -0.68, -1.4))
	assert(not boss.is_weak_spot_hit(weak))
	var hp: float = boss.health
	boss.take_aimed_sauce_hit(weak, 10)
	var shielded: float = hp - boss.health
	boss.wash_armor(0.4, weak)
	assert(boss.wash_progress() > 0.5 and not boss.is_weak_spot_hit(weak))
	boss.wash_armor(0.36, weak)
	assert(boss.is_weak_spot_hit(weak) and boss.exposed_left == 10.0)
	for i in 120:
		boss.advance(1.0 / 60, [])
	assert(boss.exposed_left > 7.9)
	hp = boss.health
	boss.take_aimed_sauce_hit(boss.to_global(Vector3(0, -0.68, -1.4)), 10)
	assert(hp - boss.health > shielded * 3)
	boss.exposed_left = 0.01
	boss.advance(0.02, [])
	assert(not boss.is_weak_spot_hit(weak))
	print("CHECK_ARMOR_OK")
	var mate = world.create_avatar(222, 1, false)
	mate.player.set_physics_process(false)
	mate.player.global_position = player.global_position + Vector3.RIGHT
	mate.player.reset_state()
	mate.player.global_position = player.global_position + Vector3.RIGHT
	world.put_in_free_slot(222, LuxuryItems.Kind.INES_BAG)
	world.put_in_free_slot(222, LuxuryItems.Kind.WALLET)
	world.put_in_free_slot(222, 1)
	var count: int = world._healing_tomatoes.size()
	world._boss_entrance.active = false
	mate.player.damage_grace = 0.0
	mate.player.debug_invincible = false
	print("CHECK_DEATH ", world.is_cinematic_active(), " ", mate.player.health, " ", world.item_slots(222))
	world._damage_player(mate.player, 10000)
	assert(world.is_tomatina_rescuable(mate.player))
	spawner._pending.append({"sector": 3, "origin": at, "landing": at, "left": 1.0})
	spawner._wait = 0.0
	spawner.advance(0.01)
	assert(spawner._pending.is_empty() and spawner._wait >= 3.0)
	world._hose_users[0] = player.peer_id
	world.play_support._context_results.clear()
	assert(world.play_support.context_target(world._local).kind == "rescue")
	world._hose_users.erase(0)
	world._horde_pending = 3
	world._hose_wave_pending = 5
	world._advance_hose_wave(1.3)
	assert(world._horde_pending == 8 and world._hose_wave_pending == 0)
	assert(world._horde_spawn_wait > world.TOMATINA_RESCUE_TIME)
	print("CHECK_RESCUE_PAUSE_OK")
	assert(world.item_slots(222).slice(1).count(0) == 4)
	assert(world._floor_items.items.size() == 2 and world._healing_tomatoes.size() == count + 1)
	for id in world._floor_items.items.keys():
		world._pick_floor_item(world._local, id)
		world._pick_floor_item(world._local, id)
	assert(world.item_slots(player.peer_id).count(LuxuryItems.Kind.INES_BAG) == 1)
	assert(world.item_slots(player.peer_id).count(LuxuryItems.Kind.WALLET) == 1)
	world._rescue_attempts[player.peer_id] = {"peer":222, "health":player.health, "left":0.1}
	world._advance_tomatina_rescues(0.2)
	assert(mate.player.state == MayoPlayer.State.NORMAL and world.item_slots(222).slice(1).count(0) == 4)
	world._hose_users[0] = player.peer_id
	world.play_support._context_results.clear()
	assert(world.play_support.context_target(world._local).kind == "hose")
	world._hose_users.erase(0)
	print("CHECK_OWNERSHIP_OK")
	var carriers := []
	for i in 3:
		var pos: Vector3 = at + Vector3.FORWARD * 9.0 + Vector3.RIGHT * (i * world.ketchup_burst_radius * 0.72)
		var id: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, pos)
		var actor = world._enemies[id]
		actor.global_position = pos + Vector3.UP
		actor.health = 10000.0
		actor.ketchup_stacks = actor.ketchup_burst_stacks - (2 if i == 2 else 1)
		world.show_ketchup_layer(id, Vector3.UP, actor.ketchup_stacks)
		carriers.append(actor)
	assert(carriers[0].get_node("KetchupDollop").mesh == carriers[1].get_node("KetchupDollop").mesh)
	world._burst_ketchup(carriers[0], world._local)
	assert(carriers[0].ketchup_stacks == 0 and carriers[1].ketchup_stacks == 0)
	assert(carriers[2].ketchup_stacks > 0 and carriers[2].health < 10000.0)
	assert(carriers[1].is_alive() and not carriers[1].get_node("KetchupDollop").visible)
	print("CHECK_CHAIN_OK")
	world.queue_free()
	await process_frame
	print("TOMATINA_ENCOUNTERS_OK")
	quit()
