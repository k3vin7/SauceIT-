extends SceneTree
## Check the new dynamic HUD text, gate labels and mission transitions in
## isolation. probe_texas_fair_sectors exercises the actual map and transport.
const Objectives := preload("res://scripts/texas_objectives.gd")
const Language := preload("res://scripts/i18n/language.gd")
const Controls := preload("res://scripts/game_options.gd")

class District extends Node3D:
	const SECTORS := preload("res://scripts/texas_fair_sectors.gd")
	var pending_mission := -1
	var missions := 0
	var stream_sectors := true
	var active_sector := 1
	var _livestock: Node3D

	func _interact_text(source: String) -> String:
		return Language.t(source).replace("[E]", "[%s]" % Controls.key_label("interact"))

	func target_available(index: int) -> bool:
		return active_sector == index + 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var district := District.new()
	root.add_child(district)
	var task := Objectives.new()
	district.add_child(task)
	task.setup(district)
	var korean := RegEx.create_from_string("[가-힣]")
	var failed := false
	var checks := 0
	for code in Language.NAMES:
		Language.apply(code)
		for step in [[1, 1], [2, 0], [2, task.OPEN], [2, task.OPEN | task.BELL],
				[3, 4], [4, task.RADIO + task.BAR], [4, task.RADIO + 3 * task.BAR]]:
			district.active_sector = step[0]
			task.apply(step[1])
			task.refresh()
			var samples := [task.hint()]
			if step[0] == 2 and (step[1] & task.BELL) == 0:
				var action := task.BELL_ACTION if task.bits & task.OPEN else task.PEN_ACTION
				samples.append(task.prompt(action))
				var player := task.action_point(action) + Vector3.BACK * 1.25
				player.y = MayoPlayer.CAPSULE_HEIGHT * .5
				if task.near_action(player) != action or task.near_action(player + Vector3.BACK) >= 0:
					push_error("Invalid gate/bell reach")
					failed = true
			for sample: String in samples:
				checks += 1
				if sample.is_empty() or sample.contains("%") or (code != "ko" and korean.search(sample) != null):
					push_error("Invalid mission prompt in %s: %s" % [code, sample])
					failed = true
	Language.apply("ko")
	district.free()
	await process_frame
	if not failed:
		print("TEXAS_OBJECTIVE_CAPTIONS_OK ", checks)
	quit(1 if failed else 0)
