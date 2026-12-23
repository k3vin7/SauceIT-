extends Resource
## Offline orthographic view of the Texas fair. The desk uses a small print
## with the same UVs, while the full map and photos load when the board opens.
const PATH := "res://assets/props/Stage3_TexasFair/MissionAtlas.res"
const PRINT_PATH := "res://assets/props/Stage3_TexasFair/MissionPrint.res"
# Keep both the playable entrance and the stadium lights on the print.
const FOCUS := Vector3(0, 0, 116)
const WIDTH := 350.
const PITCH := 33.

## Only the offline baker and regression check read these source revisions.
@export_storage var sources: Dictionary[String, String] = {}
@export var map: Texture2D
@export var hub: Vector2
@export var entrance: Vector2
@export var pins: PackedVector2Array
@export var routes: Array[PackedVector2Array]
@export var shortcuts: Array[PackedVector2Array]
@export var districts: Array[PackedVector2Array]
@export var skylines: Array[PackedVector2Array]
@export var photos: Array[Texture2D]
@export var mascot: Texture2D


## The near courts can cover the far ones, especially the Midway wheel
## in front of the stadium. Both the paper map and HUD resolve the same hit.
func sector_at(uv: Vector2) -> int:
	if not Rect2(0, 0, 1, 1).has_point(uv):
		return 0
	for i: int in [0, 2, 1, 3]:
		var profile := skylines[i]
		var span := profile[floori(uv.x * profile.size())]
		if (uv.y >= span.x and uv.y <= span.y) or Geometry2D.is_point_in_polygon(uv, districts[i]):
			return i + 1
	return 0
