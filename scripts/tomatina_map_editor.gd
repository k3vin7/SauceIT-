@tool
class_name TomatinaMapEditor
extends Node3D

## 토마티나 맵 데이터의 루트. 노드 구조는 TomatinaAuthoredMap 참고.
const NAMED_REGIONS := ["Leg0", "Leg1", "Leg2", "Leg3"]
const ART_PIECE := preload("res://addons/level_designer/tomatina_art_piece.tscn")
const FLOOR_SHADER := preload("res://scripts/contamination.gdshader")
const PREVIEW_CHUNK := 32.0

var _floor_preview: MeshInstance3D
var _preview_data: TomatinaAuthoredMap
var _preview_cooldown := 0.0


func _ready() -> void:
	set_process(Engine.is_editor_hint())


func _process(delta: float) -> void:
	var grid := get_node_or_null("Floor") as GridMap
	if grid == null or grid.visible:
		if is_instance_valid(_floor_preview):
			_floor_preview.hide()
		return
	if is_instance_valid(_floor_preview):
		_floor_preview.show()
	_preview_cooldown -= delta
	if _preview_cooldown > 0.0:
		return
	_preview_cooldown = 0.25
	var ground := TomatinaAuthoredMap.read_ground(self)
	if _preview_data != null and ground.floor_legs == _preview_data.floor_legs \
			and ground.safe_rooms == _preview_data.safe_rooms \
			and ground.ground_edits == _preview_data.ground_edits \
			and ground.street_profile_enabled == _preview_data.street_profile_enabled:
		return
	_preview_data = ground
	_rebuild_floor_preview(ground)


func _rebuild_floor_preview(ground: TomatinaAuthoredMap) -> void:
	var bounds := ground.floor_bounds()
	if not bounds.has_area():
		if is_instance_valid(_floor_preview):
			_floor_preview.mesh = null
		return
	if not is_instance_valid(_floor_preview):
		_floor_preview = MeshInstance3D.new()
		_floor_preview.name = "TerrainPreview"
		_floor_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_floor_preview, false, Node.INTERNAL_MODE_BACK)
	var pavement := TomatinaVillageArt.pavement_bounds(bounds)
	var area := pavement.grow(StreetMap.CELL * StreetMap.FLOOR_MARGIN_CELLS)
	var relief := ground.relief_bounds()
	var mesh_spacing := 2.0 if ground.ground_edits.is_empty() else 1.0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ceili(area.size.y / PREVIEW_CHUNK):
		for column in ceili(area.size.x / PREVIEW_CHUNK):
			var corner := area.position + Vector2(column, row) * PREVIEW_CHUNK
			var region := Rect2(corner, (area.end - corner).min(Vector2.ONE * PREVIEW_CHUNK))
			var detail := false
			for region_bounds in relief:
				if region.grow(1.0).intersects(region_bounds):
					detail = true
					break
			var tile := FloorContamination.terrain_tile(region, detail,
				Vector3.ZERO, ground.ground_height, mesh_spacing)
			surface.append_from(tile, 0, Transform3D.IDENTITY)
	var material := ShaderMaterial.new()
	material.shader = FLOOR_SHADER
	material.set_shader_parameter("clean_color", Color("5c5c5c"))
	material.set_shader_parameter("paved", true)
	material.set_shader_parameter("pavement_mask", TomatinaVillageArt.make_pavement_mask(ground.floor_legs, bounds))
	material.set_shader_parameter("pavement_origin", pavement.position)
	material.set_shader_parameter("pavement_size", pavement.size)
	_floor_preview.mesh = surface.commit()
	_floor_preview.material_override = material


static func add_walls(parent: Node3D, boxes: Array[Dictionary]) -> void:
	for index in boxes.size():
		var box := boxes[index]
		var size: Vector3 = box["size"]
		var wall := TomatinaMapWall.new()
		wall.name = "Wall%03d" % index
		wall.size = size
		wall.position = box["position"] - Vector3.UP * size.y * 0.5
		parent.add_child(wall)


## 길가 조각(담장, 집, 창문, 가게 앞면, 길바닥 쓰레기)을 종류/구간 폴더로 나눠 넣는다.
static func add_street_pieces(parent: Node3D, recorded: Array) -> void:
	var folders := {}
	var counts := {}
	for entry: Array in recorded:
		var key: String = entry[0]
		var xf: Transform3D = entry[1]
		var category := _street_category(key, entry[2])
		var region := _region(xf.origin)
		var path := "%s/%s" % [category, region]
		if not folders.has(path):
			var group: Node = parent.get_node_or_null(category)
			if group == null:
				group = Node3D.new()
				group.name = category
				parent.add_child(group)
			var leaf := Node3D.new()
			leaf.name = region
			group.add_child(leaf)
			folders[path] = leaf
		var count := int(counts.get(key, 0))
		counts[key] = count + 1
		folders[path].add_child(make_piece(key, xf, "%s_%04d" % [key, count]))


static func make_piece(key: String, xf: Transform3D, piece_name: String) -> TomatinaArtPiece:
	var piece := ART_PIECE.instantiate() as TomatinaArtPiece
	piece.name = piece_name
	piece.model = key
	piece.transform = xf
	return piece


static func _street_category(key: String, tag: String) -> String:
	if tag == "arcade":
		return "Arcades"
	if key == "BoundaryWall":
		return "BoundaryWalls"
	if key in TomatinaVillageArt.HOUSES:
		return "BackHouses" if tag == "backlot" else "Houses"
	if key.begins_with("Facade"):
		return "Facades"
	if TomatinaVillageArt.STREET_ACCENTS.has(key):
		return "StreetFronts"
	return "Litter"


## 가장 가까운 도로 구간 이름.
static func _region(at: Vector3) -> String:
	var cell := TomatinaAuthoredMap.world_to_cell(at)
	var best := 0
	var best_distance := INF
	for leg in TomatinaMap.route_points().size():
		var distance := TomatinaMap.route_distance(cell, leg)
		if distance < best_distance:
			best_distance = distance
			best = leg
	return NAMED_REGIONS[best] if best < NAMED_REGIONS.size() else "Leg%d" % best



static func can_regenerate(piece: TomatinaArtPiece, zone: Node3D) -> bool:
	var category := piece.get_parent() as Node3D
	if category == null or category.get_parent() != zone or piece.owner != zone:
		return false
	if piece.has_meta(&"map_locked") or category.has_meta(&"map_locked") or zone.has_meta(&"map_locked"):
		return false
	return piece.has_meta(&"generated_path") and zone.get_path_to(piece) == piece.get_meta(&"generated_path") \
		and piece.transform.is_equal_approx(piece.get_meta(&"generated_transform")) \
		and piece.model == piece.get_meta(&"generated_model") \
		and piece.visible == piece.get_meta(&"generated_visible") and piece.get_child_count() == 0 \
		and category.transform.is_equal_approx(Transform3D.IDENTITY)
