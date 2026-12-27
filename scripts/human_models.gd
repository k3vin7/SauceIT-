extends RefCounted
## 사람 모델: 축제 손님 모델 묶음(역할 8가지 × 생김새 3가지)과 이네스. 토마티나와 텍사스가
## 같이 쓴다. 누가 어디에 나오는지는 스테이지가 정한다(토마티나는 `tomatina_human_cast.gd`,
## 텍사스는 `texas_fair_refuge.gd`). 2026-12-14 `tomatina_human_cast.gd`에서 떼어 냄.

const ROOT := "res://assets/characters/Stage2_FestivalGuest/Stage2_FestivalGuest"
const INES_MODEL := "res://assets/characters/Stage2_Ines/Stage2_Ines.glb"
const ROLES := ["Man", "Woman", "Boy", "Girl", "Grandmother", "Grandfather", "Cook", "Vendor"]
const CHILD_SCALE := .71
const Motion := preload("res://scripts/cast_motion.gd")
const WITNESSES := ["Boy1", "Girl2", "Grandmother1", "Grandmother3", "Grandfather3", "Cook1"]


static func make(role: String, look := 1, resident := "") -> Node3D:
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
	if resident.is_empty():
		ensemble(actor, role if role == "Ines" else role+str(look))
	else:
		_resident(actor,resident)
	return actor


static func ensemble(actor: Node3D, id: String) -> void:
	var player := actor.find_child("AnimationPlayer",true,false) as AnimationPlayer
	var group := Motion.library("Guest_"+id) as Motion
	var personal := ""
	if id in WITNESSES:
		personal = "Crowd_"+id
	elif id.begins_with("Crew_"):
		personal = id
	var clips := {}
	for key in group.get_animation_list():
		clips[key] = group.get_animation(key)
	if not personal.is_empty():
		var role := Motion.library(personal) as Motion
		role.attach(actor)
		for key in clips:
			clips[key] = role.native(clips[key])
		clips[&"Respond"] = group.native(role.get_animation(Motion.ACTION))
		clips[&"Wait"] = group.native(role.get_animation(Motion.REST))
		actor.set_meta(&"cast_gesture",personal)
	group.install(actor,player,clips)


static func _resident(actor: Node3D, id: String) -> void:
	var player := actor.find_child("AnimationPlayer",true,false) as AnimationPlayer
	var role := Motion.library(id) as Motion
	var seated := role.seat_height > 0.
	var still := &"Seated" if seated else &"Idle"
	var reply := &"SeatedTalk" if seated else &"Talk"
	var clips := {}
	clips[still] = role.get_animation(Motion.REST)
	clips[reply] = role.get_animation(Motion.ACTION)
	if role.has_animation(&"Serve"):
		clips[&"Serve"] = role.get_animation(&"Serve")
	role.install(actor,player,clips,false)
	# Hold a conversation without repeating the large hand gesture.
	player.animation_set_next(reply,still)
	if clips.has(&"Serve"):
		player.animation_set_next(&"Serve",still)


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
