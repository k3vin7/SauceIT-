extends RefCounted
## 사람 모델: 축제 손님 모델 묶음(역할 8가지 × 생김새 3가지)과 이네스. 토마티나와 텍사스가
## 같이 쓴다. 누가 어디에 나오는지는 스테이지가 정한다(토마티나는 `tomatina_human_cast.gd`,
## 텍사스는 `texas_fair_refuge.gd`). 2026-12-14 `tomatina_human_cast.gd`에서 떼어 냄.

const ROOT := "res://assets/characters/Stage2_FestivalGuest/Stage2_FestivalGuest"
const INES_MODEL := "res://assets/characters/Stage2_Ines/Stage2_Ines.glb"
const ROLES := ["Man", "Woman", "Boy", "Girl", "Grandmother", "Grandfather", "Cook", "Vendor"]
const CHILD_SCALE := .71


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
	if is_child(role):
		actor.scale = Vector3.ONE * CHILD_SCALE
	# Uniform hats are part of GuestBody. Only the scene can opt into extra equipment.
	for prop_name in ["BeerMug", "FireHelmet"]:
		var prop := actor.find_child(prop_name, true, false) as Node3D
		if prop != null:
			prop.hide()
	actor.set_meta(&"human_role", role)
	actor.set_meta(&"human_look", look)
	return actor


static func is_child(role: String) -> bool:
	return role == "Boy" or role == "Girl"


## Panic 접지 구간에서는 발이 프레임당 0.16m씩 뒤로 간다.
static func panic_speed(actor: Node3D, metres_per_second: float) -> float:
	return metres_per_second / (24.0 * .16 * actor.scale.y)


## 뼈 하나를 쉬는 자세에서 몸의 좌우 축(골격의 X축)을 중심으로 `degrees`만큼 굽힌다.
## 앉히거나 다친 다리를 굽힐 때 쓴다.
static func bend(skeleton: Skeleton3D, bone: int, degrees: float) -> void:
	var rest_axes := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var local_rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var turn := Quaternion(Vector3.RIGHT, deg_to_rad(degrees))
	skeleton.set_bone_pose_rotation(bone, local_rest * rest_axes.inverse() * turn * rest_axes)
