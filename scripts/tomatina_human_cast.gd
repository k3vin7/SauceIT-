extends RefCounted
## Who plays whom at La Tomatina: the refuge survivors by name, the street and
## plaza crowds, the people in the rescue truck. The models themselves are the
## common `human_models.gd` (2026-12-14).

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


static func crowd_role(index: int) -> String:
	return STREET_CAST[index] if index < STREET_CAST.size() else PLAZA_CAST[(index - STREET_CAST.size()) % PLAZA_CAST.size()]
