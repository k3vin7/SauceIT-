class_name TomatinaVictims
extends Node3D
## The festival-goers already lying in the streets when the party arrives.
##
## Each has a `TomatinaVictimCorpse` for sauce and water hits. Each body can be searched once by holding
## interact for a full second. The cash (dollars) goes straight into every purse
## (`TomatinaSauceParts.grant_coins`) and the HUD flies it in ten dollars at a time,
## so the only new state on the wire is which bodies have been searched, and
## that rides on the coin state (see `TomatinaSauceParts.coin_state`).
## Now and then a body holds a luxury item instead of cash (`LuxuryItems`, 2026-12-06): it goes
## into the searcher's item slots, or onto the ground beside the body when they are full.
## As often as that, at the Tomatina, the body was never dead at all (`wake_chance`, 2026-12-07): the
## person sits up, says they will sue, and runs off down the street to the nearest refuge. Nothing is
## found on them. Every peer is told through the searched list (`set_looted`) and draws the runner
## itself along the same way (`flee_route`). Where no way is open, nobody wakes.

## How close, flat, a player has to stand to the middle of a body to search it.
const LOOT_REACH := 1.9
const LOOT_BUCKET_SIZE := 4.0
const LOOT_TIME := 1.0
## What one body gives up, in dollars: $10 to $50 in tens, 19% each, and
## `LOOT_JACKPOT` the remaining 5% of the time. The Texas fair has twelve times the
## bodies, so each one holds less: $5 to $15 (about 32% each) or $40, after a 40%
## chance of nothing at all (`tools/economy_sim.py`).
const LOOT_STEPS := [10, 20, 30, 40, 50]
const LOOT_JACKPOT := 100
const TEXAS_FAIR_STEPS := [5, 10, 15]
const TEXAS_FAIR_JACKPOT := 40
const LOOT_JACKPOT_CHANCE := 0.05
const TEXAS_FAIR_EMPTY_CHANCE := 0.40
## `loot` gave a luxury item instead of cash.
const ITEM_FOUND := -2
## `loot` woke somebody up instead: nothing found, and they ran.
const WOKE_UP := -3
## The searcher is told this code (`MayoPrototype.receive_body_search_result`). Item codes are small.
const WOKE_UP_RESULT := 999
const TomatinaRefuge := preload("res://scripts/tomatina_refuge.gd")
const HUMAN_CAST := preload("res://scripts/tomatina_human_cast.gd")
const WAKE_LINE := "지금 뭐 하시는 거예요?!\n고소하겠어요!"
## How long they sit up and shout before they run, and how fast they run (the rescued run at 6.2).
const WAKE_PAUSE := 1.4
const WAKE_RUN_SPEED := 5.6
const WAKE_LINE_SECONDS := 4.0
## The line is drawn over everything at one size, so past this it would hang in front of teammates
## streets away.
const WAKE_LINE_RANGE := 30.0
## How far out from a refuge door the street part of the run ends: the middle of the cell before it.
const DOOR_STEP := 2.3
## Where they stop: this far short of the refuge's middle, in cells. The brazier stands there.
const WAKE_REFUGE_STOP := 0.8
## Room kept on each side of a straight run, so it does not shave a corner.
const WAKE_RUN_SIDE := 0.7

var world: Node3D
var bodies: Array[TomatinaVictimCorpse] = []
var positions: Array[Vector3] = []
var empty_chance := 0.0
## The Texas fair's smaller purses (`TEXAS_FAIR_STEPS`).
var texas_fair := false
## Of the searches that find something, how many find a luxury item (`LuxuryItems`).
var luxury_chance := LuxuryItems.CHANCE_TOMATINA
## Of the searches that find something, how many find a living person instead: the Tomatina sets it to
## `luxury_chance`. 0 elsewhere (the fair has no people who can stand up yet).
var wake_chance := 0.0
## The model each body was built with ("FallenMan_Prone_1"), so the one who gets up looks the same.
var models: Array[String] = []
var _looted := {}
## Bodies that were alive and ran off: index -> true. They are searched, and gone.
var _awake := {}
## Who is running right now: {"index", "person", "path", "walked", "line"}.
var _runners: Array[Dictionary] = []
## Bodies with something still on them after they were searched (Inés's wallet,
## `TomatinaLostItems`): searched again until it is found, for nothing else.
var _held := {}
var _loot_buckets: Dictionary[Vector2i, PackedInt32Array] = {}
var _rng := RandomNumberGenerator.new()


## Builds every body, in `TomatinaVillageArt.victim_placements` order. Each box
## is added to the world's walls here, so call this at the same point of the
## build on every peer: the wall index is what a splat on it is sent as.
func build(art: TomatinaVillageArt) -> void:
	var finish := ShaderMaterial.new()
	finish.shader = TomatinaVillageArt.TOON_SHADER
	var placements := TomatinaVillageArt.victim_placements()
	var shapes: Dictionary[String, ConcavePolygonShape3D] = {}
	var cast: Array[String] = []
	for index in placements.size():
		var placement: Dictionary = placements[index]
		var at: Vector3 = placement.at
		var facing: Vector3 = placement.facing
		var model: String = placement.model
		if art != null and not art.fallen_models.is_empty() and model not in art.fallen_models:
			model = _choose_model(art.fallen_models, cast, at, index)
		cast.append(model)
		models.append(model)
		var size := TomatinaVillageArt.VICTIM_SIZE
		var mesh := art.victim_mesh_for(model) if art != null else null
		var bounds := mesh.get_aabb() if mesh != null else AABB(Vector3.ZERO, size)
		var native_size := model.begins_with("Fallen") and mesh != null
		if native_size:
			size = bounds.size
		var body := TomatinaVictimCorpse.new()
		body.name = "FestivalVictim%02d" % index
		body.size = size
		body.paint_only = true
		body.lazy_paint = true
		body.visible_surface = false
		body.cell_size = world.grid_cell_size
		body.brush_radius = world.contamination_brush_radius
		# Found by the stream's casts, walked through by everyone.
		body.collision_layer = world.CORPSE_LAYER
		body.collision_mask = 0
		if native_size:
			if not shapes.has(model):
				shapes[model] = art.mesh_for(model).create_trimesh_shape()
				shapes[model].backface_collision = true
			body.body_shape = shapes[model]
			body.body_shape_transform.origin = -bounds.get_center()
		add_child(body)
		var orientation := Basis(Vector3.UP, atan2(facing.x, facing.z))
		body.global_transform = Transform3D(orientation, at + Vector3.UP * size.y * 0.5)
		world._walls.push_back(body)
		bodies.push_back(body)
		_add_position(at)
		# 시체마다 피부와 머리색이 다르다. 번호로 정하므로 모든 화면에서 같은 사람이다.
		if mesh == null:
			continue
		var view := MeshInstance3D.new()
		view.name = "FestivalVictimBody%02d" % index
		view.mesh = mesh
		view.material_override = finish
		add_child(view)
		# 새 쓰러진 손님 모델(Fallen*)은 제 크기로 만든 것이라 늘이지 않는다.
		view.global_transform = art.placement_transform(model, at, facing, Vector3.ZERO if native_size else size)
		body.attach_view(view)
		body.lift_stain(.006)


func add_fair_guest(view: MeshInstance3D, shapes: Dictionary[Mesh, ConcavePolygonShape3D], slot := -1) -> TomatinaVictimCorpse:
	var mesh := view.mesh
	var bounds := mesh.get_aabb()
	var pose := view.global_transform
	var body := TomatinaVictimCorpse.new()
	body.name = view.name
	body.size = bounds.size * pose.basis.get_scale()
	body.paint_only = true
	body.lazy_paint = true
	body.visible_surface = false
	body.cell_size = world.grid_cell_size
	body.brush_radius = world.contamination_brush_radius
	body.collision_layer = world.CORPSE_LAYER
	body.collision_mask = 0
	if not shapes.has(mesh):
		var shell := mesh.create_trimesh_shape()
		shell.backface_collision = true
		shapes[mesh] = shell
	body.body_shape = shapes[mesh]
	var frame := Transform3D(pose.basis.orthonormalized(), pose * bounds.get_center())
	body.body_shape_transform = frame.affine_inverse() * pose
	add_child(body)
	body.global_transform = frame
	body.attach_view(view)
	body.lift_stain(.006)
	if slot < 0:
		world._walls.push_back(body)
		bodies.push_back(body)
		_add_position(view.global_position)
	else:
		bodies[slot] = body
		positions[slot] = view.global_position
		_bucket_body(slot, view.global_position)
	return body


func reserve_fair_bodies(count: int) -> void:
	bodies.resize(count)
	positions.resize(count)


func unload_fair_bodies() -> void:
	for i in bodies.size():
		if is_instance_valid(bodies[i]):
			bodies[i].free()
			bodies[i] = null
	_loot_buckets.clear()


func _loot_bucket(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / LOOT_BUCKET_SIZE), floori(at.z / LOOT_BUCKET_SIZE))


func _add_position(at: Vector3) -> void:
	_bucket_body(positions.size(), at)
	positions.push_back(at)


func _bucket_body(index: int, at: Vector3) -> void:
	var bucket := _loot_bucket(at)
	if not _loot_buckets.has(bucket):
		_loot_buckets[bucket] = PackedInt32Array()
	_loot_buckets[bucket].push_back(index)


func _choose_model(options: Array[String], cast: Array[String], at: Vector3, index: int) -> String:
	var nearby: Array[int] = []
	for i in positions.size():
		if at.distance_squared_to(positions[i]) < 16.0 ** 2:
			nearby.append(i)
	var start := posmod((roundi(at.x * 87) ^ roundi(at.z * 173)) + index * 29, options.size())
	var used_poses := {}
	var used_roles := {}
	for previous in cast:
		used_poses[previous.get_slice("_", 1)] = true
		used_roles[previous.get_slice("_", 0)] = true
	var cell := StreetMap.cell_at(at)
	var at_market := cell.distance_squared_to(Vector2i(TomatinaMap.STREET_PROFILE.MARKET_CREST)) < 240
	var best := options[start]
	var best_cost := INF
	for offset in options.size():
		var candidate := options[(start + offset) % options.size()]
		var role := candidate.get_slice("_", 0)
		var pose := candidate.get_slice("_", 1)
		var look := candidate.get_slice("_", 2)
		var cost := 0.5 if used_poses.size() < 6 and used_poses.has(pose) else 0.0
		if used_roles.size() < 8 and used_roles.has(role):
			cost += .55
		if at_market and role not in ["FallenCook", "FallenVendor"]:
			cost += .12
		for i in nearby:
			var previous := cast[i]
			var weight := 1.0 - at.distance_squared_to(positions[i]) / (16.0 ** 2)
			if previous.get_slice("_", 1) == pose:
				cost += weight
			if previous.get_slice("_", 0) == role:
				cost += weight * (3.0 if previous.get_slice("_", 2) == look else 0.45)
		if cost < best_cost:
			best = candidate
			best_cost = cost
		if is_zero_approx(best_cost):
			break
	return best


## The nearest body within reach of `at` that has not been searched (or is
## held), or -1.
func in_reach(at: Vector3, visible_body := Callable(), include_searched := false) -> int:
	var best := -1
	var best_distance := LOOT_REACH * LOOT_REACH
	var low := _loot_bucket(at - Vector3.ONE * LOOT_REACH)
	var high := _loot_bucket(at + Vector3.ONE * LOOT_REACH)
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var bucket := Vector2i(x, z)
			if not _loot_buckets.has(bucket):
				continue
			for index in _loot_buckets[bucket]:
				if _awake.has(index) or (not include_searched and _looted.has(index) and not _held.has(index)):
					continue
				var offset := positions[index] - at
				var distance := Vector2(offset.x, offset.z).length_squared()
				if distance > best_distance or (distance == best_distance and index < best) or absf(offset.y) >= 2.5:
					continue
				if visible_body.is_valid() and not visible_body.call(index):
					continue
				best = index
				best_distance = distance
	return best


func is_looted(index: int) -> bool:
	return _looted.has(index)


func can_loot(index: int, at: Vector3) -> bool:
	if index < 0 or index >= positions.size() or not is_instance_valid(bodies[index]) \
			or (is_looted(index) and not _held.has(index)):
		return false
	var offset := positions[index] - at
	return Vector2(offset.x, offset.z).length_squared() <= LOOT_REACH * LOOT_REACH and absf(offset.y) < 2.5


## How many dollars a body holds, given a roll in [0, 1).
static func coins_for(roll: float, empty := 0.0, texas := false) -> int:
	if roll < empty:
		return 0
	roll = (roll - empty) / (1.0 - empty)
	if roll < LOOT_JACKPOT_CHANCE:
		return TEXAS_FAIR_JACKPOT if texas else LOOT_JACKPOT
	var steps: Array = TEXAS_FAIR_STEPS if texas else LOOT_STEPS
	var rest := (roll - LOOT_JACKPOT_CHANCE) / (1.0 - LOOT_JACKPOT_CHANCE)
	return int(steps[clampi(int(rest * steps.size()), 0, steps.size() - 1)])


## Authority only: searches body `index` for `peer` and pays its cash into every
## purse. Returns the dollars, 0 for an empty body (a held body searched before
## also gives nothing the second time), -1 when there is nothing to search, or
## `ITEM_FOUND` when a luxury item came out instead (`world.give_found_item`).
func loot(index: int, peer := 0) -> int:
	if index < 0 or index >= positions.size():
		return -1
	if _looted.has(index):
		return 0 if _held.has(index) else -1
	world._sauce_parts.dirty = true
	if _rng.randf() < empty_chance:
		_looted[index] = false
		return 0
	_looted[index] = true
	# One roll: a luxury item below `luxury_chance`, a living person in the next `wake_chance`.
	var roll := _rng.randf()
	if luxury_chance > 0.0 and roll < luxury_chance and world.has_method("give_found_item"):
		world.give_found_item(peer, LuxuryItems.kind_for(_rng.randf()), positions[index])
		return ITEM_FOUND
	if wake_chance > 0.0 and roll < luxury_chance + wake_chance and _can_wake(index):
		_looted[index] = false
		_awake[index] = true
		_wake(index)
		return WOKE_UP
	var count := coins_for(_rng.randf(), 0.0, texas_fair)
	world._sauce_parts.grant_coins(count, positions[index] + Vector3.UP * 0.4)
	return count


## What a peer has been told was searched, and which of those got up and ran (`awake`).
func set_looted(indices: Array, empty_searches: Dictionary = {}, awake: Dictionary = {}) -> void:
	var before := _looted
	_looted = {}
	for index in indices:
		var found_coins := not empty_searches.has(int(index)) and not awake.has(int(index))
		_looted[int(index)] = found_coins
		if awake.has(int(index)) and not _awake.has(int(index)):
			_awake[int(index)] = true
			_wake(int(index))
		if found_coins and not before.has(int(index)) and int(index) >= 0 and int(index) < positions.size() \
				and world != null and world.get("_sauce_parts") != null:
			world._sauce_parts.note_burst(positions[int(index)] + Vector3.UP * 0.4)


func looted_indices() -> Array:
	return _looted.keys()


func search_was_empty(index: int) -> bool:
	return not _looted.get(index, true)


func is_awake(index: int) -> bool:
	return _awake.has(index)


## Not Inés's wallet body: the wallet has to stay where the doctor said it was. Nor one with no way
## to a refuge yet.
func _can_wake(index: int) -> bool:
	if index < 0 or index >= bodies.size() or not is_instance_valid(bodies[index]):
		return false
	var lost = world.get("_lost_items") if world != null else null
	if is_instance_valid(lost) and int(lost.wallet_body) == index:
		return false
	return not flee_route(positions[index]).is_empty()


## The body at `index` was alive: hide it, stand a person up in its place, and send them running.
func _wake(index: int) -> void:
	if index < 0 or index >= bodies.size() or not is_instance_valid(bodies[index]):
		return
	var corpse := bodies[index]
	corpse.collision_layer = 0
	if is_instance_valid(corpse._view):
		corpse._view.hide()
	var model := models[index] if index < models.size() else ""
	var role := model.get_slice("_", 0).trim_prefix("Fallen")
	if role not in HUMAN_CAST.ROLES:
		role = HUMAN_CAST.ROLES[index % HUMAN_CAST.ROLES.size()]
	var look := clampi(model.get_slice("_", 2).to_int(), 0, 3)
	if look == 0:
		look = 1 + index % 3
	var person := HUMAN_CAST.make(role, look)
	person.name = "WokenGuest%02d" % index
	add_child(person)
	for hidden: String in ["FireHelmet", "BeerMug"]:
		var prop := person.find_child(hidden, true, false) as Node3D
		if prop != null:
			prop.hide()
	var start := positions[index]
	start.y = TomatinaMap.ground_height(start)
	person.global_position = start
	var route := flee_route(start)
	var path: PackedVector3Array = route.get("path", PackedVector3Array([start]))
	if path.size() > 1:
		var heading := path[1] - path[0]
		person.rotation.y = atan2(heading.x, heading.z)
	var line := Label3D.new()
	line.text = WAKE_LINE
	line.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	line.no_depth_test = true
	line.fixed_size = true
	line.pixel_size = 0.0016
	line.font_size = 34
	line.outline_size = 10
	line.modulate = Color(1.0, 0.93, 0.78)
	line.outline_modulate = Color(0.12, 0.05, 0.03)
	# 글자 아래쪽이 머리 위에 오게 한다: 가까이에서도 얼굴을 가리지 않는다.
	line.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	line.position = Vector3.UP * 2.75
	line.visibility_range_end = WAKE_LINE_RANGE
	person.add_child(line)
	var animation := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation != null:
		if animation.has_animation("Panic"):
			animation.get_animation("Panic").loop_mode = Animation.LOOP_LINEAR
		animation.play("Startle" if animation.has_animation("Startle") else "Panic")
	_runners.append({"index": index, "person": person, "path": path, "door": route.get("door"),
		"walked": -WAKE_PAUSE, "line": WAKE_LINE_SECONDS})


## The way from where the body lay into a refuge: {"path", "door"}, the path ending with the doorway
## and a spot in the room. It is the router's (`StreetNav`), so it goes round the trucks and stalls in
## the road, to whichever door onto this stretch is nearer on foot. Empty when nothing gets through, as
## while the heap still shuts the first leg. The same on every peer.
func flee_route(from: Vector3) -> Dictionary:
	var nav: StreetNav = world.get("_nav")
	if nav == null:
		return {}
	var sector := TomatinaMap.sector_at(from)
	var cells := PackedVector3Array()
	var door: TomatinaRefuge.Door = null
	for other: TomatinaRefuge.Door in world._refuge_doors:
		if other.encounter != sector:
			continue
		var found := nav.route(from, other.to_global(Vector3(0.0, 0.0, DOOR_STEP)))
		if not found.is_empty() and (door == null or found.size() < cells.size()):
			cells = found
			door = other
	if door == null:
		return {}
	var path := PackedVector3Array([from])
	# The router steps from cell to cell. Only the corners it really turns are kept.
	cells.push_back(door.to_global(Vector3(0.0, 0.0, DOOR_STEP)))
	var at := 0
	path.push_back(cells[0])
	while at < cells.size() - 1:
		var next := at + 1
		while next + 1 < cells.size() and _straight_run(nav, cells[at], cells[next + 1]):
			next += 1
		path.push_back(cells[next])
		at = next
	path.push_back(door.global_position)
	var room: Rect2i = TomatinaMap.safe_rooms()[door.room_index]
	var middle := TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5)
	path.push_back(middle.move_toward(door.global_position, WAKE_REFUGE_STOP * StreetMap.CELL))
	for point in path.size():
		path[point].y = TomatinaMap.ground_height(path[point])
	return {"path": path, "door": door}


func _straight_run(nav: StreetNav, from: Vector3, to: Vector3) -> bool:
	var side := from.direction_to(to).cross(Vector3.UP) * WAKE_RUN_SIDE
	return nav.line_is_walkable(from + side, to + side) and nav.line_is_walkable(from - side, to - side)


func _process(delta: float) -> void:
	for runner_index in range(_runners.size() - 1, -1, -1):
		if _advance_runner(_runners[runner_index], delta):
			var person := _runners[runner_index].person as Node3D
			if is_instance_valid(person):
				person.queue_free()
			_runners.remove_at(runner_index)


## Moves one runner on. True once they are inside the refuge (and gone): in the room, or at the door
## when it is shut, so that nobody in the room sees them come through it.
func _advance_runner(runner: Dictionary, delta: float) -> bool:
	var person := runner.person as Node3D
	if not is_instance_valid(person):
		return true
	runner.line = float(runner.line) - delta
	for child in person.get_children():
		if child is Label3D:
			child.visible = float(runner.line) > 0.0
	var before := float(runner.walked)
	runner.walked = before + delta * (1.0 if before < 0.0 else WAKE_RUN_SPEED)
	var walked := float(runner.walked)
	if walked < 0.0:
		return false
	var animation := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if before < 0.0 and animation != null and animation.has_animation("Panic"):
		animation.play("Panic", 0.15, 1.5)
	var path: PackedVector3Array = runner.path
	var left := walked
	for point in range(1, path.size()):
		var span := path[point - 1].distance_to(path[point])
		if left <= span and span > 0.0:
			if point == path.size() - 1 and is_instance_valid(runner.door) and not runner.door.is_passable():
				return true
			var at := path[point - 1].lerp(path[point], left / span)
			at.y = TomatinaMap.ground_height(at)
			var heading := path[point] - path[point - 1]
			person.global_position = at
			person.rotation.y = lerp_angle(person.rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 9.0))
			return false
		left -= span
	return true


func hold(index: int) -> void:
	if index >= 0 and index < positions.size():
		_held[index] = true


func release(index: int) -> void:
	_held.erase(index)


func reset() -> void:
	_looted.clear()
	_held.clear()
	for index: int in _awake:
		if index < bodies.size() and is_instance_valid(bodies[index]):
			bodies[index].collision_layer = world.CORPSE_LAYER
			if is_instance_valid(bodies[index]._view):
				bodies[index]._view.show()
	_awake.clear()
	for runner in _runners:
		if is_instance_valid(runner.person):
			(runner.person as Node3D).queue_free()
	_runners.clear()
