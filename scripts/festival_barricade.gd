extends RefCounted
## Texas road closures fit the same three-metre bays as the garden fence.
## All parts face local +Z. Drawing and paint receivers share these placements.
const RAIL := preload("res://assets/props/Stage3_FairGear/Stage3_FairRail.res")
const BRACES := preload("res://assets/props/Stage3_FairGear/Stage3_FairBraces.res")
const BALE := preload("res://assets/props/Stage3_FairGear/Stage3_FairBale.res")
const BADGE := preload("res://assets/props/Stage3_FairGear/Stage3_FairBadge.res")
const BUNTING := preload("res://assets/props/Stage3_FairGear/Stage3_FairBunting.res")
const MODELS := [RAIL, BRACES, BALE, BADGE, BUNTING]


static func add_panel(batches: Dictionary, frame: Transform3D, index: int, count: int) -> void:
	_append(batches, RAIL, frame)
	var edge := mini(index, count - 1 - index)
	if edge % 3 == 0:
		# Most of the straw sits outside the actor boundary, behind the uprights.
		_append(batches, BALE, frame.translated_local(Vector3(0, 0, -.3)))
	else:
		_append(batches, BRACES, frame.translated_local(Vector3(0, .15, 0)))
	if edge % 3 == 1:
		_append(batches, BADGE, frame.translated_local(Vector3(0, 1.32, .08)))
	elif edge > 0:
		_append(batches, BUNTING, frame.translated_local(Vector3(0, 1.26, .09)))


static func _append(batches: Dictionary, mesh: Mesh, frame: Transform3D) -> void:
	if not batches.has(mesh):
		batches[mesh] = []
	batches[mesh].append(frame)
