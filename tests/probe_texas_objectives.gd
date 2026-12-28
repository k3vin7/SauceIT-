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
	# Zone 2 starts at the pig (2026-12-28): hot dog and coleslaw ordered, then
	# one plate served, then both, before the pen and the bell.
	var ordered: int = (1 << task.MENU_SHIFT) | (5 << (task.MENU_SHIFT + 4))
	var half_fed: int = ordered | (2 << task.PLATE_SHIFT)
	var fed: int = half_fed | (1 << (task.PLATE_SHIFT + 2))
	for code in Language.NAMES:
		Language.apply(code)
		for step in [[1, 1], [2, 0], [2, ordered], [2, half_fed], [2, fed], [2, fed | task.OPEN],
				[2, task.OPEN], [2, task.OPEN | task.BELL], [3, 4], [4, task.RADIO + task.BAR],
				[4, task.RADIO + 3 * task.BAR]]:
			district.active_sector = step[0]
			task.apply(step[1])
			task.refresh()
			var samples := [task.hint()]
			if step[0] == 2 and (step[1] & task.BELL) == 0:
				var action := -1
				var side := Vector3.BACK
				if not task.pig_fed(task.bits):
					if task.dishes(task.bits).x < 0:
						action = task.PIG_ACTION
						side = Vector3.RIGHT
				else:
					action = task.BELL_ACTION if task.bits & task.OPEN else task.PEN_ACTION
				var pen := task.action_point(task.PEN_ACTION) + Vector3.BACK * 1.25
				pen.y = MayoPlayer.CAPSULE_HEIGHT * .5
				if action < 0:
					# Waiting for the plates: neither the pig nor the pen answers E.
					var aisle := task.action_point(task.PIG_ACTION) + Vector3.RIGHT * 1.25
					aisle.y = MayoPlayer.CAPSULE_HEIGHT * .5
					if task.near_action(aisle) >= 0 or task.near_action(pen) >= 0:
						push_error("E works while the pig waits for its plates")
						failed = true
					continue
				samples.append(task.prompt(action))
				var player := task.action_point(action) + side * 1.25
				player.y = MayoPlayer.CAPSULE_HEIGHT * .5
				if task.near_action(player) != action or task.near_action(player + side) >= 0:
					push_error("Invalid pig/gate/bell reach at %d" % step[1])
					failed = true
				if action == task.PIG_ACTION and task.near_action(pen) >= 0:
					push_error("The pen opens before the pig is fed")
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
