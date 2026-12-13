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
## faster and allows a few more at once than the one before, and the plaza is
## the quickest of all until the generator starts the finale, which has its own
## waves. Leaving a section switches its crates off by distance alone -- only
## places near somebody are used -- and a grunt everyone has left far behind is
## taken away, which gives its place under the cap back.
##
## Authority only for the deciding. The bodies travel the road the finale's
## horde already uses (`tutorial_spawn_enemy`), the stir is a combat cue, and
## the puff is drawn by whoever is told a body arrived.

enum Source { CRATE, TRUCK, ROOF }

## Seconds between summons and how many may be alive at once, per section, for
## one player. Legs 0 to 3 in order, then the plaza.
## The street caps count the ones still walking in from up the street, which
## is most of them, so they are half as large again as the fight they make.
const SECTIONS := [
	{"interval": 3.4, "cap": 14},
	{"interval": 2.8, "cap": 18},
	{"interval": 2.2, "cap": 22},
	{"interval": 1.7, "cap": 27},
	{"interval": 0.8, "cap": 30},
]
const PLAZA_SECTION := 4
## 토마토가 땅에서 튀어나올 때 나는 소리.
const SPAWN_POP_SOUND := preload("res://assets/audio/combat/spawn_pop.wav")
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
const POOF_POOL := 10

var world
## Every place a grunt can come from: "origin" where it appears, "land" the
## street cells it can hop down to, "source", and "box" for a prop that can be
## smashed (its middle), else `Vector3.INF`, and "along", how far down the
## street it is in metres.
var points: Array[Dictionary] = []
var _points_by_sector: Dictionary[int, PackedInt32Array] = {}
var _leg_start: Array[float] = []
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
var _poofs: Array[CPUParticles3D] = []
var _poof_cursor := 0
var _tomato_material: StandardMaterial3D
var _smoke_mesh: SphereMesh
var _smoke_grow: Curve
var _smoke_fade: Gradient


func build() -> void:
	points.clear()
	_points_by_sector.clear()
	_rng.seed = TomatinaMap.SEED ^ 0x5BA3
	var floor := TomatinaMap.floor_cells()
	var nav: StreetNav = world._nav
	_leg_start.clear()
	var walked := 0.0
	for curve: PackedVector2Array in TomatinaMap._routes:
		_leg_start.push_back(walked)
		walked += TomatinaMap._curve_length(curve)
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
	var here := TomatinaAuthoredMap.world_to_cell(at)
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
	return (_leg_start[leg] + along) * StreetMap.CELL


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


func cap_for(section: int) -> int:
	return int(SECTIONS[section]["cap"]) + CAP_PER_PLAYER * (clampi(world.party_size(), 1, 4) - 1)


func interval_for(section: int) -> float:
	return float(SECTIONS[section]["interval"]) \
		/ (1.0 + PACE_PER_PLAYER * float(clampi(world.party_size(), 1, 4) - 1))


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
	if section < 0:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var pending := 0
	for summon in _pending:
		pending += int(_summon_is_active(summon))
	var available := cap_for(section) - pending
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
	_wait = interval_for(section)
	var origin: Vector3 = point["origin"]
	world.show_combat_warning(origin, Vector3.ZERO, STIR_SECONDS, STIR_CUE)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(origin, Vector3.ZERO, STIR_SECONDS, STIR_CUE)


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


## The pop: a small, thin puff of smoke where the grunt appeared.
func show_poof(at: Vector3) -> void:
	var poof: CPUParticles3D
	if _poofs.size() < POOF_POOL:
		poof = _make_poof()
		_poofs.push_back(poof)
	else:
		poof = _poofs[_poof_cursor]
		_poof_cursor = (_poof_cursor + 1) % _poofs.size()
	poof.global_position = at
	poof.restart()
	poof.emitting = true
	if not world.muted:
		world._play_contact_accent(SPAWN_POP_SOUND, at, world._feel_rng.randf_range(0.92, 1.08), -9.0)


func warm_poofs(parent: Node) -> void:
	while _poofs.size() < POOF_POOL:
		_poofs.append(_make_poof())
	var sample := _make_poof(parent)
	sample.position = Vector3(.75, .1, 0.0)
	sample.emitting = true


func _make_poof(parent: Node = null) -> CPUParticles3D:
	var poof := CPUParticles3D.new()
	poof.name = "SpawnPoof"
	poof.emitting = false
	poof.one_shot = true
	poof.amount = 16
	poof.lifetime = 0.6
	poof.explosiveness = 1.0
	poof.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	poof.emission_sphere_radius = 0.5
	poof.direction = Vector3.UP
	poof.spread = 180.0
	poof.initial_velocity_min = 1.1
	poof.initial_velocity_max = 2.4
	poof.gravity = Vector3(0.0, 1.1, 0.0)
	poof.damping_min = 2.5
	poof.damping_max = 3.5
	poof.scale_amount_min = 0.7
	poof.scale_amount_max = 1.3
	if _smoke_mesh == null:
		_smoke_grow = Curve.new()
		_smoke_grow.add_point(Vector2(0.0, 0.45))
		_smoke_grow.add_point(Vector2(0.35, 1.0))
		_smoke_grow.add_point(Vector2(1.0, 0.7))
		_smoke_fade = Gradient.new()
		_smoke_fade.set_color(0, Color(1.0, 0.97, 0.93, 0.6))
		_smoke_fade.set_color(1, Color(1.0, 0.97, 0.93, 0.0))
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.vertex_color_use_as_albedo = true
		_smoke_mesh = SphereMesh.new()
		_smoke_mesh.radius = 0.4
		_smoke_mesh.height = 0.8
		_smoke_mesh.radial_segments = 8
		_smoke_mesh.rings = 4
		_smoke_mesh.material = material
	poof.scale_amount_curve = _smoke_grow
	poof.color_ramp = _smoke_fade
	poof.mesh = _smoke_mesh
	poof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(poof)
	return poof
