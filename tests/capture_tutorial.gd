extends "res://tests/probe_tutorial.gd"

## 봇이 튜토리얼을 하는 동안 장면마다 화면을 찍는다. 창이 있어야 한다:
## godot --path . --windowed --resolution 1280x720 --fixed-fps 60 --script res://tests/capture_tutorial.gd -- --out=<폴더>
## 폴더를 주지 않으면 reports/에 tutorial_flow_*.png로 남긴다.

## 박사의 말과 목표를 읽는 시간만큼 멈춰 서서 찍는 단계.
const CALM := [S.WALK, S.JUMP, S.RUN_JUMP, S.GET_SAUCE, S.FIRST_SHOT, S.MAYO_DARE, S.MAYO_FLOOR,
	S.GET_MUSTARD, S.GET_KETCHUP, S.WIPE, S.SHAKE, S.REFILL, S.OUTRO]

var out := "res://reports"
var _wanted: Array = []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	call_deferred("_run")


func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/tutorial_flow_%s.png" % [out, label])
	print("SHOT ", label)


func step() -> void:
	# 찍는 동안 이 컴퓨터를 쓰는 사람의 마우스를 붙잡지 않는다.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await super.step()
	if world == null:
		return
	for entry: Array in _wanted:
		if entry[1].call():
			_wanted.erase(entry)
			await shot(entry[0])
			break


func on_stage() -> void:
	if not tutorial.stage in CALM:
		return
	var number := seen_stages.size()
	stop()
	if tutorial.stage in [S.WALK, S.OUTRO]:
		world.debug_aim_at(tutorial.marker_position() - Vector3.UP * 1.2)
	elif tutorial.stage != S.WIPE:
		var ahead := tutorial.marker_position()
		if ahead != Vector3.INF:
			world.debug_aim_at(ahead)
	for frame in 100:
		await physics_frame
		await process_frame
		if frame == 20 and tutorial.lesson() > 1:
			await shot("%02d_%s_stamp" % [number, stage_name().to_lower()])
	await shot("%02d_%s" % [number, stage_name().to_lower()])


## 졸업 마당에서는 나가기 전에 부품 하나를 끼워 허수아비를 쏴 본다.
func play(stage: int) -> bool:
	if stage == S.OUTRO:
		await travel(Vector3(-2.6, 0.0, -138.4))
		world.debug_aim_at(Course.PART_RACK + Vector3.UP * 0.5)
		await wait(40)
		await shot("56_parts")
		var part: Node3D = world._sauce_part_racks[0].get_child(world.SauceParts.Part.FAN)
		await walk(part.global_position + Vector3.BACK * 1.5, false, 0.25)
		world.debug_aim_at(part.global_position)
		await wait(20)
		await shot("57_part_prompt")
		await press("interact")
		world.debug_aim_at(Course.TARGET_FAREWELL + Vector3.UP * 1.2)
		world.debug_set_input(Vector2.ZERO, false, true)
		await wait(45)
		await shot("58_part_shot")
		stop()
	return await super.play(stage)


func on_certificate() -> void:
	await wait(70)
	await shot("90_certificate")


func _stage_seconds() -> float:
	return float(_tick - _stage_tick) / 60.0


func _run() -> void:
	await fresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var near := func(gap: float) -> bool:
		var enemy := nearest_enemy()
		return enemy != null and flat(enemy.global_position) < gap
	_wanted = [
		["39_jump", func() -> bool: return tutorial.stage == S.JUMP and world._player.global_position.y > Course.STEP_HIGH + 1.3],
		["40_gap", func() -> bool: return tutorial.stage == S.RUN_JUMP and Course.is_over_gap(world._player.global_position)],
		["41_at_station", func() -> bool: return tutorial.stage == S.GET_SAUCE and world.local_at_station()],
		["42_first_shot", func() -> bool: return tutorial.stage == S.FIRST_SHOT and tutorial.progress >= 50],
		["43_toast_cooking", func() -> bool: return tutorial.stage == S.FIRST_FIGHT and _stage_seconds() > 1.3],
		["44_toast_fight", func() -> bool: return tutorial.stage == S.FIRST_FIGHT and near.call(4.2)],
		["45_mustard_fight", func() -> bool: return tutorial.stage == S.MUSTARD and tutorial._mustard_used and near.call(5.0)],
		["46_ketchup_ring", func() -> bool: return tutorial.stage == S.KETCHUP and tutorial.progress >= 3],
		["47_ketchup_burst", func() -> bool: return tutorial._burst_clock >= 0.0 and tutorial._clock - tutorial._burst_clock > 0.12],
		["48_clogged", func() -> bool: return tutorial.stage == S.SHAKE and tutorial._shake_told and _stage_seconds() > 1.0],
		["49_shaking", func() -> bool: return tutorial.stage == S.SHAKE and world._local.bottle_charge > 0.7],
		["50_shaken_shot", func() -> bool: return tutorial.stage == S.SHAKE and tutorial.progress >= 50],
		["51_burger_breaks_out", func() -> bool: return tutorial.stage == S.MONSTER_ARRIVES and _stage_seconds() > 0.5],
		["52_run", func() -> bool: return tutorial.stage == S.RUN and _stage_seconds() > 0.9],
		["53_trapped", func() -> bool: return tutorial.stage == S.TRAPPED and _stage_seconds() > 2.2],
		["54_smashed", func() -> bool: return tutorial.stage == S.FINAL_FIGHT and _stage_seconds() > 0.35],
		["55_final_fight", func() -> bool: return tutorial.stage == S.FINAL_FIGHT and _stage_seconds() > 3.0],
	]
	await playthrough()
	report()
	for entry: Array in _wanted:
		print("MISSED ", entry[0])
	await close()
	finish("TUTORIAL_CAPTURE_OK")
