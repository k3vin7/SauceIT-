extends Node3D

const Enemy := preload("res://scripts/texas_fair_enemy.gd")
const SauceCatch := preload("res://scripts/texas_sauce_catch.gd")
const MissionRoutes := preload("res://scripts/texas_fair_routes.gd")
const Footprint := preload("res://scripts/texas_fair_attack_footprint.gd")
const Chili := preload("res://scripts/texas_chili.gd")
const PopLote := preload("res://scripts/texas_poplote.gd")
const Popcorn := preload("res://scripts/texas_popcorn.gd")
const SHUTTER_RATTLE_SOUND := preload("res://assets/audio/combat/shutter_rattle.wav")
const CRATE_RATTLE_SOUND := preload("res://assets/audio/combat/crate_rattle.wav")
const CREATURE_WINDUP_SOUND := preload("res://assets/audio/combat/creature_windup.wav")
const Shape := Footprint.Shape
const R := Enemy.Role
const FIRST_KIND := 100
const KIND_STRIDE := 16
const WARN := 500
const STALL_RATTLE := 508
const STRIKE_CUE := 510
const POSE_CUE := 522
const ENEMY_BURST_CUE := 523
const DONUT_BURST_CUE := 524
const CHILI_CUE := 525
const POP_START := 526
const POP_BURST := 527
const POP_STATE := 528
## Something bursts out of a hay pile or a crate: a mission horde's spot.
const HORDE_CUE := 529
# These spare spawn slots preserve the topping in replicated and late-join spawns.
# All three resolve to one combat role.
const COOKIE_ROLL := 12
const MAPLE_ROLL := 13
const DONUT_MODELS := ["JamRoll", "CookieRoll", "MapleRoll"]
const BURGER_MODELS := ["Flap", "Flip", "Flop"]
const BURGER_DAMAGE := 12.0
const DONUT_RADIUS := 2.8
const DONUT_DAMAGE := 24.0
const DONUT_SOUND := preload("res://assets/audio/combat/donut_burst.wav")
const POPLOTE_PULL := preload("res://assets/audio/combat/poplote_pull.wav")
const OPEN_TIME := 0.6
const ALIVE_LIMIT := 38
const SPAWNS_PER_FRAME := 2
const COURT_REACH := 29.0
const ROUTE_REACH := 11.0
const GUARD_SIGHT := 21.0
const RETIRE_DISTANCE := 170.0
const NO_TARGETS := []
# Keep network IDs stable. The first 32 site IDs belonged to retired ambushes.
const VENDOR_BASE := 32
const VENDOR_ID_LIMIT := 512
const VENDOR_TYPES := [&"stall", &"cart", &"truck"]

# Route anchors, donut variant and original position in the six-slot wave.
# That position determines the vendor preference, emergence delay and facing.
const ROUTES := [
	[[Vector2(0, 299), Vector2(-7, 218)], R.DONUT, 3],
	[[Vector2(-69, 149)], COOKIE_ROLL, 5],
	[[Vector2(-49, 78), Vector2(-22, 74), Vector2(-22, 61), Vector2(-22, 48)], MAPLE_ROLL, 5],
	[[Vector2(71, 152)], R.DONUT, 4],
	[[Vector2(21, 74), Vector2(58, 25)], COOKIE_ROLL, 2],
]

static var _models: Dictionary[String, Mesh] = {}
static var _rigs: Dictionary[String, PackedScene] = {}
static var _shapes: Dictionary[String, Shape3D] = {}
var world
var fair
var active_enemies: Array[int] = []
var _vendor_spawns: Array[Dictionary] = []
var _vendors_by_sector: Array[Array] = []
var _queued: Array[Dictionary] = []
var _route_packs: Dictionary[Vector2i, bool] = {}
var _hazards: Array[Dictionary] = []
var chili_shots: Array[Chili] = []
var popcorn: Dictionary[int, Popcorn] = {}
var _footprint_material: StandardMaterial3D
var _poofs: SpawnPoof
var _clock := 0.0
var _spawn_frame := -1
var _spawns_left := SPAWNS_PER_FRAME
var _check_at := 0.0
var _serial_alive: Array[MayoEnemy] = []


func build() -> void:
	_poofs = SpawnPoof.new()
	_poofs.world = world
	add_child(_poofs)
	_build_vendor_spawns()
	build_standing()
	refresh_sector()


func refresh_sector() -> void:
	if not fair.stream_sectors:
		return
	active_enemies.clear()
	for index in world._enemies.size():
		var enemy: MayoEnemy = world._enemies[index]
		var awake := _active_sector(int(enemy.get_meta(&"fair_sector", 0))) and not enemy.vanished
		enemy.visible = awake
		enemy.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
		if awake:
			active_enemies.append(index)
	_clear_hazards()


func _active_sector(sector: int) -> bool:
	return not fair.stream_sectors or sector == fair.active_sector


func build_standing() -> void:
	_build_guards(MissionRoutes.STANDING, R.DONUT)
	_build_guards(MissionRoutes.BURGERS, R.BURGER)
	_build_guards(MissionRoutes.CHILI_DOGS, R.CHILI)
	_build_guards(MissionRoutes.POPLOTES, R.POPLOTE)
	# Burger models cycle with the roster index. Register them together so
	# the new groups don't all get the same model at a stride of three.
	const ROLLS := [COOKIE_ROLL, R.DONUT, COOKIE_ROLL, MAPLE_ROLL, MAPLE_ROLL]
	for route in MissionRoutes.STREET_MIX.size():
		# Keep the spawn row quiet until the party crosses the arch.
		_place_guard(route, MissionRoutes.STREET_MIX[route].burger, R.BURGER, 13. if route == 0 else 22.)
	for route in MissionRoutes.STREET_MIX.size():
		var group: Dictionary = MissionRoutes.STREET_MIX[route]
		_place_guard(route, group.roll, ROLLS[route], 21.)
		_place_guard(route, group.chili, R.CHILI, 25.)
	world.rescale_enemies()


func _build_guards(groups: Array, role: int) -> void:
	for route in groups.size():
		var slot: int = ROUTES[route][1] if role == R.DONUT else role
		for i in groups[route].size():
			_place_guard(route, groups[route][i], slot, 40. if route == 0 else GUARD_SIGHT, i)


func _place_guard(route: int, point: Vector2, slot: int, sight: float, ordinal := 0) -> void:
	var ground: Vector3 = fair.to_global(Vector3(point.x, .025, point.y))
	var enemy := add_enemy(FIRST_KIND + slot, ground, true)
	if enemy == null:
		return
	enemy.set_meta(&"fair_sector", route)
	enemy.sight_range = sight
	enemy.show_sight_rings = world.show_enemy_sight
	var first := posmod(int(ROUTES[route][2]) - route, 6)
	enemy.facing_yaw = fposmod((first + ordinal * 6) * 2.39996 + route, TAU)
	if slot == R.CHILI:
		var approach: Vector2 = ROUTES[route][0][0] - point
		enemy.facing_yaw = atan2(-approach.x, -approach.y)
	enemy.rotation.y = enemy.facing_yaw
	enemy.reset_physics_interpolation()
	world._register_enemy(enemy)


static func is_fair_kind(kind: int) -> bool:
	# This ambush is authored on the ground, never launched by a vendor.
	if kind == FIRST_KIND + R.POPLOTE:
		return true
	if kind < FIRST_KIND:
		return false
	var slot := kind - FIRST_KIND
	var site := floori(float(slot) / KIND_STRIDE) - 1
	return (site == -1 or (site >= VENDOR_BASE and site < VENDOR_BASE + VENDOR_ID_LIMIT)) \
		and slot % KIND_STRIDE in [R.DONUT, COOKIE_ROLL, MAPLE_ROLL, R.BURGER, R.CHILI]


func add_enemy(kind: int, at: Vector3, standing := false) -> MayoEnemy:
	if not is_fair_kind(kind):
		return null
	var slot := kind - FIRST_KIND
	var flavour := slot % KIND_STRIDE - R.DONUT
	var vendor_index := floori(float(slot) / KIND_STRIDE) - 1 - VENDOR_BASE
	if vendor_index >= _vendor_spawns.size():
		return null
	var burger := slot % KIND_STRIDE == R.BURGER
	var chili := slot % KIND_STRIDE == R.CHILI
	var corn := slot == R.POPLOTE
	# Defeated enemies keep their IDs. Late joiners replay the same spawn order.
	var key: String
	if corn:
		key = "PopLote"
	elif chili:
		key = "Hiccup"
	elif burger:
		flavour = world._enemies.size() % BURGER_MODELS.size()
		key = BURGER_MODELS[flavour]
	else:
		key = DONUT_MODELS[flavour]
	var rig: Node3D
	var mesh: Mesh
	if burger or chili or corn:
		if not _rigs.has(key):
			var folder := "Stage3_Hiccup" if chili else "Stage3_FlutterBurger"
			if corn:
				folder = "Stage3_PopLote"
			_rigs[key] = load("res://assets/enemies/%s/%s.scn" % [folder, key])
		rig = _rigs[key].instantiate()
		mesh = rig.find_children("*", "MeshInstance3D", true, false)[0].mesh
	else:
		if not _models.has(key):
			_models[key] = load("res://assets/enemies/Stage3_JamRoll/%s.res" % key)
		mesh = _models[key]
	if not _shapes.has(key):
		var bounds := mesh.get_aabb()
		var shape := BoxShape3D.new()
		# Keep the height and most of the footprint. The inset keeps corners
		# of narrow food shapes from catching on adjacent enemies as they turn.
		shape.size = bounds.size * Vector3(0.87, 1.0, 0.87)
		_shapes[key] = shape
	var enemy: Enemy = PopLote.new() if corn else Enemy.new()
	enemy.collision_mask |= fair.GARDEN_FENCE.ACTOR_MASK
	enemy.name = "Fair_%s_%d" % [key, world._enemies.size()]
	if corn:
		enemy.role = R.POPLOTE
	elif chili:
		enemy.role = R.CHILI
	elif burger:
		enemy.role = R.BURGER
	else:
		enemy.donut_flavour = flavour
	enemy.set_meta(&"fair_sector", fair.active_sector)
	if vendor_index >= 0:
		enemy.set_meta(&"fair_sector", _vendor_spawns[vendor_index].sector)
		enemy.set_meta(&"fair_spawn_vendor", vendor_index)
	enemy.home = at
	enemy.encounters = self
	enemy.authority = world._is_authority()
	enemy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON if enemy.authority else Node.PHYSICS_INTERPOLATION_MODE_OFF
	enemy.horde_alert = not standing
	if standing:
		enemy.set_meta(&"fair_standing", true)
	world.add_child(enemy)
	enemy.build_fair(mesh, _shapes[key], world.body_cell_size, world.contamination_brush_radius, rig)
	enemy.global_position = at + Vector3.UP * enemy.stand_height()
	if is_instance_valid(world.play_support):
		enemy.attack_permission = world.play_support.request_special
	if standing:
		enemy.sight_range = 40.0
		return enemy
	_serial_alive.append(enemy)
	if vendor_index >= 0:
		if world._stage_input_enabled and _active_sector(_vendor_spawns[vendor_index].sector):
			var vendor := _vendor_spawns[vendor_index]
			enemy.emerge(vendor.spawn_window, .46, .62)
	enemy.reset_physics_interpolation()
	return enemy


func _poof(at: Vector3) -> void:
	if DisplayServer.get_name() != "headless":
		_poofs.show_at(at)


func _clear_hazards() -> void:
	_hazards.clear()
	for shot in chili_shots:
		shot.queue_free()
	chili_shots.clear()


func reset() -> void:
	active_enemies.clear()
	for field: Popcorn in popcorn.values():
		field.queue_free()
	popcorn.clear()
	for debris: TomatoDebris in world._debris:
		debris.queue_free()
	world._debris.clear()
	_clear_hazards()
	_queued.clear()
	_route_packs.clear()
	_serial_alive.clear()
	_clock = 0.0
	_spawn_frame = -1
	_check_at = 0.0
	fair.apply_state(0, 0)


func enemy_defeated(enemy: Enemy, index: int) -> void:
	if world._is_authority() and is_instance_valid(enemy) and not enemy.is_alive() and not enemy.vanished:
		var at := enemy.global_position
		hide_enemy(enemy, index, true)
		if int(enemy.get_meta(&"fair_sector", 0)) == 1:
			fair.objectives.enemy_defeated(world, at)
		world._net.broadcast_combat_warning(at, Vector3(float(index), 0.0, 0.0), 0.0, ENEMY_BURST_CUE)


func hide_enemy(enemy: Enemy, index: int, burst: bool) -> void:
	if enemy.vanished:
		return
	if world._is_authority() and popcorn.has(index):
		var field := popcorn[index]
		field.stop_releasing()
		world._net.broadcast_combat_warning(field.global_position, popcorn_state(field), field.limit, POP_STATE)
	active_enemies.erase(index)
	var at := enemy.global_position
	enemy.vanish()
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	if burst:
		var start := at + Vector3.UP * .2
		var ground := _wall_end(start, Vector3.DOWN * 20.0, enemy)
		var floor_y := ground.y if ground.y > start.y - 19.99 else at.y - enemy.stand_height()
		_poof(at)
		var color := Color("bd7737")
		if enemy.role == R.CHILI:
			color = Color("b83216")
		elif enemy.role == R.POPLOTE:
			color = Color("f6c048")
		elif enemy.role == R.DONUT:
			color = Enemy.DonutFX.PALETTES[enemy.donut_flavour][0]
		world._leave_debris(at, clampf(enemy.radius, .35, 1.45), color, floor_y)


func targets_for(enemy: Enemy, targets: Array) -> Array:
	# Buried cobs only sense within 3 m horizontally. Leave vertical clearance
	# here for jumping, then let the cob check the exact radius and sight line.
	var reach_sq := 64.0 ** 2
	if enemy is PopLote and enemy.elapsed < 0.:
		reach_sq = (PopLote.RANGE + 2.) ** 2
	var available: Array = NO_TARGETS
	for player: MayoPlayer in targets:
		if enemy.home.distance_squared_to(player.global_position) >= reach_sq or not _can_hit(player):
			continue
		if targets.size() == 1:
			return targets
		if available.is_empty():
			available = []
		available.append(player)
	return available


func advance(delta: float, targets: Array) -> void:
	_clock += delta
	_advance_hazards()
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
		if targets.is_empty() or not _active_sector(enemy.get_meta(&"fair_sector", 0)):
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


func _build_vendor_spawns() -> void:
	for sector in ROUTES.size():
		_vendors_by_sector.append([])
	for vendor: Dictionary in fair.refill_stations + fair.vendor_windows:
		if not vendor.has("spawn_window"):
			continue
		var source := vendor.duplicate()
		source.sector = vendor.get("sector", fair.SECTORS.at_position(fair.to_local(vendor.position)))
		# Keep the original network ID even for windows inside the shelter.
		if not fair.contains_refuge_player(source.position):
			_vendors_by_sector[source.sector].append(_vendor_spawns.size())
		_vendor_spawns.append(source)
	assert(_vendor_spawns.size() <= VENDOR_ID_LIMIT, "Too many Texas Fair vendors for spawn IDs")


func _advance_route_packs(targets: Array, capacity: int) -> void:
	if _clock < 2.0 or _pending_in_sector() >= capacity:
		return
	for route in ROUTES.size():
		if not _active_sector(route) or (route == ROUTES.size() - 1 and fair.missions != fair.ALL_MISSIONS):
			continue
		# Do not spring a missed service-window encounter on a reporting party.
		if route > 0 and route <= fair.MISSION_COUNT:
			var mission := route - 1
			if fair.pending_mission == mission or (fair.missions & (1 << mission)) != 0:
				continue
		var anchors: Array = ROUTES[route][0]
		for i in anchors.size():
			var key := Vector2i(route, i)
			if _route_packs.has(key):
				continue
			var at: Vector3 = fair.to_global(Vector3(anchors[i].x, .05, anchors[i].y))
			# Start the court encounter on approach to the arch, outside the spawn row.
			var reach := ROUTE_REACH
			if route == 0:
				reach = 6.0 if i == 0 else COURT_REACH
			var player := _near_player(targets, at, reach)
			if player == null:
				continue
			var candidates := _nearby_vendors(at, route)
			if _queue_route_enemy(candidates, player, route, false):
				_route_packs[key] = true
				# Only the entrance arch and the livestock street send a
				# pair. One roll per window keeps the compact turns and the
				# return lanes readable.
				if ((route == 0 and i == 0) or (route == 2 and i > 0)) and _pending_in_sector() < capacity:
					_queue_route_enemy(candidates, player, route, true)
				return


func _nearby_vendors(center: Vector3, sector: int) -> Array[Vector2]:
	var candidates: Array[Vector2] = []
	for index: int in _vendors_by_sector[sector]:
		var source := _vendor_spawns[index]
		var distance: float = center.distance_squared_to(source.position)
		candidates.append(Vector2(distance, index))
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	return candidates


func _queue_route_enemy(candidates: Array[Vector2], player: MayoPlayer, sector: int, burger: bool) -> bool:
	var slot: int = R.BURGER if burger else ROUTES[sector][1]
	var i: int = 0 if burger else ROUTES[sector][2]
	var delay := OPEN_TIME + i * .33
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
		if sector != 0 and candidates[candidate].x > 16.0 ** 2:
			continue
		var facing: Vector3 = source.facing
		var lateral := float(posmod(i, 3) - 1) * 2.6
		var seed: Vector3 = source.position + facing * (4.6 + float(i / 3) * 1.6) \
			+ facing.cross(Vector3.UP) * lateral
		var at := _clear_spawn(seed, player.global_position, 2.8, 5.0)
		if not at.is_finite():
			continue
		_emit(STALL_RATTLE, source.spawn_window, facing, delay)
		_queue_spawn(slot, at, delay, VENDOR_BASE + index)
		return true
	return false


func _near_player(targets: Array, at: Vector3, reach: float) -> MayoPlayer:
	for player: MayoPlayer in targets:
		if not player.is_incapacitated() and not fair.contains_refuge_player(player.global_position) \
				and player.global_position.distance_squared_to(at) < reach * reach:
			return player
	return null


func _clear_spawn(seed: Vector3, player: Vector3, spread := 4.6, player_gap := 3.3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var party := _players()
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CylinderShape3D.new()
	capsule.radius = 1.0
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


## A mission horde (2026-12-29). The pig's dishes, the chicks and the cows'
## dinner bell call monsters from fixed spots out of sight of the task. Host
## only. The roles go round the spots in turn, one every `gap` seconds after
## `wait`, and the pack stops at the live cap. Returns how many were queued.
func summon(spots: Array, roles: Array, wait := 0., gap := .45) -> int:
	if not world._is_authority() or spots.is_empty():
		return 0
	var party := _players()
	var present := 0
	for enemy in _serial_alive:
		if is_instance_valid(enemy) and enemy.is_alive() and _active_sector(enemy.get_meta(&"fair_sector", 0)):
			present += 1
	var room := ALIVE_LIMIT + mini(maxi(0, party.size() - 1), 3) * 4 - present - _pending_in_sector()
	var queued := 0
	var heard := {}
	for i in roles.size():
		if queued >= room:
			break
		var spot: Vector2 = spots[i % spots.size()]
		var at := _clear_spawn(fair.to_global(Vector3(spot.x, .05, spot.y)), Vector3.INF, 2.8, 6.0)
		if not at.is_finite():
			continue
		# One rattle per spot tells the party where the pack comes from.
		if not heard.has(spot):
			heard[spot] = true
			_emit(HORDE_CUE, at, Vector3.ZERO, wait + i * gap)
		_queue_spawn(int(roles[i]), at, wait + i * gap)
		queued += 1
	return queued


func _queue_spawn(role: int, at: Vector3, wait: float, site := -1) -> void:
	_queued.append({"kind": FIRST_KIND + (site + 1) * KIND_STRIDE + role,
		"at": at, "due": _clock + wait, "sector": fair.active_sector})


func _emit(cue: int, at: Vector3, direction: Vector3, duration: float) -> void:
	show_cue(at, direction, duration, cue)
	world._net.broadcast_combat_warning(at, direction, duration, cue)


func offer_splash(source: PopLote, at: Vector3, tint: Color, runner: Node3D) -> void:
	# Use the live roster. Never summon an enemy or delay an attack to stage
	# the gag. Prefer Flop, the burger in the fair shot, among close mouths.
	var guest: Enemy
	var best := INF
	for candidate in world._enemies:
		var bun := candidate as Enemy
		if not is_instance_valid(bun) or not bun._burger or not bun.is_alive() or not bun.is_visible_in_tree() \
				or not bun.near_visuals or bun._drive_remaining > 0. or bun._preparing > 0. or bun._remote_rushing \
				or bun._burger.current_animation not in [&"Flutter",&"Idle"]:
			continue
		var flat := Vector2(bun.global_position.x-at.x,bun.global_position.z-at.z)
		if flat.length_squared() > 4.2**2 or absf(bun.global_position.y-at.y) > 2.75:
			continue
		var score := flat.length_squared() + (0. if bun._burger.get_parent().name == &"Flop" else 4.)
		if score < best and _clear_line(at,bun.global_position,source):
			guest = bun
			best = score
	if not guest:
		return
	var dollop := SauceCatch.new()
	guest._attack_pose.add_child(dollop)
	var eyes := runner.find_child("Skeleton3D",true,false) as Skeleton3D if runner else null
	dollop.start(guest._burger,at,tint,source._animator.get_parent().find_child("Skeleton3D",true,false),eyes)


func start_poplote(enemy: Enemy) -> void:
	var feet := enemy.global_position - Vector3.UP * enemy.stand_height()
	_emit(POP_START, feet, Vector3(enemy.roster_index, enemy.facing_yaw,
		enemy.get_meta(&"fair_sector", 0)), -PopLote.RISE)


# Split a 36-bit consumed mask into two exactly representable vector components.
func popcorn_state(field: Popcorn) -> Vector3:
	return Vector3(field.source_id, field.consumed & 0x3ffff, field.consumed >> 18)


func show_cue(at: Vector3, direction: Vector3, duration: float, cue: int) -> void:
	if cue == POP_START:
		var id := int(direction.x)
		if popcorn.has(id):
			return
		var field := Popcorn.new()
		popcorn[id] = field
		add_child(field)
		field.start(id, at, direction.y, duration, int(direction.z))
		# A joining peer can receive a partially elapsed rise. Only the initial
		# trigger starts the pull, whose release is timed to the roots clearing soil.
		if is_equal_approx(duration, -PopLote.RISE) and DisplayServer.get_name() != "headless":
			world._play_combat_warning(at, 220., POPLOTE_PULL.get_length(), POPLOTE_PULL)
		return
	if cue == POP_BURST or cue == POP_STATE:
		var field := popcorn.get(int(direction.x)) as Popcorn
		if field:
			if cue == POP_BURST:
				field.detonate(int(direction.y))
			else:
				field.restore(int(duration), int(direction.y) | (int(direction.z) << 18))
		return
	if cue == CHILI_CUE:
		# The reliable cue carries launch and landing world positions plus age
		# for joining players. Only the authority applies the damage.
		var shot := Chili.new()
		chili_shots.append(shot)
		add_child(shot)
		shot.launch(at, direction, duration)
		return
	if cue == ENEMY_BURST_CUE:
		var enemy := world.enemy_at(int(direction.x)) as Enemy
		if is_instance_valid(enemy) and not enemy.vanished:
			enemy.global_position = at
			enemy.health = 0.0
			hide_enemy(enemy, int(direction.x), true)
		return
	var present := DisplayServer.get_name() != "headless"
	if cue >= STRIKE_CUE:
		var camera := get_viewport().get_camera_3d()
		if camera != null and camera.global_position.distance_squared_to(at) > 90.0 ** 2:
			present = false
	if cue == POSE_CUE:
		var index := int(direction.x)
		if index >= 0 and index < world._enemies.size():
			var enemy := world._enemies[index] as Enemy
			if is_instance_valid(enemy) and enemy.is_alive():
				enemy.show_attack_pose(duration)
				if present:
					world._play_combat_warning(at, 196.0 + enemy.role * 6.0, duration, CREATURE_WINDUP_SOUND)
		return
	if not present:
		return
	if cue == DONUT_BURST_CUE:
		Enemy.DonutFX.burst(self, at, DONUT_RADIUS, direction.y, clampi(roundi(direction.x), 0, DONUT_MODELS.size() - 1))
		world._play_combat_warning(at, 220.0, DONUT_SOUND.get_length(), DONUT_SOUND, 5.0)
		return
	if cue == STRIKE_CUE + Shape.LANE:
		_show_footprint(at, direction, duration)
		return
	if cue == STALL_RATTLE:
		_poof(at + Vector3.UP * .32)
		world._play_combat_warning(at, 220.0, duration, SHUTTER_RATTLE_SOUND)
		return
	if cue == HORDE_CUE:
		world._play_combat_warning(at, 220.0, duration, CRATE_RATTLE_SOUND, 4.0)
		return


func add_spawn_warmup(viewport: SubViewport) -> void:
	_poofs.warm(viewport)


func footprint_material() -> StandardMaterial3D:
	if _footprint_material == null:
		_footprint_material = _effect_material(Color.WHITE)
		_footprint_material.vertex_color_use_as_albedo = true
		_footprint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_footprint_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _footprint_material


func _show_footprint(at: Vector3, direction: Vector3, duration: float) -> void:
	var marker := MeshInstance3D.new()
	marker.mesh = Footprint.mesh(Shape.LANE, direction, Color("f85f252c"), Color("ffd681"))
	marker.material_override = footprint_material()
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


func begin_attack(enemy: Enemy, aim: Vector3, windup: float) -> float:
	var base := enemy.global_position - Vector3.UP * enemy.stand_height()
	var heading := Vector3(aim.x - base.x, 0.0, aim.z - base.z).normalized()
	if heading.is_zero_approx():
		heading = -enemy.global_basis.z
	var index: int = world._enemies.find(enemy)
	_emit(POSE_CUE, base, Vector3(float(index), 0.0, 0.0), windup)
	var reach := Enemy.BURGER_RANGE if enemy.role == R.BURGER else Enemy.DONUT_RANGE
	var span := _open_lane(enemy, base, heading, reach)
	if span > .15:
		var direction := heading * span + Vector3.UP * (enemy.radius + MayoPlayer.CAPSULE_RADIUS)
		_hazards.append({"due": _clock + windup, "owner": enemy, "start": enemy.global_position,
			"at": base, "direction": direction})
		_emit(STRIKE_CUE + Shape.LANE, base, direction, windup)
	return windup


func _open_lane(enemy: Enemy, base: Vector3, heading: Vector3, reach: float) -> float:
	var end := _wall_end(base + Vector3.UP * .56, heading * reach, enemy)
	return clampf((end - base).dot(heading), 0.0, reach)


func _chili_origin(enemy: Enemy) -> Vector3:
	return enemy.to_global(Chili.RELEASE - Vector3.UP * enemy.stand_height())


func _chili_clear(enemy: Enemy, at: Vector3) -> bool:
	var start := _chili_origin(enemy)
	if not _clear_line(enemy.global_position, start, enemy):
		return false
	var flight := Chili.flight_seconds(start, at)
	var last := start
	var steps := maxi(18, ceili(at.distance_to(start) * 2.))
	for i in range(1, steps + 1):
		var point := Chili.arc(start, at, flight, float(i) / steps)
		if not _clear_line(last, point, enemy):
			return false
		last = point
	return true


func begin_chili(enemy: Enemy, aim: Vector3) -> bool:
	if not world._is_authority():
		return false
	var at := _surface_at(aim)
	if not at.is_finite() or fair.contains_refuge_player(at) or not _chili_clear(enemy, at):
		return false
	# Lock the landing point now, so dodging during either hiccup works.
	var index: int = world._enemies.find(enemy)
	_emit(POSE_CUE, enemy.global_position, Vector3(index, 0, 0), Enemy.CHILI_RELEASE)
	_hazards.append({"due": _clock + Enemy.CHILI_RELEASE, "owner": enemy,
		"start": enemy.global_position, "at": at})
	return true


func chili_hit(at: Vector3) -> void:
	for player: MayoPlayer in _players():
		var feet := player.global_position - Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5
		var offset := feet - at
		if absf(offset.y) <= .48 and Vector2(offset.x, offset.z).length_squared() <= Chili.RADIUS ** 2 \
				and _clear_line(at + Vector3.UP * .2, feet + Vector3.UP * .2, null, player):
			world._damage_player(player, Chili.DAMAGE)


func _advance_hazards() -> void:
	for i in range(_hazards.size() - 1, -1, -1):
		var charge := _hazards[i]
		# Do not defer an exact animation key by a tick due to rounding.
		if _clock + .000001 < float(charge.due):
			continue
		_hazards.remove_at(i)
		var owner := charge.owner as Enemy
		if is_instance_valid(owner) and owner.is_alive() and not owner.vanished \
				and not is_instance_valid(owner.bait) and owner.global_position.distance_squared_to(charge.start) <= .36 * .36:
			if owner.role == R.CHILI:
				if _chili_clear(owner, charge.at):
					_emit(CHILI_CUE, _chili_origin(owner), charge.at, 0.0)
			else:
				owner.launch_drive(charge.at, charge.direction)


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


func drive_contact(enemy: Enemy, from: Vector3, to: Vector3) -> MayoPlayer:
	var start := Vector2(from.x, from.z)
	var end := Vector2(to.x, to.z)
	for player: MayoPlayer in _players():
		var at := player.global_position
		var point := Vector2(at.x, at.z)
		var near := start if start == end else Geometry2D.get_closest_point_to_segment(point, start, end)
		# Fixed footprint, independent of inflating jam or opening buns.
		var heading := Vector2(enemy.drive_footprint.x, enemy.drive_footprint.z).normalized()
		var gap := point - near
		var side := gap.cross(heading) / (enemy.radius + MayoPlayer.CAPSULE_RADIUS)
		var depth := enemy.radius if enemy.role == R.BURGER else enemy.stand_height()
		var forward := gap.dot(heading) / (depth + MayoPlayer.CAPSULE_RADIUS)
		if absf(at.y - to.y) <= (enemy.height + enemy._target_height(player)) * .5 \
				and side * side + forward * forward <= 1.0 \
				and _clear_line(to, at, enemy, player):
			return player
	return null


func bite(enemy: Enemy, player: MayoPlayer) -> void:
	if world._is_authority() and enemy.is_alive() and enemy.role == R.BURGER:
		player.apply_enemy_impact(player.global_position - enemy.global_position, 3.2, .55)
		world._damage_player(player, BURGER_DAMAGE)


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
