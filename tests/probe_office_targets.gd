extends SceneTree

# 사무실에서 E로 쓰는 것들이 어디서 잡히는가(2026-12-10).
#   * 방 안에서 걸어 닿는 바닥이면, 손이 닿는 거리 어디서든 바라보는 대상이 잡힌다(금고 포함)
#   * 벽 너머(소스 진열대가 있는 연습장 쪽)에서는 잡히지 않는다
#   * 팀원이 나와 물건 사이에 서 있어도 잡힌다
# 몸과 눈을 바로 옮겨 세우고 `interact_target()`을 묻는다.
#     godot --headless --path . --script tests/probe_office_targets.gd

const STEP := 0.5
## 방 안에 있는 것들. 샤워 커튼과 샤워기는 방 밖(샤워실)에 있다.
const IN_ROOM := [OfficeLobby.Target.MAP, OfficeLobby.Target.LOCKER, OfficeLobby.Target.DOCTOR,
	OfficeLobby.Target.WORKBENCH, OfficeLobby.Target.CASE, OfficeLobby.Target.TRANSMITTER,
	OfficeLobby.Target.SAFE, OfficeLobby.Target.RECORDS, OfficeLobby.Target.STORAGE]

var failures: Array[String] = []
var office: OfficeLobby
var body: CharacterBody3D
var camera: Camera3D
var eye_height := 0.0


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.name = "View"
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_office_targets_%d.cfg" % Time.get_ticks_usec()
	set_multiplayer(SceneMultiplayer.new(), NodePath("/root/View/App"))
	viewport.add_child(app)
	await process_frame
	app._start_solo()
	await process_frame
	app._character_layer._select(0)
	app._character_layer._confirm_pick()
	office = app.current_space as OfficeLobby
	for _frame in 3600:
		if office.in_range():
			break
		await process_frame
	_check(office.in_range(), "the office never handed over to the range body")
	for _frame in 20:
		await physics_frame
	if failures.is_empty():
		body = office._occupants[office._local_id()]
		camera = office._view_camera()
		eye_height = camera.global_position.y - body.global_position.y
		await _map_prompt()
		# 이제부터 몸과 눈은 검사가 옮긴다.
		office.set_process(false)
		office.set_physics_process(false)
		_every_spot()
		await _behind_a_teammate()
	if failures.is_empty():
		print("OFFICE_TARGETS_OK")
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)


func _map_prompt() -> void:
	var world := office.range_world()
	var at := office._screen_position
	_check(not office._room.has_node("MapScreen/Label"), "permanent text covers the map")
	for distance in [OfficeLobby.OFFICE_REACH + 0.5, 1.2]:
		world._local.player.global_position = Vector3(at.x, MayoPlayer.CAPSULE_HEIGHT * 0.5, at.z + distance)
		world._local.player.velocity = Vector3.ZERO
		for frame in 6:
			await physics_frame
			world.debug_aim_at(at + Vector3.DOWN * 1.6)
		if distance > OfficeLobby.OFFICE_REACH:
			_check(not office._prompt.visible, "map prompt visible out of reach")
		else:
			_check(office._prompt.visible and office._prompt.bottom_centered and office._prompt.show_key,
				"missing compact prompt near the lower part of the map")
	Input.action_press("interact")
	await physics_frame
	await physics_frame
	Input.action_release("interact")
	_check(office.is_map_open() and not office._prompt.visible, "E should replace the prompt with the map")
	office.close_map()


## `spot`(x, z)에 서서 `mark`를 바라볼 때 E가 쓰는 것.
func _target_from(spot: Vector2, mark: Vector3) -> int:
	body.global_position = Vector3(spot.x, body.global_position.y, spot.y)
	camera.global_position = body.global_position + Vector3.UP * eye_height
	camera.look_at(mark)
	return office.interact_target()


func _every_spot() -> void:
	var rects := office._solid_rects()
	var seen := OfficeDecor._reach(OfficeDecor._walkable(rects), OfficeDecor._door_spot())
	var fit := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = MayoPlayer.CAPSULE_RADIUS * 0.95
	capsule.height = MayoPlayer.CAPSULE_HEIGHT * 0.9
	fit.shape = capsule
	fit.collision_mask = 1
	fit.exclude = [body.get_rid(), office.range_world()._local.player.get_rid()]
	var space := office.get_world_3d().direct_space_state
	for target: int in IN_ROOM:
		var label: String = OfficeLobby.Target.find_key(target)
		var at := office._target_position(target)
		_check(at.is_finite(), "%s is nowhere in the office" % label)
		if not at.is_finite():
			continue
		var span: Array = office._spans.get(target, [Vector3.ZERO, 0.0])
		var extent := OfficeLobby.OFFICE_REACH + float(span[1])
		var inside := 0
		var missed := 0
		var through := 0
		for i in range(floori((at.x - extent) / STEP), ceili((at.x + extent) / STEP) + 1):
			for j in range(floori((at.z - extent) / STEP), ceili((at.z + extent) / STEP) + 1):
				var spot := Vector2(i, j) * STEP
				var along := clampf((Vector3(spot.x, at.y, spot.y) - at).dot(span[0]), -float(span[1]), float(span[1]))
				var mark: Vector3 = at + span[0] * along
				if Vector2(mark.x, mark.z).distance_to(spot) > OfficeLobby.OFFICE_REACH:
					continue
				if OfficeDecor.ROOM.has_point(spot):
					if not OfficeDecor._near_seen(seen, spot) or not office._free_for_body(spot, rects):
						continue
					inside += 1
					if _target_from(spot, mark) != target:
						missed += 1
				else:
					fit.transform.origin = Vector3(spot.x, MayoPlayer.CAPSULE_HEIGHT * 0.5 + 0.1, spot.y)
					if space.intersect_shape(fit, 1).is_empty() and _target_from(spot, mark) == target:
						through += 1
		_check(inside > 10 and missed == 0, "%s: %d of %d spots in reach do not offer it" % [label, missed, inside])
		_check(through == 0, "%s can be used through a wall from %d spots" % [label, through])


func _behind_a_teammate() -> void:
	office._spawn_occupant(2, 1)
	var mate := office._occupants[2] as CharacterBody3D
	for target: int in [OfficeLobby.Target.MAP, OfficeLobby.Target.SAFE, OfficeLobby.Target.STORAGE]:
		var at := office._target_position(target)
		# 그 물건이 붙은 벽에서 방 안쪽으로.
		var inward := Vector2(-signf(at.x), 0.0) if absf(at.x) > 11.0 else Vector2(0.0, -signf(at.z))
		var flat := Vector2(at.x, at.z)
		mate.global_position = Vector3(flat.x + inward.x * 1.45, body.global_position.y, flat.y + inward.y * 1.45)
		for _frame in 2:
			await physics_frame
		_check(_target_from(flat + inward * 2.6, at) == target,
			"%s cannot be used from behind a teammate" % OfficeLobby.Target.find_key(target))
