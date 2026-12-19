extends SceneTree

## 바닥 소스는 발이 바닥에 있을 때만 밟힌다. 격자는 높이를 버리므로, 트럭 위에 선 사람에게도 그 밑 도로의
## 소스를 답한다. 트럭 위에서는 뛰고 달려도 케찹이 튀지 않고, 머스타드에 느려지거나 마요에 미끄러지지
## 않아야 한다. 같은 자리의 도로에서는 모두 그대로 일어나야 한다.

## 트럭 짐칸 지붕의 높이.
const ROOF := 3.2

var failures: Array[String] = []
var world
var me
var player: MayoPlayer
var road := Vector3.ZERO


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.push_back(message)
		push_error(message)


func thrown_since(cursor: int) -> int:
	return posmod(world._speck_cursor - cursor, world._specks.size())


## `height`에서 뛰어내려 서고, 이어서 4 m쯤 달린다. 그동안 바닥의 소스가 이 사람에게 한 일을 모은다.
func tread(height: float) -> Dictionary:
	var feet := road + Vector3(0.0, height, 2.5)
	player.reset_state()
	player.velocity = Vector3.ZERO
	player.global_position = feet + Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * 0.5 + 1.2)
	world.debug_set_aim(0.0, 0.0)
	world._juice_splash_clock.clear()
	var did := {"landed": 0, "ran": 0, "stained": false, "slowed": false, "slipped": false, "metres": 0.0}
	var cursor: int = world._speck_cursor
	for _i in 50:
		await physics_frame
		did["stained"] = did["stained"] or float(world._juice_splash_clock.get(me.peer_id, 0.0)) > 0.0
	did["landed"] = thrown_since(cursor)
	check(player.is_on_floor(), "nobody stands at %.1f m" % height)
	cursor = world._speck_cursor
	Input.action_press("move_forward")
	Input.action_press("run")
	for _i in 36:
		await physics_frame
		did["slowed"] = did["slowed"] or player.in_mustard
		did["slipped"] = did["slipped"] or player.state != MayoPlayer.State.NORMAL
	did["metres"] = feet.z - player.global_position.z
	Input.action_release("move_forward")
	Input.action_release("run")
	did["ran"] = thrown_since(cursor)
	await physics_frame
	return did


func run() -> void:
	world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	for _i in 4:
		await physics_frame
	# 거리를 비운다. 갇힌 트럭은 에워싼 적의 번호를 들고 있고, 소환은 다시 채우므로 함께 치운다.
	world._truck_rescue.free()
	world._truck_rescue = null
	world.debug_clear_enemies()
	world._spawner.free()
	world._spawner = null
	world._stage_input_enabled = true
	me = world._local
	player = me.player
	road = TomatinaMap.at_cell(TomatinaMap._route_pose(0, 0.3)[0])
	road.y = TomatinaMap.ground_height(road)
	var truck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var roof := BoxShape3D.new()
	roof.size = Vector3(8.0, 0.4, 8.0)
	shape.shape = roof
	truck.add_child(shape)
	world.add_child(truck)

	var checked := 0
	for kind: int in [ContaminationGrid.KIND_KETCHUP, ContaminationGrid.KIND_MUSTARD, ContaminationGrid.KIND_MAYO]:
		world._floor.fill_rect(road - Vector3(4.0, 0.0, 4.0), road + Vector3(4.0, 0.0, 4.0), 8, kind)
		truck.global_position = road + Vector3.DOWN * 40.0
		var below := await tread(0.0)
		truck.global_position = road + Vector3.UP * (ROOF - 0.2)
		var above := await tread(ROOF)
		print("sauce %d | on the road %s | on the truck %s" % [kind, below, above])
		match kind:
			ContaminationGrid.KIND_KETCHUP:
				check(below["landed"] > 0 and below["ran"] > 0 and below["stained"],
					"deep ketchup on the road no longer splashes")
			ContaminationGrid.KIND_MUSTARD:
				check(below["slowed"] and below["metres"] < above["metres"] * 0.9, "mustard on the road no longer slows")
			ContaminationGrid.KIND_MAYO:
				check(below["slipped"], "mayo on the road no longer trips a runner")
		check(above["landed"] == 0 and above["ran"] == 0 and not above["stained"],
			"sauce %d on the road below splashes somebody on a truck" % kind)
		check(not above["slowed"] and not above["slipped"],
			"sauce %d on the road below slows or trips somebody on a truck" % kind)
		check(above["metres"] > 2.5, "nobody ran on the truck")
		checked += 1
	check(checked == 3, "only %d of the three sauces were checked" % checked)
	if failures.is_empty():
		print("FLOOR_SAUCE_HEIGHT_OK")
	quit(int(not failures.is_empty()))
