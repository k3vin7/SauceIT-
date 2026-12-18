extends SceneTree

## Stage 2's summoned grunts (`TomatinaSpawner`): nothing stands on the street
## beforehand, places exist to summon from, the count stays under the section's
## cap, a grunt lands on the street, later sections are quicker and fuller, and
## a grunt left far behind is taken away.
## 2026-12-18부터: 구간 안에서는 첫머리가 느리고 끝으로 갈수록 세지고, 광장(발전기 전)은 거리보다
## 고요하며, 몰아침이 끝나면 소강 동안 소환하지 않는다(완급의 나머지는 `probe_tomatina_pacing.gd`).

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func _run_for(seconds: float) -> void:
	for step in int(seconds * 60.0):
		await physics_frame


func _place(world, player: MayoPlayer, leg: int, fraction: float) -> void:
	var pose := TomatinaMap._route_pose(leg, fraction)
	var at := TomatinaMap.at_cell(pose[0])
	player.global_position = at + Vector3.UP * 1.28
	player.velocity = Vector3.ZERO


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame
	var spawner: TomatinaSpawner = world._spawner
	_check(spawner != null, "stage 2 built no spawner")
	if spawner == null:
		_finish()
		return
	var grunts := 0
	var others := 0
	for enemy: MayoEnemy in world._enemies:
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
			grunts += 1
		elif enemy.kind != MayoEnemy.EnemyKind.TOMATO_BALL:
			others += 1
	# All that stands beforehand: the three the opening shows, and the rings
	# around the stranded vans.
	var placed: int = world.OPENING_GRUNTS
	for van in world._truck_rescue.vans:
		for index: int in van["ring"]:
			placed += int(world._enemies[index].kind == MayoEnemy.EnemyKind.TOMATO_GRUNT)
	_check(grunts == placed,
		"%d grunts were standing on the street before anything was summoned, not %d" % [grunts, placed])
	_check(others >= 10, "the placed specials are missing (%d)" % others)
	var by_source := [0, 0, 0]
	for point in spawner.points:
		by_source[int(point["source"])] += 1
	print("spawn places: crates %d, trucks %d, roofs %d; specials %d" % [
		by_source[0], by_source[1], by_source[2], others])
	_check(by_source[0] >= 20 and by_source[1] >= 4 and by_source[2] >= 20,
		"too few places to summon from")
	# No place to summon from is in a refuge or lands on its doorstep.
	for point in spawner.points:
		var origin_cell := StreetMap.cell_at(point["origin"])
		_check(int(point["source"]) == TomatinaSpawner.Source.ROOF or TomatinaMap.safe_room_at(origin_cell) < 0,
			"a refuge's own crate is a place to summon from")
		for cell: Vector2i in point["land"]:
			for room: Rect2i in TomatinaMap.safe_rooms():
				_check(not room.grow(1).has_point(cell), "a summons can land on a refuge's doorstep")
	for section in range(1, TomatinaSpawner.PLAZA_SECTION):
		_check(spawner.interval_for(section) < spawner.interval_for(section - 1)
			and spawner.cap_for(section) > spawner.cap_for(section - 1),
			"section %d is not quicker and fuller than the one before" % section)
	# 발전기를 켜기 전의 광장은 폭풍 전 고요다: 마지막 구간보다 느리고 적다.
	var plaza := TomatinaSpawner.PLAZA_SECTION
	_check(spawner.interval_for(plaza) > spawner.interval_for(plaza - 1)
		and spawner.cap_for(plaza) < spawner.cap_for(plaza - 1), "the plaza before the generator is not a calm")
	# 구간 안에서도 첫머리는 느리고 적게, 끝(다음 대피소 앞)으로 갈수록 빠르고 많게.
	for section in TomatinaSpawner.PLAZA_SECTION:
		_check(spawner.interval_for(section, 0.0) > spawner.interval_for(section, 0.5)
			and spawner.interval_for(section, 0.5) > spawner.interval_for(section, 1.0)
			and spawner.cap_for(section, 0.0) < spawner.cap_for(section, 1.0)
			and is_equal_approx(spawner.interval_for(section, 1.0), spawner.interval_for(section))
			and spawner.cap_for(section, 1.0) == spawner.cap_for(section),
			"section %d does not build up along its length" % section)
	_check(spawner.cap_for(plaza, 0.0) == spawner.cap_for(plaza), "the plaza's cap depends on a leg's length")
	_check(spawner.cap_for(0) < world.minion_spawn_count(100), "cap sanity")

	var player: MayoPlayer = world._local.player
	print("input %s cinematic %s" % [world._stage_input_enabled, world.is_cinematic_active()])
	# Skip whatever opening is playing so the street is live.
	var waited := 0
	while world.is_cinematic_active() and waited < 3600:
		await physics_frame
		waited += 1
	_check(not world.is_cinematic_active(), "the opening never ended")

	# The fixture starts beyond the first encounter. Open its rubble gate before
	# moving there, otherwise it correctly suppresses all summons in the market.
	var rubble = world._rubble_gate.prop
	for hit in TomatinaMap.RUBBLE_GATE_HITS:
		rubble._hit_block_until = 0
		rubble.smash(Vector3.RIGHT)
	# Leg 1, well along it. 몰아침 동안은 그 자리의 간격으로 소환하고 그 자리의 상한을 넘지 않는다.
	# 몰아침이 끝나면 소강인데, 아무도 처치하지 않아 조용해지지 않으므로 남은 1분 동안 더 소환하지 않는다.
	_place(world, player, 1, 0.45)
	player.damage_grace = 9999.0
	var progress: float = spawner.leg_progress([player], 1)
	var cap: int = spawner.cap_for(1, progress)
	var interval: float = spawner.interval_for(1, progress)
	var peak: int = 0
	var first_enemy: int = world._enemies.size()
	var added_in_surge := 0
	var surge_end := int(TomatinaSpawner.SURGE_SECONDS) + 2
	var heading := TomatinaMap._route_pose(1, 0.45)[1]
	var facing := atan2(-heading.x, -heading.y)
	world._local.aim_yaw = facing
	player.rotation.y = facing
	for second in 60:
		await _run_for(1.0)
		_place(world, player, 1, 0.45)
		world._local.aim_yaw = facing
		player.rotation.y = facing
		player.damage_grace = 9999.0
		peak = maxi(peak, spawner.alive_count())
		_check(spawner.alive_count() <= cap, "more alive (%d) than the section allows here (%d)" % [
			spawner.alive_count(), cap])
		if second + 1 == surge_end:
			added_in_surge = world._enemies.size() - first_enemy
	var added: int = world._enemies.size() - first_enemy
	print("leg 1 after 60 s: alive %d, peak %d, cap %d here (progress %.2f, every %.1f s), bodies added %d (%d in the surge)" % [
		spawner.alive_count(), peak, cap, progress, interval, added, added_in_surge])
	_check(progress > 0.3 and progress < 0.6, "the leg's progress at 45%% of it reads %.2f" % progress)
	var expected := mini(cap, int(TomatinaSpawner.SURGE_SECONDS / interval))
	_check(added_in_surge >= expected - 2, "the surge did not summon at its pace (%d of about %d)" % [
		added_in_surge, expected])
	_check(added == added_in_surge, "%d more were summoned in the lull after the surge" % (added - added_in_surge))
	_check(spawner._pace == TomatinaSpawner.Pace.LULL, "no lull followed the surge")

	# Most come from up the street, ahead of the player; the close ones are
	# mostly where the player is facing.
	var ahead := 0
	var total_seen := 0
	var distant := 0
	var behind := 0
	var here := spawner.along_street(player.global_position)
	for entry in world._tutorial_spawned:
		var at: Vector3 = entry[1]
		var gap := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
		if gap > TomatinaSpawner.FAR:
			distant += 1
			_check(gap <= TomatinaSpawner.FAR_MAX + 0.1, "a summons was further off than allowed (%.0f m)" % gap)
			continue
		total_seen += 1
		if spawner.in_front_of_any(at, [player]):
			ahead += 1
	for point in spawner.points:
		var o: Vector3 = point["origin"]
		var d := Vector2(o.x - player.global_position.x, o.z - player.global_position.z).length()
		if d > TomatinaSpawner.FAR and d <= TomatinaSpawner.FAR_MAX \
				and float(point["along"]) < here + TomatinaSpawner.AHEAD_MARGIN:
			behind += 1
	print("summoned up the street: %d, close: %d (in front %d); places behind left unused: %d" % [
		distant, total_seen, ahead, behind])
	_check(distant > total_seen, "most summons were not from up the street (%d distant, %d close)" % [
		distant, total_seen])
	_check(behind > 0, "no distant place behind the player to tell ahead from behind")
	var front_points := 0
	var reach_points := 0
	for point in spawner.points:
		var o: Vector3 = point["origin"]
		var d := Vector2(o.x - player.global_position.x, o.z - player.global_position.z).length()
		if d >= TomatinaSpawner.NEAR and d <= TomatinaSpawner.FAR:
			reach_points += 1
			if spawner.in_front_of_any(o, [player]):
				front_points += 1
	print("places in reach %d, in front %d" % [reach_points, front_points])
	_check(front_points >= 3, "too few places in front of the player to tell (%d)" % front_points)
	_check(ahead * 3 >= total_seen * 2, "most summons were not in front of the player (%d of %d)" % [ahead, total_seen])

	# Every summoned grunt that has landed is standing on the street.
	var floating := 0
	var off_street := 0
	var roof_seen := false
	for index in range(first_enemy, world._enemies.size()):
		var enemy: MayoEnemy = world._enemies[index]
		if not enemy.is_alive() or spawner.is_jumping(index):
			continue
		_check(enemy.has_meta(TomatinaSpawner.STREET_SPAWN), "a summoned grunt is not marked")
		var ground := TomatinaMap.ground_height(enemy.global_position)
		if enemy.global_position.y - ground > enemy.stand_height() + 1.2:
			floating += 1
		if not world._nav.is_walkable(StreetMap.cell_at(enemy.global_position)):
			off_street += 1
	_check(floating == 0, "%d summoned grunts are still up in the air" % floating)
	_check(off_street == 0, "%d summoned grunts are standing off the street" % off_street)

	# They come for the player, not stand where they landed.
	var nearest := INF
	for index in range(first_enemy, world._enemies.size()):
		var enemy: MayoEnemy = world._enemies[index]
		if enemy.is_alive():
			nearest = minf(nearest, enemy.global_position.distance_to(player.global_position))
	print("nearest summoned grunt %.1f m" % nearest)
	_check(nearest < 8.0, "no summoned grunt closed on the player in 60 s (nearest %.1f m)" % nearest)

	# Walk away to another leg: the ones left behind are taken away.
	var before: int = spawner.alive_count()
	var left_behind: Array[int] = []
	for index in range(first_enemy, world._enemies.size()):
		if world._enemies[index].is_alive():
			left_behind.push_back(index)
	_place(world, player, 3, 0.5)
	await _run_for(2.0)
	_place(world, player, 3, 0.5)
	var gone := 0
	for index in left_behind:
		var enemy: MayoEnemy = world._enemies[index]
		if not enemy.is_alive() and enemy.global_position.y < -40.0:
			gone += 1
	print("left behind %d, taken away %d" % [before, gone])
	_check(before == 0 or gone >= before - 1, "grunts left far behind were not taken away")

	# A refuge is a rest: nothing is summoned while everybody is inside one.
	var room: Rect2i = TomatinaMap.safe_rooms()[0]
	var inside := TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5)
	player.global_position = inside + Vector3.UP * 1.28
	await _run_for(3.0)
	var resting: int = world._enemies.size()
	for second in 8:
		player.global_position = inside + Vector3.UP * 1.28
		await _run_for(1.0)
	_check(world._enemies.size() == resting, "grunts were summoned while the party rested in a refuge")

	# Only with its doors shut. Open one and they are summoned again and come
	# for the player inside; shut it and it is a rest again; open it once more
	# and they start once more.
	var door_count := 0
	for door in world._refuge_doors:
		if door.room_index == 0:
			door_count += 1
	_check(door_count > 0, "the first refuge has no doors to open")
	for round in 2:
		for door in world._refuge_doors:
			if door.room_index == 0:
				door.set_open(true, true)
		var shut_count: int = world._enemies.size()
		for second in 14:
			player.global_position = inside + Vector3.UP * 1.28
			await _run_for(1.0)
		_check(world._enemies.size() > shut_count,
			"nothing was summoned with the refuge door open (time %d)" % (round + 1))
		_check(spawner.street_players().has(player), "a player in an open refuge is not come for")
		for door in world._refuge_doors:
			if door.room_index == 0:
				door.set_open(false, true)
		await _run_for(1.5)
		var closed_count: int = world._enemies.size()
		for second in 6:
			player.global_position = inside + Vector3.UP * 1.28
			await _run_for(1.0)
		_check(world._enemies.size() == closed_count,
			"grunts were still summoned after the door was shut (time %d)" % (round + 1))
		_check(not spawner.street_players().has(player), "a player behind shut doors is still come for")

	# The people sat in the refuges take sauce the way everything else does:
	# a mark where it landed, on a stain box the splat batch knows.
	var survivors = world._refuge_survivors
	_check(survivors != null and not survivors.people.is_empty(), "nobody is sat in the refuges")
	if survivors != null and not survivors.people.is_empty():
		var sat = survivors.people[0]
		var box: TomatinaVictimCorpse = sat.sauce_target
		_check(box != null and world._walls.has(box), "a refuge survivor has no stain box the world knows")
		if box != null:
			var front: Vector3 = sat.global_position + Vector3.UP * 1.2 + sat.global_basis.z * 3.0
			var chest: Vector3 = sat.global_position + Vector3.UP * 1.2
			var query := PhysicsRayQueryParameters3D.create(front, chest, world.CORPSE_LAYER)
			var found: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
			_check(not found.is_empty() and found.collider == box, "a ray at a refuge survivor misses them")
			var marks: int = box.painted_cell_count()
			world._record_splat(box, found.get("position", chest), sat.global_basis.z, world._local, true,
				ContaminationGrid.KIND_KETCHUP)
			_check(box.painted_cell_count() > marks, "sauce on a refuge survivor left no mark")
			await _run_for(0.1)
			var view := sat.find_child("GuestBody", true, false) as MeshInstance3D
			_check(view != null and view.material_overlay != null, "the mark is not drawn on the survivor")
	_finish()


func _finish() -> void:
	print("TOMATINA_SPAWNER_OK" if failures.is_empty() else "TOMATINA_SPAWNER_FAILED %d" % failures.size())
	quit(0 if failures.is_empty() else 1)
