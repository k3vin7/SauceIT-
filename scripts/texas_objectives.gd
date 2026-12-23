extends Node3D
## Only the host accepts hits and advances the timers. The high bits of the
## existing search-mask snapshot also carry these steps to late joiners.
const L10n := preload("res://scripts/i18n/language.gd")
const Props := preload("res://scripts/texas_objective_props.gd")
const Herd := preload("res://scripts/texas_fair_livestock.gd")
const VALVE_SOUND := preload("res://assets/audio/combat/hose_open.wav")
const PEN_SOUND := preload("res://assets/audio/slot/lever.wav")
const DUCK_SOUND := preload("res://assets/audio/combat/spawn_pop.wav")
const PRIZE_SOUND := preload("res://assets/audio/slot/win_small.wav")
const VALVES := 0b11
const DUCKS := 0b11100
const OPEN := 1 << 5
const BELL := 1 << 6
const CLEAR := 1 << 7
const RADIO := 1 << 8
const TRANSMITTING := 1 << 9
const BAR := 1 << 10
const SECONDS_PER_BAR := 3.0
const SIGNAL_RADIUS := 6.0
const PEN_ACTION := 8
const BELL_ACTION := 9
const PEN_AT := Vector3(-43, 1.55, 24.4)
const USE_REACH := 1.5
const BELL_AT := Vector3(-41.25, 2.3, 30)
const SAUCE_LAYER := 1 << 19

var bits := 0
var fair
var targets: Array[StaticBody3D] = []
var _props: Props
var _herd_left := 0.0
var _signal_time := 0.0
var _spray_left := 0.0


func setup(stage: Node3D) -> void:
	name = "MissionMechanisms"
	fair = stage
	_props = Props.new()
	add_child(_props)
	_props.build()
	for x: float in [-109., -95.]:
		_target(Vector3(x, 1.77, 119), Vector3(2.12, 2.12, .56))
	for i in 3:
		_target(Vector3(104 + (i - 1) * 3.72, 2.48, 111.72), Vector3(2.16, 2.14, 1.66))
	refresh()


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


func refresh(instant := true) -> void:
	if not is_instance_valid(_props):
		return
	for i in targets.size():
		var live := _active(1 if i < 2 else 3) and (bits & (1 << i)) == 0 and not _done(0 if i < 2 else 2)
		targets[i].collision_layer = SAUCE_LAYER if live else 0
	var fed := (bits & BELL) != 0 or _done(1)
	if instant and fed and is_instance_valid(fair._livestock):
		fair._livestock.feed_cows(true)
	_props.display(fair.active_sector if fair.stream_sectors else -1,
		bits & VALVES if not _done(0) else VALVES, (bits & OPEN) != 0 or fed,
		fed, _done(1), (bits & DUCKS) >> 2 if not _done(2) else 7,
		_done(2), (bits & TRANSMITTING) != 0, bars(), instant)


func apply(value: int) -> void:
	var old := bits
	bits = value & (4 * BAR - 1)
	if not bits & RADIO:
		_signal_time = 0.
	if not bits & BELL:
		_herd_left = 0.
	elif not old & BELL:
		_herd_left = Herd.FEED_SECONDS
		if is_instance_valid(fair._livestock):
			fair._livestock.feed_cows((bits & CLEAR) != 0)
	refresh(false)


func play_change(world, previous: int) -> void:
	if world.muted or previous == bits:
		return
	var added := bits & ~previous
	if _active(1) and added & VALVES:
		var index := 0 if added & 1 else 1
		world._play_combat_warning(targets[index].global_position, 220., .6, VALVE_SOUND)
	if _active(2) and added & OPEN:
		world._play_combat_warning(action_point(PEN_ACTION), 168., .5, PEN_SOUND)
	if _active(2) and added & BELL and not added & CLEAR:
		world._play_combat_warning(action_point(BELL_ACTION), 220., 1., _cowbell())
	if _active(3) and added & DUCKS:
		var won := (bits & DUCKS) == DUCKS
		world._play_combat_warning(fair.points[2], 235., .6, PRIZE_SOUND if won else DUCK_SOUND)
	if _active(4) and bars() > previous / BAR:
		world._play_combat_warning(fair.points[fair.EXTRACTION], 220., .18,
			world._placeholder_tone(520. + bars() * 130., .18))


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
	return bits / BAR


func can_use(index: int) -> bool:
	match index:
		0: return false # The second aligned nozzle starts the pump.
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
		6:
			point = fair.points[index]
			const TOP := preload("res://scripts/texas_fair_refuge.gd").REPORT_TOP
			half = Vector2(TOP.x, TOP.z) * .5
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
	return absf(at.y - global_position.y - MayoPlayer.CAPSULE_HEIGHT * .5) <= 1.0 \
		and gap.x * gap.x + gap.z * gap.z <= USE_REACH * USE_REACH


func near_action(at: Vector3) -> int:
	if not fair.target_available(1) or bits & BELL:
		return -1
	var index := BELL_ACTION if bits & OPEN else PEN_ACTION
	return index if in_reach(index, at) else -1


func prompt(index: int) -> String:
	return fair._interact_text("[E]  %s") % L10n.t("우리 문 열기" if index == PEN_ACTION else "여물 종 울리기")


func hint() -> String:
	if not is_instance_valid(fair) or not fair.stream_sectors or fair.pending_mission >= 0:
		return ""
	var task := ""
	match fair.active_sector:
		1:
			if not _done(0):
				task = L10n.t("빨간 밸브에 소스 쏘기  %d/2") % _hits(0, 2)
		2:
			if not _done(1) and not bits & CLEAR:
				task = L10n.t("우리 문 열기")
				if bits & OPEN:
					task = L10n.t("여물 종 울리기")
				if bits & BELL:
					task = L10n.t("소들이 이동 중입니다")
		3:
			if not _done(2) and not can_use(2):
				task = L10n.t("소스로 오리 맞히기  %d/3") % _hits(2, 5)
		4:
			if bits & RADIO:
				if bars() == 3:
					task = L10n.t("송신기 주변에 전원 집결")
				else:
					task = L10n.t("송신기 곁에서 신호 보내기  %d/3") % bars()
	if task.is_empty():
		return ""
	return L10n.t(fair.SECTORS.NAMES[fair.active_sector]) + "\n" + task


func _hits(start: int, end: int) -> int:
	var count := 0
	for i in range(start, end):
		count += (bits >> i) & 1
	return count


func _commit(world, next: int, water_complete := false) -> void:
	var state: Vector2i = fair.progress_state()
	state.y = fair.searched | (next << 3)
	if water_complete:
		state.x = fair.missions | (1 << fair.MISSION_COUNT)
	world._commit_fair_state(state)


func hit(world, body: Node) -> void:
	var index := int(body.get_meta(&"fair_target"))
	if index < 0 or index >= targets.size() or targets[index] != body or bits & (1 << index):
		return
	if not fair.target_available(0 if index < 2 else 2):
		return
	var next := bits | (1 << index)
	_commit(world, next, index < 2 and (next & VALVES) == VALVES)
	if index < 2:
		_spray_left = .65


func interact(world, index: int) -> void:
	match index:
		PEN_ACTION: _commit(world, bits | OPEN)
		BELL_ACTION: _commit(world, bits | BELL)
		7: _commit(world, bits | RADIO)


func advance(delta: float, world) -> void:
	if _spray_left > 0. and _active(1):
		_spray_left -= delta
		for i in 2:
			if bits & (1 << i):
				_push(world, targets[i].global_position, to_global(Vector3(-102, 1, 119)), 4.0)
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
		var count := mini(3, floori(_signal_time / SECONDS_PER_BAR))
		next = (next % BAR) + count * BAR
		if count < 3:
			next |= TRANSMITTING
		_push(world, to_global(Props.CANNON), to_global(Props.LANDING), 5.5)
	if next != bits:
		_commit(world, next)
	if defended and gathered and bars() == 3:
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
