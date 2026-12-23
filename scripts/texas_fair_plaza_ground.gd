@tool
extends "res://scripts/texas_fair_plaza_props.gd"
## Replace the imported plaza discs but retain their lamps, benches, refuse
## and plinth fixtures. The entrance, court and hall share one walking plane.
const Paving := preload("res://scripts/texas_fair_paving.gd")
const Sectors := preload("res://scripts/texas_fair_sectors.gd")
const BED_HEIGHT := .093
const MASK_BOUNDS := Rect2(-64, 96, 128, 256)
const MASK_DENSITY := 4

## X distances from the centreline, going south from the shelter. Follow
## each terrace separately until the two walks mirror one another.
@export var east_patio: PackedVector2Array
@export var west_patio: PackedVector2Array
@export var edge: PackedVector2Array
## Inset lawns on either side of the food row (XZ minimum, width and depth).
@export var verges: Array[Rect2]
## Flush tree surrounds for the existing woodland trunks (x, z, outer radius).
@export var tree_wells: PackedVector3Array
## Garden around the two existing stone blocks by the food row.
@export var garden: PackedVector2Array

var curb_paths: Array[PackedVector3Array] = []
var ground_faces := PackedVector3Array()
var _contours: Array[PackedVector2Array] = []
var _grass_mask: ImageTexture


func _ready() -> void:
	if edge.is_empty():
		return
	var paving := Paving.new()
	var outline := PackedVector2Array()
	var lawns: Array[PackedVector2Array] = []
	for side in [1, -1]:
		var rim := (east_patio if side > 0 else west_patio) + edge
		for i in rim.size():
			rim[i].x *= side
		var path := Paving.round_bends(rim, 2.3, 4)
		_edge(path, false)
		path.insert(0, Vector2(side * Sectors.SIDE_WALL_X, Sectors.REAR_WALL_Z))
		if side < 0:
			path.reverse()
		outline.append_array(path)
		for bed in verges:
			var loop := _verge(bed, side)
			lawns.append(loop)
			_edge(loop, true)
		var island := garden.duplicate()
		for i in island.size():
			island[i].x *= side
		lawns.append(island)
		_edge(island, true)
	_contours = [outline]
	_contours.append_array(lawns)
	var slabs := _contours.duplicate()
	for well in tree_wells:
		var at := Vector2(well.x, well.y)
		var surround := Paving.oval(at, Vector2.ONE * well.z, 12)
		var pit := Paving.oval(at, Vector2.ONE * (well.z - .18), 12)
		slabs.append(surround)
		paving.fill([surround, pit], HEIGHT, Color("957454"), Paving.INLAY)
		paving.fill([pit], HEIGHT, Color("78543c"), Paving.EARTH)
	paving.fill(slabs, HEIGHT, Color("d7b899"), Paving.PROMENADE)
	for loop in lawns:
		paving.fill([loop], BED_HEIGHT, Color("899451"), Paving.SOD)
	ground_faces = paving.faces
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "Promenade"
	floor_mesh.mesh = paving.finish()
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)


## The wind shader tests the bent tip as well as the root. Use a small
## clearance mask from the same outlines as the stone, never the old road
## atlas. The atlas outside the promenade still belongs to the outer park.
func bind_grass(material: ShaderMaterial) -> void:
	if not _grass_mask:
		_grass_mask = ImageTexture.create_from_image(grass_mask())
	material.set_shader_parameter("promenade_mask", _grass_mask)
	material.set_shader_parameter("promenade_rect", Vector4(MASK_BOUNDS.position.x,
		MASK_BOUNDS.position.y, MASK_BOUNDS.size.x, MASK_BOUNDS.size.y))


func grass_mask() -> Image:
	var size := Vector2i(MASK_BOUNDS.size) * MASK_DENSITY
	var mask := Image.create_empty(size.x, size.y, false, Image.FORMAT_L8)
	for i in _contours.size():
		var margin := .39 if i == 0 else -.39
		for loop in Geometry2D.offset_polygon(_contours[i], margin, Geometry2D.JOIN_SQUARE):
			# Pixel centres belong to the half-open span [bottom, top).
			# Visit only the rows each edge actually crosses.
			var rows: Dictionary[int, Array] = {}
			for j in loop.size():
				var a := loop[j - 1]
				var b := loop[j]
				var start := _mask_row(minf(a.y, b.y), size.y)
				var end := _mask_row(maxf(a.y, b.y), size.y)
				for row in range(start, end):
					var y := MASK_BOUNDS.position.y + (row + .5) / MASK_DENSITY
					var x := lerpf(a.x, b.x, inverse_lerp(a.y, b.y, y))
					if not rows.has(row):
						rows[row] = []
					rows[row].append(roundi((x - MASK_BOUNDS.position.x) * MASK_DENSITY))
			for row in rows:
				var hits := rows[row]
				hits.sort()
				for j in range(0, hits.size(), 2):
					mask.fill_rect(Rect2i(hits[j], row, hits[j + 1] - hits[j], 1),
						Color.WHITE if i == 0 else Color.BLACK)
	return mask


static func _mask_row(z: float, height: int) -> int:
	return clampi(ceili((z - MASK_BOUNDS.position.y) * MASK_DENSITY - .5), 0, height)


func _edge(line: PackedVector2Array, closed: bool) -> void:
	var path := PackedVector3Array()
	for at in line:
		path.append(Vector3(at.x, 0, at.y))
	if closed:
		path.append(path[0])
	curb_paths.append(path)


func _verge(rect: Rect2, side: int) -> PackedVector2Array:
	var origin := rect.position
	var end := rect.end
	var cut := minf(.85, rect.size.x * .3)
	var polygon := PackedVector2Array([origin + Vector2(cut, 0), Vector2(end.x - cut, origin.y),
		Vector2(end.x, origin.y + cut), end - Vector2(0, cut), end - Vector2(cut, 0),
		Vector2(origin.x + cut, end.y), Vector2(origin.x, end.y - cut), origin + Vector2(0, cut)])
	for i in polygon.size():
		polygon[i].x *= side
	return polygon
