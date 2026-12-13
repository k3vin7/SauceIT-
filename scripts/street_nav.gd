class_name StreetNav
extends RefCounted

enum EnemyWork { SENSE, CHECK_STRAIGHT, REPATH }
# Requests beyond the budget stay due for the following tick. The enemy
# keeps following its last path during that time.
const ENEMY_WORK_PER_TICK := [72, 80, 24]
var _enemy_work_left := PackedInt32Array()
var _enemy_path_cells := {}
var measure_enemy_work := false
var enemy_navigation_us := 0
var enemy_visibility_us := 0
var enemy_movement_us := 0
var enemy_crowd_us := 0


func begin_enemy_tick(measure := false) -> void:
	_enemy_work_left = PackedInt32Array(ENEMY_WORK_PER_TICK)
	measure_enemy_work = measure
	enemy_navigation_us = 0
	enemy_visibility_us = 0
	enemy_movement_us = 0
	enemy_crowd_us = 0


func end_enemy_tick() -> void:
	_enemy_work_left.clear()
	_enemy_path_cells.clear()
	measure_enemy_work = false


func spend_enemy_work(kind: int) -> bool:
	if _enemy_work_left.is_empty():
		return true
	if _enemy_work_left[kind] <= 0:
		return false
	_enemy_work_left[kind] -= 1
	return true

## Routes across the street, for anything that has to get somewhere it cannot
## see.
##
## The enemies used to walk at the player along the straight line between them,
## which works until a wall is on that line -- and then they lean on it. The map
## is already a lattice of walkable cells, so there is no need to infer its shape
## with feeler rays and no need to bake a navigation mesh over geometry that was
## generated from that lattice in the first place: `AStarGrid2D` runs on the
## cells directly, and what comes back is a real route round the corner rather
## than a guess that gets stuck in one.
##
## Feeler rays still earn their keep, just not for finding the way. A route made
## of cells hugs the middle of them, which reads as an enemy walking a staircase
## down an open street, so `is_clear` lets a chaser skip the route entirely while
## it can see where it is going. See `MayoEnemy.advance`.

var grid := AStarGrid2D.new()
var _region := Rect2i()
## Optional physical passage narrower than a lattice cell. Tutorial-only,
## configured per world; normal maps retain their existing routing.
var passage := Rect2()
var refuge_doors: Array = []
var _refuge_cells := {}
var _doors_by_room: Dictionary[int, Array] = {}


func configure_refuges(doors: Array) -> void:
	refuge_doors = doors
	_doors_by_room.clear()
	_refuge_cells.clear()
	for door in doors:
		if not _doors_by_room.has(door.room_index):
			_doors_by_room[door.room_index] = []
		_doors_by_room[door.room_index].append(door)
	for index in TomatinaMap.safe_rooms().size():
		var room := TomatinaMap.safe_rooms()[index]
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				_refuge_cells[Vector2i(x, y)] = index


func refuge_at(at: Vector3) -> int:
	return int(_refuge_cells.get(StreetMap.cell_at(at), -1))


func open_refuge_encounters(room: int) -> int:
	var legs := 0
	for door in _doors_by_room.get(room, []):
		if door.opened and door.is_passable() and door.encounter >= 0:
			legs |= 1 << door.encounter
	return legs


func refuge_door_between(from: Vector3, to: Vector3, from_room: int, to_room: int, radius: float):
	var room := from_room if from_room >= 0 else to_room
	var outside := to if from_room >= 0 else from
	var leg := TomatinaMap.encounter_at(StreetMap.cell_at(outside))
	var best
	var shortest := INF
	for door in _doors_by_room.get(room, []):
		if not door.can_cross(radius) or (leg >= 0 and leg != door.encounter):
			continue
		var length: float = from.distance_to(door.global_position) + to.distance_to(door.global_position)
		if length < shortest:
			shortest = length
			best = door
	return best


func build() -> void:
	_region = StreetMap.bounds().grow(2)
	grid.region = _region
	grid.cell_size = Vector2.ONE
	# Straight lines only. A diagonal step between two cells that share nothing
	# but a corner cuts that corner, and a body as wide as a cell clips the wall
	# on the way through.
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()

	var walkable := StreetMap.walkable_cells()
	for j in range(_region.position.y, _region.end.y):
		for i in range(_region.position.x, _region.end.x):
			var cell := Vector2i(i, j)
			grid.set_point_solid(cell, not walkable.has(cell))


func is_walkable(cell: Vector2i) -> bool:
	return _region.has_point(cell) and not grid.is_point_solid(cell)


## The nearest walkable cell to this one, so a body that has been shoved into a
## stall still has somewhere to route from. Rings outwards rather than scanning
## the map: whatever pushed it in is right next to it.
func nearest_walkable(cell: Vector2i) -> Vector2i:
	if is_walkable(cell):
		return cell
	for radius in range(1, 8):
		for j in range(-radius, radius + 1):
			for i in range(-radius, radius + 1):
				if maxi(absi(i), absi(j)) != radius:
					continue
				var probe := Vector2i(cell.x + i, cell.y + j)
				if is_walkable(probe):
					return probe
	return cell


## Whether a body may walk the straight line between two points.
##
## Asked of the cells rather than of a ray, because the question is "can I walk
## there", and a ray answers "can I see there" -- which is a different question
## wherever something is at neither eye height nor ground height. A chest-high
## ray down a market street passes **under every canopy and over every counter**
## and reports a clear road, so a chaser dropped its route and walked into a
## stall it was never going to fit through. The router already knows exactly
## which cells a body fits in; this walks the line through them.
##
## Sampled at a third of a cell, so no cell the line crosses is stepped over.
func line_is_walkable(from: Vector3, to: Vector3) -> bool:
	if not measure_enemy_work:
		return _line_is_walkable(from, to)
	var started := Time.get_ticks_usec()
	var walkable := _line_is_walkable(from, to)
	enemy_navigation_us += Time.get_ticks_usec() - started
	return walkable


func _line_is_walkable(from: Vector3, to: Vector3) -> bool:
	if passage.has_area() and absf(to.z - from.z) > 0.001:
		for z in [passage.position.y, passage.end.y]:
			var fraction: float = (z - from.z) / (to.z - from.z)
			if fraction >= 0.0 and fraction <= 1.0:
				var x := lerpf(from.x, to.x, fraction)
				if x < passage.position.x + 0.7 or x > passage.end.x - 0.7:
					return false
	var span := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var distance := span.length()
	if distance < 0.001:
		return true
	var step := StreetMap.CELL / 3.0
	var count := int(ceil(distance / step))
	# The two ends are where the bodies are standing, so they are walkable
	# whatever the lattice says about them. A cell is solid if a prop touches
	# any part of it, and a sauce truck 3 m deep leaves most of its 4.6 m cell
	# as open road: a player standing on that road was "unreachable", every
	# chaser on the street fell back to the router, and the router -- which can
	# only end a route on an open cell -- walked them to the middle of the
	# nearest open cell instead. Seen from the street, a grunt three metres from
	# the player turned and walked round them.
	var from_cell := StreetMap.cell_at(from)
	var to_cell := StreetMap.cell_at(to)
	for i in count + 1:
		var at: Vector3 = from + span * (float(i) / float(count))
		var cell := StreetMap.cell_at(at)
		if cell == from_cell or cell == to_cell:
			continue
		if not is_walkable(cell):
			return false
	return true


## The route from one world position to another, as world points on the ground.
## Empty if there is no way through.
func route(from: Vector3, to: Vector3, lateral := 0.0) -> PackedVector3Array:
	if not measure_enemy_work:
		return _route(from, to, lateral)
	var started := Time.get_ticks_usec()
	var points := _route(from, to, lateral)
	enemy_navigation_us += Time.get_ticks_usec() - started
	return points


func has_route(from: Vector3, to: Vector3) -> bool:
	return not _route_cells(from, to).is_empty()


func _route_cells(from: Vector3, to: Vector3) -> Array[Vector2i]:
	var start := nearest_walkable(StreetMap.cell_at(from))
	var goal := nearest_walkable(StreetMap.cell_at(to))
	if not is_walkable(start) or not is_walkable(goal):
		return []
	var key := Vector4i(start.x, start.y, goal.x, goal.y)
	var cells: Array[Vector2i]
	if _enemy_path_cells.has(key):
		cells = _enemy_path_cells[key]
	else:
		cells = grid.get_id_path(start, goal)
		if not _enemy_work_left.is_empty():
			_enemy_path_cells[key] = cells
	return cells


func _route(from: Vector3, to: Vector3, lateral: float) -> PackedVector3Array:
	var cells := _route_cells(from, to)
	var points := PackedVector3Array()
	for index in cells.size():
		var cell := cells[index]
		var point := StreetMap.cell_middle(cell)
		if lateral != 0.0 and index > 0 and index < cells.size() - 1:
			var direction := cells[index + 1] - cell
			var side := Vector2i(-direction.y, direction.x)
			if is_walkable(cell + side) and is_walkable(cell - side):
				point += Vector3(side.x, 0.0, side.y) * clampf(lateral,
					-StreetMap.CELL * 0.2, StreetMap.CELL * 0.2)
		if passage.has_area() and point.z >= passage.position.y - StreetMap.CELL \
				and point.z <= passage.end.y + StreetMap.CELL \
				and absf(point.x - passage.get_center().x) <= StreetMap.CELL:
			point.x = passage.get_center().x
		points.push_back(point)
	return points
