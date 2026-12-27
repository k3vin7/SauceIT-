extends RefCounted
## Who plays whom at La Tomatina: the refuge survivors by name, the street and
## plaza crowds, the people in the rescue truck. The models themselves are the
## common `human_models.gd` (2026-12-14), except the rescue crew's firefighters,
## which only La Tomatina has (`firefighter`).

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


## 구조대 소방관: 토마티나에만 있는 모델이라 공통 사람 모델(`human_models.gd`)이 아니라 여기 있다.
## 표시는 다른 사람들과 같은 `human_role`이다(2026-12-14 합치며 `tomatina_role`에서 바꿈).
static func firefighter(guide := false) -> Node3D:
	var scene := preload("res://assets/characters/Stage2_RescueCrew/Stage2_RescueCrew_Woman.glb") if guide else preload("res://assets/characters/Stage2_RescueCrew/Stage2_RescueCrew_Man.glb")
	var actor := scene.instantiate() as Node3D
	actor.set_meta(&"human_role", "Firefighter")
	preload("res://scripts/human_models.gd").ensemble(actor,"Crew_Woman" if guide else "Crew_Man")
	return actor


static func crowd_role(index: int) -> String:
	return STREET_CAST[index] if index < STREET_CAST.size() else PLAZA_CAST[(index - STREET_CAST.size()) % PLAZA_CAST.size()]
