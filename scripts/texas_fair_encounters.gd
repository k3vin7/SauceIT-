extends Node3D

const Enemy := preload("res://scripts/texas_fair_enemy.gd")
const MissionRoutes := preload("res://scripts/texas_fair_routes.gd")
const Footprint := preload("res://scripts/texas_fair_attack_footprint.gd")
const SHUTTER_BURST_SOUND := preload("res://assets/audio/combat/breakout_breach.wav")
const SHUTTER_RATTLE_SOUND := preload("res://assets/audio/combat/shutter_rattle.wav")
const CRATE_RATTLE_SOUND := preload("res://assets/audio/combat/crate_rattle.wav")
const CREATURE_WINDUP_SOUND := preload("res://assets/audio/combat/creature_windup.wav")
const Shape := Footprint.Shape
const R := Enemy.Role
const MODEL_PATH := "res://assets/enemies/Stage3_FairEnemies/TexasFairEnemies.glb"
const FIRST_KIND := 100
const KIND_STRIDE := 16
const WARN := 500
const STIR := 501
const STREAK := 502
const LOB := 503
const STALL_RATTLE := 508
const STRIKE_CUE := 510
const IMPACT_CUE := 514
const POOL_CUE := 518
const POSE_CUE := 522
const ENEMY_BURST_CUE := 523
const DONUT_BURST_CUE := 524
# These spare spawn slots preserve the topping in replicated and late-join spawns.
# All three resolve to one combat role.
const COOKIE_ROLL := 12
const MAPLE_ROLL := 13
const DONUT_MODELS := ["JamRoll", "CookieRoll", "MapleRoll"]
const DONUT_RADIUS := 2.8
const DONUT_DAMAGE := 24.0
const DONUT_SOUND := preload("res://assets/audio/combat/spawn_pop.wav")
const FOOTPRINT_FILL: Array[Color] = [Color("f85f252c"), Color("fb4a3770"), Color("52cbcb5e")]
const FOOTPRINT_EDGE: Array[Color] = [Color("ffd681"), Color("fff2cf"), Color("a4fff1")]
const OPEN_TIME := 0.6
const ALIVE_LIMIT := 38
const SPAWNS_PER_FRAME := 2
const ROUTE_REACH := 29.0
const RETIRE_DISTANCE := 170.0
# Coordinates are the authored service points rounded to the nearest metre.
# The last four are on the Cotton Bowl approach and concourse.
const STALL_ANCHORS := [
	Vector2(-11, 284), Vector2(22, 240),
	Vector2(-96, 143), Vector2(-109, 148), Vector2(-286, 161),
	Vector2(-294, 118), Vector2(-314, 15),
	Vector2(-108, -35), Vector2(-142, -93), Vector2(-220, -183), Vector2(-176, -212),
	Vector2(134, 173), Vector2(215, 112),
	Vector2(315, 216), Vector2(134, 257), Vector2(260, 215), Vector2(321, 102),
	Vector2(211, -79), Vector2(313, -108), Vector2(411, -155), Vector2(421, -236),
]
const STADIUM_STALLS := 4
const VENDOR_ID_LIMIT := 512
const VENDOR_TYPES := [&"stall", &"cart", &"truck"]
const STALL_ROSTERS := [
	[R.PICKLE_CHIP, R.CHURRO, R.COOKIE],
	[R.BRISKET, R.CORNDOG, R.PICKLE_CHIP, R.CHURRO],
]

# Tag, mission (-1 for entrance, 3 for stadium), first creature, followers.
const SITES := [
	["EntryLoading", -1, R.PICKLE_CHIP, [R.CHURRO, R.CORNDOG]],
	["ExhibitLower", 0, R.CHURRO, [R.CORNDOG]],
	["ExhibitUpper", 0, R.COOKIE, [R.PICKLE_CHIP]],
	["WaterService", 0, R.PICKLE, [R.CHURRO, R.CORNDOG]],
	["StockTransfer", 1, R.COOKIE, [R.TURKEY]],
	["StockTack", 1, R.CORNDOG, [R.BRISKET]],
	["StockService", 1, R.FOAM, [R.PICKLE_CHIP]],
	["MidwayDrinks", 2, R.LEMONADE, [R.FOAM]],
	["MidwayReceiving", 2, R.CHURRO, [R.POPCORN, R.COOKIE]],
	["CottonBowlQueue", 3, R.CORNDOG, [R.POPCORN]],
	["CottonBowlBeer", 3, R.FOAM, [R.LEMONADE]],
]
const OBJECTIVE_ROSTERS := [
	[R.PICKLE, R.CHURRO, R.CORNDOG, R.PICKLE_CHIP, R.COOKIE, R.CHURRO, R.FOAM, R.PICKLE_CHIP],
	[R.BRISKET, R.TURKEY, R.COOKIE, R.CORNDOG, R.PICKLE_CHIP, R.COOKIE, R.CHURRO, R.CORNDOG],
	[R.POPCORN, R.LEMONADE, R.PICKLE_CHIP, R.CHURRO, R.FOAM, R.CORNDOG, R.COOKIE, R.CHURRO],
	[R.GRILLER, R.POPCORN, R.FOAM, R.CORNDOG, R.COOKIE, R.LEMONADE, R.CHURRO, R.PICKLE_CHIP,
		R.BRISKET, R.CORNDOG],
]
# Route bends and side exits from the level layout. Packs trigger in either
# direction, including after a district's objective has been reported.
const ROUTES := [
	[[Vector2(0, 299), Vector2(-7, 218), Vector2(-5, 157)],
		[R.CHURRO, R.PICKLE_CHIP, R.CORNDOG, R.DONUT, R.CHURRO, R.PICKLE_CHIP]],
	[[Vector2(-105, 143), Vector2(-164, 135), Vector2(-227, 117), Vector2(-265, 65),
		Vector2(-286, 9)],
		[R.COOKIE, R.CHURRO, R.PICKLE_CHIP, R.PICKLE, R.CORNDOG, COOKIE_ROLL]],
	[[Vector2(-54, 16), Vector2(-100, -47), Vector2(-132, -103), Vector2(-184, -146),
		Vector2(-229, -216), Vector2(-138, -244)],
		[R.CORNDOG, R.COOKIE, R.PICKLE_CHIP, R.TURKEY, R.COOKIE, MAPLE_ROLL]],
	[[Vector2(99, 139), Vector2(139, 189), Vector2(186, 225), Vector2(236, 194),
		Vector2(311, 174), Vector2(244, 69)],
		[R.PICKLE_CHIP, R.CHURRO, R.LEMONADE, R.POPCORN, R.DONUT, R.COOKIE]],
	[[Vector2(91, 27), Vector2(156, -24), Vector2(221, -62), Vector2(276, -95),
		Vector2(315, -137), Vector2(337, -183), Vector2(502, -286)],
		[R.CORNDOG, R.FOAM, COOKIE_ROLL, R.POPCORN, R.CORNDOG, R.PICKLE_CHIP]],
]
const RETURN_ROSTERS := [
	[R.PICKLE_CHIP, R.CORNDOG, R.CHURRO, R.PICKLE],
	[R.CORNDOG, R.PICKLE_CHIP, R.TURKEY, R.COOKIE],
	[R.CHURRO, R.PICKLE_CHIP, R.LEMONADE, R.CORNDOG],
]
const DEBRIS_COLORS: Array[Color] = [
	Color("e89b40"), Color("628441"), Color("713626"), Color("efe1ac"), Color("f1e3bd"),
	Color("6b5147"), Color("9f9b45"), Color("cd8040"), Color("9b592e"), Color("a65628"), Color("dcd35b"),
	Color("ed487b"),
]

static var _models: Dictionary[String, Mesh] = {}
static var _shapes: Dictionary[String, Shape3D] = {}
var world
var fair
var active_enemies: Array[int] = []
var _sites: Array[Dictionary] = []
var _stalls: Array[Dictionary] = []
var _vendor_spawns: Array[Dictionary] = []
var _stall_ready_at := 0.0
var _queued: Array[Dictionary] = []
var _waves: Dictionary = {}
var _route_packs: Dictionary[Vector2i, bool] = {}
var _return_packs: Dictionary[int, bool] = {}
var _hazards: Array[Dictionary] = []
var _footprint_material: StandardMaterial3D
var _poofs: SpawnPoof
var _boss: MayoEnemy
var _clock := 0.0
var _spawn_frame := -1
var _spawns_left := SPAWNS_PER_FRAME
var _warning_ring: TorusMesh
var _check_at := 0.0
var _serial_alive: Array[MayoEnemy] = []
var _site_progress: Dictionary[String, Vector2i] = {}


func build() -> void:
	_poofs = SpawnPoof.new()
	_poofs.world = world
	add_child(_poofs)
	_bind_sites()
	_build_stalls()
	_build_vendor_spawns()
	build_standing()
	refresh_sector()


func _bind_sites() -> void:
	_sites.clear()
	for spec in SITES:
		var tag: String = spec[0]
		var pivot := fair.art.find_child("AmbushLidPivot_" + tag, true, false) as Node3D
		var interior := fair.art.find_child("AmbushInterior_" + tag, true, false) as Node3D
		var exit := fair.art.find_child("AmbushExit_" + tag, true, false) as Node3D
		var lid := fair.art.find_child("AmbushCrateLid_" + tag, true, false) as Node3D
		if lid == null:
			lid = fair.art.find_child("AmbushBarrelLid_" + tag, true, false) as Node3D
		if pivot == null or interior == null or exit == null or lid == null:
			if not fair.stream_sectors:
				push_warning("Missing Texas Fair ambush art: " + tag)
			_sites.append({})
			continue
		var axis := (exit.global_position - interior.global_position).cross(Vector3.UP).normalized()
		var paint: Array[Dictionary] = []
		for surface: ContaminableObject in fair.paint_targets:
			var rest: Transform3D = surface.get_meta(&"ambush_rest", surface.global_transform)
			var offset := rest.origin - interior.global_position
			if absf(rest.origin.y - pivot.global_position.y) < 0.31 \
					and Vector2(offset.x, offset.z).length_squared() < 5.0 and surface.size.y < 0.65 \
					and surface.size.x > 1.7 and surface.size.z > 1.0:
				surface.set_meta(&"ambush_rest", rest)
				paint.append({"node": surface, "rest": rest})
		var progress: Vector2i = _site_progress.get(tag, Vector2i.ZERO)
		var site := {"pivot": pivot.global_position, "inside": interior.global_position,
			"exit": exit.global_position, "axis": axis, "lid": lid, "rest": lid.global_transform,
			"paint": paint, "started": progress.x != 0, "opened": false}
		_sites.append(site)
		if progress.y:
			_open_site(_sites.size() - 1, true)


func finish_sector_motion() -> void:
	for site in _sites:
		if site.has("motion"):
			site.motion.kill()


func refresh_sector() -> void:
	if not fair.stream_sectors:
		return
	_bind_sites()
	active_enemies.clear()
	for index in world._enemies.size():
		var enemy: MayoEnemy = world._enemies[index]
		var awake := _active_sector(int(enemy.get_meta(&"fair_sector", 0))) and not enemy.vanished
		enemy.visible = awake
		enemy.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
		if awake:
			active_enemies.append(index)
	for stall in _stalls:
		if stall.has("panel"):
			var panel: ContaminableObject = stall.panel
			var awake := _active_sector(int(stall.sector))
			panel.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
			panel.visible = awake and not stall.opened
	_hazards.clear()


func _active_sector(sector: int) -> bool:
	return not fair.stream_sectors or sector == fair.active_sector


func build_standing() -> void:
	for route in MissionRoutes.STANDING.size():
		var roster: Array = ROUTES[route][1]
		var positions: Array = MissionRoutes.STANDING[route]
		for i in positions.size():
			var point: Vector2 = positions[i]
			var role: int = roster[(i + route) % roster.size()]
			var ground: Vector3 = fair.to_global(Vector3(point.x, .025, point.y))
			var enemy := add_enemy(FIRST_KIND + role, ground, true)
			if enemy == null:
				continue
			enemy.set_meta(&"fair_sector", route)
			enemy.show_sight_rings = world.show_enemy_sight
			enemy.facing_yaw = fposmod(i * 2.39996 + route, TAU)
			enemy.rotation.y = enemy.facing_yaw
			world._register_enemy(enemy)
	world.rescale_enemies()


static func is_fair_kind(kind: int) -> bool:
	if kind < FIRST_KIND:
		return false
	var slot := kind - FIRST_KIND
	return slot < (vendor_site_base() + VENDOR_ID_LIMIT + 1) * KIND_STRIDE \
		and (slot % KIND_STRIDE < Enemy.ROSTER.size() or slot % KIND_STRIDE in [COOKIE_ROLL, MAPLE_ROLL])


static func vendor_site_base() -> int:
	return SITES.size() + STALL_ANCHORS.size()


func add_enemy(kind: int, at: Vector3, standing := false) -> MayoEnemy:
	var slot := kind - FIRST_KIND
	var role := slot % KIND_STRIDE
	var flavour := 0
	if role in [COOKIE_ROLL, MAPLE_ROLL]:
		flavour = 1 if role == COOKIE_ROLL else 2
		role = R.DONUT
	var site_index := floori(float(slot) / KIND_STRIDE) - 1
	var vendor_index := site_index - vendor_site_base()
	if vendor_index >= _vendor_spawns.size():
		return null
	var key: String = DONUT_MODELS[flavour] if role == R.DONUT else Enemy.ROSTER[role][0]
	if _models.is_empty():
		var packed := load(MODEL_PATH) as PackedScene
		if packed == null:
			push_error("Missing Texas Fair enemy GLB")
			return null
		var prefab := packed.instantiate()
		for piece: MeshInstance3D in prefab.find_children("*", "MeshInstance3D", true, false):
			_models[String(piece.name)] = piece.mesh
		prefab.free()
	if role == R.DONUT and not _models.has(key):
		_models[key] = load("res://assets/enemies/Stage3_JamRoll/%s.res" % key)
	if not _models.has(key):
		push_error("Missing Texas Fair enemy mesh: " + key)
		return null
	var mesh: Mesh = _models[key]
	if not _shapes.has(key):
		var bounds := mesh.get_aabb()
		var shape := BoxShape3D.new()
		# Keep the height and most of the footprint. The inset keeps corners
		# of narrow food shapes from catching on adjacent enemies as they turn.
		shape.size = bounds.size * Vector3(0.87, 1.0, 0.87)
		_shapes[key] = shape
	var enemy := Enemy.new()
	if fair.stream_sectors:
		enemy.collision_mask |= fair.GARDEN_FENCE.ACTOR_MASK
	enemy.name = "Fair_%s_%d" % [key, world._enemies.size()]
	enemy.role = role
	enemy.donut_flavour = flavour
	enemy.set_meta(&"fair_sector", fair.active_sector)
	if vendor_index >= 0:
		enemy.set_meta(&"fair_sector", _vendor_spawns[vendor_index].sector)
		enemy.set_meta(&"fair_spawn_vendor", vendor_index)
	enemy.home = at
	enemy.encounters = self
	enemy.authority = world._is_authority()
	enemy.horde_alert = not standing
	if standing:
		enemy.set_meta(&"fair_standing", true)
	world.add_child(enemy)
	enemy.build_fair(mesh, _shapes[key], world.body_cell_size, world.contamination_brush_radius)
	enemy.global_position = at + Vector3.UP * enemy.stand_height()
	if is_instance_valid(world.play_support):
		enemy.attack_permission = world.play_support.request_special
	if standing:
		enemy.sight_range = 40.0
		return enemy
	_serial_alive.append(enemy)
	if role == R.GRILLER:
		_boss = enemy
		enemy.defeated.connect(_unlock_extraction)
	if vendor_index >= 0:
		if world._stage_input_enabled and _active_sector(_vendor_spawns[vendor_index].sector):
			var vendor := _vendor_spawns[vendor_index]
			enemy.emerge(vendor.spawn_window, .46, .62)
	elif site_index >= SITES.size():
		var stall_index := site_index - SITES.size()
		if stall_index < _stalls.size() and not _stalls[stall_index].is_empty():
			_emerge_from_stall(enemy, _stalls[stall_index])
	elif site_index >= 0 and not _sites[site_index].is_empty():
		var site := _sites[site_index]
		_open_site(site_index)
		if world._stage_input_enabled:
			var launch: Vector3 = site.inside
			launch.y = float(site.pivot.y) + 0.34
			_poof(launch)
			# Peers see the same short visual leap. The body starts at the
			# clear exit so its collider never gets trapped inside the prop.
			enemy.emerge(launch)
	return enemy


func _poof(at: Vector3) -> void:
	if DisplayServer.get_name() != "headless":
		_poofs.show_at(at)


func can_extract() -> bool:
	return fair.extraction_guard_down


func _unlock_extraction() -> void:
	fair.extraction_guard_down = true


func reset() -> void:
	active_enemies.clear()
	for debris: TomatoDebris in world._debris:
		debris.queue_free()
	world._debris.clear()
	_hazards.clear()
	_queued.clear()
	_waves.clear()
	_route_packs.clear()
	_return_packs.clear()
	_site_progress.clear()
	_serial_alive.clear()
	_boss = null
	_clock = 0.0
	_spawn_frame = -1
	_check_at = 0.0
	_stall_ready_at = 0.0
	for stall in _stalls:
		if stall.is_empty():
			continue
		stall.started = false
		stall.opened = false
		if stall.has("panel"):
			var panel: ContaminableObject = stall.panel
			panel.show()
			panel.collision_layer = 1
	fair.extraction_guard_down = false
	fair.apply_state(0, 0)
	for site in _sites:
		if site.is_empty():
			continue
		if site.has("motion"):
			site.motion.kill()
		site.lid.global_transform = site.rest
		for surface: Dictionary in site.paint:
			surface.node.global_transform = surface.rest
		site.started = false
		site.opened = false


func enemy_defeated(enemy: Enemy, index: int) -> void:
	if world._is_authority() and is_instance_valid(enemy) and not enemy.is_alive() and not enemy.vanished:
		var at := enemy.global_position
		hide_enemy(enemy, index, true)
		world._net.broadcast_combat_warning(at, Vector3(float(index), 0.0, 0.0), 0.0, ENEMY_BURST_CUE)


func hide_enemy(enemy: Enemy, index: int, burst: bool) -> void:
	if enemy.vanished:
		return
	active_enemies.erase(index)
	var at := enemy.global_position
	enemy.vanish()
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	if burst:
		var start := at + Vector3.UP * .2
		var ground := _wall_end(start, Vector3.DOWN * 20.0, enemy)
		var floor_y := ground.y if ground.y > start.y - 19.99 else at.y - enemy.stand_height()
		_poof(at)
		var color := DEBRIS_COLORS[enemy.role]
		if enemy.role == R.DONUT:
			color = Enemy.DonutFX.PALETTES[enemy.donut_flavour][0]
		world._leave_debris(at, clampf(enemy.radius, .35, 1.45), color, floor_y)


func _mission_allowed(mission: int) -> bool:
	if mission < 0:
		return true
	if mission == 3:
		return fair.missions == 7
	return fair.pending_mission < 0 and (fair.missions & (1 << mission)) == 0


func targets_for(enemy: MayoEnemy, targets: Array) -> Array:
	var available: Array = []
	for player: MayoPlayer in targets:
		if not player.is_incapacitated() and not fair.contains_refuge_player(player.global_position) \
				and enemy.get("home").distance_squared_to(player.global_position) < 64.0 ** 2:
			available.append(player)
	return available


func advance(delta: float, targets: Array) -> void:
	_clock += delta
	_advance_hazards(targets)
	var frame := Engine.get_process_frames()
	if frame != _spawn_frame:
		_spawn_frame = frame
		_spawns_left = SPAWNS_PER_FRAME
	for i in range(_queued.size() - 1, -1, -1):
		if _spawns_left <= 0:
			break
		var order := _queued[i]
		if not _active_sector(int(order.sector)) or float(order.due) > _clock:
			continue
		_queued.remove_at(i)
		_spawns_left -= 1
		world.tutorial_spawn_enemy(order.kind, order.at)
	if _clock < _check_at:
		return
	_check_at = _clock + .22
	_retire_distant(targets)
	var present := _serial_alive.size()
	if fair.stream_sectors:
		present = 0
		for enemy in _serial_alive:
			if is_instance_valid(enemy) and _active_sector(enemy.get_meta(&"fair_sector", 0)):
				present += 1
	var capacity := ALIVE_LIMIT + mini(maxi(0, targets.size() - 1), 3) * 4 - present
	if _pending_in_sector() >= capacity:
		return
	_advance_objectives(targets, capacity)
	_advance_stalls(targets, capacity)
	_advance_sites(targets, capacity)
	_advance_return_pack(targets, capacity)
	_advance_route_packs(targets, capacity)


func _pending_in_sector() -> int:
	if not fair.stream_sectors:
		return _queued.size()
	var count := 0
	for order in _queued:
		if _active_sector(int(order.sector)):
			count += 1
	return count


func _retire_distant(targets: Array) -> void:
	for i in range(_serial_alive.size() - 1, -1, -1):
		var enemy := _serial_alive[i]
		if not is_instance_valid(enemy) or not enemy.is_alive():
			_serial_alive.remove_at(i)
			continue
		if enemy == _boss or targets.is_empty() or not _active_sector(enemy.get_meta(&"fair_sector", 0)):
			continue
		var near_party := false
		for player: MayoPlayer in targets:
			if player.global_position.distance_squared_to(enemy.global_position) < RETIRE_DISTANCE ** 2:
				near_party = true
				break
		if not near_party:
			var index: int = world._enemies.find(enemy)
			if index >= 0:
				world.retire_tomatina_enemy(index)
				_serial_alive.remove_at(i)


func _advance_sites(targets: Array, capacity: int) -> void:
	for index in _sites.size():
		var site := _sites[index]
		if site.is_empty() or site.started or not _mission_allowed(SITES[index][1]):
			continue
		var followers: Array = SITES[index][3]
		if capacity - _pending_in_sector() < 1 + followers.size():
			continue
		var exit: Vector3 = site.exit
		var player := _near_player(targets, exit, 23.0 if index == 0 else 12.0)
		if player == null:
			continue
		var at := _clear_spawn(exit, player.global_position, SITES[index][2])
		if at == Vector3.INF:
			continue
		site.started = true
		_site_progress[String(SITES[index][0])] = Vector2i(1, 0)
		_emit(STIR, site.pivot, Vector3.ZERO, OPEN_TIME)
		_queue_spawn(SITES[index][2], at, OPEN_TIME, index)
		for follower in followers.size():
			var side: Vector3 = site.axis * (6.0 if follower % 2 == 0 else -6.0)
			var other := _clear_spawn(exit + side, player.global_position, followers[follower])
			if other != Vector3.INF:
				_queue_spawn(followers[follower], other, 1.1 + follower * .73, index)
		break


func _advance_objectives(targets: Array, capacity: int) -> void:
	for mission in OBJECTIVE_ROSTERS.size():
		if _waves.has(mission) or not _mission_allowed(mission) or not _active_sector(mission + 1):
			continue
		var roster: Array = OBJECTIVE_ROSTERS[mission]
		if capacity - _pending_in_sector() < roster.size():
			continue
		var objective: Vector3 = fair.points[mission if mission < 3 else fair.EXTRACTION]
		var player := _near_player(targets, objective, 27.0 if mission < 3 else 52.0)
		if player == null:
			continue
		if not _queue_vendor_pack(objective, player, roster, mission + 1, .48):
			continue
		_waves[mission] = true
		break


func _build_vendor_spawns() -> void:
	for vendor: Dictionary in fair.refill_stations:
		if not vendor.has("spawn_window"):
			continue
		var source := vendor.duplicate()
		source.sector = fair.SECTORS.at_position(fair.to_local(vendor.position))
		_vendor_spawns.append(source)
	assert(_vendor_spawns.size() <= VENDOR_ID_LIMIT, "Too many Texas Fair vendors for spawn IDs")


func _build_stalls() -> void:
	for i in STALL_ANCHORS.size():
		var anchor: Vector2 = STALL_ANCHORS[i]
		var choice := -1
		var best := 2.0 ** 2
		for j in fair.refill_stations.size():
			var vendor: Dictionary = fair.refill_stations[j]
			if not vendor.kiosk:
				continue
			var local: Vector3 = fair.to_local(vendor.position)
			if fair.REFUGE_INTERIOR.grow(18.0).has_point(local):
				continue
			var distance := anchor.distance_squared_to(Vector2(local.x, local.z))
			if distance < best:
				best = distance
				choice = j
		if choice < 0:
			_stalls.append({})
			continue
		var vendor: Dictionary = fair.refill_stations[choice]
		var at: Vector3 = vendor.position
		var facing: Vector3 = vendor.facing
		var heavy := i % 3 == 1
		var stadium := i >= STALL_ANCHORS.size() - STADIUM_STALLS
		var stall := {"at": at, "facing": facing, "heavy": heavy,
			"sector": 4 if stadium else fair.SECTORS.at_position(at),
			"stadium": stadium, "started": false, "opened": false}
		if heavy:
			stall.panel = _build_stall_shutter(at, facing)
		_stalls.append(stall)


func _build_stall_shutter(at: Vector3, facing: Vector3) -> ContaminableObject:
	var panel := ContaminableObject.new()
	panel.size = Vector3(3.22, 1.72, .22)
	panel.position = to_local(at - facing * .25 + Vector3.UP * .88)
	panel.rotation.y = atan2(facing.x, facing.z)
	fair._register_paint_target(self, panel, true)
	world._walls.append(panel)
	var tones := [Color("#885035"), Color("#a16a44"), Color("#704129")]
	for i in 8:
		_stall_board(panel, Vector3((i - 3.5) * .4, 0, 0), Vector3(.397, 1.72, .22), tones[i % 3])
	for y: float in [-.53, .52]:
		_stall_board(panel, Vector3(0, y, .137), Vector3(3.21, .16, .073), tones[2])
	var brace := _stall_board(panel, Vector3(0, 0, .162), Vector3(3.15, .105, .07), tones[1])
	brace.rotation.z = .35
	return panel


func _stall_board(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var finish := StandardMaterial3D.new()
	finish.albedo_color = tint
	finish.roughness = .91
	mesh.material = finish
	model.mesh = mesh
	model.position = at
	parent.add_child(model)
	return model


func _advance_stalls(targets: Array, capacity: int) -> void:
	if _clock < _stall_ready_at:
		return
	for i in _stalls.size():
		var stall := _stalls[i]
		if stall.is_empty() or not _active_sector(int(stall.sector)) or stall.started or (stall.stadium and not _mission_allowed(3)):
			continue
		var roster: Array = STALL_ROSTERS[int(stall.heavy)]
		if capacity - _pending_in_sector() < roster.size():
			continue
		var facing: Vector3 = stall.facing
		var side := facing.cross(Vector3.UP)
		var at: Vector3 = stall.at
		for player: MayoPlayer in targets:
			if player.is_incapacitated() or fair.contains_refuge_player(player.global_position):
				continue
			var relative := player.global_position - at
			var front := relative.dot(facing)
			if front < .25 or front > 8.0 or absf(relative.dot(side)) > 3.8 or absf(relative.y) > 2.0:
				continue
			var lead := _clear_spawn(at + facing * 3.8, player.global_position, roster[0], 2.3, 2.3)
			if lead == Vector3.INF:
				continue
			stall.started = true
			_stall_ready_at = _clock + 4.0
			_emit(STALL_RATTLE, at, facing, .82)
			_queue_spawn(roster[0], lead, .82, i + SITES.size())
			for j in range(1, roster.size()):
				var across := -1.0 if j % 2 == 0 else 1.0
				var seed := at + facing * (3.6 + j * .8) + side * across * (1.6 + j * .6)
				var spot := _clear_spawn(seed, player.global_position, roster[j], 4.0, 2.6)
				if spot != Vector3.INF:
					_queue_spawn(roster[j], spot, 1.14 + j * .36, i + SITES.size())
			return


func _emerge_from_stall(enemy: Enemy, stall: Dictionary) -> void:
	var at: Vector3 = stall.at
	var facing: Vector3 = stall.facing
	if not stall.opened and (not stall.heavy or enemy.role == R.BRISKET):
		stall.opened = true
		if stall.has("panel"):
			_burst_stall_shutter(stall.panel, facing)
	if not world._stage_input_enabled:
		return
	_poof(at + Vector3.UP * .75)
	var behind_counter := at - facing * .85 + Vector3.UP * .20
	enemy.emerge(behind_counter, .36, .85)
	if enemy.authority and enemy.role == R.BRISKET:
		var heading := facing
		var target := _near_player(_players(), at, 13.0)
		if target != null:
			var aim := (target.global_position - enemy.global_position).slide(Vector3.UP).normalized()
			if aim.dot(facing) > .55:
				heading = aim
		enemy.hold_attack(.58, Enemy.ROSTER[R.BRISKET][5])
		_queue_drive(enemy, enemy.global_position - Vector3.UP * enemy.stand_height(), heading, 6.8, .58)


func _burst_stall_shutter(panel: ContaminableObject, facing: Vector3) -> void:
	panel.hide()
	panel.set_deferred("collision_layer", 0)
	if DisplayServer.get_name() == "headless" or not world._stage_input_enabled:
		return
	world._play_combat_warning(panel.global_position, 220.0, .22, SHUTTER_BURST_SOUND)
	var fragments := Node3D.new()
	add_child(fragments)
	var flight := fragments.create_tween().set_parallel()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(panel.global_position)
	for source: MeshInstance3D in panel.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		if not source.mesh is BoxMesh:
			continue
		var piece := source.duplicate() as MeshInstance3D
		fragments.add_child(piece)
		piece.global_transform = source.global_transform
		var start := piece.global_position
		var speed := facing * rng.randf_range(3.4, 7.0) + Vector3.UP * rng.randf_range(1.5, 4.7)
		speed += facing.cross(Vector3.UP) * rng.randf_range(-3.0, 3.0)
		var spin := rng.randf_range(-6.0, 6.0)
		flight.tween_method(func(t: float) -> void:
			piece.global_position = start + speed * t + Vector3.DOWN * (6.5 * t * t)
			piece.rotate_object_local(Vector3.RIGHT, spin * .016)
			piece.scale = Vector3.ONE * (1.0 - smoothstep(.50, .82, t)), 0.0, .82, .82)
	flight.chain().tween_callback(fragments.queue_free)


func _advance_route_packs(targets: Array, capacity: int) -> void:
	if _clock < 2.0:
		return
	for route in ROUTES.size():
		if not _active_sector(route) or (route == ROUTES.size() - 1 and not _mission_allowed(3)):
			continue
		var roster: Array = ROUTES[route][1]
		# Leave enough slots for the next authored ambush or objective fight.
		if capacity - _pending_in_sector() < roster.size() + 10:
			return
		var anchors: Array = ROUTES[route][0]
		for i in anchors.size():
			var key := Vector2i(route, i)
			if _route_packs.has(key):
				continue
			var at: Vector3 = fair.to_global(Vector3(anchors[i].x, .05, anchors[i].y))
			# Start the court encounter on approach to the arch, outside the spawn row.
			var reach := 6.0 if route == 0 and i == 0 else ROUTE_REACH
			var player := _near_player(targets, at, reach)
			if player != null and _queue_vendor_pack(at, player, roster, route, .33):
				_route_packs[key] = true
				return


func _advance_return_pack(targets: Array, capacity: int) -> void:
	var mission: int = fair.pending_mission
	if mission < 0 or _return_packs.has(mission) or not _active_sector(mission + 1):
		return
	var roster: Array = RETURN_ROSTERS[mission]
	if capacity - _pending_in_sector() < roster.size():
		return
	var objective: Vector3 = fair.points[mission]
	var hub: Vector3 = fair.points[fair.HUB_SUPPLY]
	for player: MayoPlayer in targets:
		var at := player.global_position
		var distance := objective.distance_to(at)
		if player.is_incapacitated() or distance < 19.0 or distance > 64.0:
			continue
		if at.distance_squared_to(hub) >= objective.distance_squared_to(hub):
			continue
		var toward_hub := (hub - at).slide(Vector3.UP).normalized()
		if _queue_vendor_pack(at + toward_hub * 11.0, player, roster, mission + 1, .33):
			_return_packs[mission] = true
			return


func _queue_vendor_pack(center: Vector3, player: MayoPlayer, roster: Array, sector: int, interval: float) -> bool:
	var candidates: Array[Vector2] = []
	for index in _vendor_spawns.size():
		var source := _vendor_spawns[index]
		if source.sector != sector or fair.contains_refuge_player(source.position):
			continue
		var distance: float = center.distance_squared_to(source.position)
		candidates.append(Vector2(distance, index))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var warned: Dictionary[int, bool] = {}
	for i in roster.size():
		var delay := OPEN_TIME + i * interval
		var nearby := mini(candidates.size(), 8)
		var order := range(nearby)
		var preferred: StringName = VENDOR_TYPES[i % VENDOR_TYPES.size()]
		for candidate in nearby:
			if candidates[candidate].x > 32.0 ** 2:
				break
			if _vendor_spawns[int(candidates[candidate].y)].vendor_type == preferred:
				order.remove_at(candidate)
				order.push_front(candidate)
				break
		for candidate: int in order:
			var index := int(candidates[candidate].y)
			var source := _vendor_spawns[index]
			var facing: Vector3 = source.facing
			var lateral := float(posmod(i, 3) - 1) * 2.6
			var seed: Vector3 = source.position + facing * (4.6 + float(i / 3) * 1.6) \
				+ facing.cross(Vector3.UP) * lateral
			var at := _clear_spawn(seed, player.global_position, roster[i], 2.8, 5.0)
			if not at.is_finite():
				continue
			if not warned.has(index):
				_emit(STALL_RATTLE, source.spawn_window, facing, delay)
				warned[index] = true
			_queue_spawn(roster[i], at, delay, vendor_site_base() + index)
			break
		if i == 0 and warned.is_empty():
			return false
	return not warned.is_empty()


func _near_player(targets: Array, at: Vector3, reach: float) -> MayoPlayer:
	for player: MayoPlayer in targets:
		if not player.is_incapacitated() and not fair.contains_refuge_player(player.global_position) \
				and player.global_position.distance_squared_to(at) < reach * reach:
			return player
	return null


func _clear_spawn(seed: Vector3, player: Vector3, role: int, spread := 4.6, player_gap := 3.3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var party := _players()
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CylinderShape3D.new()
	capsule.radius = 1.68 if role in [R.BRISKET, R.GRILLER] else 1.0
	capsule.height = 2.0
	query.shape = capsule
	query.collision_mask = 1 | fair.GARDEN_FENCE.ACTOR_MASK
	for i in 13:
		var offset := Vector3(sin(i*2.4), 0.0, cos(i*2.4)) * spread * (0.0 if i == 0 else .7 + .05 * i)
		var test := seed + offset
		if fair.stream_sectors and not fair.GARDEN_FENCE.contains(fair.active_sector, fair.to_local(test)):
			continue
		if test.distance_squared_to(player) < player_gap ** 2:
			continue
		var down := PhysicsRayQueryParameters3D.create(test + Vector3.UP * 7.0, test - Vector3.UP * 6.0, 1)
		var floor_hit := space.intersect_ray(down)
		if floor_hit.is_empty() or not floor_hit.collider.is_in_group("mayo_floor"):
			continue
		var at: Vector3 = floor_hit.position
		if fair.REFUGE_INTERIOR.grow(8.0).has_point(fair.to_local(at)):
			continue
		if _near_player(party, at, player_gap) != null:
			continue
		var reserved := false
		for order in _queued:
			if at.distance_squared_to(order.at) < 3.25 ** 2:
				reserved = true
				break
		if reserved:
			continue
		query.transform.origin = at + Vector3.UP * 1.09
		if space.intersect_shape(query, 1).is_empty():
			return at
	return Vector3.INF


func _queue_spawn(role: int, at: Vector3, wait: float, site := -1) -> void:
	_queued.append({"kind": FIRST_KIND + (site + 1) * KIND_STRIDE + role,
		"at": at, "due": _clock + wait, "sector": fair.active_sector})


func _open_site(index: int, restored := false) -> void:
	var site := _sites[index]
	if site.opened:
		return
	site.opened = true
	_site_progress[String(SITES[index][0])] = Vector2i(1, 1)
	var pivot: Vector3 = site.pivot
	var hinge := Basis(site.axis, 1.95)
	var xf := Transform3D(hinge, pivot - hinge * pivot)
	for surface: Dictionary in site.paint:
		surface.node.global_transform = xf * surface.rest
	if restored:
		site.lid.global_transform = xf * site.rest
		return
	var lift := create_tween()
	site.motion = lift
	lift.tween_property(site.lid, "global_transform", xf * site.rest, .25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _emit(cue: int, at: Vector3, direction: Vector3, duration: float) -> void:
	show_cue(at, direction, duration, cue)
	world._net.broadcast_combat_warning(at, direction, duration, cue)


func show_cue(at: Vector3, direction: Vector3, duration: float, cue: int) -> void:
	if cue == ENEMY_BURST_CUE:
		var enemy := world.enemy_at(int(direction.x)) as Enemy
		if is_instance_valid(enemy) and not enemy.vanished:
			enemy.global_position = at
			enemy.health = 0.0
			hide_enemy(enemy, int(direction.x), true)
		return
	if DisplayServer.get_name() == "headless":
		return
	if cue >= STRIKE_CUE or cue in [STREAK, LOB]:
		var camera := get_viewport().get_camera_3d()
		if camera != null and camera.global_position.distance_squared_to(at) > 90.0 ** 2:
			return
	if cue == DONUT_BURST_CUE:
		Enemy.DonutFX.burst(self, at, DONUT_RADIUS, direction.y, clampi(roundi(direction.x), 0, DONUT_MODELS.size() - 1))
		world._play_combat_warning(at, 155.0, .25, DONUT_SOUND)
		return
	if cue == POSE_CUE:
		var index := int(direction.x)
		if index >= 0 and index < world._enemies.size():
			var enemy := world._enemies[index] as Enemy
			if is_instance_valid(enemy) and enemy.is_alive():
				enemy.show_attack_pose(duration)
				# 역할마다 목소리 높이가 조금씩 다르다(실제 소리라 예전 삐 소리보다 폭을 좁혔다).
				world._play_combat_warning(at, 196.0 + enemy.role * 6.0, duration, CREATURE_WINDUP_SOUND)
		return
	if cue >= STRIKE_CUE and cue < POSE_CUE:
		_show_footprint(at, direction, duration, cue)
		return
	if cue == STALL_RATTLE:
		_poof(at + Vector3.UP * .32)
		world._play_combat_warning(at, 220.0, duration, SHUTTER_RATTLE_SOUND)
		return
	if cue == STIR:
		for site in _sites:
			if site.is_empty() or site.opened or at.distance_squared_to(site.pivot) > .01:
				continue
			var shake := create_tween()
			site.motion = shake
			for i in 6:
				var offset := Vector3.UP * (.075 if i % 2 == 0 else 0.0)
				shake.tween_property(site.lid, "global_position", site.rest.origin + offset, duration / 6.0)
			break
		world._play_combat_warning(at, 220.0, duration, CRATE_RATTLE_SOUND)
		return
	if cue in [STREAK, LOB]:
		var shot := _effect_ball(at, .19 if cue == STREAK else .27,
			Color("abe3ed") if cue == STREAK else Color("fff0a4"))
		var tick := create_tween()
		var animate := func(t: float) -> void:
			shot.global_position = at + direction * t
			if cue == LOB:
				shot.global_position.y += 3.1 * sin(t * PI)
		tick.tween_method(animate, 0.0, 1.0, duration)
		tick.tween_callback(shot.queue_free)
		return
	var radius := maxf(direction.length(), 0.66)
	var sign := _make_warning_ring()
	add_child(sign)
	sign.global_position = at + Vector3.UP * .06
	sign.scale = Vector3(radius, radius * .12, radius)
	get_tree().create_timer(duration).timeout.connect(sign.queue_free)


func _make_warning_ring() -> MeshInstance3D:
	if _warning_ring == null:
		_warning_ring = TorusMesh.new()
		_warning_ring.inner_radius = .94
		_warning_ring.outer_radius = 1.0
		_warning_ring.rings = 24
		_warning_ring.ring_segments = 8
		_warning_ring.material = _effect_material(Color("ffe179"))
	var sign := MeshInstance3D.new()
	sign.mesh = _warning_ring
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sign


func add_spawn_warmup(viewport: SubViewport) -> void:
	var ring := _make_warning_ring()
	ring.scale = Vector3(.21, .025, .21)
	ring.rotation.x = PI * .4
	ring.position = Vector3(-.7, .1, 0)
	viewport.add_child(ring)
	_poofs.warm(viewport)


func _show_footprint(at: Vector3, direction: Vector3, duration: float, cue: int) -> void:
	var phase := floori(float(cue - STRIKE_CUE) / 4.0)
	var shape := (cue - STRIKE_CUE) % 4
	if _footprint_material == null:
		_footprint_material = _effect_material(Color.WHITE)
		_footprint_material.vertex_color_use_as_albedo = true
		_footprint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_footprint_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var marker := MeshInstance3D.new()
	marker.mesh = Footprint.mesh(shape, direction, FOOTPRINT_FILL[phase], FOOTPRINT_EDGE[phase])
	marker.material_override = _footprint_material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	marker.global_position = at + Vector3.UP * .075
	var lifetime := marker.create_tween()
	lifetime.tween_interval(duration)
	lifetime.tween_callback(marker.queue_free)


func _effect_material(tint: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = tint
	return ink


func _effect_ball(at: Vector3, radius: float, tint: Color) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 8
	shape.rings = 4
	var piece := MeshInstance3D.new()
	piece.mesh = shape
	piece.material_override = _effect_material(tint)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	piece.global_position = at
	return piece


func begin_attack(enemy: Enemy, aim: Vector3, windup: float) -> float:
	var base := enemy.global_position - Vector3.UP * enemy.stand_height()
	var heading := Vector3(aim.x - base.x, 0.0, aim.z - base.z).normalized()
	if heading.is_zero_approx():
		heading = -enemy.global_basis.z
	var target_floor := aim - Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5)
	var index: int = world._enemies.find(enemy)
	_emit(POSE_CUE, base, Vector3(float(index), 0.0, 0.0), windup)
	match enemy.role:
		R.DONUT:
			# Commit to a straight line so a sidestep after the tell works.
			var span := _open_lane(enemy, base, heading, Enemy.DONUT_RANGE)
			if span > .15:
				var width := enemy.radius + MayoPlayer.CAPSULE_RADIUS
				_queue_strike(enemy, Shape.LANE, base, heading * span + Vector3.UP * width,
					windup, 0.0, {"type": "drive"})
		R.CORNDOG:
			_queue_strike(enemy, Shape.SECTOR, base,
				_sector(heading.rotated(Vector3.UP, .36), 3.65, .77), windup, 8.0)
			_queue_strike(enemy, Shape.SECTOR, base,
				_sector(heading.rotated(Vector3.UP, -.36), 3.65, .77), windup + .42, 8.0, {"lead": .42})
			return windup + .42
		R.PICKLE:
			var span := _open_lane(enemy, base, heading, 9.2)
			if span > .15:
				_queue_strike(enemy, Shape.LANE, base, heading * span + Vector3.UP * .99,
					windup, 9.0, {"slow": true})
		R.BRISKET, R.CHURRO:
			_queue_drive(enemy, base, heading, 9.6 if enemy.role == R.BRISKET else 4.6, windup)
		R.POPCORN:
			var across := heading.cross(Vector3.UP)
			for i in 3:
				var landing := _surface_at(target_floor + across * (float(i) - 1.0) * 2.55)
				if landing.is_finite():
					_queue_strike(enemy, Shape.DISC, landing, Vector3.RIGHT * 1.32,
						windup + i * .29, 10.0, {"lead": .66, "lob": true})
			return windup + .58
		R.FOAM:
			for i in 3:
				var spot := _surface_at(base + heading * (1.8 + i * 1.72))
				if not spot.is_finite() or not _clear_line(base + Vector3.UP * .52, spot + Vector3.UP * .52, enemy):
					break
				_queue_strike(enemy, Shape.DISC, spot, Vector3.RIGHT * 1.10,
					windup, 0.0, {"type": "pool"})
		R.GRILLER:
			_queue_strike(enemy, Shape.DISC, base, Vector3.RIGHT * 3.6,
				windup, 17.0, {"push": 5.5})
			_queue_strike(enemy, Shape.RING, base, Vector3(6.6, 3.6, 0.0),
				windup + .68, 13.0, {"lead": .68, "push": 4.0})
			return windup + .68
		R.PICKLE_CHIP:
			var bite := base + heading * 1.05
			_queue_strike(enemy, Shape.DISC, bite, Vector3.RIGHT * 1.06, windup, 6.0)
		R.COOKIE:
			_queue_strike(enemy, Shape.DISC, base, Vector3.RIGHT * 2.85, windup, 9.0, {"push": 3.4})
		R.TURKEY:
			_queue_strike(enemy, Shape.SECTOR, base, _sector(heading, 4.65, 1.16),
				windup, 14.0, {"push": 4.5})
		R.LEMONADE:
			var origin := base + Vector3.UP * .95
			var shot := (aim - origin).normalized() * 15.0
			var end := _wall_end(origin, shot, enemy)
			var flat := Vector3(end.x - origin.x, 0.0, end.z - origin.z)
			if flat.length_squared() > .04:
				_queue_strike(enemy, Shape.LANE, base,
					flat + Vector3.UP * (MayoPlayer.CAPSULE_RADIUS + .19), windup, 10.0,
					{"type": "fire_ice", "origin": origin, "finish": end})
	return windup


func _sector(heading: Vector3, reach: float, half_angle: float) -> Vector3:
	return heading * reach + Vector3.UP * half_angle


func _queue_drive(enemy: Enemy, base: Vector3, heading: Vector3, reach: float, windup: float) -> void:
	var width := enemy.radius + MayoPlayer.CAPSULE_RADIUS
	var span := _open_lane(enemy, base, heading, reach)
	if span > .15:
		_queue_strike(enemy, Shape.LANE, base, heading * span + Vector3.UP * width,
			windup, 0.0, {"type": "drive"})


func _open_lane(enemy: Enemy, base: Vector3, heading: Vector3, reach: float) -> float:
	var end := _wall_end(base + Vector3.UP * .56, heading * reach, enemy)
	return clampf((end - base).dot(heading), 0.0, reach)


func _queue_strike(owner: Enemy, shape: int, at: Vector3, direction: Vector3, delay: float,
		damage: float, options: Dictionary = {}) -> void:
	var lead := float(options.get("lead", delay))
	var strike := {
		"type": options.get("type", "strike"), "due": _clock + delay, "owner": owner,
		"start": owner.global_position, "at": at, "direction": direction, "shape": shape,
		"damage": damage, "push": options.get("push", 0.0), "slow": options.get("slow", false),
		"lob": options.get("lob", false), "committed": false,
		"origin": options.get("origin"), "finish": options.get("finish"),
	}
	_hazards.append(strike)
	if lead < delay:
		_hazards.append({"type": "warn", "due": _clock + delay - lead, "strike": strike})
	else:
		_warn_strike(strike, lead)


func _warn_strike(strike: Dictionary, lead: float) -> void:
	_emit(STRIKE_CUE + int(strike.shape), strike.at, strike.direction, lead)
	if strike.lob:
		var origin: Vector3 = strike.start + Vector3.UP * .38
		_emit(LOB, origin, strike.at - origin, lead)
		strike.committed = true


func _attack_source_ready(strike: Dictionary) -> bool:
	if strike.committed:
		return true
	var owner := strike.owner as Enemy
	var tolerance := .36 if strike.type in ["drive", "fire_ice"] else 1.25
	return is_instance_valid(owner) and owner.is_alive() and not owner.vanished and not is_instance_valid(owner.bait) \
		and owner.global_position.distance_squared_to(strike.start) <= tolerance * tolerance


func _players() -> Array:
	var players: Array = []
	for shooter in world._shooters.values():
		var player: MayoPlayer = shooter.player
		if _can_hit(player):
			players.append(player)
	return players


func _can_hit(player: MayoPlayer) -> bool:
	return not player.is_incapacitated() and not fair.contains_refuge_player(player.global_position)


func _surface_at(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .75, at - Vector3.UP * 1.35, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not hit.collider.is_in_group("mayo_floor"):
		return Vector3.INF
	return hit.position


func _wall_end(start: Vector3, travel: Vector3, owner: Enemy = null, player: MayoPlayer = null) -> Vector3:
	var skip: Array[RID] = []
	if is_instance_valid(owner):
		skip.append(owner.get_rid())
	if is_instance_valid(player):
		skip.append(player.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(start, start + travel, 1, skip)
	var space := get_world_3d().direct_space_state
	# Bodies are processed separately. A teammate in the way isn't terrain cover.
	for index in 6:
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return ray.to
		if hit.collider is not MayoPlayer and hit.collider is not MayoEnemy:
			return hit.position
		skip.append(hit.rid)
		ray.exclude = skip
	return start


func _clear_line(start: Vector3, end: Vector3, owner: Enemy = null, player: MayoPlayer = null) -> bool:
	return _wall_end(start, end - start, owner, player).is_equal_approx(end)


func _hit_strike(strike: Dictionary, targets: Array) -> void:
	var at: Vector3 = strike.at
	var owner := strike.owner as Enemy
	for player: MayoPlayer in targets:
		if not _can_hit(player):
			continue
		var offset := player.global_position - at - Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5)
		if offset.y < -.70 or offset.y > .92 or not Footprint.contains(strike.shape, strike.direction, offset):
			continue
		if not _clear_line(at + Vector3.UP * .53, player.global_position - Vector3.UP * .28, owner, player):
			continue
		if strike.push > 0.0:
			player.apply_enemy_impact(offset, strike.push, 1.1)
		world._damage_player(player, strike.damage)
		if strike.slow:
			player.splash_mustard()


func donut_contact(enemy: Enemy, from: Vector3, to: Vector3) -> bool:
	var start := Vector2(from.x, from.z)
	var end := Vector2(to.x, to.z)
	for player: MayoPlayer in _players():
		var at := player.global_position
		var point := Vector2(at.x, at.z)
		var near := start if start == end else Geometry2D.get_closest_point_to_segment(point, start, end)
		# Use the fixed dough profile for contact, ignoring the soft jam blisters.
		var heading := Vector2(enemy.drive_footprint.x, enemy.drive_footprint.z).normalized()
		var gap := point - near
		var side := gap.cross(heading) / (enemy.radius + MayoPlayer.CAPSULE_RADIUS)
		var forward := gap.dot(heading) / (enemy.stand_height() + MayoPlayer.CAPSULE_RADIUS)
		if absf(at.y - to.y) <= (enemy.height + enemy._target_height(player)) * .5 \
				and side * side + forward * forward <= 1.0 \
				and _clear_line(to, at, enemy, player):
			return true
	return false


func burst_donut(enemy: Enemy) -> void:
	if not world._is_authority() or enemy.role != R.DONUT or not enemy.is_alive() or enemy.vanished:
		return
	var at := enemy.global_position
	# Health setter queues the normal replicated removal. Shooting it first disarms it.
	enemy.health = 0.0
	_emit(DONUT_BURST_CUE, at, Vector3(enemy.donut_flavour, enemy.stand_height(), 0.), .65)
	for player: MayoPlayer in _players():
		var offset := player.global_position - at
		# Measure to the player's vertical axis so shorter party members take the same hit.
		var half := enemy._target_height(player) * .5
		offset.y -= clampf(offset.y, -half, half)
		if offset.length_squared() <= DONUT_RADIUS ** 2 and _clear_line(at, player.global_position, enemy, player):
			player.apply_enemy_impact(offset, 5.4, 1.2)
			world._damage_player(player, DONUT_DAMAGE)


func drive_contact(enemy: Enemy, from: Vector3, to: Vector3, heading: Vector3) -> bool:
	var heavy := enemy.role == R.BRISKET
	var width := enemy.drive_footprint.y
	var start := Vector3(from.x, 0.0, from.z)
	var end := Vector3(to.x, 0.0, to.z)
	for player: MayoPlayer in _players():
		var at := player.global_position
		var height := at.y - MayoPlayer.CAPSULE_HEIGHT * .5 - (to.y - enemy.stand_height())
		if height < -.68 or height > .92 \
				or not Footprint.contains(Shape.LANE, enemy.drive_footprint, at - enemy.drive_origin):
			continue
		var flat := Vector3(at.x, 0.0, at.z)
		if (flat - start).dot(heading) < -.12:
			continue
		var near := Geometry3D.get_closest_point_to_segment(flat, start, end)
		if near.distance_squared_to(flat) > width * width:
			continue
		if not _clear_line(enemy.global_position, at - Vector3.UP * .30, enemy, player):
			continue
		player.apply_enemy_impact(heading, 7.5 if heavy else 3.6, 1.2)
		world._damage_player(player, 16.0 if heavy else 8.0)
		return true
	return false


func _advance_hazards(targets: Array) -> void:
	for i in range(_hazards.size() - 1, -1, -1):
		var hazard := _hazards[i]
		if hazard.type == "pool_active":
			if _clock >= float(hazard.due):
				_hazards.remove_at(i)
			else:
				_slow_pool(hazard, targets)
			continue
		if hazard.type == "ice":
			var finished := _advance_ice(hazard, targets)
			if finished:
				_hazards.remove_at(i)
			continue
		if _clock < float(hazard.due):
			continue
		_hazards.remove_at(i)
		if hazard.type == "warn":
			var strike: Dictionary = hazard.strike
			if _attack_source_ready(strike):
				_warn_strike(strike, maxf(.05, float(strike.due) - _clock))
			continue
		if not _attack_source_ready(hazard):
			continue
		match String(hazard.type):
			"drive":
				var enemy: Enemy = hazard.owner
				enemy.launch_drive(hazard.at, hazard.direction)
			"fire_ice":
				_fire_ice(hazard.origin, hazard.finish)
			"pool":
				_emit(POOL_CUE + int(hazard.shape), hazard.at, hazard.direction, 3.6)
				hazard.type = "pool_active"
				hazard.due = _clock + 3.6
				_hazards.append(hazard)
			_:
				_emit(IMPACT_CUE + int(hazard.shape), hazard.at, hazard.direction, .18)
				_hit_strike(hazard, targets)


func _slow_pool(pool: Dictionary, targets: Array) -> void:
	var at: Vector3 = pool.at
	for player: MayoPlayer in targets:
		if not _can_hit(player):
			continue
		var offset := player.global_position - at - Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5)
		if absf(offset.y) <= .38 and Footprint.contains(pool.shape, pool.direction, offset) \
				and _clear_line(at + Vector3.UP * .25, player.global_position, null, player):
			player.mustard_slow = maxf(player.mustard_slow, .32)


func _fire_ice(start: Vector3, finish: Vector3) -> void:
	var travel := maxf(.04, start.distance_to(finish) / 16.0)
	_emit(STREAK, start, finish - start, travel)
	_hazards.append({"type": "ice", "start": start, "at": start, "finish": finish,
		"began": _clock, "due": _clock + travel, "hit": {}})


func _advance_ice(shot: Dictionary, targets: Array) -> bool:
	var phase := clampf((_clock - float(shot.began)) / (float(shot.due) - float(shot.began)), 0.0, 1.0)
	var start: Vector3 = shot.start
	var previous: Vector3 = shot.at
	var point := start.lerp(shot.finish, phase)
	if point.is_equal_approx(previous):
		return phase >= 1.0
	for player: MayoPlayer in targets:
		if shot.hit.has(player.peer_id) or not _can_hit(player):
			continue
		var spine := Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * .5 - MayoPlayer.CAPSULE_RADIUS)
		var closest := Geometry3D.get_closest_points_between_segments(previous, point,
			player.global_position - spine, player.global_position + spine)
		if closest[0].distance_squared_to(closest[1]) <= (MayoPlayer.CAPSULE_RADIUS + .19) ** 2 \
				and _clear_line(closest[0], closest[1], null, player):
			world._damage_player(player, 10.0)
			shot.hit[player.peer_id] = true
	shot.at = point
	return phase >= 1.0
