extends SceneTree

## 터지는 토마토(과숙)는 팀이 모두 합쳐 `OVERRIPE_AFTER_KILLS`마리를 쓰러뜨린 뒤에야 새로 나온다.
## 처음 서 있는 셋은 늘 일반 토마토이고, 트럭을 에워싼 토마토는 예전 그대로 섞여 있다. 어떤 몸인지는
## 번호와 종류만으로 정해져서, 나중에 들어온 사람도 호스트가 보낸 목록으로 같은 몸을 짓는다.

const SUMMONS := 60

var failures: Array[String] = []
var world


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.push_back(message)
		push_error(message)


## 토마토를 `SUMMONS`마리 부르고 그중 터지는 것의 수를 돌려준다.
func summon(at: Vector3) -> int:
	var overripe := 0
	for _i in SUMMONS:
		var index: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, at)
		var enemy: MayoEnemy = world.enemy_at(index)
		var order: Array = world.tutorial_spawned().back()
		var deal: Dictionary = world._deal_grunt_burst(index, order[0] == MayoTutorial.KIND_FRESH_GRUNT)
		check(enemy.burst_tier == deal["tier"] and is_equal_approx(enemy.burst_radius, deal["radius"]),
			"body %d is not the one a guest builds from the host's list" % index)
		overripe += int(enemy.burst_tier >= 2)
	return overripe


func run() -> void:
	world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	world.set_physics_process(false)
	check(world.dynamic_spawns_enabled(), "the stage does not summon its grunts")

	var ringed := {}
	var ringed_overripe := 0
	for van: Dictionary in world._truck_rescue.vans:
		for index: int in van["ring"]:
			ringed[index] = true
			var enemy: MayoEnemy = world.enemy_at(index)
			if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT:
				check(enemy.burst_tier == world._deal_grunt_burst(index)["tier"], "a van's ring was dealt again")
				ringed_overripe += int(enemy.burst_tier >= 2)
	check(ringed_overripe > 0, "the rings around the vans lost their overripe tomatoes")
	var opening := 0
	for index in world.enemy_count():
		var enemy: MayoEnemy = world.enemy_at(index)
		if enemy.kind == MayoEnemy.EnemyKind.TOMATO_GRUNT and not ringed.has(index):
			opening += 1
			check(enemy.burst_tier < 2, "an overripe tomato stands at the start")
	check(opening == world.OPENING_GRUNTS, "%d grunts stand at the start" % opening)

	var street := TomatinaMap.at_cell(TomatinaMap._route_pose(0, 0.5)[0])
	var first: int = world.enemy_count()
	check(summon(street) == 0, "an overripe tomato was summoned before anything was put down")
	# 치워진 몸은 쓰러뜨린 것이 아니다.
	world.retire_tomatina_enemy(first)
	for kill in world.OVERRIPE_AFTER_KILLS - 1:
		world.enemy_at(first + 1 + kill).health = 0.0
	check(summon(street) == 0, "an overripe tomato was summoned after %d kills" % (world.OVERRIPE_AFTER_KILLS - 1))
	world.enemy_at(first + world.OVERRIPE_AFTER_KILLS).health = 0.0
	var ripe := summon(street)
	check(ripe > 4 and ripe < 28, "%d of %d tomatoes summoned after %d kills are overripe" % [
		ripe, SUMMONS, world.OVERRIPE_AFTER_KILLS])
	if failures.is_empty():
		print("OVERRIPE_AFTER_KILLS_OK opening=%d ringed_overripe=%d summoned_overripe=%d of %d" % [
			opening, ringed_overripe, ripe, SUMMONS])
	quit(int(not failures.is_empty()))
