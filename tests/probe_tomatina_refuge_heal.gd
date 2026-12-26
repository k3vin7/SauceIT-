extends SceneTree

# 토마티나 대피소의 회복. 모두 들어온 뒤 문이 다 닫혀야 체력이 차고, 대피소마다 한 번뿐이다.
# 부활 지점은 모두 들어온 순간에 잡힌다. 문은 실제 문을 E 키와 같은 길로 여닫는다.

const DOOR_SECONDS := 1.4

var failures: Array[String] = []
var world
var door
var door_index := -1


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _wait(seconds: float) -> void:
	for _index in int(seconds * 60.0):
		await physics_frame


## 로컬 플레이어가 입구 문 앞(대피소 안쪽)에 서서 문을 쓴다.
func _use_door() -> void:
	var facing: Vector3 = door.global_basis.z
	world._local.aim_yaw = atan2(-facing.x, -facing.z)
	world._local.aim_pitch = 0.0
	world._player.teleport_to(door.to_global(Vector3(0.0, 1.28, -1.4)))
	await physics_frame
	world.perform_context_action(world._local.peer_id, "refuge_door", door_index)


func _notices() -> String:
	var lines := PackedStringArray()
	for row in world._health_hud.feedback_rows:
		lines.append(row.text)
	return " | ".join(lines)


func _run() -> void:
	create_timer(60.0).timeout.connect(func(): push_error("REFUGE_HEAL_TIMEOUT"); quit(2))
	world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	world.set_gameplay_input_enabled(true)
	var me: MayoPlayer = world._player
	var mate: MayoPlayer = world.create_avatar(2, 1, false).player
	for index in world._refuge_doors.size():
		if world._refuge_doors[index].room_index == 0 and world._refuge_doors[index].is_entrance:
			door_index = index
			door = world._refuge_doors[index]
	_check(door != null, "the first refuge has no entrance")
	if not failures.is_empty():
		_finish()
		return
	var inside: Vector3 = world._tomatina_refuge_spawn(0, 1)

	# 한 명이 아직 밖이다: 아무 일도 없다.
	await _use_door()
	await _wait(DOOR_SECONDS)
	_check(door.opened and door.is_passable(), "the entrance did not open")
	mate.teleport_to(door.to_global(Vector3(0.0, 1.28, 6.0)))
	me.health = 30.0
	mate.health = 45.0
	await _wait(0.3)
	_check(world._tomatina_checkpoint == -1 and me.health == 30.0, "the refuge counted before everybody was in")

	# 모두 들어왔지만 문이 열려 있다: 부활 지점만 잡히고 체력은 그대로다.
	mate.teleport_to(inside)
	await _wait(0.5)
	_check(world._tomatina_checkpoint == 0, "everybody is in and the checkpoint was not taken")
	_check(me.health == 30.0 and mate.health == 45.0 and world._tomatina_healed_room == -1,
		"the refuge healed the party with its door open (%.0f, %.0f)" % [me.health, mate.health])
	_check(world._tomatina_refuge_status().ends_with("문을 닫으면 체력이 회복돼요"),
		"the party is not told to shut the door: %s" % world._tomatina_refuge_status())
	_check(_notices().contains("문을 닫으면 체력이 회복돼요") and not _notices().contains("회복 완료"),
		"wrong notice on arrival: %s" % _notices())

	# 닫히는 동안은 아직이고, 다 닫히면 한 번에 찬다.
	await _use_door()
	await _wait(0.2)
	_check(not door.opened and me.health == 30.0 and mate.health == 45.0,
		"the refuge healed the party while the door was still moving")
	await _wait(DOOR_SECONDS)
	_check(door.is_fully_closed(), "the entrance did not shut")
	_check(me.health == me.max_health and mate.health == mate.max_health and world._tomatina_healed_room == 0,
		"the shut refuge did not heal the party (%.0f, %.0f)" % [me.health, mate.health])
	_check(world._tomatina_refuge_status().contains("체크포인트 확보"),
		"the status still asks for the door: %s" % world._tomatina_refuge_status())
	_check(_notices().contains("회복 완료"), "nobody was told about the heal: %s" % _notices())

	# 참가자도 같은 안내를 보도록 상태에 실린다.
	var status: PackedFloat64Array = world.tomatina_status()
	world._tomatina_healed_room = -1
	world._tomatina_checkpoint = -1
	world.apply_tomatina_status(status, false)
	_check(world._tomatina_healed_room == 0 and world._tomatina_checkpoint == 0,
		"the heal does not travel with the Tomatina status")

	# 같은 대피소의 문을 다시 여닫아도 또 차지 않는다.
	me.health = 20.0
	await _use_door()
	await _wait(DOOR_SECONDS)
	await _use_door()
	await _wait(DOOR_SECONDS)
	_check(door.is_fully_closed() and me.health == 20.0, "the same refuge healed the party twice")

	# 다음 대피소는 문이 이미 닫혀 있으면 들어온 순간에 찬다.
	me.teleport_to(world._tomatina_refuge_spawn(1, 0))
	mate.teleport_to(world._tomatina_refuge_spawn(1, 1))
	await _wait(0.3)
	_check(world._tomatina_checkpoint == 1 and world._tomatina_healed_room == 1 and me.health == me.max_health,
		"a refuge with its doors already shut did not heal the party")
	_check(_notices().contains("시장 피난처 · 회복 완료"), "the second refuge gave the wrong notice: %s" % _notices())

	# 안내는 알림 칸(520px)에 다 들어간다.
	for text in ["축제 본부 · 회복 완료 · 마지막 보급 지점 · 교회 광장 진입 준비",
			"급수 마당 · 회복 완료 · 세척과 보급 후 시장으로 이동하세요"]:
		_check(ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 28.0 <= 520.0,
			"the notice does not fit its row: %s" % text)

	# 처음부터 다시 하면 처음 상태로 돌아간다.
	world._reset_tomatina_finale()
	_check(world._tomatina_healed_room == -1 and world._tomatina_checkpoint == -1, "a restart kept the last heal")
	world.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("TOMATINA_REFUGE_HEAL_OK")
	quit(0 if failures.is_empty() else 1)
