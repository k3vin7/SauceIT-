extends RefCounted

const SCENES := "res://assets/props/Stage3_TexasFair/Sectors/"
const NAMES := ["중앙 대피소", "1구역 · 에스플러네이드", "2구역 · 가축관",
	"3구역 · 미드웨이", "4구역 · 코튼 볼"]
const HUB_DOORS := [Vector3.ZERO, Vector3(-36, 0, 99), Vector3(-26, 0, 71),
	Vector3(36, 0, 99), Vector3(26, 0, 71)]
const HUB_INSIDE := [Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.BACK]
const FIELD_DOORS := [Vector3.ZERO, Vector3(-75, 0, 127), Vector3(-44, 0, 39),
	Vector3(74, 0, 131), Vector3(61, 0, 58)]
const FIELD_INSIDE := [Vector3.ZERO, Vector3.LEFT, Vector3(-0.45, 0, -0.89),
	Vector3.RIGHT, Vector3(0.71, 0, -0.71)]
const BOUNDS := [Rect2(-98, 25, 196, 463), Rect2(-720, -170, 655, 550),
	Rect2(-560, -509, 552, 564), Rect2(63, 28, 771, 411), Rect2(35, -481, 642, 552)]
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
	return HUB_DOORS[other] if sector == 0 else FIELD_DOORS[sector]


static func inside(sector: int, other: int) -> Vector3:
	return HUB_INSIDE[other] if sector == 0 else FIELD_INSIDE[sector]


static func arrival(sector: int, other: int, slot: int) -> Vector3:
	var direction := inside(sector, other).normalized()
	var tangent := direction.cross(Vector3.UP)
	return door(sector, other) + direction * (7.0 + (slot / 2) * 2.4) 		+ tangent * (-1.2 if slot % 2 == 0 else 1.2) + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * 0.5
