extends RefCounted
## Street plan in metres. The source kit stores individual props in world space.
## Translate district groups as units, with no change to door or vehicle width.
const WATER := Vector3(314, 0, 70)
const WEST := Vector3(174, 0, 25)
const EAST := Vector3(-246, 0, 0)
const LOADING := Vector3(-1, 0, -70)

const FREIGHT := {
	Vector2(-19, 402): LOADING,
	Vector2(-482, 299): Vector3(292, 0, -135),
	Vector2(-635, 17): Vector3(342, 0, 19),
	Vector2(610, 360): Vector3(-409, 0, -236),
	Vector2(728, 323): Vector3(-422, 0, -135),
}

# All district loads use the same authored service_roads.tscn. Keep
# coordinates only, so the nodes can be released with their world.
static var _lanes: Array[PackedVector2Array] = []


static func read_streets(streets: Node3D) -> void:
	_lanes.clear()
	for street in streets.get_children():
		_lanes.append(street.outbound)
		if not street.shortcut.is_empty():
			_lanes.append(street.shortcut)


static func shift(at: Vector3) -> Vector3:
	if at.x < -510.0 and at.z >= -158.0 and at.z < -86.0:
		return WATER
	if at.x <= -315.0 and at.z >= -158.0 and (at.x < -385.0 or at.z > 25.0):
		return WEST
	if at.x >= 335.0 and at.z > 25.0:
		return EAST
	return Vector3.ZERO


static func prop_shift(at: Vector3) -> Vector3:
	# Painting and lid collisions share the transform of each independent
	# shipping crate, barrel or radio counter in the sector scenes.
	var point := Vector2(at.x, at.z)
	if absf(at.x - 729.0) < .1 and (absf(at.z - 127.0) < .1 or absf(at.z - 122.27) < .1):
		return Vector3(-439, 0, 0)
	for source: Vector2 in FREIGHT:
		if point.distance_squared_to(source) < 2.35 * 2.35:
			return FREIGHT[source]
	return shift(at)


static func removed(at: Vector3) -> bool:
	if Rect2(-130, -92, 11, 10).has_point(Vector2(at.x, at.z)):
		return true
	if (absf(at.x + 119.0) < 6.4 and at.z > -165.0 and at.z < -78.0) or (
			at.x > -88.0 and at.x < -75.0 and at.z > -17.0 and at.z < -7.0):
		return true
	# The old promenades occupied the space now taken by the shifted districts.
	if at.z > 65.0 and at.z < 205.0:
		return (at.x < -126.0 and at.x > -315.0) or (at.x > 110.0 and at.x < 335.0)
	return false


static func in_lane(at: Vector3, margin := 9.0) -> bool:
	var point := Vector2(at.x, at.z)
	for path in _lanes:
		for i in range(1, path.size()):
			var nearest := Geometry2D.get_closest_point_to_segment(point, path[i - 1], path[i])
			if point.distance_squared_to(nearest) < margin * margin:
				return true
	return false
