extends SceneTree
## Zone 2's gourmet pig (2026-12-28) without the map: the host's menu roll,
## the sauce judgement and the complaint gap, the replicated bits and the
## captions each peer plays, in every language. probe_texas_interactions and
## probe_texas_fair_sectors check reach, the rail and the guest on the real map.
const Objectives := preload("res://scripts/texas_objectives.gd")
const Order := preload("res://scripts/texas_pig_order.gd")
const Language := preload("res://scripts/i18n/language.gd")
const Controls := preload("res://scripts/game_options.gd")

class District extends Node3D:
	const SECTORS := preload("res://scripts/texas_fair_sectors.gd")
	const MISSION_COUNT := 3
	var pending_mission := -1
	var missions := 0
	var searched := 0
	var stream_sectors := true
	var active_sector := 2
	var _livestock: Node3D
	var objectives

	func _interact_text(source: String) -> String:
		return Language.t(source).replace("[E]", "[%s]" % Controls.key_label("interact"))

	func target_available(index: int) -> bool:
		return active_sector == index + 1 and pending_mission < 0 and (missions & (1 << index)) == 0

	func progress_state() -> Vector2i:
		return Vector2i(missions | ((pending_mission + 1) << MISSION_COUNT), searched | (objectives.bits << 3))


## The host side of a state commit, as MayoPrototype does it.
class Host extends Node:
	var muted := true
	var fair: District
	var commits := 0
	var sounds: Array = []

	func _play_combat_warning(at: Vector3, _pitch: float, _duration: float, sound: AudioStream = null,
			_gain_db := 0.) -> void:
		sounds.append([sound, at, Time.get_ticks_msec()])

	func _commit_fair_state(state: Vector2i) -> void:
		var previous: int = fair.objectives.bits
		fair.objectives.apply(state.y >> 3)
		fair.objectives.play_change(self, previous)
		commits += 1


var failed := false
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error(label)


func _menu_roll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	var seen := {}
	var chicken := 0
	const ROLLS := 4000
	for i in ROLLS:
		var menu := Order.pick(rng)
		seen[menu.x] = true
		seen[menu.y] = true
		var a: Array = Order.DISHES[menu.x]
		var b: Array = Order.DISHES[menu.y]
		_check(menu.x != menu.y and a[2] != b[2], "Two plates name the same sauce: %s" % menu)
		_check(int(a[3]) + int(b[3]) <= 1, "Two chicken dishes at once: %s" % menu)
		chicken += int(a[3] or b[3])
	_check(seen.size() == Order.DISHES.size(), "A dish never comes up: %s" % [seen.keys()])
	var share := float(chicken) / ROLLS
	_check(share > .45 and share < .55, "Chicken share %.2f is not about half" % share)
	for dish in Order.DISHES.size():
		_check(Order.accepts(dish, Order.DISHES[dish][2]), "Dish %d refuses its own named sauce" % dish)
		var accepted := 0
		for sauce in 3:
			accepted += int(Order.accepts(dish, sauce))
		_check(accepted >= 1 and accepted <= 2, "Dish %d accepts %d sauces" % [dish, accepted])
	_check(not Order.accepts(0, ContaminationGrid.KIND_DRINK) and not Order.accepts(0, -1), "A drink pleased the pig")


func _caption_text(order: Order) -> String:
	return "" if order._line.is_empty() else order._caption.line.text


func _run() -> void:
	_menu_roll()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var district := District.new()
	root.add_child(district)
	var task := Objectives.new()
	district.objectives = task
	district.add_child(task)
	task.setup(district)
	task.build_dialogue(layer)
	# The Dummy audio driver never mixes, so a played stream is still held at
	# exit. Lines carry their voice cue; the probe checks the cue, not the sound.
	task._order._voice.free()
	task._order._voice = null
	var host := Host.new()
	host.fair = district
	root.add_child(host)
	var order: Order = task._order
	var korean := RegEx.create_from_string("[가-힣]")

	# Arriving in zone 2 before the order: the cow chair calls out the strike.
	task.arrived()
	_check(order._line.size() == 5 and order._line[1] == Order.STRIKE, "No strike call on arrival")
	_check(task.near_action(task.action_point(task.PEN_ACTION) + Vector3.BACK * 1.2) < 0,
		"The pen opens before the pig is fed")
	var aisle := task.action_point(task.PIG_ACTION) + Vector3.RIGHT * 1.2
	aisle.y = MayoPlayer.CAPSULE_HEIGHT * .5
	_check(task.near_action(aisle) == task.PIG_ACTION, "No E at the pig from the aisle")
	_check(task.targets[task.FIRST_PLATE].collision_layer == 0, "Plates take sauce before the order")

	order.silence()
	task.interact(host, task.PIG_ACTION)
	var menu := task.dishes(task.bits)
	_check(menu.x >= 0 and menu.y >= 0 and menu.x != menu.y, "The pig ordered nothing")
	_check(task.near_action(aisle) < 0, "The pig takes a second order")
	task.interact(host, task.PIG_ACTION)
	_check(task.dishes(task.bits) == menu, "A second E changed the menu")
	_check(task.targets[task.FIRST_PLATE].collision_layer == task.SAUCE_LAYER
		and task.targets[task.FIRST_PLATE + 1].collision_layer == task.SAUCE_LAYER, "Plates closed after the order")
	var expected := 2 + (2 if Order.is_chicken(menu.x) or Order.is_chicken(menu.y) else 0)
	_check(order._queue.size() + 1 == expected, "Order captions %d, expected %d" % [order._queue.size() + 1, expected])
	_check(order._labels[0].visible and order._labels[0].text == Order.DISHES[menu.x][0], "Plate label missing")
	# Each line brings its speaker's voice and gesture; the voice ends before
	# the caption does.
	var lines: Array = [order._line] + order._queue
	_check(lines[0][3] == &"grunt_b" and lines[0][4] == &"talk_b" and lines[1][3] == &"grunt_a",
		"The order lines lost their voices: %s" % [lines])
	if expected == 4:
		_check(lines[2][0] == Order.CHICKEN and lines[2][3] == &"squawk" and lines[2][4] == &"flap",
			"The chicken protest has no voice")
	for cue: StringName in Order.VOICES:
		var clip: AudioStreamWAV = Order.VOICES[cue]
		_check(clip.get_length() > .3 and clip.get_length() < 3.4, "Voice %s lasts %.2f s" % [cue, clip.get_length()])
	# The dishes are set down one after the other, each heard on its plate.
	await create_timer(Order.DISH_GAP + .3).timeout
	var dishes := host.sounds.filter(func(row): return row[0] == Order.DISH_SOUND)
	_check(dishes.size() == 2 and dishes[0][1].is_equal_approx(order.to_global(Order.plate_point(0)))
		and dishes[1][1].is_equal_approx(order.to_global(Order.plate_point(1))), "Dish sounds: %s" % [dishes])

	# A wrong sauce: a complaint naming the right colour, then the gap.
	order.silence()
	var wrong := -1
	for sauce in 3:
		if not Order.accepts(menu.y, sauce):
			wrong = sauce
			break
	var before := task.bits
	task.hit(host, task.targets[task.FIRST_PLATE + 1], wrong)
	_check(task.served_kinds(task.bits)[1] < 0 and task.bits != before and task.bits & task.WRONG_PLATE,
		"A wrong sauce made no complaint about plate 2")
	_check(_caption_text(order).contains(Order.dish_name(menu.y)), "Complaint names another dish")
	_check(order._line[3] == &"spit" and order._line[4] == &"refuse", "The complaint is not spat")
	var after_one := task.bits
	task.hit(host, task.targets[task.FIRST_PLATE + 1], wrong)
	_check(task.bits == after_one, "A held stream repeated the complaint")
	task._complain_at = 0
	task.hit(host, task.targets[task.FIRST_PLATE + 1], wrong)
	_check(task.bits != after_one, "No complaint after the gap")

	# Suitable sauces. The second plate finishes the course and frees the pen.
	order.silence()
	var right := Vector2i(Order.DISHES[menu.x][2], -1)
	for sauce in 3:
		if Order.accepts(menu.y, sauce) and sauce != Order.DISHES[menu.y][2]:
			right.y = sauce
	right.y = Order.DISHES[menu.y][2] if right.y < 0 else right.y
	host.sounds.clear()
	task.hit(host, task.targets[task.FIRST_PLATE], right.x)
	_check(task.served_kinds(task.bits)[0] == right.x and not task.pig_fed(task.bits), "Plate 1 was not eaten")
	_check(order._line[3] == &"" and order._line[1] == Order.SERVED[0], "The first plate's caption is wrong")
	var served_at := Time.get_ticks_msec()
	await create_timer(Order.BITES[0] + .1).timeout
	var chew := host.sounds.filter(func(row): return row[0] == Order.CHEW_SOUND)
	_check(chew.size() == 1 and chew[0][1].is_equal_approx(order.to_global(Order.plate_point(0)))
		and absf((chew[0][2] - served_at) / 1000. - (Order.BITES[0] - .02)) < .12,
		"The chewing is not heard at the plate on the first bite: %s" % [chew])
	_check(task.targets[task.FIRST_PLATE].collision_layer == 0, "An eaten plate still takes sauce")
	task.hit(host, task.targets[task.FIRST_PLATE], right.x)
	order.silence()
	task.hit(host, task.targets[task.FIRST_PLATE + 1], right.y)
	_check(task.pig_fed(task.bits) and task.served_kinds(task.bits)[1] == right.y, "Plate 2 was not eaten")
	_check(order._line.size() == 5 and order._line[1] == Order.SERVED[1] and not order._queue.is_empty()
		and order._queue[-1][1] == Order.COW_DONE and order._queue[-1][3] == &"moo_short"
		and order._queue.any(func(line: Array): return line[1] == Order.PIG_DONE and line[3] == &"burp"),
		"The deal was not announced")
	var pen := task.action_point(task.PEN_ACTION) + Vector3.BACK * 1.2
	pen.y = MayoPlayer.CAPSULE_HEIGHT * .5
	_check(task.near_action(pen) == task.PEN_ACTION, "The pen stays shut after the meal")
	order.silence()
	task.arrived()
	_check(order._line.is_empty(), "The strike call repeats after the deal")

	# A late joiner receives the whole state at once: one summary, no replay.
	var full := task.bits
	task.apply(0)
	order.silence()
	host._commit_fair_state(Vector2i(0, full << 3))
	_check(order._queue.size() <= 2, "A late join replayed every caption: %d" % (order._queue.size() + 1))
	_check(task.bits == full and task.near_action(pen) == task.PEN_ACTION, "Late join lost the meal")
	# The stadium's signal level sits right below the order (bits 10-11).
	for level in 4:
		task.bits = full | task.RADIO | (level * task.BAR)
		_check(task.bars() == level, "The pig's order changed the signal level %d" % level)
	task.bits = full

	# Every caption, hint and label in every language: filled in, translated.
	var hints := 0
	for code in Language.NAMES:
		Language.apply(code)
		var texts: Array[String] = []
		for dish in Order.DISHES.size():
			var other := (dish + 1) % Order.DISHES.size()
			var probe_menu := ((dish + 1) << task.MENU_SHIFT) | ((other + 1) << (task.MENU_SHIFT + 4))
			texts.append(Objectives.briefing(2, probe_menu).hint)
			texts.append(Objectives.briefing(2, probe_menu | (1 << task.PLATE_SHIFT)).hint)
			texts.append(Order.dish_name(dish))
			for line: String in Order.SERVED:
				texts.append(Language.t(line) % Order.dish_name(dish))
			for line: String in Order.WRONG:
				texts.append(Language.t(line) % [Order.dish_name(dish), Language.t(Order.SAUCE_HINTS[Order.DISHES[dish][2]])])
			texts.append(Language.t(Order.ORDER) % [Order.dish_name(dish), Order.dish_name(other)])
		texts.append(Objectives.briefing(2, 0).hint)
		texts.append_array(Objectives.briefing(2, 0).lines)
		for line: String in [Order.PIG, Order.CHICKEN, Order.COW, Order.STRIKE, Order.GREETING,
				Order.CHICKEN_ORDERED, Order.SHRUG, Order.CHICKEN_SERVED, Order.PIG_DONE, Order.COW_DONE]:
			texts.append(Language.t(line))
		texts.append(task.prompt(task.PIG_ACTION))
		for text in texts:
			hints += 1
			if text.is_empty() or text.contains("%") or (code != "ko" and korean.search(text) != null):
				failed = true
				push_error("Untranslated pig text in %s: %s" % [code, text])
	Language.apply("ko")
	district.free()
	host.free()
	layer.free()
	await process_frame
	if not failed:
		print("TEXAS_PIG_ORDER_OK ", checks, " checks, ", hints, " texts")
	quit(1 if failed else 0)
