extends RefCounted
## 사람 모델: 축제 손님 모델 묶음(역할 8가지 × 생김새 3가지)과 이네스. 토마티나와 텍사스가
## 같이 쓴다. 누가 어디에 나오는지는 스테이지가 정한다(토마티나는 `tomatina_human_cast.gd`,
## 텍사스는 `texas_fair_refuge.gd`). 2026-12-14 `tomatina_human_cast.gd`에서 떼어 냄.

const ROOT := "res://assets/characters/Stage2_FestivalGuest/Stage2_FestivalGuest"
const INES_MODEL := "res://assets/characters/Stage2_Ines/Stage2_Ines.glb"
const ROLES := ["Man", "Woman", "Boy", "Girl", "Grandmother", "Grandfather", "Cook", "Vendor"]


static func make(role: String, look := 1) -> Node3D:
	assert(role in ROLES or role == "Ines")
	assert(look >= 1 and look <= 3)
	var suffix := "" if role == "Man" and look == 1 else "_" + role
	if look > 1:
		suffix += "_" + str(look)
	var path := INES_MODEL if role == "Ines" else ROOT + suffix + ".glb"
	var scene := load(path) as PackedScene
	assert(scene != null, "Missing human model: " + role)
	var actor := scene.instantiate() as Node3D
	actor.set_meta(&"human_role", role)
	actor.set_meta(&"human_look", look)
	return actor


static func is_child(role: String) -> bool:
	return role == "Boy" or role == "Girl"


## 뼈 하나를 쉬는 자세에서 몸의 좌우 축(골격의 X축)을 중심으로 `degrees`만큼 굽힌다.
## 앉히거나 다친 다리를 굽힐 때 쓴다.
static func bend(skeleton: Skeleton3D, bone: int, degrees: float) -> void:
	var rest_axes := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var local_rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var turn := Quaternion(Vector3.RIGHT, deg_to_rad(degrees))
	skeleton.set_bone_pose_rotation(bone, local_rest * rest_axes.inverse() * turn * rest_axes)
