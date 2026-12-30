extends Node3D
## Only the host accepts hits and advances the timers. Late joiners receive
## all three districts and the stadium in one progress snapshot.
const L10n := preload("res://scripts/i18n/language.gd")
const Props := preload("res://scripts/texas_objective_props.gd")
const Waterworks := preload("res://scripts/texas_waterworks.gd")
const Herd := preload("res://scripts/texas_fair_livestock.gd")
const Order := preload("res://scripts/texas_pig_order.gd")
const Encounters := preload("res://scripts/texas_fair_encounters.gd")
const Chicks := preload("res://scripts/texas_chicks.gd")
const MissionAudio := preload("res://scripts/texas_mission_audio.gd")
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
# The chicken rep's request has its own word, `stock` (2026-12-29): a bit once
# the rep has been talked to, each chick's hiding spot (three bits) and where
# each chick is now (three bits: 0 at its spot, 1-4 following the player at
# that place in the sorted peer list, 5 back with the rep).
const TALKED := 1
const SPOT_SHIFT := 1
const CHICK_SHIFT := SPOT_SHIFT + 3 * Chicks.COUNT
const CHICK_HOME := 5
const STOCK_MASK := (1 << (CHICK_SHIFT + 3 * Chicks.COUNT)) - 1
const CALL_REACH := 2.6
# After the valves and ducks come five flags, two radio bits and two
# partial-coat bits per valve. Each plate needs four menu and two sauce bits.
const FIRST_PLATE := VALVE_COUNT + Props.DUCK_COUNT
const MENU_SHIFT := FIRST_PLATE + 5 + 2 + VALVE_COUNT * 2
const PLATE_SHIFT := MENU_SHIFT + Order.PLATES * 4
const COMPLAINT_SHIFT := PLATE_SHIFT + Order.PLATES * 2
const WRONG_PLATE := 1 << (COMPLAINT_SHIFT + 2)
const WHEEL_SHIFT := COMPLAINT_SHIFT + 3
const PIG_MASK := ((1 << WHEEL_SHIFT) - 1) & ~((1 << MENU_SHIFT) - 1)
# A 7+7 bit metre grid covers the entire water district. Three reserved
# codes mean absent, carried by the party and installed, respectively.
const WHEEL_MASK := 0x3fff << WHEEL_SHIFT
const STATE_MASK := WHEEL_MASK | ((1 << WHEEL_SHIFT) - 1)
const CARRIED := 1 << WHEEL_SHIFT
const INSTALLED := 2 << WHEEL_SHIFT
const DROP_ORIGIN := Vector3(-151., 1.17, 56.)
const DROP_CHANCE := .35
const GUARANTEE_AT := 3
const SOCKET := Waterworks.MISSING_WHEEL
const COMPLAINT_GAP_MSEC := 2600
const MISSION_COUNT := len(MISSION_STEPS)
const PENDING_MASK := 3 << MISSION_COUNT
const ORDER_OFFSET := MISSION_COUNT + 2
const SEARCH_BITS := 3
# Where the chicken rep's word sits in the snapshot: above the 15 order bits
# in x and above the lower steps in y. Both end at bit 30.
const STOCK_X_SHIFT := ORDER_OFFSET + COMPLAINT_SHIFT + 3 - MENU_SHIFT
const STOCK_Y_SHIFT := SEARCH_BITS + MENU_SHIFT
const SPOT_CODE_BITS := 5
const STOCK_X_CHICKS := 2
const SECONDS_PER_BAR := 3.0
const SIGNAL_RADIUS := 6.0
const HUB_SUPPLY := 6
const PEN_ACTION := 8
const BELL_ACTION := 9
const PIG_ACTION := 10
const CHICKEN_ACTION := 11
## Calling chick 0, 1 or 2.
const CHICK_ACTION := 12
const TAKE_WHEEL := CHICK_ACTION + Chicks.COUNT
const FIT_WHEEL := TAKE_WHEEL + 1
const PEN_AT := Vector3(-43, 1.55, 24.4)
const USE_REACH := 1.5
const BELL_AT := Vector3(-41.25, 2.3, 30)
const SAUCE_LAYER := 1 << 19
## Mission hordes (2026-12-29), from spots out of sight of the task. Each
## dish set down at the pig's trough draws a few monsters by its smell, from
## past the hall's north-west corner and from the yard south of the hall.
const ROLL := Encounters.MAPLE_ROLL
const BURGER := Encounters.R.BURGER
const CHILI := Encounters.R.CHILI
const PIG_SPOTS := [Vector2(-62, 40), Vector2(-53, 80)]
const PIG_PACK := [ROLL, BURGER, ROLL]
## The dinner bell is the stockyard's crescendo: while the cows walk in
## (Herd.HERD_SECONDS) four waves close on the plaza from both ends. West
## and east spots alternate, so every wave comes from both.
const BELL_SPOTS := [Vector2(-66, 33), Vector2(-10, 40), Vector2(-62, 40), Vector2(-9, 28),
	Vector2(-64, 30), Vector2(-14, 40)]
const BELL_WAVES := [
	[.5, [ROLL, BURGER, ROLL, BURGER]],
	[8., [ROLL, ROLL, BURGER, CHILI, ROLL]],
	[15.5, [BURGER, ROLL, BURGER, ROLL, ROLL]],
	[23., [ROLL, CHILI, BURGER, ROLL]],
]
## A chick called out of hiding peeps for joy, and two monsters hear it. They
## come from the two horde spots nearest the chick that are not right on top
## of it.
const CHICK_PACK := [ROLL, BURGER]
const CHICK_SPOTS := [Vector2(-62, 40), Vector2(-53, 80), Vector2(-66, 33), Vector2(-10, 40),
	Vector2(-9, 28), Vector2(-14, 40), Vector2(-28, 73), Vector2(-12, 62), Vector2(-30, 46)]
const CHICK_PACK_GAP := 14.
const ISSUES := [
	"적을 처치해 빠진 밸브를 찾아 끼우세요.\n파란 관을 따라 밸브에 마요네즈를 뿌리세요.",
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
var stock := 0
var fair
var targets: Array[StaticBody3D] = []
var _props: Props
var _audio: MissionAudio
var _order: Order
var _chicks: Chicks
## The peer each chick follows, as decoded when the state was applied. The
## host re-encodes a chick whose player left or moved in the peer list.
var _follow_peers := PackedInt32Array([0, 0, 0])
var _old_stock := 0
var _herd_left := 0.0
var _waves_sent := 0
var _signal_time := 0.0
var _spray_left := 0.0
var _complain_at := 0
var _oil_cooldown := PackedFloat32Array()
## When the second course is set down (msec), while the pig eats the first.
var _course_at := 0
var _world: WeakRef
var _misses := 0
var _loot_rng := RandomNumberGenerator.new()


func setup(stage: Node3D, works: Waterworks) -> void:
	name = "MissionMechanisms"
	fair = stage
	_props = Props.new()
	add_child(_props)
	_props.build(works)
	_audio = MissionAudio.new()
	add_child(_audio)
	_audio.setup(_host_world(), _props._works, works, Props.DRAIN)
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
	_chicks = Chicks.new()
	add_child(_chicks)
	_chicks.build()
	_chicks.world = fair.get_parent()
	refresh()


func build_dialogue(layer: CanvasLayer) -> void:
	_order.build_dialogue(layer)


func dialogue_top() -> float:
	return _order.dialogue_top() if is_instance_valid(_order) else INF


## The order and chicken rep already share x and y with the other missions.
## Keep their layout intact and store the spare valve's 14-bit code in z.
static func snapshot(reported: int, pending: int, searched: int, steps: int, chicks := 0) -> Vector3i:
	var reports := reported | ((pending + 1) << MISSION_COUNT)
	var order := (steps & PIG_MASK) >> MENU_SHIFT
	var word := pack_stock(chicks)
	var low := steps & ((1 << MENU_SHIFT) - 1)
	return Vector3i(reports | (order << ORDER_OFFSET) | (word.x << STOCK_X_SHIFT),
		searched | (low << SEARCH_BITS) | (word.y << STOCK_Y_SHIFT), (steps & WHEEL_MASK) >> WHEEL_SHIFT)


static func unpack_steps(reports: int, loot: int, wheel: int) -> int:
	return ((wheel << WHEEL_SHIFT) & WHEEL_MASK) | (((reports >> ORDER_OFFSET) << MENU_SHIFT) & PIG_MASK) \
		| ((loot >> SEARCH_BITS) & ((1 << MENU_SHIFT) - 1))


## The rep's word on the wire (2026-12-29). x keeps 11 bits above the order:
## five for the hiding spots (0 before the rep is asked, then one plus each
## chick's place inside its SPOTS group, read as mixed-radix digits) and three
## for each of the first two chicks. The third chick rides above the steps in y.
static func pack_stock(value: int) -> Vector2i:
	var word := Vector2i.ZERO
	if value & TALKED:
		var code := 0
		var radix := 1
		var first := 0
		for chick in Chicks.COUNT:
			var size: int = Chicks.SPOTS[chick].size()
			code += (chick_spot(value, chick) - first) * radix
			radix *= size
			first += size
		word.x = code + 1
	for chick in Chicks.COUNT:
		if chick < STOCK_X_CHICKS:
			word.x |= chick_state(value, chick) << (SPOT_CODE_BITS + 3 * chick)
		else:
			word.y |= chick_state(value, chick) << (3 * (chick - STOCK_X_CHICKS))
	return word


static func unpack_stock(reports: int, loot: int) -> int:
	var x := reports >> STOCK_X_SHIFT
	var y := loot >> STOCK_Y_SHIFT
	var value := 0
	var code := (x & ((1 << SPOT_CODE_BITS) - 1)) - 1
	if code >= 0:
		value |= TALKED
		var first := 0
		for chick in Chicks.COUNT:
			var size: int = Chicks.SPOTS[chick].size()
			value |= (first + code % size) << (SPOT_SHIFT + 3 * chick)
			code /= size
			first += size
	for chick in Chicks.COUNT:
		var state := (x >> (SPOT_CODE_BITS + 3 * chick)) if chick < STOCK_X_CHICKS \
			else (y >> (3 * (chick - STOCK_X_CHICKS)))
		value = with_chick(value, chick, state & 7)
	return value


static func fitted(progress: int) -> bool:
	return (progress & WHEEL_MASK) == INSTALLED or (progress & (1 << SOCKET)) != 0


static func drop_position(progress: int) -> Vector3:
	var cell := ((progress & WHEEL_MASK) >> WHEEL_SHIFT) - 3
	if cell < 0 or fitted(progress):
		return Vector3.INF
	return DROP_ORIGIN + Vector3(cell & 127, 0., cell >> 7)


func _drop_cell(at: Vector3) -> int:
	var local := to_local(at) - DROP_ORIGIN
	var x := clampi(roundi(local.x), 0, 127)
	var z := clampi(roundi(local.z), 0, 126)
	return (3 + x + (z << 7)) << WHEEL_SHIFT


func _safe_drop(at: Vector3) -> int:
	# An airborne kill can be above a booth or a tank. Try the nearest
	# open metre, then the aisle directly in front of the empty socket.
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = .48
	query.shape = shape
	query.collision_mask = 1 | Props.GUARD.GUARD_MASK
	for offset: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD,
			Vector3(2, 0, 1), Vector3(-2, 0, -1), Vector3(1, 0, -2), Vector3(-1, 0, 2)]:
		var code := _drop_cell(at + offset)
		var p := to_global(drop_position(code))
		query.transform = Transform3D(Basis.IDENTITY, p)
		if fair.SECTORS.at_position(to_local(p)) != 1 or not space.intersect_shape(query, 1).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 8., p - Vector3.UP * 2., 1)
		var hit := space.intersect_ray(down)
		if not hit.is_empty() and hit.position.y < p.y - .42 and hit.normal.y > .7:
			return code
	return _drop_cell(targets[SOCKET].global_position + targets[SOCKET].global_basis.z * 3.)


func enemy_defeated(world, at: Vector3) -> void:
	if not world._is_authority() or not fair.target_available(0) or bits & WHEEL_MASK or fitted(bits):
		return
	_misses += 1
	if _misses < GUARANTEE_AT and _loot_rng.randf() >= DROP_CHANCE:
		return
	_misses = 0
	_commit(world, bits | _safe_drop(at))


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


static func chick_state(value: int, chick: int) -> int:
	return (value >> (CHICK_SHIFT + 3 * chick)) & 7


static func chick_spot(value: int, chick: int) -> int:
	return (value >> (SPOT_SHIFT + 3 * chick)) & 7


static func with_chick(value: int, chick: int, state: int) -> int:
	var shift := CHICK_SHIFT + 3 * chick
	return (value & ~(7 << shift)) | (state << shift)


static func chicks_home(value: int) -> int:
	var count := 0
	for chick in Chicks.COUNT:
		count += int(chick_state(value, chick) == CHICK_HOME)
	return count


## All three chicks are back with the rep. An open pen or a later step also
## counts, as for the pig.
static func chicken_done(progress: int, value: int) -> bool:
	return chicks_home(value) == Chicks.COUNT or (progress & (OPEN | BELL | CLEAR)) != 0


## The cow chair ends the sit-in once the pig and the hen are both happy.
static func cows_listen(progress: int, value: int) -> bool:
	return pig_fed(progress) and chicken_done(progress, value)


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
				and not pig_fed(bits) and not _done(1) and course_open(i - FIRST_PLATE)
		else:
			var mission := 0 if i < VALVE_COUNT else 2
			live = _active(mission + 1) and (bits & (1 << i)) == 0 and not _done(mission)
			if i == SOCKET and not fitted(bits):
				live = false
		targets[i].collision_layer = SAUCE_LAYER if live else 0
	_order.visible = _active(2)
	_chicks.visible = _active(2)
	var spots := PackedInt32Array()
	var states := PackedInt32Array()
	for chick in Chicks.COUNT:
		spots.append(chick_spot(stock, chick))
		states.append(CHICK_HOME if chicken_done(bits, stock) else chick_state(stock, chick))
	_chicks.display((stock & TALKED) != 0 or chicken_done(bits, stock), spots, states, _follow_peers,
		CHICK_HOME, instant)
	var menu := dishes(bits)
	if not course_open(1):
		menu.y = -1
	_order.display(menu, served_kinds(bits), instant)
	var fed := (bits & BELL) != 0 or _done(1)
	if instant and fed and is_instance_valid(fair._livestock):
		fair._livestock.feed_cows(true)
	var water := VALVES if _done(0) else bits
	_props._works.show_spare(fitted(water), drop_position(water), instant, (water & WHEEL_MASK) == CARRIED)
	var levels := PackedInt32Array()
	for i in VALVE_COUNT:
		levels.append(valve_level(water, i))
	var sector: int = fair.active_sector if fair.stream_sectors else -1
	_props.display(sector,
		levels, (bits & OPEN) != 0 or fed,
		fed, _done(1), (DUCKS if _done(2) else bits & DUCKS) >> VALVE_COUNT,
		_done(2), (bits & TRANSMITTING) != 0, bars(), instant)
	_audio.sync(sector, water & VALVES)


## One course at a time: the second plate is open once the first is eaten.
func course_open(plate: int) -> bool:
	return plate == 0 or (served_kinds(bits)[0] >= 0 and _course_at == 0)


## Before `apply`: the chicken rep's word from the same snapshot.
func apply_stock(value: int) -> void:
	_old_stock = stock
	stock = value & STOCK_MASK
	var peers := _peers(_host_world())
	for chick in Chicks.COUNT:
		var state := chick_state(stock, chick)
		_follow_peers[chick] = peers[state - 1] if state >= 1 and state <= 4 and state <= peers.size() else 0


func apply(value: int, reports_changed := false) -> void:
	var old := bits
	bits = value & STATE_MASK
	if bits == 0:
		_misses = 0
	if old & PIG_MASK and not bits & PIG_MASK:
		_complain_at = 0
		_order.silence()
	var first := served_kinds(bits)[0]
	if first < 0 or served_kinds(bits)[1] >= 0:
		_course_at = 0
	elif served_kinds(old)[0] < 0:
		_course_at = Time.get_ticks_msec() + Order.NEXT_COURSE_MSEC
	if not bits & RADIO:
		_signal_time = 0.
	if not bits & (VALVES | OIL_MASK):
		_oil_cooldown.fill(0.)
	if (bits & VALVES) != VALVES:
		_spray_left = 0.
	if not bits & BELL:
		_herd_left = 0.
		_waves_sent = 0
		if old & BELL and is_instance_valid(fair._livestock):
			fair._livestock.reset_cows()
	elif bits & CLEAR:
		_herd_left = 0.
	elif not old & BELL:
		_herd_left = Herd.HERD_SECONDS
		_waves_sent = 0
		if is_instance_valid(fair._livestock):
			fair._livestock.feed_cows(false)
	# A debug report can skip straight over the animated steps or undo them.
	refresh(reports_changed or (bits & CLEAR and not old & BELL))


func play_change(world, previous: int, previous_pending := -1, restoring := false) -> void:
	_world = weakref(world)
	var was_stock := _old_stock
	if previous != bits and _active(2):
		_announce(world, previous)
	if _old_stock != stock and _active(2):
		_announce_chicks(world, _old_stock)
		_old_stock = stock
	# A joining player still gets the livestock summary and running water,
	# but none of the previous repairs, starts or awards.
	if world.muted or restoring:
		return
	# Starting the generator or collecting the radio only changes the
	# pending report. The final valve also sets it, in the same update.
	var pending: int = fair.pending_mission
	var completed := pending >= 0 and previous_pending != pending and _active(pending + 1)
	var added := bits & ~previous
	if _active(1) and added & VALVES:
		for i in VALVE_COUNT:
			if added & (1 << i):
				_audio.open_valve(targets[i].global_position, i, completed)
				break
	elif completed:
		if pending == 1:
			_audio.start_generator(fair.points[1])
		else:
			_audio.confirm()
	elif _active(2) and ((served_count(previous) < Order.PLATES and served_count(bits) == Order.PLATES) \
			or (chicks_home(was_stock) < Chicks.COUNT and chicks_home(stock) == Chicks.COUNT)):
		_audio.confirm(true)
	if _active(1) and (bits & WHEEL_MASK) == INSTALLED and (previous & WHEEL_MASK) == CARRIED:
		_audio.seated(action_point(FIT_WHEEL))
	if _active(2) and added & OPEN:
		world._play_combat_warning(action_point(PEN_ACTION), 168., .5, PEN_SOUND)
	if _active(2) and added & BELL and not added & CLEAR:
		world._play_combat_warning(action_point(BELL_ACTION), 220., 1., _cowbell())
	if _active(3) and added & DUCKS:
		var won := (bits & DUCKS) == DUCKS
		world._play_combat_warning(fair.points[2], 235., .6, PRIZE_SOUND if won else DUCK_SOUND)
	if _active(4) and bars() > (previous & BAR_MASK) / BAR:
		if bars() == Props.SIGNAL_BARS:
			_audio.confirm()
			return
		world._play_combat_warning(fair.points[fair.EXTRACTION], 220., .18,
			world._placeholder_tone(520. + bars() * 130., .18))


func _process(_delta: float) -> void:
	if _course_at == 0 or Time.get_ticks_msec() < _course_at:
		return
	_course_at = 0
	refresh(false)
	var world = _world.get_ref() if _world != null else null
	if _active(2) and not pig_fed(bits) and is_instance_valid(_order):
		_order.next_course(dishes(bits).y, world)
		if world != null and world.has_method("_is_authority") and world._is_authority():
			_summon(world, PIG_SPOTS, PIG_PACK, 1.)
	if world != null and world.has_method("_update_stage_objective"):
		world._update_stage_objective()


func _announce(world, previous: int) -> void:
	var menu := dishes(bits)
	if menu.x < 0:
		return
	var count := (bits >> COMPLAINT_SHIFT) & 3
	var complaint := count if count != (previous >> COMPLAINT_SHIFT) & 3 else -1
	_order.announce(menu, served_kinds(previous), served_kinds(bits), dishes(previous).x < 0,
		complaint, 1 if bits & WRONG_PLATE else 0, world, chicken_done(bits, stock))


func _announce_chicks(world, previous: int) -> void:
	if not is_instance_valid(_order):
		return
	if stock & TALKED and not previous & TALKED:
		_order.chicken_request()
	var home := chicks_home(stock)
	if home > chicks_home(previous):
		_order.chick_home(Chicks.COUNT - home, pig_fed(bits))


## After every district move. The cow chair calls out the strike to a party
## that has not fed the pig yet; stale captions from the last district stop.
func arrived() -> void:
	if not is_instance_valid(_order):
		return
	_order.silence()
	if _active(2) and fair.target_available(1) and not pig_fed(bits) and dishes(bits).x < 0 \
			and not stock & TALKED and not chicken_done(bits, stock):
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
		TAKE_WHEEL:
			return to_global(drop_position(bits))
		FIT_WHEEL:
			return targets[SOCKET].global_position + targets[SOCKET].global_basis.z * .33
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
		CHICKEN_ACTION:
			# The yard fence is open between its posts below the top rail.
			return to_global(Chicks.REP_HEAD)
		CHICK_ACTION, CHICK_ACTION + 1, CHICK_ACTION + 2:
			return call_point(index - CHICK_ACTION) + Vector3.UP * .25
		PIG_ACTION:
			# On the line to the pig's head, where it meets the rail's aisle face.
			var local := to_local(at) if at.is_finite() else Vector3.INF
			if not at.is_finite() or local.x <= Order.SIGHT_X:
				return to_global(Order.HEAD)
			return to_global(local.lerp(Order.HEAD, (local.x - Order.SIGHT_X) / (local.x - Order.HEAD.x)))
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
	var reach := USE_REACH
	if index == PIG_ACTION:
		gap = at - to_global(Order.HEAD)
		reach = Order.TALK_REACH
	elif index == CHICKEN_ACTION:
		gap = at - to_global(Chicks.REP_HEAD)
		reach = Order.TALK_REACH
	elif index >= CHICK_ACTION and index < CHICK_ACTION + Chicks.COUNT:
		gap = at - call_point(index - CHICK_ACTION)
		reach = CALL_REACH
	elif index in [FIT_WHEEL, TAKE_WHEEL]:
		reach = 2.15
	if index == HUB_SUPPLY:
		# The stacked tins are behind the counter. Measure reach from its front.
		const Hall := preload("res://scripts/texas_fair_refuge.gd")
		gap.z = at.z - global_position.z - Hall.SERVING_EDGE
		if gap.z < 0.:
			return false
		gap.x = maxf(0., absf(gap.x) - 1.)
	return absf(at.y - global_position.y - MayoPlayer.CAPSULE_HEIGHT * .5) <= 1.0 \
		and gap.x * gap.x + gap.z * gap.z <= reach * reach


func near_action(at: Vector3) -> int:
	if fair.target_available(0) and not fitted(bits):
		if (bits & WHEEL_MASK) == CARRIED and in_reach(FIT_WHEEL, at):
			return FIT_WHEEL
		if drop_position(bits).is_finite() and in_reach(TAKE_WHEEL, at):
			return TAKE_WHEEL
	if not fair.target_available(1) or bits & BELL:
		return -1
	if cows_listen(bits, stock):
		var index := BELL_ACTION if bits & OPEN else PEN_ACTION
		return index if in_reach(index, at) else -1
	# The pig and the hen, in either order.
	if not pig_fed(bits) and dishes(bits).x < 0 and in_reach(PIG_ACTION, at):
		return PIG_ACTION
	if chicken_done(bits, stock):
		return -1
	if not stock & TALKED:
		return CHICKEN_ACTION if in_reach(CHICKEN_ACTION, at) else -1
	var nearest := -1
	var gap := INF
	for chick in Chicks.COUNT:
		var point := call_point(chick)
		if point.is_finite() and in_reach(CHICK_ACTION + chick, at) and at.distance_squared_to(point) < gap:
			nearest = CHICK_ACTION + chick
			gap = at.distance_squared_to(point)
	return nearest


## Where a chick can be called from: its hiding spot, or beside the player it
## followed while that player is down or gone. INF while it follows a player
## who is up, or is home.
func call_point(chick: int) -> Vector3:
	if not stock & TALKED or chicken_done(bits, stock):
		return Vector3.INF
	var state := chick_state(stock, chick)
	if state == 0:
		return to_global(Chicks.spot(chick_spot(stock, chick)))
	if state > 4:
		return Vector3.INF
	var player := _peer_player(_follow_peers[chick])
	if player == null:
		return to_global(_chicks.chick_position(chick)) if is_instance_valid(_chicks) else Vector3.INF
	if player.state == MayoPlayer.State.NORMAL:
		return Vector3.INF
	return player.global_position - Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5


## Where to look to talk to an animal or call a chick, INF for the rest.
func look_point(index: int) -> Vector3:
	match index:
		PIG_ACTION:
			return to_global(Order.HEAD)
		CHICKEN_ACTION:
			return to_global(Chicks.REP_HEAD)
	if index >= CHICK_ACTION and index < CHICK_ACTION + Chicks.COUNT:
		return action_point(index)
	return Vector3.INF


func prompt(index: int) -> String:
	if index in [TAKE_WHEEL, FIT_WHEEL]:
		return fair._interact_text("[E]  %s") % L10n.t("밸브 줍기" if index == TAKE_WHEEL else "밸브 끼우기")
	if index == PIG_ACTION:
		return fair._interact_text("[E]  %s") % L10n.t("돼지 대표에게 말 걸기")
	if index == CHICKEN_ACTION:
		return fair._interact_text("[E]  %s") % L10n.t("닭 대표에게 말 걸기")
	if index >= CHICK_ACTION and index < CHICK_ACTION + Chicks.COUNT:
		return fair._interact_text("[E]  %s") % L10n.t("병아리 부르기")
	return fair._interact_text("[E]  %s") % L10n.t("소 우리 문 열기" if index == PEN_ACTION else "여물 종 울리기")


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
	if sector == 2 and _course_at != 0 and _active(2) and not _anyone_followed():
		return L10n.t("돼지 대표가 먹는 중입니다")
	return briefing(sector, bits, false, -1, stock).hint


func _anyone_followed() -> bool:
	for chick in Chicks.COUNT:
		var state := chick_state(stock, chick)
		if state >= 1 and state <= 4:
			return true
	return false


## Build the card and the current HUD instruction from the same snapshot.
## A report can arrive without individual target bits on a late join.
## `value` is the chicken rep's word, `nearby` the valve a local player faces.
static func briefing(sector: int, progress: int, complete := false, nearby := -1, value := 0) -> Briefing:
	var card := Briefing.new()
	match sector:
		1:
			var valves := VALVES if complete else progress & VALVES
			var missing := not complete and not fitted(progress)
			var carried := (progress & WHEEL_MASK) == CARRIED
			var dropped := drop_position(progress).is_finite()
			var most_oil := -1
			for index in VALVE_COUNT:
				var done := (valves & (1 << index)) != 0
				var level := Waterworks.COATS if done else valve_level(progress, index)
				if index == SOCKET and missing:
					card.add(L10n.t("물벼락 양동이 · 밸브 장착") if carried else L10n.t("물벼락 양동이 · 밸브 없음"))
					card.coats.append(-1)
					continue
				card.add(valve_caption(index, level), done)
				card.coats.append(level)
				if not done and level > most_oil:
					card.station = index
					most_oil = level
			# Focus is local. Two players can be repairing different valves.
			if card.station >= 0 and nearby >= 0 and nearby < VALVE_COUNT:
				card.station = nearby
			if missing and (nearby == SOCKET or (nearby < 0 and (carried or dropped or most_oil <= 0))):
				card.station = SOCKET
			if card.station >= 0:
				var tip := L10n.t("녹슨 밸브에 마요네즈 뿌리기  %d/%d") % [_hits(valves), VALVE_COUNT]
				if missing and card.station == SOCKET:
					var task := L10n.t("급수장 적을 처치해 밸브 찾기")
					if dropped:
						task = L10n.t("노란 표시에서 밸브 줍기")
					elif carried:
						task = L10n.t("빈 축에 밸브 끼우기")
					tip = L10n.t("%s  %d/%d") % [task, _hits(valves), VALVE_COUNT]
				card.hint = card.lines[card.station] + "\n" + tip
		2:
			var fed := complete or pig_fed(progress)
			var hens := complete or chicken_done(progress, value)
			var plates := Order.PLATES if fed else served_count(progress)
			var home := Chicks.COUNT if hens else chicks_home(value)
			# The pig and the hen in either order, then the cows. The HUD
			# keeps the pen and the bell as separate steps.
			card.add(L10n.t("돼지 대표 주문 들어주기  %d/%d") % [plates, Order.PLATES], fed)
			card.add(L10n.t("닭 대표의 병아리 찾아 주기  %d/%d") % [home, Chicks.COUNT], hens)
			card.add(L10n.t("소 우리 문 열고 여물 종 울리기"), complete or (progress & BELL) != 0)
			card.add(L10n.t("소들이 비키면 발전기 가동"), complete)
			if not complete and not progress & CLEAR:
				var menu := dishes(progress)
				var pig := ""
				if not fed and menu.x < 0:
					pig = L10n.t("서쪽 돼지 우리에서 돼지 대표에게 말 걸기")
				elif not fed:
					var waiting := 0 if served_kinds(progress)[0] < 0 else 1
					pig = L10n.t("%s에 어울리는 소스 뿌리기  %d/%d") \
						% [Order.dish_name(menu[waiting]), plates, Order.PLATES]
				var hen := ""
				var led := false
				for chick in Chicks.COUNT:
					var state := chick_state(value, chick)
					led = led or (state >= 1 and state <= 4)
				if not hens and not value & TALKED:
					hen = L10n.t("광장 옆 닭장에서 닭 대표에게 말 걸기")
				elif not hens:
					hen = L10n.t("병아리를 닭 대표에게 데려가기  %d/%d" if led else "삐약 소리를 따라 병아리 찾기  %d/%d") \
						% [home, Chicks.COUNT]
				if fed and hens:
					if card.finished[2]:
						card.hint = L10n.t("소들이 여물통에 들어갈 때까지 버티기")
					else:
						card.hint = L10n.t("여물 종 울리기" if progress & OPEN else "소 우리 문 열기")
				elif hens:
					card.hint = pig
				elif fed:
					card.hint = hen
				elif led or (value & TALKED and menu.x < 0):
					card.hint = hen
				elif menu.x >= 0:
					card.hint = pig
				else:
					card.hint = L10n.t("돼지 대표와 닭 대표의 요구 들어주기")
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
	world._commit_fair_state(snapshot(fair.missions, pending, fair.searched, next, stock))


func _commit_stock(world, next: int) -> void:
	world._commit_fair_state(snapshot(fair.missions, fair.pending_mission, fair.searched, bits, next))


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
		if index == SOCKET and not fitted(bits):
			return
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
	if not course_open(plate):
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


func interact(world, index: int, peer := 0) -> void:
	if index == CHICKEN_ACTION and not stock & TALKED and not chicken_done(bits, stock):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var next := stock | TALKED
		var spots := Chicks.pick(rng)
		for chick in Chicks.COUNT:
			next |= spots[chick] << (SPOT_SHIFT + 3 * chick)
		_commit_stock(world, next)
		return
	if index >= CHICK_ACTION and index < CHICK_ACTION + Chicks.COUNT:
		var chick := index - CHICK_ACTION
		var slot := _peers(world).find(peer)
		if slot < 0 or slot > 3 or not call_point(chick).is_finite():
			return
		var found := chick_state(stock, chick) == 0
		_commit_stock(world, with_chick(stock, chick, slot + 1))
		if found:
			_summon(world, _spots_near(Chicks.spot(chick_spot(stock, chick)), CHICK_SPOTS, CHICK_PACK_GAP),
				CHICK_PACK, 1.2)
		return
	match index:
		TAKE_WHEEL:
			if drop_position(bits).is_finite() and fair.target_available(0):
				_commit(world, (bits & ~WHEEL_MASK) | CARRIED)
		FIT_WHEEL:
			if (bits & WHEEL_MASK) == CARRIED and fair.target_available(0):
				_commit(world, (bits & ~WHEEL_MASK) | INSTALLED)
		PIG_ACTION:
			if dishes(bits).x < 0 and not pig_fed(bits):
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				var menu := Order.pick(rng)
				_commit(world, bits | ((menu.x + 1) << MENU_SHIFT) | ((menu.y + 1) << (MENU_SHIFT + 4)))
				_summon(world, PIG_SPOTS, PIG_PACK, 2.5)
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
	if _active(2) and stock & TALKED and not chicken_done(bits, stock):
		_lead_chicks(world)
	if _active(2) and bits & BELL and not bits & CLEAR:
		_herd_left -= delta
		var since := Herd.HERD_SECONDS - _herd_left
		while _waves_sent < BELL_WAVES.size() and since >= float(BELL_WAVES[_waves_sent][0]):
			# Each wave starts from the next pair of spots.
			var lead := _waves_sent % (BELL_SPOTS.size() / 2) * 2
			var spots := BELL_SPOTS.slice(lead) + BELL_SPOTS.slice(0, lead)
			_summon(world, spots, BELL_WAVES[_waves_sent][1], 0., .55)
			_waves_sent += 1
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


## Host: re-encode a chick whose player moved in the peer list, send one
## whose player left back to its spot, and bring home every chick whose
## player is up and at the fence in front of the rep.
func _lead_chicks(world) -> void:
	var peers := _peers(world)
	var fence := to_global(Chicks.FENCE_POINT)
	var next := stock
	for chick in Chicks.COUNT:
		var state := chick_state(stock, chick)
		if state < 1 or state > 4:
			continue
		var slot := peers.find(_follow_peers[chick])
		if slot < 0 or slot > 3:
			next = with_chick(next, chick, 0)
			continue
		var player: MayoPlayer = world._shooters[peers[slot]].player
		var gap := Vector2(player.global_position.x - fence.x, player.global_position.z - fence.z)
		if player.state == MayoPlayer.State.NORMAL and gap.length() <= Chicks.DELIVER_REACH:
			next = with_chick(next, chick, CHICK_HOME)
		elif slot + 1 != state:
			next = with_chick(next, chick, slot + 1)
	if next != stock:
		_commit_stock(world, next)


## The horde spots nearest a point, skipping those closer than `gap`.
static func _spots_near(at: Vector3, spots: Array, gap: float) -> Array:
	var ranked := []
	for spot: Vector2 in spots:
		var distance := Vector2(at.x, at.z).distance_to(spot)
		if distance >= gap:
			ranked.append([distance, spot])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return ranked.slice(0, 2).map(func(entry: Array) -> Vector2: return entry[1])


## Every player's peer id in one order all peers agree on.
static func _peers(world) -> PackedInt32Array:
	var peers := PackedInt32Array()
	if world == null or not "_shooters" in world:
		return peers
	for peer: int in world._shooters.keys():
		peers.append(peer)
	peers.sort()
	return peers


func _host_world():
	var world = _world.get_ref() if _world != null else null
	if world == null and fair != null:
		world = fair.get_parent()
	return world if world != null and "_shooters" in world else null


func _peer_player(peer: int) -> MayoPlayer:
	var world = _host_world()
	if world == null or peer == 0:
		return null
	var shooter = world._shooters.get(peer)
	return shooter.player if shooter != null and is_instance_valid(shooter.player) else null


func _summon(world, spots: Array, roles: Array, wait: float, gap := .6) -> void:
	if world != null and "_texas_encounters" in world and is_instance_valid(world._texas_encounters):
		world._texas_encounters.summon(spots, roles, wait, gap)


func _push(world, source: Vector3, end: Vector3, radius: float) -> void:
	for index in world._texas_encounters.active_enemies:
		var enemy: MayoEnemy = world._enemies[index]
		var at := enemy.global_position
		if not enemy.is_alive() or enemy.vanished:
			continue
		if Geometry3D.get_closest_point_to_segment(at, source, end).distance_squared_to(at) < radius * radius:
			enemy.take_shove(source)
