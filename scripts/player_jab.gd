extends RefCounted

const DURATION := 0.38
const CONTACT := 0.14
const REACH := 1.55
const DAMAGE := 3.0
# About one metre of breathing room against a minion, half against a heavy.
const KNOCKBACK_SPEED := 8.0
const MOTION_LEFT := 5
const MOTION_RIGHT := 6

var serial := 0
var age := DURATION
var cancelled := false
var resolved := false


func start(sequence: int, elapsed := 0.0) -> void:
	serial = sequence
	age = elapsed
	cancelled = false
	resolved = false


func arm() -> int:
	return (serial - 1) & 1


func active() -> bool:
	return age < DURATION and not cancelled


# Both rigs close into guard, snap one fist out, then ease back to locomotion.
func guard() -> float:
	return smoothstep(0.0, 0.065, age) * (1.0 - smoothstep(0.24, DURATION, age))


func extension() -> float:
	return smoothstep(0.055, CONTACT, age) * (1.0 - smoothstep(0.16, 0.32, age))


func palm(side: float, reach: float) -> Basis:
	return Basis(Vector3.BACK, side * reach * 1.35) * Basis(Vector3.RIGHT, -1.62)


func tuck_thumb(sk: Skeleton3D, side: String) -> void:
	var sign_x := 1.0 if side == "Left" else -1.0
	var thumb := sk.find_bone("mixamorig_" + side + "Thumb")
	var pad := sk.find_bone("mixamorig_" + side + "ThumbPad")
	var weight := guard()
	sk.set_bone_pose_rotation(thumb, sk.get_bone_pose_rotation(thumb).slerp(
		Quaternion(Vector3.UP, -sign_x * .42), weight))
	sk.set_bone_pose_rotation(pad, sk.get_bone_pose_rotation(pad).slerp(
		Quaternion(Vector3.UP, -sign_x * .46), weight))
