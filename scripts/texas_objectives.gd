extends Node3D
## Only the host accepts hits and advances the timers. Late joiners receive
## all three districts and the stadium in one progress snapshot.
const L10n := preload("res://scripts/i18n/language.gd")
const Props := preload("res://scripts/texas_objective_props.gd")
const Waterworks := preload("res://scripts/texas_waterworks.gd")
const Herd := preload("res://scripts/texas_fair_livestock.gd")
const Order := preload("res://scripts/texas_pig_order.gd")
const VALVE_SOUND := preload("res://assets/audio/combat/hose_open.wav")
const PEN_SOUND := preload("res://assets/audio/slot/lever.wav")
const DUCK_SOUND := preload("res://assets/audio/combat/spawn_pop.wav")
const PRIZE_SOUND := preload("res://assets/audio/slot/win_small.wav")
# The low bits follow the target list. The two bits above the radio flags
# are the signal level. Each valve owns two more bits for unfinished coats.
const VALVE_COUNT := len(Waterworks.STATIONS)
const VALVES := (1 << VALVE_COUNT) - 1
const DUCKS := ((1 << Props.DUCK_COUNT) - 1) << VALVE_COUNT
const OPEN := 1 << (VALVE_COUNT + Props.DUCK_COUNT)
const BELL := OPEN << 1
const CLEAR := BELL << 1
const MISSION_STEPS := [VALVES, OPEN | BELL | CLEAR, DUCKS]
const RADIO := CLEAR << 1
const TRANSMITTING := RADIO << 1
const BAR := TRANSMITTING << 1
const BAR_MASK := 3 * BAR
const OIL_UNIT := BAR << 2
const OIL_MASK := ((1 << (VALVE_COUNT * 2)) - 1) * OIL_UNIT
const OIL_INTERVAL := .20
# After the valves and ducks come five flags, two radio bits and two
# partial-coat bits per valve. Each plate needs four menu and two sauce bits.
const FIRST_PLATE := VALVE_COUNT + Props.DUCK_COUNT
const MENU_SHIFT := FIRST_PLATE + 5 + 2 + VALVE_COUNT * 2
const PLATE_SHIFT := MENU_SHIFT + Order.PLATES * 4
const COMPLAINT_SHIFT := PLATE_SHIFT + Order.PLATES * 2
const WRONG_PLATE := 1 << (COMPLAINT_SHIFT + 2)
const STATE_MASK := (WRONG_PLATE << 1) - 1
const PIG_MASK := STATE_MASK & ~((1 << MENU_SHIFT) - 1)
const COMPLAINT_GAP_MSEC := 2600
const MISSION_COUNT := len(MISSION_STEPS)
const PENDING_MASK := 3 << MISSION_COUNT
const ORDER_OFFSET := MISSION_COUNT + 2
const SEARCH_BITS := 3
const SECONDS_PER_BAR := 3.0
const SIGNAL_RADIUS := 6.0
const HUB_SUPPLY := 6
const PEN_ACTION := 8
const BELL_ACTION := 9
const PIG_ACTION := 10
const PEN_AT := Vector3(-43, 1.55, 24.4)
const USE_REACH := 1.5
const BELL_AT := Vector3(-41.25, 2.3, 30)
const SAUCE_LAYER := 1 << 19
const ISSUES := [
	"녹슨 밸브가 꼼짝도 안 해요!\n파란 관을 따라 마요네즈로 기름칠해 주세요.",
	"소들이 발전기 앞에 드러누웠어요.\n대표 한 마리가 여물을 요구합니다.",
	"무전기를 경품으로 걸었더니\n당첨자를 부를 무전기가 없네요.",
	"구조 신호가 안 잡혀요.\n감자튀김 주문만 세 번 들어왔어요.",
]


class Briefing:
	var lines: Array[String] = []
	var finished: Array[bool] = []
	var hint := ""
	var station := -1
	var coats := PackedInt32Array()

	func add(text: String, checked := false) -> void:
		lines.append(text)
		finished.append(checked)


var bits := 0
var fair
var targets: Array[StaticBody3D] = []
var _props: Props
var _order: Order
var _herd_left := 0.0
var _signal_time := 0.0
var _spray_left := 0.0
var _complain_at := 0
var _oil_cooldown := PackedFloat32Array()


func setup(stage: Node3D, works: Waterworks) -> void:
	name = "MissionMechanisms"
	fair = stage
	_props = Props.new()
	add_child(_props)
	_props.build(works)
	_oil_cooldown.resize(VALVE_COUNT)
	for i in VALVE_COUNT:
		var valve := works.valve_frame(i)
		_target(valve.origin, Vector3(2.10, 2.10, .54))
		targets.back().basis = valve.basis
	for i in Props.DUCK_COUNT:
		_target(Props.duck_position(i) + Vector3.UP * 1.09, Vector3(2.16, 2.14, 1.66))
	_order = Order.new()
	add_child(_order)
	_order.build()
	for plate in Order.PLATES:
		# Above the paddock's low rail (0.54-0.61 m), which takes sauce.
		_target(Order.plate_point(plate) + Vector3.UP * .45, Vector3(.8, .9, .8))
	refresh()


func build_dialogue(layer: CanvasLayer) -> void:
	_order.build_dialogue(layer)


func dialogue_top() -> float:
	return _order.dialogue_top() if is_instance_valid(_order) else INF


## GDScript integers hold all 40 step bits, but each Vector2i component is
## only 32 bits. Put the order above the reports in x, the other steps above
## the three loot flags in y. Neither component uses the sign bit.
static func snapshot(reported: int, pending: int, searched: int, steps: int) -> Vector2i:
	var reports := reported | ((pending + 1) << MISSION_COUNT)
	var order := (steps & PIG_MASK) >> MENU_SHIFT
	return Vector2i(reports | (order << ORDER_OFFSET), searched | ((steps & ~PIG_MASK) << SEARCH_BITS))


static func unpack_steps(reports: int, loot: int) -> int:
	return ((reports >> ORDER_OFFSET) << MENU_SHIFT) | ((loot >> SEARCH_BITS) & ~PIG_MASK)


## The two dishes of the pig's order, -1 before anyone has talked to it.
static func dishes(progress: int) -> Vector2i:
	return Vector2i(((progress >> MENU_SHIFT) & 15) - 1, ((progress >> (MENU_SHIFT + 4)) & 15) - 1)


## The sauce kind each plate was served with, -1 while it waits.
static func served_kinds(progress: int) -> PackedInt32Array:
	return PackedInt32Array([((progress >> PLATE_SHIFT) & 3) - 1, ((progress >> (PLATE_SHIFT + 2)) & 3) - 1])


static func served_count(progress: int) -> int:
	var kinds := served_kinds(progress)
	return int(kinds[0] >= 0) + int(kinds[1] >= 0)


## The cows only listen once the pig is fed. An open pen or a later step also
## counts, so earlier snapshots and checks keep their meaning.
static func pig_fed(progress: int) -> bool:
	return served_count(progress) == Order.PLATES or (progress & (OPEN | BELL | CLEAR)) != 0


func _target(at: Vector3, size: Vector3) -> void:
	# Sauce uses a broad ray mask. A private layer keeps these forgiving hit
	# volumes out of player movement, enemy navigation and interaction rays.
	var body := StaticBody3D.new()
	body.name = "SauceTarget%d" % targets.size()
	body.position = at
	body.collision_mask = 0
	body.collision_layer = 0
	body.add_to_group("mayo_contaminable")
	body.set_meta(&"fair_target", targets.size())
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	targets.append(body)


func _active(sector: int) -> bool:
	return not fair.stream_sectors or fair.active_sector == sector


func _done(mission: int) -> bool:
	return fair.pending_mission == mission or (fair.missions & (1 << mission)) != 0


static func valve_caption(index: int, level: int) -> String:
	var site := L10n.t(Waterworks.STATIONS[index])
	return L10n.t("%s  %d%%") % [site, level * 100 / Waterworks.COATS]


static func valve_level(progress: int, index: int) -> int:
	if progress & (1 << index):
		return Waterworks.COATS
	return (progress / (OIL_UNIT << (index * 2))) & 3


func refresh(instant := true) -> void:
	if not is_instance_valid(_props):
		return
	for i in targets.size():
		var live: bool
		if i >= FIRST_PLATE:
			live = _active(2) and dishes(bits).x >= 0 and served_kinds(bits)[i - FIRST_PLATE] < 0 \
				and not pig_fed(bits) and not _done(1)
		else:
			var mission := 0 if i < VALVE_COUNT else 2
			live = _active(mission + 1) and (bits & (1 << i)) == 0 and not _done(mission)
		targets[i].collision_layer = SAUCE_LAYER if live else 0
	_order.visible = _active(2)
	_order.display(dishes(bits), served_kinds(bits), instant)
	var fed := (bits & BELL) != 0 or _done(1)
	if instant and fed and is_instance_valid(fair._livestock):
		fair._livestock.feed_cows(true)
	var water := VALVES if _done(0) else bits
	var levels := PackedInt32Array()
	for i in VALVE_COUNT:
		levels.append(valve_level(water, i))
	_props.display(fair.active_sector if fair.stream_sectors else -1,
		levels, (bits & OPEN) != 0 or fed,
		fed, _done(1), (DUCKS if _done(2) else bits & DUCKS) >> VALVE_COUNT,
		_done(2), (bits & TRANSMITTING) != 0, bars(), instant)


func apply(value: int, reports_changed := false) -> void:
	var old := bits
	bits = value & STATE_MASK
	if old & PIG_MASK and not bits & PIG_MASK:
		_complain_at = 0
		_order.silence()
	if not bits & RADIO:
		_signal_time = 0.
	if not bits & (VALVES | OIL_MASK):
		_oil_cooldown.fill(0.)
	if (bits & VALVES) != VALVES:
		_spray_left = 0.
	if not bits & BELL:
		_herd_left = 0.
		if old & BELL and is_instance_valid(fair._livestock):
			fair._livestock.reset_cows()
	elif bits & CLEAR:
		_herd_left = 0.
	elif not old & BELL:
		_herd_left = Herd.FEED_SECONDS
		if is_instance_valid(fair._livestock):
			fair._livestock.feed_cows(false)
	# A debug report can skip straight over the animated steps or undo them.
	refresh(reports_changed or (bits & CLEAR and not old & BELL))


func play_change(world, previous: int) -> void:
	if previous != bits and _active(2):
		_announce(world, previous)
	if world.muted or previous == bits:
		return
	var added := bits & ~previous
	if _active(1) and added & VALVES:
		var index := 0
		while not (added & (1 << index)):
			index += 1
		world._play_combat_warning(targets[index].global_position, 220., .6, VALVE_SOUND)
	if _active(2) and added & OPEN:
		world._play_combat_warning(action_point(PEN_ACTION), 168., .5, PEN_SOUND)
	if _active(2) and added & BELL and not added & CLEAR:
		world._play_combat_warning(action_point(BELL_ACTION), 220., 1., _cowbell())
	if _active(3) and added & DUCKS:
		var won := (bits & DUCKS) == DUCKS
		world._play_combat_warning(fair.points[2], 235., .6, PRIZE_SOUND if won else DUCK_SOUND)
	if _active(4) and bars() > (previous & BAR_MASK) / BAR:
		world._play_combat_warning(fair.points[fair.EXTRACTION], 220., .18,
			world._placeholder_tone(520. + bars() * 130., .18))


func _announce(world, previous: int) -> void:
	var menu := dishes(bits)
	if menu.x < 0:
		return
	var count := (bits >> COMPLAINT_SHIFT) & 3
	var complaint := count if count != (previous >> COMPLAINT_SHIFT) & 3 else -1
	_order.announce(menu, served_kinds(previous), served_kinds(bits), dishes(previous).x < 0,
		complaint, 1 if bits & WRONG_PLATE else 0, world)


## After every district move. The cow chair calls out the strike to a party
## that has not fed the pig yet; stale captions from the last district stop.
func arrived() -> void:
	if not is_instance_valid(_order):
		return
	_order.silence()
	if _active(2) and fair.target_available(1) and not pig_fed(bits) and dishes(bits).x < 0:
		_order.strike()


# A short metallic strike with separate rim and clapper decays.
static func _cowbell() -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(wave.mix_rate * 2)
	for i in wave.mix_rate:
		var t := float(i) / wave.mix_rate
		var phase := TAU * t
		var tone := .42 * sin(phase * 613.) * exp(-5.1 * t) + .34 * sin(phase * 857.) * exp(-7.4 * t)
		tone += .18 * sin(phase * 1567.) * exp(-18. * t)
		data.encode_s16(i * 2, roundi(tone * minf(1., t * 850.) * 32767.))
	wave.data = data
	return wave


func bars() -> int:
	return (bits & BAR_MASK) / BAR


func can_use(index: int) -> bool:
	match index:
		0: return false # Restoring the last branch starts the main pump.
		1: return (bits & CLEAR) != 0
		2: return (bits & DUCKS) == DUCKS
		7: return (bits & RADIO) == 0
	return true


## Use the surface the player can touch. The route markers for the
## generator and the radio are standing positions in the aisle.
func action_point(index: int, at := Vector3.INF) -> Vector3:
	var point: Vector3
	var half := Vector2.ZERO
	match index:
		PEN_ACTION:
			point = to_global(PEN_AT)
			# On the north approach the invisible barrier is in front of
			# the timber. End the sight ray on the player's side of it.
			if at.is_finite() and at.z < global_position.z + Props.PEN_BARRIER_Z:
				point.z = global_position.z + Props.PEN_BARRIER_Z - Props.PEN_BARRIER_DEPTH * .5 - .02
			half.x = 5.65
		BELL_ACTION:
			point = to_global(BELL_AT)
			half = Vector2(.52, .52)
		PIG_ACTION:
			point = to_global(Order.TALK_AT)
			half = Order.TALK_HALF
		1:
			point = fair.points[index] + Vector3.FORWARD * 1.2
			half.x = 1.85
		2:
			point = _props.radio_point()
			half.x = .28
		3, 4, 5:
			# The search markers lie exactly on the collision triangles.
			# A ray ending there intermittently hits the box's own lid.
			point = fair.points[index] + Vector3.UP * .08
			half = Vector2(.72, .4)
		7:
			point = fair.points[index]
			half = Vector2(1.36, .8)
		_:
			point = fair.points[index]
	if at.is_finite():
		point.x += clampf(at.x - point.x, -half.x, half.x)
		point.z += clampf(at.z - point.z, -half.y, half.y)
	return point


func in_reach(index: int, at: Vector3) -> bool:
	var gap := at - action_point(index, at)
	if index == HUB_SUPPLY:
		# The stacked tins are behind the counter. Measure reach from its front.
		const Hall := preload("res://scripts/texas_fair_refuge.gd")
		gap.z = at.z - global_position.z - Hall.SERVING_EDGE
		if gap.z < 0.:
			return false
		gap.x = maxf(0., absf(gap.x) - 1.)
	return absf(at.y - global_position.y - MayoPlayer.CAPSULE_HEIGHT * .5) <= 1.0 \
		and gap.x * gap.x + gap.z * gap.z <= USE_REACH * USE_REACH


func near_action(at: Vector3) -> int:
	if not fair.target_available(1) or bits & BELL:
		return -1
	if not pig_fed(bits):
		return PIG_ACTION if dishes(bits).x < 0 and in_reach(PIG_ACTION, at) else -1
	var index := BELL_ACTION if bits & OPEN else PEN_ACTION
	return index if in_reach(index, at) else -1


func prompt(index: int) -> String:
	if index == PIG_ACTION:
		return fair._interact_text("[E]  %s") % L10n.t("돼지 대표에게 말 걸기")
	return fair._interact_text("[E]  %s") % L10n.t("우리 문 열기" if index == PEN_ACTION else "여물 종 울리기")


func hint() -> String:
	if not is_instance_valid(fair) or not fair.stream_sectors or fair.pending_mission >= 0:
		return ""
	var task := next_step(fair.active_sector)
	if task.is_empty():
		return ""
	return sector_hint(fair.active_sector, task)


func sector_hint(sector: int, instructions: String) -> String:
	return L10n.t(fair.SECTORS.NAMES[sector]) + "\n" + instructions


func next_step(sector: int) -> String:
	if sector <= 0 or (sector < 4 and _done(sector - 1)):
		return ""
	return briefing(sector, bits).hint


## Build the card and the current HUD instruction from the same snapshot.
## A report can arrive without individual target bits on a late join.
static func briefing(sector: int, progress: int, complete := false, nearby := -1) -> Briefing:
	var card := Briefing.new()
	match sector:
		1:
			var valves := VALVES if complete else progress & VALVES
			var most_oil := -1
			for index in VALVE_COUNT:
				var done := (valves & (1 << index)) != 0
				var level := Waterworks.COATS if done else valve_level(progress, index)
				card.add(valve_caption(index, level), done)
				card.coats.append(level)
				if not done and level > most_oil:
					card.station = index
					most_oil = level
			# Focus is local. Two players can be repairing different valves.
			if card.station >= 0 and nearby >= 0 and nearby < VALVE_COUNT:
				card.station = nearby
			if card.station >= 0:
				card.hint = card.lines[card.station] + "\n" + L10n.t("녹슨 밸브에 마요네즈 뿌리기  %d/%d") % [_hits(valves), VALVE_COUNT]
		2:
			var fed := complete or pig_fed(progress)
			var plates := Order.PLATES if fed else served_count(progress)
			# Three lines like the other districts. The HUD keeps the pen and
			# the bell as separate steps.
			card.add(L10n.t("돼지 대표 주문 들어주기  %d/%d") % [plates, Order.PLATES], fed)
			card.add(L10n.t("우리 문 열고 여물 종 울리기"), complete or (progress & BELL) != 0)
			card.add(L10n.t("소들이 비키면 발전기 가동"), complete)
			if not complete and not progress & CLEAR:
				var menu := dishes(progress)
				if not fed and menu.x < 0:
					card.hint = L10n.t("서쪽 돼지 우리에서 돼지 대표에게 말 걸기")
				elif not fed:
					var waiting := 0 if served_kinds(progress)[0] < 0 else 1
					card.hint = L10n.t("%s에 어울리는 소스 뿌리기  %d/%d") \
						% [Order.dish_name(menu[waiting]), plates, Order.PLATES]
				elif card.finished[1]:
					card.hint = L10n.t("소들이 이동 중입니다")
				else:
					card.hint = L10n.t("여물 종 울리기" if progress & OPEN else "우리 문 열기")
		3:
			var hits := Props.DUCK_COUNT if complete else _hits(progress & DUCKS)
			card.add(L10n.t("동쪽 오리 사격장으로 이동"), hits > 0)
			card.add(L10n.t("소스로 오리 맞히기  %d/%d") % [hits, Props.DUCK_COUNT], hits == Props.DUCK_COUNT)
			card.add(L10n.t("경품대에서 휴대 무전기 회수"), complete)
			if not card.finished[1]:
				card.hint = card.lines[1]
		4:
			var level := (progress & BAR_MASK) / BAR
			card.add(L10n.t("경기장 안쪽 송신기 켜기"), (progress & RADIO) != 0)
			card.add(L10n.t("송신기 곁에서 신호 보내기  %d/%d") % [level, Props.SIGNAL_BARS], level == Props.SIGNAL_BARS)
			card.add(L10n.t("송신기 주변에 전원 집결"))
			if card.finished[0]:
				card.hint = card.lines[2 if card.finished[1] else 1]
	return card


static func _hits(mask: int) -> int:
	var count := 0
	while mask > 0:
		mask &= mask - 1
		count += 1
	return count


func _commit(world, next: int, water_complete := false) -> void:
	var pending: int = 0 if water_complete else fair.pending_mission
	world._commit_fair_state(snapshot(fair.missions, pending, fair.searched, next))


func hit(world, body: Node, sauce: int) -> void:
	var index := int(body.get_meta(&"fair_target"))
	if index < 0 or index >= targets.size() or targets[index] != body:
		return
	if index >= FIRST_PLATE:
		_serve(world, index - FIRST_PLATE, sauce)
		return
	if bits & (1 << index):
		return
	var valve := index < VALVE_COUNT
	if not fair.target_available(0 if valve else 2):
		return
	var next := bits
	if valve:
		if sauce != ContaminationGrid.KIND_MAYO or _oil_cooldown[index] > 0.:
			return
		# All nozzles and players share the valve's uptake rate. A single
		# burst of pellets must not count as a full coat.
		_oil_cooldown[index] = OIL_INTERVAL
		var unit := OIL_UNIT << (index * 2)
		if valve_level(bits, index) + 1 < Waterworks.COATS:
			_commit(world, bits + unit)
			return
		next &= ~(3 * unit)
	next |= 1 << index
	var restored := valve and (next & VALVES) == VALVES
	_commit(world, next, restored)
	if restored:
		_spray_left = .65


## A plate takes any sauce the dish suits. A wrong one only makes the pig
## complain, at most once per COMPLAINT_GAP_MSEC however long the stream runs.
func _serve(world, plate: int, sauce: int) -> void:
	var menu := dishes(bits)
	if not fair.target_available(1) or menu.x < 0 or pig_fed(bits) or served_kinds(bits)[plate] >= 0:
		return
	if Order.accepts(menu[plate], sauce):
		_commit(world, bits | ((sauce + 1) << (PLATE_SHIFT + 2 * plate)))
		return
	var now := Time.get_ticks_msec()
	if now < _complain_at:
		return
	_complain_at = now + COMPLAINT_GAP_MSEC
	var count := (((bits >> COMPLAINT_SHIFT) & 3) + 1) & 3
	var next := (bits & ~((3 << COMPLAINT_SHIFT) | WRONG_PLATE)) | (count << COMPLAINT_SHIFT)
	_commit(world, next | (WRONG_PLATE if plate == 1 else 0))


func interact(world, index: int) -> void:
	match index:
		PIG_ACTION:
			if dishes(bits).x < 0 and not pig_fed(bits):
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				var menu := Order.pick(rng)
				_commit(world, bits | ((menu.x + 1) << MENU_SHIFT) | ((menu.y + 1) << (MENU_SHIFT + 4)))
		PEN_ACTION: _commit(world, bits | OPEN)
		BELL_ACTION: _commit(world, bits | BELL)
		7: _commit(world, bits | RADIO)


func advance(delta: float, world) -> void:
	if _active(1):
		for i in VALVE_COUNT:
			_oil_cooldown[i] = maxf(0., _oil_cooldown[i] - delta)
	if _spray_left > 0. and _active(1):
		_spray_left -= delta
		for x in Props.PUMP_X:
			_push(world, to_global(Vector3(x, 3.05, 116.2)), to_global(Props.DRAIN), 4.0)
	if _active(2) and bits & BELL and not bits & CLEAR:
		_herd_left -= delta
		if _herd_left <= 0.:
			_commit(world, bits | CLEAR)
	if not _active(4) or not bits & RADIO or not fair.target_available(fair.EXTRACTION):
		return
	var at: Vector3 = fair.points[fair.EXTRACTION]
	var defended := false
	var gathered := true
	for shooter in world._shooters.values():
		var player: MayoPlayer = shooter.player
		if player.state == MayoPlayer.State.DEAD:
			continue
		var gap := player.global_position.distance_to(at)
		if player.state == MayoPlayer.State.NORMAL and gap <= SIGNAL_RADIUS:
			defended = true
		if gap > 32.:
			gathered = false
	var next := bits & ~TRANSMITTING
	if defended:
		_signal_time = maxf(_signal_time, bars() * SECONDS_PER_BAR) + delta
		var count := mini(Props.SIGNAL_BARS, floori(_signal_time / SECONDS_PER_BAR))
		next = (next & ~BAR_MASK) | (count * BAR)
		if count < Props.SIGNAL_BARS:
			next |= TRANSMITTING
		_push(world, to_global(Props.CANNON), to_global(Props.LANDING), 5.5)
	if next != bits:
		_commit(world, next)
	if defended and gathered and bars() == Props.SIGNAL_BARS:
		world._stage_clear_emitted = true
		world.set_gameplay_input_enabled(false)
		world.stage_cleared.emit()


func _push(world, source: Vector3, end: Vector3, radius: float) -> void:
	for index in world._texas_encounters.active_enemies:
		var enemy: MayoEnemy = world._enemies[index]
		var at := enemy.global_position
		if not enemy.is_alive() or enemy.vanished:
			continue
		if Geometry3D.get_closest_point_to_segment(at, source, end).distance_squared_to(at) < radius * radius:
			enemy.take_shove(source)
