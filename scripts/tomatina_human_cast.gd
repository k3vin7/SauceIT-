extends RefCounted
## Shared appearance and dialogue identities for the Tomatina actors.

const ROOT := "res://assets/characters/Stage2_FestivalGuest/Stage2_FestivalGuest"
const INES_MODEL := "res://assets/characters/Stage2_Ines/Stage2_Ines.glb"
const ROLES := ["Man", "Woman", "Boy", "Girl", "Grandmother", "Grandfather", "Cook", "Vendor"]
const REFUGE_CAST := {
	"루시아": ["Woman", 1], "파블로": ["Man", 2], "알바": ["Vendor", 3],
	"이네스": ["Ines", 1], "라울": ["Grandfather", 2], "카르멘": ["Grandmother", 1],
	"하비에르": ["Man", 1], "누리아": ["Woman", 3], "디에고": ["Man", 3],
	"마테오": ["Vendor", 1], "엘레나": ["Grandmother", 3], "세르히오": ["Grandfather", 3],
}
const STREET_CAST := [
	"Vendor", "Girl", "Grandmother", "Man", "Woman", "Boy",
	"Vendor", "Grandfather", "Woman", "Cook", "Man",
]
const PLAZA_CAST := [
	"Man", "Vendor", "Woman", "Man", "Girl", "Man", "Grandfather",
	"Woman", "Grandmother", "Boy", "Cook", "Vendor", "Woman",
]
const RESCUE_CAST := ["Woman", "Grandfather", "Vendor", "Grandmother"]


static func firefighter(guide := false) -> Node3D:
	var scene := preload("res://assets/characters/Stage2_RescueCrew/Stage2_RescueCrew_Woman.glb") if guide else preload("res://assets/characters/Stage2_RescueCrew/Stage2_RescueCrew_Man.glb")
	var actor := scene.instantiate() as Node3D
	actor.set_meta(&"tomatina_role", "Firefighter")
	return actor


static func make(role: String, look := 1) -> Node3D:
	assert(role in ROLES or role == "Ines")
	assert(look >= 1 and look <= 3)
	var suffix := "" if role == "Man" and look == 1 else "_" + role
	if look > 1:
		suffix += "_" + str(look)
	var path := INES_MODEL if role == "Ines" else ROOT + suffix + ".glb"
	var scene := load(path) as PackedScene
	assert(scene != null, "Missing Tomatina human: " + role)
	var actor := scene.instantiate() as Node3D
	actor.set_meta(&"tomatina_role", role)
	actor.set_meta(&"tomatina_look", look)
	return actor


static func crowd_role(index: int) -> String:
	return STREET_CAST[index] if index < STREET_CAST.size() else PLAZA_CAST[(index - STREET_CAST.size()) % PLAZA_CAST.size()]


static func is_child(role: String) -> bool:
	return role == "Boy" or role == "Girl"
