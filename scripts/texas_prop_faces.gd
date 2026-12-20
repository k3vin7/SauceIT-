extends Resource

## Extra sauce surfaces in district space. The lookup covers only nearby
## triangles when a stain first needs a mesh, never the full district.
const PATH := "res://assets/props/Stage3_TexasFair/Sectors/PropPaint%d.res"
const CELL := 2.0
@export var shape: ConcavePolygonShape3D
@export var cells: Dictionary[Vector3i, PackedInt32Array] = {}
var triangles := PackedVector3Array()
