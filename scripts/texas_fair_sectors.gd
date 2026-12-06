extends RefCounted

const SCENES := "res://assets/props/Stage3_TexasFair/Sectors/"
const NAMES := ["중앙 대피소", "1구역 · 에스플러네이드", "2구역 · 가축관",
	"3구역 · 미드웨이", "4구역 · 코튼 볼"]
const WEST_GATE_X := -75.0
const EAST_GATE_X := 70.0
const NORTH_GATE_Z := 48.0
# The same freestanding gate and threshold are visible from both sectors.
const DOORS := [Vector3.ZERO, Vector3(WEST_GATE_X, 0, 126), Vector3(-37, 0, NORTH_GATE_Z),
	Vector3(EAST_GATE_X, 0, 130), Vector3(44, 0, NORTH_GATE_Z)]
const HUB_INSIDE := [Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.BACK]
const FRAME_WIDTH := 4.4
const ARRIVAL_DEPTH := 2.6
const REACH := 5.0
const PARTY_REACH := 20.0


static func asset(sector: int) -> String:
	return SCENES + "Sector%d.glb" % sector


# Classifies mixed map batches and authored paint by their world XZ coordinates.
static func at_position(at: Vector3) -> int:
	if absf(at.x) <= 90.0 and at.z >= 50.0:
		return 0
	if at.x < -62.0 and at.z >= -158.0 and (at.z > 25.0 or at.x < -385.0):
		return 1
	if at.x < 0.0:
		return 2
	return 3 if at.z > 38.0 else 4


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
	return offset.length_squared() < REACH * REACH and offset.dot(direction) >= -0.05 \
		and absf(offset.dot(direction.cross(Vector3.UP))) <= FRAME_WIDTH * 0.5
