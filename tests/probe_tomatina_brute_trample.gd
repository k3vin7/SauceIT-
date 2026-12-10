extends SceneTree

## 돌진하는 브루트는 길을 막은 기본 토마토(GRUNT)를 쓰러뜨리며 그대로 지나간다. 그 토마토가
## 터지는 즙에 돌진이 끊기지 않고, 특수 적은 밀고 지나가지 않으며, 걷는 브루트는 아무도 안 죽인다.
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)


func run() -> void:
	var world = load("res://stage_2_tomatina.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	await physics_frame
	# 자리에 있던 적은 치우고, 이 검사가 놓는 몸만 부딪히게 한다.
	for enemy in world._enemies:
		enemy.collision_layer = 0
	var player: MayoPlayer = world._local.player
	player.frozen = true
	player.global_position = Vector3(0.0, 60.0, 0.0)
	# 교회 광장의 트인 자리: 동쪽으로 12m가 비어 있다.
	var lane := _clear_lane(world)
	_check(lane != Vector3.INF, "no clear lane to charge down")
	if lane == Vector3.INF:
		_finish(world)
		return

	# 걷기만 하는 브루트는 닿아도 죽이지 않는다.
	var brute := _spawn(world, MayoTutorial.KIND_TOMATO_BRUTE, lane)
	var grunts: Array[MayoEnemy] = []
	for offset: Vector2 in [Vector2(3.0, 0.0), Vector2(4.6, 0.5), Vector2(6.2, -0.5), Vector2(7.8, 0.0)]:
		grunts.push_back(_spawn(world, MayoTutorial.KIND_TOMATO_GRUNT, lane + Vector3(offset.x, 0.0, offset.y)))
	# 마지막 하나는 너무 익은 토마토: 터지는 힘이 커도 돌진은 끊기지 않는다.
	grunts[3].burst_tier = 2
	await physics_frame
	brute.velocity = Vector3.RIGHT * 4.0
	for step in 30:
		await physics_frame
		brute.advance(1.0 / 60.0, [])
	_check(grunts.all(func(grunt): return grunt.is_alive()), "a brute that was not charging killed a grunt")

	_stand(brute, lane)
	var health := brute.health
	var hurt_before: int = grunts[0].hurt_by
	grunts[0].hurt_by = player.peer_id
	var counted: Array[MayoEnemy] = []
	for grunt in grunts:
		grunt.defeated.connect(func(): counted.push_back(grunt))
	brute.begin_breach_charge(Vector3.RIGHT, 60.0)
	var charged := 0
	for step in 60:
		await physics_frame
		brute.advance(1.0 / 60.0, [])
		world._advance_splash_ripples(1.0 / 60.0)
		world._advance_overripe_bursts(1.0 / 60.0)
		if brute.is_charging():
			charged += 1
	for index in grunts.size():
		_check(not grunts[index].is_alive() and grunts[index].vanished, "grunt %d survived the charge" % index)
	_check(counted.size() == grunts.size(), "%d deaths were announced, not %d" % [counted.size(), grunts.size()])
	_check(grunts[0].hurt_by == 0 and hurt_before == 0, "the brute's kill went to a player's credit")
	_check(charged > 50, "the charge was cut short after %d steps" % charged)
	_check(brute.global_position.x - lane.x > 9.0, "the brute only got %.1f m" % (brute.global_position.x - lane.x))
	_check(is_equal_approx(brute.health, health), "the grunts' juice took %.1f off the brute" % (health - brute.health))

	# 특수 적은 기본 적이 아니다: 돌진에 죽지 않는다.
	for grunt in grunts:
		grunt.collision_layer = 0
	_stand(brute, lane)
	brute._charge_left = 0.0
	brute._attack_lock_left = 0.0
	var spitter := _spawn(world, MayoTutorial.KIND_KETCHUP_SPITTER, lane + Vector3.RIGHT * 3.5)
	await physics_frame
	brute.begin_breach_charge(Vector3.RIGHT, 60.0)
	for step in 40:
		await physics_frame
		brute.advance(1.0 / 60.0, [])
	_check(spitter.is_alive(), "the charge killed a special")
	_finish(world)


## A start in the plaza with twelve metres of nothing to the east, wide enough for a brute.
func _clear_lane(world) -> Vector3:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 1.6
	for z in range(20, 44):
		for x in range(8, 40):
			var at := TomatinaMap.at_cell(Vector2(x, z))
			at.y = TomatinaMap.ground_height(at)
			if not TomatinaMap.in_rect(world._plaza_rect, at):
				continue
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = ball
			query.collision_mask = 1
			query.transform.origin = at + Vector3.UP * 2.0
			query.motion = Vector3.RIGHT * 14.0
			if space.intersect_shape(query, 1).is_empty() and space.cast_motion(query)[0] >= 1.0 \
					and absf(TomatinaMap.ground_height(at + Vector3.RIGHT * 14.0) - at.y) < 0.1:
				return at
	return Vector3.INF


func _spawn(world, kind: int, at: Vector3) -> MayoEnemy:
	var enemy: MayoEnemy = world._enemies[world.tutorial_spawn_enemy(kind, at)]
	_stand(enemy, at)
	return enemy


func _stand(enemy: MayoEnemy, at: Vector3) -> void:
	enemy.global_position = Vector3(at.x, TomatinaMap.ground_height(at) + enemy.stand_height(), at.z)
	enemy.velocity = Vector3.ZERO


func _finish(world) -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_BRUTE_TRAMPLE_OK")
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
