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
@export var water_main: PackedVector2Array
@export var valve_taps: PackedVector2Array
@export var districts: Array[PackedVector2Array]
@export var skylines: Array[PackedVector2Array]
@export var photos: Array[Texture2D]
@export var mascot: Texture2D


## The blue line shows the physical pipe, independent of the service road
## and its unlockable return route. Both maps use the same five taps.
func draw_water_main(canvas: CanvasItem, size: Vector2, repaired := 0, missing := -1) -> void:
	if water_main.size() < 2:
		return
	var line := PackedVector2Array()
	for uv in water_main:
		line.append(uv * size)
	var scale := size.x / 1176.
	var border := Color("fff6d5")
	canvas.draw_polyline(line, border, 7. * scale, true)
	canvas.draw_polyline(line, Color("166797"), 4.2 * scale, true)
	for i in valve_taps.size():
		var at := valve_taps[i] * size
		var done := (repaired & (1 << i)) != 0
		canvas.draw_circle(at, 9.6 * scale, Color("143e52"), true, -1., true)
		if i == missing:
			canvas.draw_circle(at, 7.8 * scale, Color("bd4426"), true, -1., true)
			canvas.draw_line(at + Vector2(-4, 4) * scale, at + Vector2(4, -4) * scale, border, 2.8 * scale, true)
			continue
		canvas.draw_circle(at, 7.8 * scale, Color("147c61") if done else Color("ffcc50"), true, -1., true)
		if done:
			canvas.draw_polyline(PackedVector2Array([at + Vector2(-4, 0) * scale,
				at + Vector2(-1, 3) * scale, at + Vector2(5, -4) * scale]), border, 2.5 * scale, true)
		else:
			canvas.draw_circle(at, 3.4 * scale, Color("9c411f"), true, -1., true)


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
