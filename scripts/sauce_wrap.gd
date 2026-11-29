class_name SauceWrap
extends RefCounted

## Carries the part of a splat that fell off the face it landed on onto
## whatever is beside that face.
##
## A room is put together out of boxes, and a splat used to be painted on the
## one face of the one box it hit and cut off at that face's edge: sauce landing
## on a locker door stopped at the door, on a line painted on the floor stopped
## at the line. Here the splat's shape is settled once, where it landed -- the
## same stamp the face itself is painted with -- and every pixel of it that lies
## outside the face is put down as it is, without spreading again, on the
## surface it meets:
##
## - **Beside or behind** (a door next to a door, a frame set back from it, the
##   floor under a painted line): straight back from where the pixel hangs, no
##   further than it overhangs the edge. That is as far as a flap folded over the
##   edge could reach, so nothing lands on a wall two metres behind a door.
## - **Round the corner** when nothing is there: onto the box's own side face,
##   as far down it as the pixel overhung.
## - **Into a corner** (a wall meeting the floor, a wall meeting a wall, a
##   neighbour that stands proud): the pixel is inside the thing in the way, so
##   it is folded out along it instead -- up its side, and if it overhangs by
##   more than the side is high, over the top of it and on along its front. The
##   length it travels is the length it overhung, as a sheet pressed into the
##   step would lie.
##
## **How far round it may go.** Each bend away from where the sauce came from
## counts for its angle and each bend back towards it counts against, and a
## pixel is put down only while the total is no more than a right angle: onto
## the side of the box it hit, never round to its back; up a step and onto the
## front beyond it, which comes back to nothing. Put as a test, the face has to
## look no more than a right angle away from the face that was hit.
##
## A splat on the floor does the same for what stands on the floor: flat things
## take it on their tops, tall things have it folded up their sides.
##
## Run by the authority when it paints and by every peer when it replays the
## splat. It reads only the centre cell, the brush and where the boxes are, so
## every peer gets the same pixels without any of them being sent.

const BUCKET := 2.0
## How far a wall's bounds are grown when it is filed, which is how far away a
## splat's stamp can reach.
const BUCKET_PAD := 0.8
## A pixel is lifted this far off the surface before it is sent back at it, so
## a neighbour standing a few millimetres proud is still in front of it.
const LIFT := 0.03
## Something on the floor no taller than this takes floor sauce on its top.
const LOW_TOP := 0.3

var world
var _buckets: Dictionary = {}
var _filed := -1
## The walls that move after the room is built (a locker door, a curtain):
## never filed by place, since the place they were filed at is not where they
## are, and always looked at instead. There are a few dozen of them.
var _moving := PackedInt32Array()
var _touched: Dictionary = {}
var _floor_touched := false


## Everything in `_walls` filed by where it is, lazily and again whenever a
## wall has been added. Bodies that move (`TomatinaVictimCorpse`) are left out:
## they are not part of the room.
func _file_walls() -> void:
	var walls: Array = world._walls
	if _filed == walls.size():
		return
	_filed = walls.size()
	_buckets.clear()
	_moving = PackedInt32Array()
	var followers := {}
	for follower: Array in world._embedded_followers:
		followers[follower[0]] = true
	for index in walls.size():
		var wall: ContaminableObject = walls[index]
		if not is_instance_valid(wall) or wall is TomatinaVictimCorpse or wall.grids.is_empty() 				or world._is_floor_decal(wall):
			continue
		if followers.has(wall):
			_moving.push_back(index)
			continue
		var place := wall.global_transform
		var half := wall.size * 0.5
		var low := Vector3.INF
		var high := -Vector3.INF
		for corner in 8:
			var at := place * Vector3(half.x * (1.0 if corner & 1 else -1.0),
				half.y * (1.0 if corner & 2 else -1.0), half.z * (1.0 if corner & 4 else -1.0))
			low = low.min(at)
			high = high.max(at)
		var first := Vector3i(((low - Vector3.ONE * BUCKET_PAD) / BUCKET).floor())
		var last := Vector3i(((high + Vector3.ONE * BUCKET_PAD) / BUCKET).floor())
		for x in range(first.x, last.x + 1):
			for y in range(first.y, last.y + 1):
				for z in range(first.z, last.z + 1):
					var key := Vector3i(x, y, z)
					# A plain Array, on purpose: a packed one read back out of a
					# dictionary is a copy, and nothing pushed onto it is kept.
					if not _buckets.has(key):
						_buckets[key] = []
					(_buckets[key] as Array).push_back(index)


func _near(at: Vector3) -> Array:
	_file_walls()
	var found: Array = _buckets.get(Vector3i((at / BUCKET).floor()), [])
	if _moving.is_empty():
		return found
	found = found.duplicate()
	found.append_array(_moving)
	return found


## After a splat centred on `centre` has been painted on face `face` of wall
## `index`: whatever of its stamp lies off that face, and whatever of it lies
## under something standing in front of the face.
func wall_splat(index: int, face: int, centre: Vector2i, kind: int, brush: int) -> void:
	var walls: Array = world._walls
	if index < 0 or index >= walls.size():
		return
	var wall: ContaminableObject = walls[index]
	if wall is TomatinaVictimCorpse or face < 0 or face >= wall.grids.size():
		return
	var grid: ContaminationGrid = wall.grids[face]
	var basis: Array = ContaminableObject.FACE_BASIS[face]
	var out: Vector3 = basis[0]
	var across: Vector3 = basis[1]
	var along: Vector3 = basis[2]
	var half := wall.size * 0.5
	var depth := half.dot(out.abs())
	var reach := Vector2(grid.extent.x * 0.5, grid.extent.y * 0.5)
	var cell := grid.cell_size
	var place := wall.global_transform
	var normal := (place.basis * out).normalized()
	var middle_u := (float(centre.x) + 0.5) * cell - reach.x
	var middle_v := (float(centre.y) + 0.5) * cell - reach.y
	var middle := place * (out * depth + across * middle_u + along * middle_v)
	# Everything near enough to be reached, each with the way into its own space.
	var others: Array = []
	for other_index in _near(middle):
		if other_index == index:
			continue
		var other: ContaminableObject = walls[other_index]
		if not is_instance_valid(other):
			continue
		var inverse := other.global_transform.affine_inverse()
		var at := inverse * middle
		var other_half := other.size * 0.5
		if at.clamp(-other_half, other_half).distance_to(at) > BUCKET_PAD:
			continue
		others.push_back([other_index, other, inverse, other_half])
	# With nothing near, only what runs off the face matters; with something
	# near, any part of the stamp may lie under it.
	var pixels := grid.stamp_pixels(centre, wall.brush_radius, kind, brush, others.is_empty())
	if pixels.is_empty():
		return
	var floor: Node3D = world._floor
	var floor_grid: ContaminationGrid = floor.grid if is_instance_valid(floor) else null
	_touched.clear()
	_floor_touched = false
	for pixel in range(0, pixels.size(), 3):
		var ink := pixels[pixel + 2]
		var pixel_u := (float(pixels[pixel]) + 0.5) * cell - reach.x
		var pixel_v := (float(pixels[pixel + 1]) + 0.5) * cell - reach.y
		if absf(pixel_u) <= reach.x and absf(pixel_v) <= reach.y:
			# On the face, and painted there already. If something stands in
			# front of the face here -- a door over the locker it hangs on, a
			# moulding along the top of a wall -- nobody will see that: the
			# sauce ran up against the thing and is on it instead.
			var here := place * (out * depth + across * pixel_u + along * pixel_v)
			for entry: Array in others:
				# Asked a little off the face: something standing on the face has
				# its back exactly in it, which is neither inside nor out.
				var inside: Vector3 = (entry[2] as Transform3D) * (here + normal * 0.012)
				var other_half: Vector3 = entry[3]
				if absf(inside.x) < other_half.x - 0.005 and absf(inside.y) < other_half.y - 0.005 \
						and absf(inside.z) < other_half.z - 0.005:
					var toward := here - middle
					var span := toward.length()
					if span > 0.0001:
						_climb(entry, middle, toward / span, span, normal, ink, kind)
					break
			continue
		# Off the face. The pixel where it is, and once more drawn in towards
		# the edge it went over: a gap narrower than a cell -- the strip of
		# locker between two doors -- lies between the edge and the first pixel
		# past it, and would otherwise never be looked at. The second look is
		# only for what is straight behind; it folds nothing.
		for pull: float in [0.0, 0.45]:
			var u := pixel_u
			var v := pixel_v
			if pull > 0.0:
				if absf(u) > reach.x:
					u -= signf(u) * minf(cell * pull, absf(u) - reach.x - 0.004)
				if absf(v) > reach.y:
					v -= signf(v) * minf(cell * pull, absf(v) - reach.y - 0.004)
			var over_u := absf(u) - reach.x
			var over_v := absf(v) - reach.y
			# How far past the edge the pixel's middle is, which is how far it
			# is carried; and half a cell more, which is how far it is looked for.
			var over := maxf(maxf(over_u, over_v), 0.004)
			var overhang := over + cell * 0.5
			var hangs := place * (out * depth + across * u + along * v)
			var edge_u := clampf(u, -reach.x, reach.x)
			var edge_v := clampf(v, -reach.y, reach.y)
			var edge := place * (out * depth + across * edge_u + along * edge_v)
			var beyond := hangs - edge
			if beyond.length_squared() < 0.0000001:
				continue
			beyond = beyond.normalized()
			if pull == 0.0:
				# Inside something -- the floor, or a box standing in the way: a
				# corner the splat runs into rather than an edge it runs off.
				var blocked := false
				if floor_grid != null and normal.y < 0.5:
					var ground := _ground(floor, hangs)
					if hangs.y < ground - 0.005 and edge.y >= ground - 0.05:
						blocked = true
						var onto := edge + normal * over
						_put_floor(floor, floor_grid, Vector3(onto.x, ground, onto.z), ink, kind)
				if not blocked:
					for entry: Array in others:
						var inside: Vector3 = (entry[2] as Transform3D) * (hangs + normal * 0.012)
						var other_half: Vector3 = entry[3]
						if absf(inside.x) < other_half.x - 0.005 and absf(inside.y) < other_half.y - 0.005 \
								and absf(inside.z) < other_half.z - 0.005:
							blocked = true
							_climb(entry, edge, beyond, over, normal, ink, kind)
							break
				if blocked:
					continue
			# Beside or behind: straight back, as far as it overhangs.
			var from := hangs + normal * LIFT
			var landed := false
			var nearest := overhang + LIFT + 0.02
			var best: Array = []
			for entry: Array in others:
				var travel := _ray_box(entry, from, -normal, nearest)
				if travel >= 0.0:
					nearest = travel
					best = entry
			if not best.is_empty():
				_put_on_box(best, from, -normal, nearest + 0.001, ink, kind, normal)
				landed = true
			if not landed and floor_grid != null and normal.y > 0.5:
				var ground := _ground(floor, hangs)
				var drop := from.y - ground
				if drop >= 0.0 and drop <= overhang + LIFT + 0.02:
					_put_floor(floor, floor_grid, Vector3(hangs.x, ground, hangs.z), ink, kind)
					landed = true
			if landed or pull > 0.0:
				continue
			# Nothing there: round the corner onto this box's own side, as far
			# down it as the pixel was past the edge.
			var side := -1
			if over_u >= over_v:
				side = wall._face_for_normal(across * signf(u))
			else:
				side = wall._face_for_normal(along * signf(v))
			if side < 0 or over > depth * 2.0:
				continue
			_put_face(index, wall, side, (place.affine_inverse() * edge) - out * over, ink, kind)
	_flush()


## A pixel that has run `span` along a face from `start`, heading `heading`,
## and has something standing in its way: up the side of that thing, and if
## there is more of the run left than the side is high, over the top of it and
## on along its front. Returns whether it was put anywhere.
func _climb(entry: Array, start: Vector3, heading: Vector3, span: float, normal: Vector3,
		ink: int, kind: int) -> void:
	var gap := _ray_box(entry, start + normal * 0.004 - heading * 0.02, heading, span + 0.09)
	if gap < 0.0:
		return
	gap = maxf(gap - 0.02, 0.0)
	var rest := maxf(span - gap, 0.004)
	var proud := _height_above(entry, start, normal)
	if proud <= 0.002:
		return
	if rest <= proud:
		_put_on_box(entry, start + heading * (gap - 0.05) + normal * rest, heading, 0.12, ink, kind, normal)
	else:
		_put_on_box(entry, start + heading * (gap + rest - proud) + normal * (proud + LIFT),
			-normal, LIFT + 0.03, ink, kind, normal)


## After a splat centred on `centre` has been painted on the floor: what
## stands on the floor under its stamp.
func floor_splat(centre: Vector2i, kind: int, brush: int) -> void:
	var floor: Node3D = world._floor
	if not is_instance_valid(floor):
		return
	var grid: ContaminationGrid = floor.grid
	var cell := grid.cell_size
	var middle_local := Vector2((float(centre.x) + 0.5) * cell - grid.extent.x * 0.5,
		(float(centre.y) + 0.5) * cell - grid.extent.y * 0.5)
	var middle := floor.to_global(Vector3(middle_local.x, 0.0, middle_local.y))
	middle.y = _ground(floor, middle)
	var walls: Array = world._walls
	var others: Array = []
	for other_index in _near(middle + Vector3.UP * 0.1):
		var other: ContaminableObject = walls[other_index]
		if not is_instance_valid(other):
			continue
		var inverse := other.global_transform.affine_inverse()
		var at := inverse * middle
		var other_half := other.size * 0.5
		if at.clamp(-other_half, other_half).distance_to(at) > BUCKET_PAD:
			continue
		# Only what stands on the floor here, and not what the splat is under.
		var up := (inverse.basis * Vector3.UP).normalized()
		var top := other.global_position.y + other_half.dot(up.abs())
		var bottom := other.global_position.y - other_half.dot(up.abs())
		if bottom > middle.y + 0.08 or top < middle.y + 0.005:
			continue
		others.push_back([other_index, other, inverse, other_half, top - middle.y])
	if others.is_empty():
		return
	var pixels := grid.stamp_pixels(centre, floor.brush_radius, kind, brush, false)
	_touched.clear()
	_floor_touched = false
	for pixel in range(0, pixels.size(), 3):
		var ink := pixels[pixel + 2]
		for _once in 1:
			var local := Vector2((float(pixels[pixel]) + 0.5) * cell - grid.extent.x * 0.5,
				(float(pixels[pixel + 1]) + 0.5) * cell - grid.extent.y * 0.5)
			var at := floor.to_global(Vector3(local.x, 0.0, local.y))
			at.y = middle.y
			for entry: Array in others:
				var inside: Vector3 = (entry[2] as Transform3D) * (at + Vector3.UP * 0.01)
				var other_half: Vector3 = entry[3]
				if absf(inside.x) > other_half.x or absf(inside.y) > other_half.y or absf(inside.z) > other_half.z:
					continue
				if float(entry[4]) <= LOW_TOP:
					# Flat on the floor: it takes the sauce on its top.
					_put_on_box(entry, at + Vector3.UP * (float(entry[4]) + LIFT), Vector3.DOWN,
						LIFT + 0.02, ink, kind)
				else:
					# Standing on the floor: folded up its side, as far up as the
					# pixel lies in under it.
					var toward := at - middle
					toward.y = 0.0
					var span := toward.length()
					if span < 0.0001:
						break
					toward /= span
					var entered := _ray_box(entry, middle + Vector3.UP * 0.01, toward, span)
					if entered < 0.0:
						break
					var foot := middle + toward * entered
					_put_on_box(entry, foot - toward * 0.05 + Vector3.UP * maxf(span - entered, cell * 0.5),
						toward, 0.12, ink, kind)
				break
	_flush()


## How far along a ray a box is met, or -1: from outside it, within `limit`.
static func _ray_box(entry: Array, from: Vector3, direction: Vector3, limit: float) -> float:
	var inverse: Transform3D = entry[2]
	var half: Vector3 = entry[3]
	var origin := inverse * from
	var heading := inverse.basis * direction
	var enter := -INF
	var leave := INF
	for axis in 3:
		if absf(heading[axis]) < 0.000001:
			if absf(origin[axis]) > half[axis]:
				return -1.0
			continue
		var first := (-half[axis] - origin[axis]) / heading[axis]
		var second := (half[axis] - origin[axis]) / heading[axis]
		enter = maxf(enter, minf(first, second))
		leave = minf(leave, maxf(first, second))
	if enter > leave or enter < 0.0 or enter > limit:
		return -1.0
	return enter


## How far a box stands above a plane: the plane through `at` that looks along
## `normal`.
static func _height_above(entry: Array, at: Vector3, normal: Vector3) -> float:
	var other: ContaminableObject = entry[1]
	var half: Vector3 = entry[3]
	var place := other.global_transform
	var reach := absf(place.basis.x.dot(normal)) * half.x + absf(place.basis.y.dot(normal)) * half.y \
		+ absf(place.basis.z.dot(normal)) * half.z
	return (place.origin - at).dot(normal) + reach


## One pixel onto whichever face of a box a ray meets. `hit_normal` is which
## way the face that was hit looks, when the pixel came off a face: a face
## turned more than a right angle away from it is left clean.
func _put_on_box(entry: Array, from: Vector3, direction: Vector3, limit: float, ink: int, kind: int,
		hit_normal := Vector3.ZERO) -> void:
	var travel := _ray_box(entry, from, direction, limit)
	if travel < 0.0:
		return
	var other: ContaminableObject = entry[1]
	var inverse: Transform3D = entry[2]
	var half: Vector3 = entry[3]
	var at := inverse * (from + direction * travel)
	# The face it came in through: the one it is on the surface of.
	var face := -1
	var closest := 0.002
	for candidate in other.grids.size():
		var out: Vector3 = ContaminableObject.FACE_BASIS[candidate][0]
		var gap := absf(at.dot(out) - half.dot(out.abs()))
		if gap < closest and (inverse.basis * direction).dot(out) < 0.0:
			closest = gap
			face = candidate
	if face < 0:
		return
	if hit_normal != Vector3.ZERO:
		var looks: Vector3 = (other.global_basis * (ContaminableObject.FACE_BASIS[face][0] as Vector3)).normalized()
		if looks.dot(hit_normal) < -0.02:
			return
	_put_face(int(entry[0]), other, face, at, ink, kind)


func _put_face(index: int, wall: ContaminableObject, face: int, local: Vector3, ink: int, kind: int) -> void:
	var basis: Array = ContaminableObject.FACE_BASIS[face]
	var grid: ContaminationGrid = wall.grids[face]
	if grid.deposit_pixel(grid.cell_of(Vector2(local.dot(basis[1]), local.dot(basis[2]))), ink, kind):
		_touched[index * 8 + face] = wall


func _put_floor(floor: Node3D, grid: ContaminationGrid, at: Vector3, ink: int, kind: int) -> void:
	var local := floor.to_local(at)
	if grid.deposit_pixel(grid.cell_of(Vector2(local.x, local.z)), ink, kind):
		_floor_touched = true


func _ground(floor: Node3D, at: Vector3) -> float:
	var height: Callable = floor.terrain_height
	return float(height.call(at)) if height.is_valid() else floor.global_position.y


func _flush() -> void:
	for key: int in _touched:
		(_touched[key] as ContaminableObject)._queue_face_upload(key % 8)
	_touched.clear()
