extends RefCounted
## Entrance props come from the original Blender export. The four new
## districts are already placed in world coordinates in their own scenes.
const LOADING := Vector3(-1, 0, -70)
# Ground shadow crop in world XZ. Shared by the offline baker and the terrain shader.
const SHADE_BOUNDS := Rect2i(-160, -80, 336, 440)
# Only the two side courts can see the strip behind the streamed hub terraces.
const COURT_EDGE_BOUNDS := Rect2i(-80, 132, 160, 52)

# Group nearby segments once for trees, curbs, and meadow sites. Store
# endpoint pairs only, so no scene nodes survive a map change.
const LANE_CELL := 24.
const LANE_MARGIN := 18.
static var _lane_cells: Dictionary[Vector2i, PackedVector2Array] = {}
static var _segments := PackedVector2Array()


static func read_streets(streets: Node3D) -> void:
	_lane_cells.clear()
	_segments.clear()
	for street in streets.get_children():
		for path: PackedVector2Array in [street.outbound, street.shortcut]:
			for i in range(1, path.size()):
				var a := path[i - 1]
				var b := path[i]
				_segments.append(a)
				_segments.append(b)
				var low := _lane_cell(a.min(b) - Vector2.ONE * LANE_MARGIN)
				var high := _lane_cell(a.max(b) + Vector2.ONE * LANE_MARGIN)
				for x in range(low.x, high.x + 1):
					for z in range(low.y, high.y + 1):
						var cell := Vector2i(x, z)
						if not _lane_cells.has(cell):
							_lane_cells[cell] = PackedVector2Array()
						_lane_cells[cell].append(a)
						_lane_cells[cell].append(b)


static func _lane_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / LANE_CELL), floori(point.y / LANE_CELL))


static func prop_shift(at: Vector3) -> Vector3:
	# Only the entrance loading crate still uses a relocated legacy receiver.
	return LOADING if Vector2(at.x, at.z).distance_squared_to(Vector2(-19, 402)) < 2.35 ** 2 else Vector3.ZERO


static func removed(at: Vector3) -> bool:
	# The original Blender export now supplies the approach and Big Tex only.
	return at.z < 178.0 or absf(at.x) > 85.0


static func in_lane(at: Vector3, margin := 9.0) -> bool:
	var point := Vector2(at.x, at.z)
	var segments := _segments
	if margin <= LANE_MARGIN:
		var cell := _lane_cell(point)
		if not _lane_cells.has(cell):
			return false
		segments = _lane_cells[cell]
	for i in range(0, segments.size(), 2):
		var nearest := Geometry2D.get_closest_point_to_segment(point, segments[i], segments[i + 1])
		if point.distance_squared_to(nearest) < margin * margin:
			return true
	return false
