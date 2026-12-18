class_name TomatinaSpawner
extends Node3D

## Stage 2's grunts, summoned as the party goes rather than stood on the street
## beforehand. The festival's own tomatoes turn: a crate, a tomato truck or a
## rooftop stirs for half a second, pops in a puff of smoke, and a grunt hops
## down from it.
##
## **Most of them come from up the street.** Three summons in four are placed
## well ahead of the party, out past where a fight reaches, and walk in: that is
## what makes the street look full. The fourth is close and in front of
## somebody, which is the one that shows how they come about.
##
## **How fast and how many is the section's**, and the section is wherever the
## player furthest along is standing: each leg of the street summons a little
## faster and allows a few more at once than the one before. The plaza, until
## the generator starts the finale (which has its own waves), is the calm before
## it. Leaving a section switches its crates off by distance alone -- only
## places near somebody are used -- and a grunt everyone has left far behind is
## taken away, which gives its place under the cap back.
##
## **완급(2026-12-18).** 거리 구간에서는 몰아침과 소강이 번갈아 온다. 소강에는 새로 소환하지 않고,
## 그 쉬는 시간만큼 몰아침이 예전(늘 같은 빠르기로 소환하던 때)보다 빨라서 구간 전체의 소환 수는 예전과
## 비슷하다. 완급은 양을 깎는 것이 아니라 옮기는 것이다. 구간 안에서도 첫머리는 느리고 적게 시작해 다음
## 대피소 앞으로 갈수록 세진다. 잔해 뚫기, 셔터·트럭에서 튀어나온 브루트, 포위된 승합차 같은 구간
## 이벤트가 누군가 가까이에서 벌어지는 동안은 몰아침/소강 시계를 멈추고 절반 빠르기로 소환한다(이벤트의
## 적이 그만큼 압박을 맡는다). 발전기를 켜기 전의 광장은 폭풍 전 고요라서 거리보다 느리고 적게 소환한다.
##
## **완급은 미션을 따른다.** 미션은 잔해 뚫기(1구간 끝)와 주민 구조(포위된 승합차)다. 아직 안 한 미션
## 가까이에서는 몰아침이 끝나도 소강을 미뤄 압박이 미션까지 이어지고, 미션 중에는 위처럼 절반
## 빠르기이며, 미션을 끝내면 보상으로 소강이 온다. 이네스의 물건을 찾는 동안 2구간(`TomatinaLostItems.LEG`)
## 에서는 소강 없이 예전 빠르기로 소환한다: 가방과 목걸이는 토마토가 떨어뜨리므로 토마토가 있어야 한다.
##
## Authority only for the deciding. The bodies travel the road the finale's
## horde already uses (`tutorial_spawn_enemy`), the stir is a combat cue, and
## the puff is drawn by whoever is told a body arrived.

enum Source { CRATE, TRUCK, ROOF }
enum Pace { SURGE, LULL }

## Seconds between summons and how many may be alive at once, per section, for
## one player. Legs 0 to 3 in order, then the plaza.
## The street caps count the ones still walking in from up the street, which
## is most of them, so they are half as large again as the fight they make.
## 거리 구간의 값은 완급이 없던 때 늘 이 빠르기로 소환하던 값이다. 그 위에 구간 안의 세기(`RAMP_*`)와
## 몰아침의 빠르기(`SURGE_PACE`)가 곱해진다. 광장의 값은 발전기를 켜기 전의 고요다(2026-12-18, 전에는
## 0.8초·30마리로 가장 빨랐다).
const SECTIONS := [
	{"interval": 3.4, "cap": 14},
	{"interval": 2.8, "cap": 18},
	{"interval": 2.2, "cap": 22},
	{"interval": 1.7, "cap": 27},
	{"interval": 3.0, "cap": 10},
]
const PLAZA_SECTION := 4
## Each player past the first: this many more alive at once, and summons this
## much more often.
const CAP_PER_PLAYER := 3
const PACE_PER_PLAYER := 0.25
## The stir before the pop: long enough to see, short enough not to be a wait.
const STIR_SECONDS := 0.55
const STIR_CUE := 27
## A close summons is no nearer a player than `NEAR` and no further than `FAR`
## from the nearest one. A distant one is between `FAR` and `FAR_MAX` from the
## nearest player, and further along the street than the player furthest along.
const NEAR := 9.0
const FAR := 42.0
const FAR_MAX := 80.0
## How many summons in a hundred are the close kind.
const CLOSE_SHARE := 0.25
## How far past the leading player, along the street, a distant summons has to be.
const AHEAD_MARGIN := 12.0
## A grunt this far from every player is taken away. Past `FAR_MAX`, or a
## distant summons would be taken away as it arrived.
const RETIRE_DISTANCE := 95.0
## How long after the opening narration the first summons waits.
const OPENING_GRACE := 2.0
## One place is not used again for this long, so a crate is not a tap.
const POINT_REST := 5.0
## A rooftop is the rarer way in where there is a crate or a truck to use, and
## the only one on the stretches of street that have neither.
const SOURCE_WEIGHT := [1.0, 1.4, 0.25]
## A place in front of somebody is this much likelier than one behind
## everybody, so the stir and the pop are seen. "In front" is the way the body
## is turned, level -- looking at the floor does not hide the street -- and
## within this many degrees either side. Behind is still possible, which is
## all that is left for somebody stood facing a wall.
const FRONT_WEIGHT := 12.0
const FRONT_HALF_ANGLE := 50.0
const STREET_SPAWN := &"street_spawn"
## 몰아침: 소환할 수 있는 동안 이만큼(초) 소환하고 소강으로 넘어간다.
const SURGE_SECONDS := 45.0
## 몰아침의 빠르기: 거리 구간의 소환 간격에 곱한다. 소강으로 쉬는 시간(미션 뒤의 소강까지)을 이만큼
## 빨리 소환해 메워서, 구간 전체의 소환 수는 완급이 없던 때와 비슷하다.
const SURGE_PACE := 0.65
## 소강: 남은 소환 적이 `LULL_QUIET_ALIVE`마리 이하로 줄어 실제로 조용한 시간을 이만큼(초) 세면
## 끝난다. 멀리서 걸어오던 것들이 다 오기 전에는 조용하지 않으므로, 소강이 시작된 때가 아니라 조용해진
## 때부터 센다. 그래도 `LULL_MAX_SECONDS`가 지나면 끝난다(남은 적을 내버려 둔 파티).
const LULL_SECONDS := 12.0
const LULL_QUIET_ALIVE := 3
const LULL_MAX_SECONDS := 25.0
## 구간 안의 세기: 앞선 사람이 구간 첫머리(0)에서 끝(1, 다음 대피소 앞)으로 나아갈수록 소환 간격은
## `RAMP_START_INTERVAL`배에서 `RAMP_END_INTERVAL`배로, 상한은 `RAMP_START_CAP`배에서 `RAMP_END_CAP`배로
## 바뀐다. 구간 전체로 고르면 `SECTIONS`의 값과 비슷하다.
const RAMP_START_INTERVAL := 1.2
const RAMP_END_INTERVAL := 0.85
const RAMP_START_CAP := 0.8
const RAMP_END_CAP := 1.2
## 구간 이벤트가 누군가 이 거리(m) 안에서 벌어지는 동안은 몰아침/소강 시계를 멈추고, 소환 시계가 이
## 빠르기로 간다(몰아침의 절반).
const EVENT_REACH := 30.0
const EVENT_PACE := 0.5
## 미션(잔해 뚫기, 주민 구조): 누군가 아직 안 한 미션에서 이 거리(m) 안에 있으면 몰아침이 끝나도
## 소강을 미룬다(최대 `MISSION_HOLD_SECONDS`초 더). 미션을 이 거리 안에서 끝내면 새 소강이 온다.
const MISSION_LEAD := 60.0
const MISSION_HOLD_SECONDS := 30.0

var world
## Every place a grunt can come from: "origin" where it appears, "land" the
## street cells it can hop down to, "source", and "box" for a prop that can be
## smashed (its middle), else `Vector3.INF`, and "along", how far down the
## street it is in metres.
var points: Array[Dictionary] = []
var _points_by_sector: Dictionary[int, PackedInt32Array] = {}
var _leg_start: Array[float] = []
## 구간마다 길의 길이(칸).
var _leg_length: Array[float] = []
## 1구간 끝 잔해(`TomatinaRubbleGate`)가 길에서 몇 m 지점인가. 잔해가 서 있는 동안
## 그 너머의 곳은 쓰지 않는다. 잔해가 없는 맵이면 INF.
var _gate_along := INF
var _held := false

var _rng := RandomNumberGenerator.new()
var _wait := 2.0
var _street_fighting := false
var _upkeep := 0.0
var _pending: Array[Dictionary] = []
var _jumps: Dictionary[int, Dictionary] = {}
var _spawned: Array[int] = []
var _rest: Dictionary[int, float] = {}
var _clock := 0.0
var _stirs: Array[Node3D] = []
## The puff a summons pops in: the common `SpawnPoof`, made the first time it is wanted.
var _poofs: SpawnPoof
var _tomato_material: StandardMaterial3D
## 완급: 몰아침이면 남은 소환 시간, 소강이면 남은 조용한 시간(초).
var _pace := Pace.SURGE
var _pace_left := SURGE_SECONDS
## 소강이 시작된 뒤 지난 시간.
var _lull_age := 0.0
## 완급을 마지막으로 맞춘 구간. 더 앞의 구간에 들어서면 새 몰아침으로 시작한다.
var _pace_section := -1
## 지난 판단에서 구간 이벤트가 벌어지는 중이었는가.
var _event_on := false
## 끝난 것으로 이미 센 미션: 잔해, 그리고 승합차마다 한 비트.
var _gate_done := false
var _vans_done := 0


func build() -> void:
	points.clear()
	_points_by_sector.clear()
	_rng.seed = TomatinaMap.SEED ^ 0x5BA3
	var floor := TomatinaMap.floor_cells()
	var nav: StreetNav = world._nav
	_leg_start.clear()
	_leg_length.clear()
	var walked := 0.0
	for curve: PackedVector2Array in TomatinaMap._routes:
		_leg_start.push_back(walked)
		_leg_length.push_back(TomatinaMap._curve_length(curve))
		walked += _leg_length.back()
	for box: Dictionary in TomatinaMap.debris_boxes() + TomatinaMap.parked_trucks():
		var name: String = box["name"]
		var source := -1
		if name.begins_with("TomatoCrate"):
			source = Source.CRATE
		elif name.ends_with("TomatoTruck"):
			source = Source.TRUCK
		if source < 0:
			continue
		var middle: Vector3 = box["position"]
		var size: Vector3 = box["size"]
		# A refuge is a rest: its own crates stay tomatoes.
		if _by_refuge(StreetMap.cell_at(middle), 0):
			continue
		var land := _landing_cells(nav, floor, StreetMap.cell_at(middle))
		if land.is_empty():
			continue
		points.push_back({"origin": middle + Vector3.UP * size.y * 0.5, "land": land,
			"source": source, "box": middle})
	for cell: Vector2i in floor:
		if int(floor[cell]) < 0 or not nav.is_walkable(cell) or _by_refuge(cell, 1) \
				or TomatinaMap.FESTIVAL_ENTRANCE.has_point(cell) or TomatinaMap.START_PLAZA.has_point(cell):
			continue
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if floor.has(cell + step):
				continue
			var house := TomatinaVillageArt.house_behind(floor, cell, step)
			if house.is_empty():
				continue
			var behind: Vector3 = house["behind"]
			var size: Vector3 = house["size"]
			var facing: Vector3 = house["facing"]
			var eave := behind + facing * (size.z * 0.5 - 0.75) + Vector3.UP * size.y
			points.push_back({"origin": eave, "land": [cell] as Array[Vector2i],
				"source": Source.ROOF, "box": Vector3.INF})
	for index in points.size():
		var point := points[index]
		var land: Array[Vector2i] = point["land"]
		point["along"] = along_street(TomatinaMap.at_cell(Vector2(land[0]) + Vector2(0.5, 0.5)))
		var sector := TomatinaMap.sector_at(point["origin"])
		point["sector"] = sector
		point["quiet_approach"] = TomatinaMap.MARKET_REFUGE_APPROACH.has_point(land[0])
		if not _points_by_sector.has(sector):
			_points_by_sector[sector] = PackedInt32Array()
		_points_by_sector[sector].append(index)
	_gate_along = INF
	if is_instance_valid(world._rubble_gate) and world._rubble_gate.prop != null:
		_gate_along = along_street(world._rubble_gate.prop.box["position"])


## 다른 곳에서 불러낸 몸(잔해 브루트)도 여기서 맡는다: 모두가 멀리 떠나면 치워지고,
## 살아 있는 동안은 이 구간의 상한에 든다.
func adopt(index: int) -> void:
	if not _spawned.has(index):
		_spawned.push_back(index)


## How far down the street a place is, in metres from the entrance, measured
## along the route of the leg it is on. -1 off the street.
func along_street(at: Vector3) -> float:
	var leg := TomatinaMap.encounter_at(StreetMap.cell_at(at))
	if leg < 0 or leg >= _leg_start.size():
		return -1.0
	return _leg_start[leg] * StreetMap.CELL + along_leg(at, leg)


## 구간 `leg`의 길에서 `at`에 가장 가까운 곳이 그 구간 첫머리에서 몇 m인가. 길 밖(대피소 안)이어도
## 그 길에 대어 잰다. 없는 구간이면 -1.
func along_leg(at: Vector3, leg: int) -> float:
	if leg < 0 or leg >= _leg_start.size():
		return -1.0
	var here := AuthoredMap.world_to_cell(at)
	var curve: PackedVector2Array = TomatinaMap._routes[leg]
	var closest := INF
	var along := 0.0
	var walked := 0.0
	for index in range(1, curve.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(here, curve[index - 1], curve[index])
		var gap := here.distance_squared_to(nearest)
		if gap < closest:
			closest = gap
			along = walked + curve[index - 1].distance_to(nearest)
		walked += curve[index - 1].distance_to(curve[index])
	return along * StreetMap.CELL


## 앞선 사람이 구간 `leg`를 얼마나 왔는가: 0이 첫머리, 1이 끝(다음 대피소 앞). 그 구간의 길 위에
## 선 사람과, 그 구간 쪽 문이 열린 대피소 안의 사람만 센다. 셀 사람이 없거나 구간이 아니면(광장) 1.
func leg_progress(players: Array, leg: int) -> float:
	if leg < 0 or leg >= _leg_length.size() or _leg_length[leg] <= 0.0:
		return 1.0
	var best := -1.0
	for player: MayoPlayer in players:
		var at := player.global_position
		var on := TomatinaMap.encounter_at(StreetMap.cell_at(at))
		if on != leg and (on >= 0 or (open_refuge_legs(at) & (1 << leg)) == 0):
			continue
		best = maxf(best, along_leg(at, leg))
	if best < 0.0:
		return 1.0
	return clampf(best / (_leg_length[leg] * StreetMap.CELL), 0.0, 1.0)


## The street cells beside a prop: its own if a body can stand there, else the
## ring around it.
func _landing_cells(nav: StreetNav, floor: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-1, 2):
		for x in range(-1, 2):
			var next := cell + Vector2i(x, y)
			if floor.has(next) and int(floor[next]) >= 0 and nav.is_walkable(next) \
					and not _by_refuge(next, 1):
				out.push_back(next)
	return out


## Whether a cell is inside a refuge or within `margin` cells of one: nothing
## lands on a refuge's doorstep either.
func _by_refuge(cell: Vector2i, margin: int) -> bool:
	for room: Rect2i in TomatinaMap.safe_rooms():
		if room.grow(margin).has_point(cell):
			return true
	return false


func reset() -> void:
	_street_fighting = false
	_wait = 2.0
	_pending.clear()
	_jumps.clear()
	_spawned.clear()
	_rest.clear()
	_held = false
	_pace = Pace.SURGE
	_pace_left = SURGE_SECONDS
	_lull_age = 0.0
	_pace_section = -1
	_event_on = false
	_gate_done = false
	_vans_done = 0


func is_jumping(index: int) -> bool:
	return _jumps.has(index)


func alive_count(stop_at := -1) -> int:
	var alive := 0
	for index in _spawned:
		var enemy: MayoEnemy = world._enemies[index]
		if enemy.is_alive() and not enemy.get_meta(&"tomatina_suspended", false):
			alive += 1
			if alive == stop_at:
				break
	return alive


## The section the summoning is paced by: the furthest along of the players
## standing on the street, or -1 when nobody is (all down, or all in a refuge).
func front_section(players: Array) -> int:
	var front := -1
	for player: MayoPlayer in players:
		var at := player.global_position
		if TomatinaMap.in_rect(world._plaza_rect, at):
			return PLAZA_SECTION
		front = maxi(front, TomatinaMap.encounter_at(StreetMap.cell_at(at)))
		# Sat in a refuge with a door open: the furthest leg it is open to.
		var open := open_refuge_legs(at)
		for leg in 4:
			if open & (1 << leg):
				front = maxi(front, leg)
	return front


## 동시 상한. 거리 구간은 `progress`(`leg_progress`)가 0인 첫머리에서 `RAMP_START_CAP`배, 1인 끝에서
## `RAMP_END_CAP`배다. 광장은 `progress`와 상관없다.
func cap_for(section: int, progress := 1.0) -> int:
	var cap := float(int(SECTIONS[section]["cap"]) + CAP_PER_PLAYER * (clampi(world.party_size(), 1, 4) - 1))
	if section < PLAZA_SECTION:
		cap *= lerpf(RAMP_START_CAP, RAMP_END_CAP, clampf(progress, 0.0, 1.0))
	return maxi(1, roundi(cap))


## 몰아침의 소환 간격(초). 거리 구간은 첫머리에서 `RAMP_START_INTERVAL`배, 끝에서 `RAMP_END_INTERVAL`배이고,
## 거기에 `SURGE_PACE`배다. 광장은 `SECTIONS`의 값 그대로다.
func interval_for(section: int, progress := 1.0) -> float:
	var interval := float(SECTIONS[section]["interval"]) \
		/ (1.0 + PACE_PER_PLAYER * float(clampi(world.party_size(), 1, 4) - 1))
	if section < PLAZA_SECTION:
		interval *= lerpf(RAMP_START_INTERVAL, RAMP_END_INTERVAL, clampf(progress, 0.0, 1.0)) * SURGE_PACE
	return interval


## One physics step, on the authority.
func advance(delta: float) -> void:
	_clock += delta
	if not _jumps.is_empty():
		_advance_jumps(delta)
	# Only the transition to an empty street matters between spawn decisions.
	var fighting := alive_count(1) > 0
	var pause := _street_fighting and not fighting
	_street_fighting = fighting
	var rescuing := false
	for peer in world._shooters:
		if world.is_tomatina_rescuable(world._shooters[peer].player):
			rescuing = true
			break
	if pause or rescuing:
		# Cancel only unmaterialised summons in this section.
		for i in range(_pending.size() - 1, -1, -1):
			if _summon_is_active(_pending[i]):
				_pending.remove_at(i)
		_wait = maxf(_wait, 3.0)
	var players: Array
	var had_pending := not _pending.is_empty()
	if had_pending:
		players = _street_players()
		_advance_pending(delta, players)
	_upkeep -= delta
	if _upkeep <= 0.0:
		_upkeep = 0.5
		_retire_strays()
	if not world._stage_input_enabled or world.is_cinematic_active() or world._horde_spawned:
		return
	# Nothing turns before the doctor has pointed the first tomatoes out, and
	# the party is given a moment after he has.
	if world.tomatina_supply_intro_pending():
		_held = true
		return
	if _held:
		_held = false
		_wait = maxf(_wait, OPENING_GRACE)
	if rescuing:
		_wait = maxf(_wait, 2.0)
		return
	if not had_pending:
		players = _street_players()
	var section := front_section(players)
	var rate := _pace_rate(delta, section, players)
	if rate <= 0.0:
		return
	_wait -= delta * rate
	if _wait > 0.0:
		return
	var pending := 0
	for summon in _pending:
		pending += int(_summon_is_active(summon))
	var progress := leg_progress(players, section)
	var available := cap_for(section, progress) - pending
	if available <= 0 or alive_count(available) >= available:
		_wait = 0.25
		return
	var pick := _pick_point(players)
	if pick < 0:
		_wait = 0.5
		return
	var point := points[pick]
	var land: Array[Vector2i] = point["land"]
	var cell: Vector2i = land[_rng.randi() % land.size()]
	var landing := TomatinaMap.at_cell(Vector2(cell) + Vector2(
		_rng.randf_range(0.3, 0.7), _rng.randf_range(0.3, 0.7)))
	_rest[pick] = _clock + POINT_REST
	_pending.push_back({"origin": point["origin"], "landing": landing, "left": STIR_SECONDS,
		"sector": point["sector"]})
	_wait = interval_for(section, progress)
	var origin: Vector3 = point["origin"]
	world.show_combat_warning(origin, Vector3.ZERO, STIR_SECONDS, STIR_CUE)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(origin, Vector3.ZERO, STIR_SECONDS, STIR_CUE)


## 완급을 한 걸음 진행하고, 소환 시계가 지금 얼마나 빨리 가는지 답한다: 0이면 새로 소환하지 않고,
## 1이면 `interval_for`대로, `EVENT_PACE`면 그만큼 느리게. `section`은 `front_section`이다.
func _pace_rate(delta: float, section: int, players: Array) -> float:
	if _mission_finished(players):
		# 미션을 끝냈다: 보상으로 소강이 온다.
		_begin_lull()
	if section < 0:
		# 모두 문 닫힌 대피소에 있거나 쓰러졌다. 쉬는 시간은 조용한 시간으로 친다.
		_event_on = false
		if _pace == Pace.LULL:
			_lull_age += delta
			_pace_left -= delta
			if _pace_left <= 0.0:
				_begin_surge()
		return 0.0
	if section > _pace_section:
		# 더 앞의 구간(대피소 너머)에 처음 들어섰다: 새 몰아침으로 시작한다. 첫머리가 약한 것은 구간
		# 안의 세기(`leg_progress`)가 맡는다. 뒤로 돌아갔다 오는 것으로는 다시 시작하지 않는다.
		_begin_surge()
		_pace_section = section
	if section == PLAZA_SECTION:
		# 발전기를 켜기 전의 광장: 몰아침도 소강도 없이 `SECTIONS`의 광장 값으로만 소환한다.
		_event_on = false
		return 1.0
	_event_on = _event_active(players)
	if _event_on:
		# 구간 이벤트가 벌어지는 동안은 몰아침/소강 시계를 멈추고 절반 빠르기로 소환한다. 끝나면 하던
		# 대로(몰아침이었으면 몰아침, 소강이었으면 남은 소강) 이어진다.
		return EVENT_PACE
	if section == TomatinaLostItems.LEG and _hunting():
		# 이네스의 물건을 찾는 중: 가방과 목걸이는 이 구간의 토마토가 떨어뜨리므로 소강 없이, 몰아침의
		# 빠르기를 걷어낸 예전 빠르기로 소환한다. 몰아침/소강 시계는 그동안 멈춘다.
		return SURGE_PACE
	if _pace == Pace.LULL:
		_lull_age += delta
		if alive_count(LULL_QUIET_ALIVE + 1) <= LULL_QUIET_ALIVE:
			_pace_left -= delta
		if _pace_left > 0.0 and _lull_age < LULL_MAX_SECONDS:
			return 0.0
		_begin_surge()
	_pace_left -= delta
	if _pace_left <= 0.0:
		if _pace_left > -MISSION_HOLD_SECONDS and _mission_ahead(players):
			# 아직 안 한 미션 앞: 몰아침이 미션까지 이어지게 소강을 미룬다.
			return 1.0
		_begin_lull()
		return 0.0
	return 1.0


func _begin_surge() -> void:
	_pace = Pace.SURGE
	_pace_left = SURGE_SECONDS
	_lull_age = 0.0


func _begin_lull() -> void:
	_pace = Pace.LULL
	_pace_left = LULL_SECONDS
	_lull_age = 0.0


## 지금 구간의 이벤트가 누군가의 `EVENT_REACH` 안에서 벌어지는 중인가: 잔해 뚫기(브루트를 유인하는
## 동안), 셔터나 트럭에서 튀어나온(튀어나오려 덜컹대는) 브루트가 아직 살아 있음, 둘레 토마토가 아직
## 선 승합차. 잔해는 서 있는 동안 누구도 그 너머로 못 가므로 거리를 따지지 않는다.
func _event_active(players: Array) -> bool:
	var gate = world._rubble_gate
	if is_instance_valid(gate) and gate.is_active():
		return true
	for breakout in world._street_breakouts:
		var brute = breakout.enemy
		if (breakout.opened or breakout.windup > 0.0) and is_instance_valid(brute) and brute.is_alive() \
				and not brute.get_meta(&"tomatina_suspended", false) \
				and _near_any(brute.global_position, players, EVENT_REACH):
			return true
	var rescue = world._truck_rescue
	if is_instance_valid(rescue):
		for van: Dictionary in rescue.vans:
			if int(van["state"]) == TomatinaTruckRescue.State.SIEGED \
					and _near_any(van["at"], players, EVENT_REACH):
				return true
	return false


## 누군가 `MISSION_LEAD` 안에 아직 안 한 미션이 있는가: 서 있는(아직 브루트를 유인하기 전의) 잔해나,
## 둘레에 토마토가 선 승합차.
func _mission_ahead(players: Array) -> bool:
	var gate = world._rubble_gate
	if is_instance_valid(gate) and gate.prop != null and gate.state == TomatinaRubbleGate.State.WAITING \
			and _near_any(gate.prop.global_position, players, MISSION_LEAD):
		return true
	var rescue = world._truck_rescue
	if is_instance_valid(rescue):
		for van: Dictionary in rescue.vans:
			if int(van["state"]) == TomatinaTruckRescue.State.SIEGED \
					and _near_any(van["at"], players, MISSION_LEAD):
				return true
	return false


## 방금 미션 하나가 끝났고 누군가 그 `MISSION_LEAD` 안에 있는가: 잔해가 무너졌거나 주민이 승합차에서
## 나왔다. 미션마다 한 번만 센다. 아무도 가까이 없을 때 끝난 것(앞서간 사람이 끝냈거나, 시험이 잔해를
## 미리 무너뜨린 것)은 보상을 주지 않는다.
func _mission_finished(players: Array) -> bool:
	var finished := false
	var gate = world._rubble_gate
	if not _gate_done and is_instance_valid(gate) and gate.prop != null \
			and gate.state == TomatinaRubbleGate.State.DONE:
		_gate_done = true
		finished = _near_any(gate.prop.global_position, players, MISSION_LEAD)
	var rescue = world._truck_rescue
	if is_instance_valid(rescue):
		for number in rescue.vans.size():
			var van: Dictionary = rescue.vans[number]
			if (_vans_done & (1 << number)) == 0 and int(van["state"]) == TomatinaTruckRescue.State.RESCUED:
				_vans_done |= 1 << number
				finished = _near_any(van["at"], players, MISSION_LEAD) or finished
	return finished


## 이네스의 물건을 찾는 중인가: 그가 부탁했고, 누구 손에도 없고 돌려주지도 않은 물건이 남았다.
func _hunting() -> bool:
	var items = world._lost_items
	return is_instance_valid(items) and items.is_enabled() and items.state_asked \
		and (items.in_hand() | items.returned) != TomatinaLostItems.ALL


func _near_any(at: Vector3, players: Array, reach: float) -> bool:
	for player: MayoPlayer in players:
		if Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length_squared() \
				< reach * reach:
			return true
	return false


## The players a summons is placed around and a summoned grunt comes for:
## standing, and either on the street or in a refuge with a door left open. A
## refuge is only a rest with its doors shut: open one and they come in, shut
## it and they stop, open it again and they start again.
func _street_players() -> Array:
	var out: Array = []
	for shooter in world._shooters.values():
		var player: MayoPlayer = shooter.player
		if player.state == MayoPlayer.State.DEAD:
			continue
		var at := player.global_position
		if TomatinaMap.encounter_at(StreetMap.cell_at(at)) >= 0 or TomatinaMap.in_rect(world._plaza_rect, at) \
				or open_refuge_legs(at) != 0:
			out.push_back(player)
	return out


## The legs the refuge at `at` is open to, as bits, or 0: not in a refuge, or
## every door of it shut.
func open_refuge_legs(at: Vector3) -> int:
	var nav: StreetNav = world._nav
	if nav == null or nav.refuge_doors.is_empty():
		return 0
	var room := nav.refuge_at(at)
	return nav.open_refuge_encounters(room) if room >= 0 else 0


func street_players() -> Array:
	return _street_players()


## Up the street most of the time, close now and then, and whichever of the
## two has somewhere to use when the other has not.
func _pick_point(players: Array) -> int:
	var close := _rng.randf() < CLOSE_SHARE
	var pick := _pick_in_band(players, close)
	return pick if pick >= 0 else _pick_in_band(players, not close)


func _pick_in_band(players: Array, close: bool) -> int:
	var total := 0.0
	var open: Array[int] = []
	var weights: Array[float] = []
	var lead := -1.0
	if not close:
		for player: MayoPlayer in players:
			lead = maxf(lead, along_street(player.global_position))
	var candidates: Variant = points.size()
	if is_instance_valid(world._tomatina_sectors):
		candidates = _points_by_sector.get(world._tomatina_sectors.active_sector, PackedInt32Array())
	var rescue: TomatinaTruckRescue = world._truck_rescue
	for index: int in candidates:
		if float(_rest.get(index, 0.0)) > _clock:
			continue
		var point := points[index]
		var origin: Vector3 = point["origin"]
		if point["quiet_approach"] or (is_instance_valid(rescue) and rescue.has_spawn_relief(origin)):
			continue
		var nearest := INF
		for player: MayoPlayer in players:
			nearest = minf(nearest, Vector2(origin.x - player.global_position.x,
				origin.z - player.global_position.z).length_squared())
		if close:
			if nearest < NEAR * NEAR or nearest > FAR * FAR:
				continue
		elif nearest <= FAR * FAR or nearest > FAR_MAX * FAR_MAX \
				or float(point["along"]) < lead + AHEAD_MARGIN:
			continue
		if _smashed(point):
			continue
		if _gate_along != INF and world._rubble_gate.blocks_along(float(point["along"]), _gate_along):
			continue
		var weight := float(SOURCE_WEIGHT[int(point["source"])])
		if in_front_of_any(origin, players):
			var seen := false
			for player: MayoPlayer in players:
				if world._nav.line_is_walkable(player.global_position, origin):
					seen = true
					break
			if seen:
				continue
			weight *= FRONT_WEIGHT
		open.push_back(index)
		weights.push_back(weight)
		total += weight
	if open.is_empty():
		return -1
	var roll := _rng.randf() * total
	for offset in open.size():
		roll -= weights[offset]
		if roll <= 0.0:
			return open[offset]
	return open.back()


## Whether `at` is in front of one of these players, going by which way each
## body is turned and nothing else.
func in_front_of_any(at: Vector3, players: Array) -> bool:
	for player: MayoPlayer in players:
		if _in_front(at, player):
			return true
	return false


func _in_front(at: Vector3, player: MayoPlayer) -> bool:
	const EDGE := cos(deg_to_rad(FRONT_HALF_ANGLE))
	var offset := at - player.global_position
	var toward := Vector2(offset.x, offset.z)
	if toward.length_squared() < 0.0001:
		return false
	var yaw := player.global_rotation.y
	return toward.normalized().dot(Vector2(-sin(yaw), -cos(yaw))) >= EDGE


## A crate or truck a brute has charged through has no tomatoes left to turn.
func _smashed(point: Dictionary) -> bool:
	var middle: Vector3 = point["box"]
	if middle == Vector3.INF:
		return false
	for prop in world._charge_props:
		if prop.broken and (prop.box["position"] as Vector3).distance_squared_to(middle) < 0.01:
			return true
	return false


func _summon_is_active(summon: Dictionary) -> bool:
	return not is_instance_valid(world._tomatina_sectors) or summon.sector == world._tomatina_sectors.active_sector


func _advance_pending(delta: float, players: Array) -> void:
	for offset in range(_pending.size() - 1, -1, -1):
		var summon := _pending[offset]
		if not _summon_is_active(summon):
			continue
		summon["left"] = float(summon["left"]) - delta
		if float(summon["left"]) > 0.0:
			continue
		_pending.remove_at(offset)
		if world._horde_spawned or not world._stage_input_enabled:
			continue
		var origin: Vector3 = summon["origin"]
		var landing: Vector3 = summon["landing"]
		# Somebody walked up to it while it stirred: it stays a tomato.
		var crowded := false
		for player: MayoPlayer in players:
			if player.global_position.distance_squared_to(landing) < 16.0:
				crowded = true
				break
		var cell := StreetMap.cell_at(landing)
		if crowded or players.is_empty() or not world._nav.is_walkable(cell) or TomatinaMap.safe_room_at(cell) >= 0:
			continue
		var watched := false
		for player: MayoPlayer in players:
			if _in_front(origin, player) and world._nav.line_is_walkable(player.global_position, origin):
				watched = true
				break
		if watched:
			continue
		var connected := false
		for player: MayoPlayer in players:
			if world._nav.has_route(landing, player.global_position):
				connected = true
				break
		if not connected:
			continue
		var index: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_GRUNT, origin)
		if index < 0:
			continue
		var enemy: MayoEnemy = world._enemies[index]
		enemy.set_meta(STREET_SPAWN, true)
		_spawned.push_back(index)
		var from := enemy.global_position
		var to := landing + Vector3.UP * enemy.stand_height()
		var drop := maxf(from.y - to.y, 0.0)
		_jumps[index] = {"from": from, "to": to, "time": 0.0,
			"length": clampf(0.38 + drop * 0.065, 0.4, 1.05), "rise": 0.7 + drop * 0.08}


## The hop down: an arc from where it popped to the street, written straight
## onto the body. The world leaves a jumping body's own step out until it lands.
func _advance_jumps(delta: float) -> void:
	for index: int in _jumps.keys():
		var jump := _jumps[index]
		var enemy: MayoEnemy = world._enemies[index]
		if not is_instance_valid(enemy) or not enemy.is_alive():
			_jumps.erase(index)
			continue
		if enemy.get_meta(&"tomatina_suspended", false):
			continue
		jump["time"] = float(jump["time"]) + delta
		var along := clampf(float(jump["time"]) / float(jump["length"]), 0.0, 1.0)
		var from: Vector3 = jump["from"]
		var to: Vector3 = jump["to"]
		var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
		if flat.length_squared() > 0.0001:
			enemy.facing_yaw = atan2(-flat.x, -flat.z)
		enemy.velocity = Vector3.ZERO
		enemy.global_transform = Transform3D(Basis(Vector3.UP, enemy.facing_yaw),
			from.lerp(to, along) + Vector3.UP * float(jump["rise"]) * 4.0 * along * (1.0 - along))
		if along >= 1.0:
			_jumps.erase(index)


## Takes away the grunts nobody is near any more. Not a kill: nothing bursts,
## nothing drops and nobody is credited. The body goes under the floor first so
## a client that sees it go draws nothing either.
func _retire_strays() -> void:
	var everyone: Array = []
	for shooter in world._shooters.values():
		if shooter.player.state != MayoPlayer.State.DEAD:
			everyone.push_back(shooter.player)
	for offset in range(_spawned.size() - 1, -1, -1):
		var index := _spawned[offset]
		var enemy: MayoEnemy = world._enemies[index]
		if not enemy.is_alive():
			_spawned.remove_at(offset)
			continue
		if everyone.is_empty() or _jumps.has(index) or enemy.get_meta(&"tomatina_suspended", false):
			continue
		var far := true
		for player: MayoPlayer in everyone:
			if player.global_position.distance_squared_to(enemy.global_position) \
					< RETIRE_DISTANCE * RETIRE_DISTANCE:
				far = false
				break
		if not far:
			continue
		_spawned.remove_at(offset)
		world.retire_tomatina_enemy(index)


# --- what is seen ---------------------------------------------------------------

func _tomato() -> StandardMaterial3D:
	if _tomato_material == null:
		_tomato_material = StandardMaterial3D.new()
		_tomato_material.albedo_color = TomatoVisuals.TOMATO
		_tomato_material.roughness = 0.6
	return _tomato_material


## The half second before: a few of the tomatoes there shake and swell.
func show_stir(at: Vector3, duration: float) -> void:
	var stir: Node3D = _stirs.pop_back() if not _stirs.is_empty() else _make_stir()
	stir.global_position = at
	stir.scale = Vector3.ONE * 0.55
	stir.rotation = Vector3.ZERO
	stir.show()
	var tween := stir.create_tween()
	tween.set_parallel(true)
	tween.tween_property(stir, "scale", Vector3.ONE * 1.25, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var shakes := maxi(2, int(duration / 0.09))
	var shake := stir.create_tween()
	for step in shakes:
		shake.tween_property(stir, "rotation:z", 0.22 if step % 2 == 0 else -0.22, duration / shakes)
	tween.chain().tween_callback(func() -> void:
		stir.hide()
		_stirs.push_back(stir))


func _make_stir() -> Node3D:
	var stir := Node3D.new()
	stir.name = "TomatoStir"
	var mesh := SphereMesh.new()
	mesh.radius = 0.2
	mesh.height = 0.36
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh.material = _tomato()
	for offset: Vector3 in [Vector3(0.0, 0.18, 0.0), Vector3(0.3, 0.14, 0.12), Vector3(-0.24, 0.14, -0.2)]:
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.position = offset
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stir.add_child(piece)
	add_child(stir)
	return stir


func show_poof(at: Vector3) -> void:
	_poof_node().show_at(at)


func warm_poofs(parent: Node) -> void:
	_poof_node().warm(parent)


func _poof_node() -> SpawnPoof:
	if _poofs == null:
		_poofs = SpawnPoof.new()
		_poofs.name = "SpawnPoofs"
		_poofs.world = world
		add_child(_poofs)
	return _poofs
