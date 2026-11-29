extends RefCounted

## Road chainage and elevations in metres. Long, constant grades join through
## short vertical curves. Shoulder grading starts outside the carriageway.
const MARKET_APPROACH := Vector2(10.1, 166.2)
const MARKET_CREST := Vector2(18.7, 163.55)
const MARKET_BEND := Vector2(20.5, 163.0)
const MARKET_AMBUSH := Vector2(22.43, 164.67)
const MARKET_SHUTTER := Vector2(22.34, 164.30)
# On the third leg with the other brute truck and the stranded vans
# (`TomatinaTruckRescue`): that leg is the one the trucks are on.
const TRUCK_AMBUSH := Vector2(20.6, 87.9)
const TERRACE_BOWLER := Vector2(27.90, 210.25)
const RESCUE_CLIMB_BOWLER := Vector2(17.0, 91.8)
const CROSS_STREET_BOWLER := Vector2(32.1, 41.45)
const TERRACE_SPITTER := Vector2(25.65, 211.5)
const GRADE_TRANSITION := 3.0
const REFUGE_APRON := 3.0
const REFUGE_APPROACH := 7.0

const PROFILES := [
	[Vector2(26.0, 216.0), Vector2(29.2, 206.8), 19.0, 31.0,
		[Vector2(-10.0, 0.0), Vector2(23.0, 3.45),
			Vector2(32.0, 3.45), Vector2(54.0, 0.0)]],
	[MARKET_APPROACH, MARKET_BEND, 19.0, 34.0,
		[Vector2(3.0, 0.0), Vector2(27.0, 5.3), Vector2(42.0, 5.3), Vector2(63.0, 0.0)]],
	[Vector2(14.8, 98.8), Vector2(17.0, 91.8), 17.0, 29.0,
		[Vector2(-8.0, 0.0), Vector2(29.0, 4.05),
			Vector2(36.0, 4.05), Vector2(57.0, 0.0)]],
	[Vector2(33.2, 77.2), Vector2(31.0, 66.1), 22.0, 36.0,
		[Vector2(-14.0, 0.0), Vector2(15.0, -2.45), Vector2(26.0, -2.45), Vector2(54.0, 0.0)]],
	[Vector2(29.8, 43.0), Vector2(30.0, 39.0), 18.0, 31.0,
		[Vector2(-26.0, 0.0), Vector2(-6.0, 2.85), Vector2(2.0, 2.85), Vector2(28.0, 0.0)]],
]


static func relief_bounds() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for profile in PROFILES:
		var start: Vector2 = profile[0]
		var end: Vector2 = profile[1]
		var direction := start.direction_to(end)
		var origin := (start - Vector2(StreetMap.ORIGIN_CELL)) * StreetMap.CELL
		var side := direction.orthogonal() * float(profile[3])
		var span: Array = profile[4]
		var first := origin + direction * (float(span[0].x) - GRADE_TRANSITION)
		var last := origin + direction * (float(span[-1].x) + GRADE_TRANSITION)
		var bounds := Rect2(first - side, Vector2.ZERO)
		result.append(bounds.expand(first + side).expand(last - side).expand(last + side))
	return result


static func height_at(at: Vector3, refuges: Array[Rect2i]) -> float:
	var cell := Vector2(at.x, at.z) / StreetMap.CELL + Vector2(StreetMap.ORIGIN_CELL)
	var height := 0.0
	for profile in PROFILES:
		var start: Vector2 = profile[0]
		var end: Vector2 = profile[1]
		var direction := start.direction_to(end)
		var offset := (cell - start) * StreetMap.CELL
		var along := offset.dot(direction)
		var span: Array = profile[4]
		if along <= span[0].x - GRADE_TRANSITION or along >= span[-1].x + GRADE_TRANSITION:
			continue
		var across := absf(offset.cross(direction))
		if across >= float(profile[3]):
			continue
		height += _road_level(span, along) * (1.0 - smoothstep(float(profile[2]), float(profile[3]), across))
	if is_zero_approx(height):
		return 0.0
	for room in refuges:
		var nearest := cell.clamp(Vector2(room.position), Vector2(room.end))
		var distance := cell.distance_to(nearest) * StreetMap.CELL
		height *= smoothstep(REFUGE_APRON, REFUGE_APRON + REFUGE_APPROACH, distance)
	return height


static func _road_level(span: Array, along: float) -> float:
	var incoming := 0.0
	for index in span.size():
		var point: Vector2 = span[index]
		var outgoing := 0.0
		if index + 1 < span.size():
			var next: Vector2 = span[index + 1]
			outgoing = (next.y - point.y) / (next.x - point.x)
		var step := along - point.x
		if step < -GRADE_TRANSITION:
			return point.y + incoming * step
		if step <= GRADE_TRANSITION:
			# Integrate the grade as it changes linearly between the two tangents.
			var offset := step + GRADE_TRANSITION
			return point.y + incoming * step + (outgoing - incoming) * offset * offset / (4.0 * GRADE_TRANSITION)
		incoming = outgoing
	return 0.0
