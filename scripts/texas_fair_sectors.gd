extends RefCounted

const SCENES := "res://assets/props/Stage3_TexasFair/Sectors/"
const OVERVIEW := SCENES + "FarCourt%d.res"
const MAP_SCENES := "res://maps/texas_fair/"
const NAMES := ["중앙 대피소", "1구역 · 에스플러네이드", "2구역 · 가축관",
	"3구역 · 미드웨이", "4구역 · 코튼 볼"]
const SIDE_WALL_X := 24.0
const REAR_WALL_Z := 105.0
const FRONT_WALL_Z := 135.0
const SIDE_DOOR_Z := (REAR_WALL_Z + FRONT_WALL_Z) * .5
const REAR_DOOR_X := 15.0
const DOORS := [Vector3.ZERO, Vector3(-SIDE_WALL_X, 0, SIDE_DOOR_Z), Vector3(-REAR_DOOR_X, 0, REAR_WALL_Z),
	Vector3(SIDE_WALL_X, 0, SIDE_DOOR_Z), Vector3(REAR_DOOR_X, 0, REAR_WALL_Z)]
const HUB_INSIDE := [Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.BACK]
const FRAME_WIDTH := 4.4
const ARRIVAL_DEPTH := 2.6
# The four co-op slots include two rows. Bound the depth from the door
# plane so the players on either side have the same reach as the centre.
const REACH := ARRIVAL_DEPTH + .05


static func asset(sector: int) -> String:
	return MAP_SCENES + "sector_%d.tscn" % sector


# Classifies mixed map batches and authored paint by their world XZ coordinates.
static func at_position(at: Vector3) -> int:
	if at.z >= 174.0 or (at.z >= FRONT_WALL_Z and absf(at.x) <= 32.0):
		return 0
	if at.z >= REAR_WALL_Z and absf(at.x) <= SIDE_WALL_X:
		return 0
	if at.x < 0.0:
		return 2 if at.z <= 76.0 or (at.x >= -56.0 and at.z < 99.0) else 1
	return 4 if at.z < 79.0 or (at.x < 26.0 and at.z < REAR_WALL_Z) else 3


static func door(sector: int, other: int) -> Vector3:
	return DOORS[other if sector == 0 else sector]


static func inside(sector: int, other: int) -> Vector3:
	return HUB_INSIDE[other] if sector == 0 else -HUB_INSIDE[sector]


static func arrival(sector: int, other: int, slot: int) -> Vector3:
	var direction := inside(sector, other)
	var tangent := direction.cross(Vector3.UP)
	const LANES := [0.0, -1.35, 1.35, 0.0]
	var row := -1.35 if slot % 4 == 3 else 0.0
	return door(sector, other) + direction * (ARRIVAL_DEPTH + row) + tangent * LANES[slot % 4] \
		+ Vector3.UP * (MayoPlayer.CAPSULE_HEIGHT * 0.5 + 0.08)


static func can_use_door(sector: int, other: int, at: Vector3) -> bool:
	var offset := at - door(sector, other)
	var direction := inside(sector, other)
	var depth := offset.dot(direction)
	return depth >= -.05 and depth <= REACH and absf(offset.y - MayoPlayer.CAPSULE_HEIGHT * .5) <= 1.0 \
		and absf(offset.dot(direction.cross(Vector3.UP))) <= FRAME_WIDTH * 0.5
