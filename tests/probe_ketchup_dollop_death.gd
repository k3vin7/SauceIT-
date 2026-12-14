extends SceneTree

# 케첩 덩어리(`KetchupDollop`)가 몬스터와 함께 사라지는가(2026-12-14, 성능 측정 아님).
# 케첩 줄기를 맞은 몸에는 빨간 덩어리가 붙어 쌓이다가 여섯 번째에 터진다. 덩어리는 몸의 그림이 아니라
# 몸에 직접 붙어 있어서, 토마토가 죽어 그림을 숨기면(`vanish`) 그 자리 허공에 떠 있었다.
#   * 살아 있는 몸의 덩어리는 그대로 보인다(대조)
#   * 죽으면 덩어리가 숨고 쌓인 수가 0이 된다
#   * 토마토가 쓰러져 사라져도(`_tomato_down`) 숨은 채로 남는다
#   * 죽은 뒤 늦게 도착한 쌓임 소식이 덩어리를 다시 띄우지 않는다
#   * 살아 있는 채로 사라져도(`vanish`) 덩어리가 숨는다

var failures: Array[String] = []
var world


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _dollop(enemy: MayoEnemy) -> MeshInstance3D:
	return enemy.get_node_or_null("KetchupDollop") as MeshInstance3D


func _shows(enemy: MayoEnemy) -> bool:
	var dollop := _dollop(enemy)
	return dollop != null and dollop.visible


func _spawn(offset: float) -> int:
	var at: Vector3 = world._local.player.global_position + Vector3(offset, 0.0, -6.0)
	return world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, at)


func _run() -> void:
	world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	world.set_physics_process(false)
	world.set_gameplay_input_enabled(false)
	var point := Vector3(0.0, 0.5, 0.3)

	# 대조: 살아 있는 몸에 세 겹 쌓인 덩어리는 보인다.
	var index := _spawn(-3.0)
	var enemy: MayoEnemy = world._enemies[index]
	enemy.ketchup_stacks = 3
	world.show_ketchup_layer(index, point, 3)
	_check(_shows(enemy), "an alive body should show its ketchup dollop")

	# 죽으면 숨고, 쓰러져 사라져도 숨은 채로 남는다.
	enemy.health = 0.0
	_check(not _shows(enemy), "the dollop stayed visible after the body died")
	_check(enemy.ketchup_stacks == 0, "a dead body kept %d ketchup stacks" % enemy.ketchup_stacks)
	world._tomato_down(enemy)
	_check(enemy.vanished, "the dead tomato did not vanish (the case this probe is about)")
	_check(not _shows(enemy), "the dollop floated where the tomato vanished")

	# 죽은 뒤 늦게 도착한 쌓임 소식은 덩어리를 다시 띄우지 않는다.
	world.show_ketchup_layer(index, point, 4)
	_check(not _shows(enemy), "a late ketchup layer brought the dollop back on a dead body")

	# 살아 있는 채로 사라져도 숨는다.
	var other_index := _spawn(3.0)
	var other: MayoEnemy = world._enemies[other_index]
	other.ketchup_stacks = 2
	world.show_ketchup_layer(other_index, point, 2)
	_check(_shows(other), "the second body should show its dollop before it vanishes")
	other.vanish()
	_check(not _shows(other), "the dollop stayed in the air after an alive body vanished")

	if failures.is_empty():
		print("KETCHUP_DOLLOP_DEATH_OK")
	else:
		for failure in failures:
			printerr(failure)
	quit(0 if failures.is_empty() else 1)
