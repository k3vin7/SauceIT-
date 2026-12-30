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


## The host side of a state commit, as MayoPrototype does it.
class Host extends Node:
	var muted := true
	var fair: District
	var commits := 0
	var sounds: Array = []

	func _play_combat_warning(at: Vector3, _pitch: float, _duration: float, sound: AudioStream = null,
			_gain_db := 0.) -> void:
		sounds.append([sound, at, Time.get_ticks_msec()])

	func _commit_fair_state(state: Vector3i) -> void:
		var previous: int = fair.objectives.bits
		fair.objectives.apply_stock(Objectives.unpack_stock(state.x, state.y))
		fair.objectives.apply(Objectives.unpack_steps(state.x, state.y, state.z))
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
	var works := preload("res://maps/texas_fair/esplanade_details.tscn").instantiate()
	task.setup(district, works)
	works.free()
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
	# Talking reaches across the aisle from the pig's head, not from one spot
	# by the rail. The line of sight ends beside the head, on the player's side
	# of the post in front of it.
	var head := task.to_global(Order.HEAD)
	var aisle := Vector3(-66., MayoPlayer.CAPSULE_HEIGHT * .5, head.z)
	_check(task.near_action(aisle) == task.PIG_ACTION, "No E at the pig from the aisle")
	for step: Vector3 in [Vector3(1.3, 0, 2.), Vector3(1.3, 0, -2.5), Vector3(Order.TALK_REACH - .2, 0, 0)]:
		var spot := Vector3(head.x, aisle.y, head.z) + step
		_check(task.near_action(spot) == task.PIG_ACTION, "No E at the pig %s from its head" % step)
	_check(task.near_action(Vector3(head.x + Order.TALK_REACH + .3, aisle.y, head.z)) < 0, "E at the pig from too far")
	for spot: Vector3 in [aisle, aisle + Vector3(1., 0, 2.5)]:
		var sight := task.action_point(task.PIG_ACTION, spot)
		var toward := (head - spot).normalized()
		_check(is_equal_approx(task.to_local(sight).x, Order.SIGHT_X)
			and (sight - spot).normalized().is_equal_approx(toward),
			"The pig's sight line does not end at the rail toward its head: %s" % sight)
	_check(task.targets[task.FIRST_PLATE].collision_layer == 0, "Plates take sauce before the order")

	order.silence()
	task.interact(host, task.PIG_ACTION)
	var menu := task.dishes(task.bits)
	_check(menu.x >= 0 and menu.y >= 0 and menu.x != menu.y, "The pig ordered nothing")
	_check(task.near_action(aisle) < 0, "The pig takes a second order")
	task.interact(host, task.PIG_ACTION)
	_check(task.dishes(task.bits) == menu, "A second E changed the menu")
	# One course at a time: only the first plate is set and open.
	_check(task.targets[task.FIRST_PLATE].collision_layer == task.SAUCE_LAYER, "Plate 1 closed after the order")
	_check(task.targets[task.FIRST_PLATE + 1].collision_layer == 0 and not task.course_open(1),
		"Plate 2 opened with the first course")
	var expected := 2 + (2 if Order.is_chicken(menu.x) else 0)
	_check(order._queue.size() + 1 == expected, "Order captions %d, expected %d" % [order._queue.size() + 1, expected])
	_check(order._labels[0].visible and order._labels[0].text == Order.DISHES[menu.x][0], "Plate label missing")
	_check(not order._labels[1].visible and order._food[1] == null, "The second dish is out before its course")
	var lines: Array = [order._line] + order._queue
	_check(lines[1][1] == Order.ORDER and lines[1][2] == [Order.DISHES[menu.x][0]], "The order names more than one dish")
	# Each line brings its speaker's voice and gesture; the voice ends before
	# the caption does.
	_check(lines[0][3] == &"grunt_b" and lines[0][4] == &"talk_b" and lines[1][3] == &"grunt_a",
		"The order lines lost their voices: %s" % [lines])
	if expected == 4:
		_check(lines[2][0] == Order.CHICKEN and lines[2][3] == &"squawk" and lines[2][4] == &"flap",
			"The chicken protest has no voice")
	for cue: StringName in Order.VOICES:
		var clip: AudioStreamWAV = Order.VOICES[cue]
		_check(clip.get_length() > .3 and clip.get_length() < 3.4, "Voice %s lasts %.2f s" % [cue, clip.get_length()])
	# The first dish is heard set down on its plate.
	await create_timer(.4).timeout
	var dishes := host.sounds.filter(func(row): return row[0] == Order.DISH_SOUND)
	_check(dishes.size() == 1 and dishes[0][1].is_equal_approx(order.to_global(Order.plate_point(0))),
		"Dish sounds: %s" % [dishes])

	# A wrong sauce: a complaint naming the right colour, then the gap.
	order.silence()
	var wrong := Vector2i(-1, -1)
	for sauce in 3:
		if not Order.accepts(menu.x, sauce) and wrong.x < 0:
			wrong.x = sauce
		if not Order.accepts(menu.y, sauce) and wrong.y < 0:
			wrong.y = sauce
	var before := task.bits
	task.hit(host, task.targets[task.FIRST_PLATE + 1], wrong.y)
	_check(task.bits == before, "Plate 2 took sauce before its course")
	task.hit(host, task.targets[task.FIRST_PLATE], wrong.x)
	_check(task.served_kinds(task.bits)[0] < 0 and task.bits != before and not task.bits & task.WRONG_PLATE,
		"A wrong sauce made no complaint about plate 1")
	_check(_caption_text(order).contains(Order.dish_name(menu.x)), "Complaint names another dish")
	_check(order._line[3] == &"spit" and order._line[4] == &"refuse", "The complaint is not spat")
	var after_one := task.bits
	task.hit(host, task.targets[task.FIRST_PLATE], wrong.x)
	_check(task.bits == after_one, "A held stream repeated the complaint")
	task._complain_at = 0
	task.hit(host, task.targets[task.FIRST_PLATE], wrong.x)
	_check(task.bits != after_one, "No complaint after the gap")

	# A suitable sauce on the first plate: the pig eats, then the second course.
	order.silence()
	var right := Vector2i(Order.DISHES[menu.x][2], -1)
	for sauce in 3:
		if Order.accepts(menu.y, sauce) and sauce != Order.DISHES[menu.y][2]:
			right.y = sauce
	right.y = Order.DISHES[menu.y][2] if right.y < 0 else right.y
	host.sounds.clear()
	# The meal cuts in on captions still waiting from the order.
	order.say(Order.PIG, Order.GREETING)
	order.say(Order.PIG, Order.SHRUG)
	task.hit(host, task.targets[task.FIRST_PLATE], right.x)
	_check(task.served_kinds(task.bits)[0] == right.x and not task.pig_fed(task.bits), "Plate 1 was not eaten")
	var stale := ([order._line] + order._queue).filter(
		func(line: Array): return not line.is_empty() and line[1] in [Order.GREETING, Order.SHRUG])
	_check(stale.is_empty(), "The meal waited behind older captions")
	_check(order._line[3] == &"" and order._line[1] == Order.SERVED[0], "The first plate's caption is wrong")
	_check(task.next_step(2) == Language.t("돼지 대표가 먹는 중입니다"), "No eating notice between courses")
	var served_at := Time.get_ticks_msec()
	await create_timer(Order.BITES[0] + .1).timeout
	var chew := host.sounds.filter(func(row): return row[0] == Order.CHEW_SOUND)
	_check(chew.size() == 1 and chew[0][1].is_equal_approx(order.to_global(Order.plate_point(0)))
		and absf((chew[0][2] - served_at) / 1000. - (Order.BITES[0] - .02)) < .12,
		"The chewing is not heard at the plate on the first bite: %s" % [chew])
	_check(task.targets[task.FIRST_PLATE].collision_layer == 0, "An eaten plate still takes sauce")
	_check(task.targets[task.FIRST_PLATE + 1].collision_layer == 0, "Plate 2 opened while the pig eats")
	var early := task.bits
	task.hit(host, task.targets[task.FIRST_PLATE + 1], right.y)
	_check(task.bits == early, "Plate 2 was served while the pig ate the first")
	await create_timer(Order.NEXT_COURSE_MSEC / 1000. - Order.BITES[0] + .1).timeout
	_check(task.course_open(1) and task.targets[task.FIRST_PLATE + 1].collision_layer == task.SAUCE_LAYER,
		"The second course never opened")
	_check(order._labels[1].visible and order._labels[1].text == Order.DISHES[menu.y][0] and order._food[1] != null,
		"The second dish was not set down")
	var named: Array = ([order._line] + order._queue).filter(
		func(line: Array): return not line.is_empty() and line[1] == Order.NEXT_ORDER)
	_check(named.size() == 1 and named[0][2] == [Order.DISHES[menu.y][0]], "The second course was not named")
	_check(not task.next_step(2).is_empty() and task.next_step(2).contains(Order.dish_name(menu.y)),
		"The hint does not ask for the second dish's sauce: %s" % task.next_step(2))
	await create_timer(.3).timeout
	var second := host.sounds.filter(func(row): return row[0] == Order.DISH_SOUND)
	_check(second.size() == 1 and second[0][1].is_equal_approx(order.to_global(Order.plate_point(1))),
		"The second dish is not heard on its plate: %s" % [second])

	# A wrong sauce on the second plate names it; the right one ends the meal.
	order.silence()
	task._complain_at = 0
	before = task.bits
	task.hit(host, task.targets[task.FIRST_PLATE + 1], wrong.y)
	_check(task.bits != before and task.bits & task.WRONG_PLATE and _caption_text(order).contains(Order.dish_name(menu.y)),
		"A wrong sauce made no complaint about plate 2")
	order.silence()
	task.hit(host, task.targets[task.FIRST_PLATE + 1], right.y)
	_check(task.pig_fed(task.bits) and task.served_kinds(task.bits)[1] == right.y, "Plate 2 was not eaten")
	_check(order._line.size() == 5 and order._line[1] == Order.SERVED[1] and not order._queue.is_empty()
		and order._queue[-1][1] == Order.COW_WAITS_HEN and order._queue[-1][3] == &"moo_short"
		and order._queue.any(func(line: Array): return line[1] == Order.PIG_DONE and line[3] == &"burp"),
		"The pig's half of the deal was not announced")
	var pen := task.action_point(task.PEN_ACTION) + Vector3.BACK * 1.2
	pen.y = MayoPlayer.CAPSULE_HEIGHT * .5
	_check(task.near_action(pen) == -1, "The pen opens before the chicks are home")

	# The hen's chicks (2026-12-29): she asks at the fence, each chick that
	# hops home is counted, and the last one wins the cows over.
	order.silence()
	var asked := task.TALKED | (1 << task.SPOT_SHIFT) | (4 << (task.SPOT_SHIFT + 3)) | (7 << (task.SPOT_SHIFT + 6))
	host._commit_fair_state(Objectives.snapshot(0, -1, 0, task.bits, asked))
	_check(task.stock == asked and order._line.size() == 5 and order._line[0] == Order.HEN
		and order._line[1] == Order.HEN_ASKS and order._line[4] == &"flap"
		and not order._queue.is_empty() and order._queue[-1][1] == Order.HEN_HOW, "The hen did not ask for her chicks")
	var stock := asked
	for chick in 3:
		order.silence()
		stock = task.with_chick(stock, chick, task.CHICK_HOME)
		host._commit_fair_state(Objectives.snapshot(0, -1, 0, task.bits, stock))
		if chick < 2:
			_check(order._line.size() == 5 and order._line[1] == Order.HEN_ONE_HOME
				and _caption_text(order).contains(str(2 - chick)), "Chick %d came home uncounted" % chick)
			_check(task.near_action(pen) == -1, "The pen opened with %d chicks home" % (chick + 1))
		else:
			_check(order._line.size() == 5 and order._line[1] == Order.HEN_ALL_HOME and not order._queue.is_empty()
				and order._queue[-1][1] == Order.COW_DONE, "The hens' vote was not announced")
	_check(task.near_action(pen) == task.PEN_ACTION, "The pen stays shut after the meal and the chicks")
	order.silence()
	task.arrived()
	_check(order._line.is_empty(), "The strike call repeats after the deal")

	# A late joiner receives the whole state at once: one summary, no replay.
	var full := task.bits
	task.apply_stock(0)
	task.apply(0)
	order.silence()
	host._commit_fair_state(Objectives.snapshot(0, -1, 0, full, stock))
	_check(order._queue.size() <= 2, "A late join replayed every caption: %d" % (order._queue.size() + 1))
	_check(task.bits == full and task.near_action(pen) == task.PEN_ACTION, "Late join lost the meal")
	# The stadium signal is independent of both the order and valve coats.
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
			texts.append(Language.t(Order.ORDER) % Order.dish_name(dish))
			texts.append(Language.t(Order.NEXT_ORDER) % Order.dish_name(other))
		texts.append(Objectives.briefing(2, 0).hint)
		texts.append_array(Objectives.briefing(2, 0).lines)
		var fed := (1 << task.MENU_SHIFT) | (5 << (task.MENU_SHIFT + 4)) | (2 << task.PLATE_SHIFT) \
			| (1 << (task.PLATE_SHIFT + 2))
		for value in [0, asked, task.with_chick(asked, 1, 1), task.with_chick(asked, 0, task.CHICK_HOME)]:
			texts.append(Objectives.briefing(2, fed, false, -1, value).hint)
			texts.append(Objectives.briefing(2, 0, false, -1, value).hint)
			texts.append_array(Objectives.briefing(2, fed, false, -1, value).lines)
		for line: String in [Order.PIG, Order.CHICKEN, Order.COW, Order.STRIKE, Order.GREETING,
				Order.CHICKEN_ORDERED, Order.SHRUG, Order.CHICKEN_SERVED, Order.PIG_DONE, Order.COW_DONE,
				Order.HEN, Order.HEN_ASKS, Order.HEN_HOW, Order.HEN_ALL_HOME, Order.COW_WAITS_HEN, Order.COW_WAITS_PIG]:
			texts.append(Language.t(line))
		texts.append(Language.t(Order.HEN_ONE_HOME) % "2")
		texts.append(task.prompt(task.CHICKEN_ACTION))
		texts.append(task.prompt(task.CHICK_ACTION))
		texts.append(task.prompt(task.PIG_ACTION))
		texts.append(task.prompt(task.PEN_ACTION))
		texts.append(Language.t("돼지 대표가 먹는 중입니다"))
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
