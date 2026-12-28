extends SceneTree
## Check the new dynamic HUD text, gate labels and mission transitions in
## isolation. probe_texas_fair_sectors exercises the actual map and transport.
const Objectives := preload("res://scripts/texas_objectives.gd")
const Language := preload("res://scripts/i18n/language.gd")
const Controls := preload("res://scripts/game_options.gd")
const Spray := preload("res://scripts/water_spray.gd")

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
	var works := preload("res://maps/texas_fair/esplanade_details.tscn").instantiate()
	task.setup(district, works)
	works.free()
	var korean := RegEx.create_from_string("[가-힣]")
	var failed := not _check_water(task._props)
	var checks := 0
	# Zone 2 starts at the pig (2026-12-28): hot dog and coleslaw ordered, then
	# one plate served, then both, before the pen and the bell.
	var ordered: int = (1 << task.MENU_SHIFT) | (5 << (task.MENU_SHIFT + 4))
	var half_fed: int = ordered | (2 << task.PLATE_SHIFT)
	var fed: int = half_fed | (1 << (task.PLATE_SHIFT + 2))
	for code in Language.NAMES:
		Language.apply(code)
		for step in [[1, 1], [1, 3 * task.OIL_UNIT], [2, 0], [2, ordered], [2, half_fed],
				[2, fed], [2, fed | task.OPEN], [2, task.OPEN], [2, task.OPEN | task.BELL],
				[3, 1 << task.VALVE_COUNT], [4, task.RADIO + task.BAR], [4, task.RADIO + 3 * task.BAR]]:
			district.active_sector = step[0]
			task.apply(step[1])
			task.refresh()
			var samples := [task.hint()]
			if step[0] == 1:
				samples.append_array(task.briefing(1, task.bits).lines)
				samples.append(Language.t("소스 바에서 마요네즈 보충"))
				if task.bars() != 0 or (step[1] == 3 * task.OIL_UNIT and not task.hint().contains("75")):
					failed = true
					push_error("Valve progress crossed into radio state or HUD did not refresh")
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
				var clean := RegEx.create_from_string("[0-9] ?%").sub(sample, "", true)
				if sample.is_empty() or clean.contains("%") or (code != "ko" and korean.search(sample) != null):
					push_error("Invalid mission prompt in %s: %s" % [code, sample])
					failed = true
	Language.apply("ko")
	district.free()
	await process_frame
	if not failed:
		print("TEXAS_OBJECTIVE_CAPTIONS_OK ", checks)
	quit(1 if failed else 0)


func _check_water(props: Objectives.Props) -> bool:
	var works := props._works
	var outlets := works._water.duplicate()
	outlets.append(works._pump)
	outlets.append(props._cannon)
	for outlet: Node3D in outlets:
		var jet := outlet.get_node_or_null("WaterJet") as MeshInstance3D
		if not jet or jet.mesh != Spray.FLOW_MESH or jet.material_override.shader != Spray.STREAM \
				or jet.material_override.get_shader_parameter("flow_type") != 1:
			push_error("Outlet has lost the hose stream at %s" % outlet.get_path())
			return false
	var pools := 0
	for piece: MeshInstance3D in works.get_children().filter(func(n): return n is MeshInstance3D):
		var water := piece.material_override as ShaderMaterial
		if water and water.shader == Spray.STREAM and water.get_shader_parameter("flow_type") == 4:
			pools += 1
	if pools != 2 or works._pump.visible or works._water.any(func(n): return n.visible):
		push_error("The two pool surfaces must be present, with all jets initially off")
		return false
	# Apply a mixed snapshot. Sharing the cast material would let the
	# last valve overwrite the corrosion on every other wheel.
	var levels := PackedInt32Array([0, 2, 4, 1, 3])
	works.refresh(levels, true)
	for i in levels.size():
		var valve := works._valves[i]
		var complete := levels[i] == Objectives.Waterworks.COATS
		var corrosion := 1. - float(levels[i]) / Objectives.Waterworks.COATS
		# A local needle reports this valve's 0/25/50/75/100% only. The two
		# central pressure gauges count restored attractions instead.
		var expected := lerpf(-1.34, 1.34, corrosion)
		if not is_equal_approx(valve.needle.rotation.z, expected) \
				or valve.needle.mesh != Objectives.Waterworks.fitting("Needle"):
			push_error("Incorrect local water pressure at station %d" % i)
			return false
		if valve.wheel.mesh != Objectives.Waterworks.fitting("Handwheel") \
				or valve.wheel.material_override != valve.cast \
				or valve.cast.shader != Objectives.Waterworks.PLANT_SHADER \
				or not is_equal_approx(valve.cast.get_shader_parameter("corrosion"), corrosion) \
				or works._water[i].visible != complete:
			push_error("Incorrect valve material or spray on station %d" % i)
			return false
		for j in Objectives.Waterworks.COATS:
			if valve.dabs[j].visible != (j < levels[i] and not complete):
				push_error("Oil and oxide disagree on station %d" % i)
				return false
	works.refresh(PackedInt32Array([0, 0, 0, 0, 0]), true)
	for valve in works._valves:
		if not is_equal_approx(valve.needle.rotation.z, 1.34):
			push_error("Local pressure still high after resetting waterworks")
			return false
	return true
