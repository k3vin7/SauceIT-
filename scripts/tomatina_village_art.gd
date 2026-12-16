class_name TomatinaVillageArt
extends RefCounted

const KIT_PATH := "res://assets/props/Stage2_TomatinaVillage/Stage2_TomatinaVillage.glb"
const FALLEN_GUESTS := preload("res://assets/characters/Stage2_FestivalGuest/Stage2_FestivalGuest_Fallen.glb")
const TOON_SHADER := preload("res://assets/props/Stage2_TomatinaVillage/tomatina_toon.gdshader")
const PARTICLE_FIRE := preload("res://assets/props/Stage2_TomatinaVillage/tomatina_particle_fire.gdshader")
const FLAME_VOLUME := preload("res://assets/props/Stage2_TomatinaVillage/tomatina_flame_volume.gdshader")
const FESTIVAL_DECOR := preload("res://scripts/tomatina_festival_decor.gd")
const HOUSES := ["HouseCream", "HousePeach", "HouseLime", "HouseSage", "HouseBlue", "HouseHoney"]
const VICTIM_MODELS := ["FallenFront", "FallenBack", "FallenSide"]
const LEGACY_VICTIM_MODELS := {
	"FallenFront": "FallenMan_Prone_1", "FestivalVictimProne": "FallenMan_Prone_1",
	"FallenBack": "FallenWoman_Supine_1", "FestivalVictimSprawled": "FallenWoman_Supine_1",
	"FallenSide": "FallenGrandfather_Curled_1", "FestivalVictimSide": "FallenGrandfather_Curled_1",
}
const ATTACK_AFTERMATH := ["FallenFront", "FallenBack", "FallenSide", "CollapsedStall",
	"OverturnedHandcart", "CollapsedStoneWall", "BrokenFestivalBarrier", "Rubble",
	"OverturnedTomatoTruck", "WreckBody", "WreckCab", "BrokenBoards", "TornBuntingHeap"]
const CARDINAL := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const CHUNK_SIZE := 42.0
const OVERVIEW_CHUNK_SIZE := CHUNK_SIZE * 2.0
const HOUSE_CHUNK_WIDTH := 56.0
const WINDOW_STYLES := ["IronBay", "TwinLouvers", "CanvasWindow", "UrbanUpperGallery", "UrbanUpperVents", "UrbanUpperBlind"]
const MERGED_FRONTAGE_MODELS := ["UrbanArcade", "UrbanArcadePier", "UrbanUpperShutters", "UrbanUpperCasements", "GardenWindow"] + WINDOW_STYLES
const STREET_DETAILS := ["TrimStone", "MarketFront", "FestivalFront", "FacadeWindow",
	"FacadeLantern", "FacadePots", "UrbanUpperShutters", "UrbanUpperCasements"]
const OVERVIEW_STRUCTURES := ["BoundaryWall", "Church", "UrbanArcade", "UrbanArcadePier"]
const DISTANT_DETAILS := ["FestivalTrashPile", "TomatoBasketSpill", "FacadeWindow", "FacadeLantern", "FacadePots",
	"CrushedTomatoes", "BrokenBoards", "TornBuntingHeap"]
const WALL_DEPTH := 0.54
const STREET_ACCENTS := {"MarketFront": Color("b87e41"), "FestivalFront": Color("934950"), "TrimStone": Color("dcc5a0")}

# The cell is inside the street. The step points through its exterior wall.
# Arrows read from the approach to each bend, with the market marking the main street.
const PLAZA_WAYMARKS := [
	[Vector2i(31, 207), Vector2i.RIGHT, "◆  ↑"],
	[Vector2i(38, 192), Vector2i.RIGHT, "←  ◆"],
	[Vector2i(8, 165), Vector2i.UP, "광장  ↗"],
	[Vector2i(34, 129), Vector2i.LEFT, "◆  ↑"],
	[Vector2i(14, 122), Vector2i.LEFT, "광장  ↑"],
	[Vector2i(13, 93), Vector2i.UP, "◆  ↑"],
	[Vector2i(28, 66), Vector2i.UP, "◆  →"],
	[Vector2i(32, 56), Vector2i.UP, "◆  ↑"],
	[Vector2i(31, 42), Vector2i.RIGHT, "광장  ↑"],
]

var _meshes: Dictionary = {}
var fallen_models: Array[String] = []
var _batches: Dictionary = {}
var _facades: Array[Transform3D] = []
var _prop_art_parent: Node3D
var _prop_finishes := {}
var _aftermath: Array[MultiMeshInstance3D] = []
## 묶음(MultiMesh)이 아닌 습격 흔적 -- 길에 쓰러진 사람들(`TomatinaVictims`)처럼 따로 서
## 있는 노드. 인트로의 "습격 전" 장면에서 묶음과 함께 숨긴다.
var aftermath_nodes: Array[Node3D] = []
var _intact_stalls: Array[Node3D] = []
var _stained_materials: Array[ShaderMaterial] = []
# Preserve original poses until the paint pass. RenderingServer readback can
# return identity transforms on a headless host.
const DETAIL_PAINT := ["BoundaryWall", "RefugeShower", "ShopShutter", "ShopCafe", "ShopBakery", "ShopProduce",
	"FacadeWindow", "FacadeLantern", "FacadePots", "TrimStone",
	"MarketFront", "FestivalFront", "Church", "FestivalTrashPile", "BrokenBoards",
	"TornBuntingHeap", "TomatoBasketSpill", "CrushedTomatoes"]
var paint_batches: Dictionary[MultiMeshInstance3D, Array] = {}
var _film_arcade_finish: ShaderMaterial
static var _merged_victim_meshes: Dictionary[String, Mesh] = {}


static func configure_pavement(floor_body: FloorContamination) -> void:
	var bounds := TomatinaMap.bounds()
	floor_body.pavement_mask = make_pavement_mask(TomatinaMap.floor_cells(), bounds)
	floor_body.pavement_bounds = pavement_bounds(bounds)


static func make_pavement_mask(cells: Dictionary, bounds: Rect2i) -> ImageTexture:
	var mask := Image.create_empty(bounds.size.x, bounds.size.y, false, Image.FORMAT_R8)
	for cell: Vector2i in cells:
		var pixel := cell - bounds.position
		mask.set_pixel(pixel.x, pixel.y, Color.WHITE)
	return ImageTexture.create_from_image(mask)


static func pavement_bounds(bounds: Rect2i) -> Rect2:
	var corner := StreetMap.cell_corner(bounds.position)
	return Rect2(Vector2(corner.x, corner.z), Vector2(bounds.size) * StreetMap.CELL)


## Returns the root so the world can register the plaques' sauce boxes.
static func build_plaza_waymarks(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "PlazaWaymarks"
	parent.add_child(root)
	var rim := BoxMesh.new()
	rim.size = Vector3(1.48, 0.51, 0.11)
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color("c3a77b")
	frame.roughness = 0.92
	rim.material = frame
	var tile := BoxMesh.new()
	tile.size = Vector3(1.38, 0.42, 0.036)
	var glaze := StandardMaterial3D.new()
	glaze.albedo_color = Color("3f6168")
	glaze.roughness = 0.78
	tile.material = glaze

	for entry in PLAZA_WAYMARKS:
		var step: Vector2i = entry[1]
		var facing := Vector3(-step.x, 0.0, -step.y)
		var curb := Vector2(entry[0]) + Vector2.ONE * 0.5 + Vector2(step) * 0.5
		var plaque := MeshInstance3D.new()
		plaque.mesh = rim
		plaque.position = TomatinaMap.at_cell(curb) + Vector3.UP * 2.24 + facing * 0.058
		plaque.rotation.y = atan2(facing.x, facing.z)
		root.add_child(plaque)

		var face := MeshInstance3D.new()
		face.mesh = tile
		face.position.z = 0.063
		plaque.add_child(face)
		# The plaque stands proud of the wall; without its own box the sauce
		# lands on the wall behind it and is hidden.
		var stain := ContaminableObject.new()
		stain.name = "WaymarkSauce"
		stain.size = Vector3(1.48, 0.51, 0.136)
		stain.position.z = 0.013
		stain.paint_only = true
		stain.lazy_paint = true
		stain.collision_layer = 2
		stain.collision_mask = 0
		plaque.add_child(stain)

		var lettering := Label3D.new()
		lettering.text = entry[2]
		lettering.position.z = 0.085
		lettering.pixel_size = 0.007
		lettering.font_size = 42
		lettering.outline_size = 0
		lettering.modulate = Color("e7d7b1")
		plaque.add_child(lettering)
	return root


static func build_route_landmarks(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "TomatinaRouteLandmarks"
	parent.add_child(root)
	var cable_material := StandardMaterial3D.new()
	cable_material.albedo_color = Color("4d3c2c")
	var floor := TomatinaMap.floor_cells()
	var signs := [
		[Vector2(12.0, 165.7), Vector2(0.93, -0.37), "토마토 시장", Color("a6542c"), 6.0, 5.4],
		[Vector2(24.0, 122.5), Vector2.LEFT, "시장 피난처", Color("276c77"), 5.1, 4.9],
		[Vector2(34.7, 66.1), Vector2.RIGHT, "축제 본부", Color("753855"), 6.0, 5.4],
		[Vector2(30.0, 38.5), Vector2.UP, "교회 광장", Color("765839"), 5.6, 5.4],
		[Vector2(30.0, 22.5), Vector2.UP, "소방차 진입구", Color("903932"), 5.5, 5.0],
	]
	for entry in signs:
		var cell: Vector2 = entry[0]
		var forward: Vector2 = entry[1]
		var width: float = entry[4]
		var panel := MeshInstance3D.new()
		var cloth := BoxMesh.new()
		cloth.size = Vector3(width, 1.1, 0.045)
		var material := StandardMaterial3D.new()
		material.albedo_color = entry[3]
		material.roughness = 0.95
		cloth.material = material
		panel.mesh = cloth
		panel.position = TomatinaMap.at_cell(cell) + Vector3.UP * float(entry[5])
		panel.rotation.y = atan2(-forward.x, -forward.y)
		root.add_child(panel)
		var title := Label3D.new()
		title.text = entry[2]
		title.font_size = 92
		title.pixel_size = 0.008
		title.outline_size = 0
		title.modulate = Color("fff5d3")
		title.position.z = 0.03
		panel.add_child(title)
		for side: float in [-1.0, 1.0]:
			var start := Vector3(side * width * 0.5, 0.5, 0.0)
			var across := panel.basis.x * side
			var reach := ceili(width * 0.5) + 1
			while reach < 32 and floor.has(StreetMap.cell_at(panel.position + across * reach)):
				reach += 1
			var anchor := panel.position + across * reach
			var end := Vector3(side * reach, TomatinaMap.ground_height(anchor) + 5.6 - panel.position.y, 0.0)
			var support := MeshInstance3D.new()
			var cable := BoxMesh.new()
			cable.size = Vector3(0.045, 0.045, start.distance_to(end))
			cable.material = cable_material
			support.mesh = cable
			support.transform = Transform3D(Basis.looking_at(end - start), (start + end) * 0.5)
			panel.add_child(support)
		if cell == Vector2(12.0, 165.7):
			var stripes := [Color("aa4933"), Color("e5cb91")]
			for index in 8:
				var awning := MeshInstance3D.new()
				var strip := BoxMesh.new()
				strip.size = Vector3(width / 8.0, 0.08, 3.9)
				var canvas := StandardMaterial3D.new()
				canvas.albedo_color = stripes[index % stripes.size()]
				canvas.roughness = 0.95
				strip.material = canvas
				awning.mesh = strip
				awning.position = Vector3(width * ((float(index) + 0.5) / 8.0 - 0.5), 0.54, -1.91)
				awning.rotation.x = -0.07
				panel.add_child(awning)


## The kit's mesh for a model name, or null.
func kit_mesh(model: String) -> Mesh:
	return _meshes.get(model) as Mesh


func load_kit() -> bool:
	var kit := load(KIT_PATH) as PackedScene
	if kit == null:
		return false
	var scene := kit.instantiate()
	for model in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[model.name] = model.mesh
	scene.free()
	var fallen := FALLEN_GUESTS.instantiate()
	for model in fallen.find_children("*", "MeshInstance3D", true, false):
		_meshes[model.name] = model.mesh
		fallen_models.append(String(model.name))
	fallen.free()
	fallen_models.sort()
	# Three legacy markers remain authored in the level. Their decoration
	# lookups use these aliases; searchable bodies choose from the whole cast.
	for legacy: String in LEGACY_VICTIM_MODELS:
		_meshes[legacy] = _meshes.get(LEGACY_VICTIM_MODELS[legacy])
	_meshes["BoundaryWall"] = _boundary_mesh()
	_meshes["UrbanArcade"] = _arcade_mesh()
	_meshes["UrbanArcadePier"] = _arcade_pier_mesh()
	_meshes["UrbanUpperShutters"] = _upper_storey_mesh(Color("536b6c"))
	_meshes["UrbanUpperCasements"] = _upper_storey_mesh(Color("825747"))
	# Leave the arcade and quay windows at their authored heights. The flower
	# boxes on plain street bays otherwise intersect the first balcony floor.
	_meshes["GardenWindow"] = _frontage_copy("FacadeWindow", Transform3D(Basis.IDENTITY, Vector3.DOWN * 1.83))
	# These two houses have additional projecting rails behind the curb wall.
	# Recess their facade without moving any anchor, roof height or spawn.
	for house in ["HouseHoney", "HouseLime"]:
		_meshes[house] = _frontage_copy(house, Transform3D(Basis.IDENTITY, Vector3.FORWARD * .24))
	for style: String in WINDOW_STYLES:
		_meshes[style] = _street_window(style)
	for name in STREET_ACCENTS:
		_meshes[name] = BoxMesh.new()
	return _meshes.has("HouseCream")


func _frontage_copy(key: String, offset: Transform3D) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(_meshes[key], 0, offset)
	return surface.commit()


func build(parent: Node3D, debris: Array[Dictionary], parked_trucks: Array[Dictionary],
		fire_truck: Dictionary, prop_art := {}) -> void:
	record_tag = "street"
	_build_frontages()
	record_tag = "arcade"
	add_arcades()
	FESTIVAL_DECOR.build(parent, _facades)
	var ember_mesh := _make_ember_mesh()
	var ember_process := _make_ember_process()
	for index in debris.size():
		var box := debris[index]
		record_tag = "debris:%d" % index
		_prop_art_parent = prop_art.get(box)
		_capture_prop(box)
		_add_debris(box)
		_capture = null
		_prop_art_parent = null
		if box["name"] == "RefugeBrazier":
			var centre: Vector3 = box["position"]
			_add_fire(parent, Vector3(centre.x, TomatinaMap.ground_height(centre) + 0.38, centre.z),
				Vector3(1.24, 1.63, 1.21), ember_mesh, ember_process)
	for index in parked_trucks.size():
		record_tag = "parked:%d" % index
		_prop_art_parent = prop_art.get(parked_trucks[index])
		_capture_prop(parked_trucks[index])
		_add_debris(parked_trucks[index])
		_capture = null
		_prop_art_parent = null
	for index in TomatinaMap.safe_rooms().size():
		record_tag = "room:%d" % index
		_place("RefugeShower", TomatinaMap.refuge_shower_at(index))
	record_tag = "landmark"
	_place("Church", TomatinaMap.at_cell(Vector2(36.5, 20.6)), Vector3.BACK, Vector3(17, 24, 9))
	if not recording:
		emit_batches(parent)


## Per prop box, the [model, world transform] of each art piece drawn for it,
## so the world can lay the prop's stain on the art itself.
var prop_placements := {}
var _capture = null


func _capture_prop(box: Dictionary) -> void:
	_capture = []
	prop_placements[box] = _capture


## 노드 맵 굽기용: 켜 두면 `_place`가 놓는 조각마다 [모델, 변환, record_tag]를 남긴다.
var recording := false
var record_tag := ""
var recorded: Array = []


func add_arcades() -> void:
	for front in TomatinaMap.arcade_fronts():
		add_placement("UrbanArcade", front)
		add_placement("UrbanArcadePier", front)
		_place("FacadeWindow", front * Vector3(0.0, TomatinaMap.ARCADE_DECK_TOP + 0.09, 0.33), front.basis.z,
			Vector3(1.55, 2.25, 0.18))


## 노드 맵의 아트 조각 하나를 묶음에 넣는다(`emit_batches` 전에).
# Small verge scenes use the same sector batches and culling as the baked street.
# Keep the middle, doors, steep ledges and the authored prop footprints clear.
func dress_festival_route() -> int:
	var floor_cells := TomatinaMap.floor_cells()
	var solids := TomatinaMap.blocked_cells()
	var count := 0
	var accents := ["TornBuntingHeap", "TomatoBasketSpill", "BrokenBoards", "CrushedTomatoes"]
	for leg in mini(TomatinaMap.route_points().size(), accents.size()):
		var key: String = accents[leg]
		if kit_mesh(key) == null or kit_mesh("CrushedTomatoes") == null:
			continue
		for step in [0.18, 0.41, 0.67, 0.84]:
			var pose := TomatinaMap._route_pose(leg, step)
			var centre := TomatinaMap.at_cell(pose[0])
			var along := Vector3(pose[1].x, 0, pose[1].y)
			var side := Vector3(along.z, 0, -along.x) * (1.0 if count % 2 == 0 else -1.0)
			for reach in [5.5, 4.4, 3.3, 2.45]:
				var at := centre + side * float(reach)
				at.y = TomatinaMap.ground_height(at)
				var ok := true
				for delta: Vector3 in [Vector3.ZERO, along, -along, side * 0.65, -side * 0.65]:
					var cell := StreetMap.cell_at(at + delta)
					if not floor_cells.has(cell) or solids.has(cell) or TomatinaMap.safe_room_at(cell) >= 0 or absf(TomatinaMap.ground_height(at + delta) - at.y) > 0.18:
						ok = false
						break
				if not ok:
					continue
				for piece in [key, "CrushedTomatoes"]:
					var size := kit_mesh(piece).get_aabb().size
					var width := 1.26 if piece == key else 0.73
					add_placement(piece, placement_transform(piece, at, along, size * (width / maxf(0.01, size.x))))
					at += along * 0.88 - side * 0.38
					at.y = TomatinaMap.ground_height(at)
					along = -along
				count += 1
				break
	return count


# Sample just inside the curb. Upper storeys sit exactly on the cell boundary.
# The shelter already has its own plaster, service signs and working doors.
static func frontage_model(key: String, placement: Transform3D) -> String:
	if key not in STREET_DETAILS:
		return key
	var facing := placement.basis.z.normalized()
	var cell := StreetMap.cell_at(placement.origin + facing * 0.4)
	if TomatinaMap.safe_room_at(cell) >= 0:
		return ""
	if key == "FacadeWindow" and placement.basis.get_scale().is_equal_approx(Vector3.ONE):
		return "GardenWindow"
	# Use the same street address for a panel, its stone surround and lintel.
	var address := Vector4i(cell.x, cell.y, roundi(facing.x), roundi(facing.z))
	if key.begins_with("UrbanUpper"):
		# Adjacent houses alternate between open and shuttered windows.
		# Vary the phase from street to street so corners don't line up.
		var across := cell.x if address.w != 0 else cell.y
		var street := cell.y if address.w != 0 else cell.x
		var variation := posmod(hash(address), 3)
		if posmod(across + hash(street), 2) == 0:
			return ["UrbanUpperGallery", "UrbanUpperShutters", "UrbanUpperCasements"][variation]
		return "UrbanUpperVents" if variation == 0 else "UrbanUpperBlind"
	if key not in STREET_ACCENTS:
		return key
	var bay := posmod(hash(Vector4i(address.y, address.x, address.w, address.z)), 12)
	if bay < 4:
		if key == "TrimStone" or placement.basis.y.length() < 1.8:
			return key
		return ["ShopShutter", "ShopCafe", "ShopBakery", "ShopProduce"][bay]
	# Residential windows have their own sills; no floor-length door surround.
	if key == "TrimStone" or placement.basis.y.length() < 1.8:
		return ""
	return ["IronBay", "TwinLouvers", "CanvasWindow"][bay % 3]


func add_placement(key: String, placement: Transform3D) -> void:
	if not _meshes.has(key):
		return
	if _capture != null:
		_capture.append([key, placement])
	if _prop_art_parent != null:
		add_prop_placement(_prop_art_parent, key, placement)
		return
	key = frontage_model(key, placement)
	if key.is_empty():
		return
	var chunk_width := HOUSE_CHUNK_WIDTH if key in HOUSES else CHUNK_SIZE
	var chunk := Vector2i(floori(placement.origin.x / chunk_width), floori(placement.origin.z / CHUNK_SIZE))
	if not _batches.has(key):
		_batches[key] = {}
	if not _batches[key].has(chunk):
		_batches[key][chunk] = []
	_batches[key][chunk].push_back(placement)
	if recording:
		recorded.push_back([key, placement, record_tag])


func add_prop_placement(parent: Node3D, key: String, placement: Transform3D) -> void:
	if not _meshes.has(key):
		return
	var model := MeshInstance3D.new()
	model.mesh = _meshes[key]
	model.material_override = finish_for(key, _prop_finishes)
	parent.add_child(model)
	model.global_transform = placement
	if key in ATTACK_AFTERMATH:
		aftermath_nodes.append(model)


## 모아 둔 조각을 모델·구역별 MultiMesh로 `parent` 아래 "TomatinaVillageArt"에 만든다.
func emit_batches(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "TomatinaVillageArt"
	parent.add_child(root)
	var split_sectors := bool(parent.get("stream_tomatina_sectors")) and bool(parent.get("staged_loading"))
	var finishes := {}
	var overview := Node3D.new() if split_sectors else null
	if overview != null:
		overview.name = "TomatinaOverview"
		root.add_child(overview)
	var overview_surfaces := {}
	var frontage_sectors: Dictionary[Vector2i, int] = {}
	var frontage_surfaces := _frontage_surfaces()
	for name: String in _batches:
		var finish := finish_for(name, finishes)
		for chunk: Vector2i in _batches[name]:
			var transforms: Array = _batches[name][chunk]
			var sector := _batch_sector(transforms) if split_sectors else -1
			if sector >= 0 and (name in HOUSES or name in OVERVIEW_STRUCTURES):
				_bake_overview_batch(overview_surfaces, sector, finish, _meshes[name], transforms)
			if name in MERGED_FRONTAGE_MODELS and frontage_surfaces.has(chunk):
				var previous := frontage_sectors.get(chunk, sector) as int
				frontage_sectors[chunk] = sector if previous == sector else -1
				var surface := frontage_surfaces[chunk]
				var origin := Vector3(chunk.x * CHUNK_SIZE, 0.0, chunk.y * CHUNK_SIZE)
				for placement: Transform3D in transforms:
					placement.origin -= origin
					surface.append_from(_meshes[name], 0, placement)
				continue
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = _meshes[name]
			multimesh.instance_count = transforms.size()
			for index in transforms.size():
				multimesh.set_instance_transform(index, transforms[index])
			var batch := MultiMeshInstance3D.new()
			batch.name = "%s_%d_%d" % [name, chunk.x, chunk.y]
			batch.multimesh = multimesh
			if DisplayServer.get_name() == "headless":
				batch.set_meta(&"authored_poses", transforms)
			if name in DETAIL_PAINT or name in MERGED_FRONTAGE_MODELS or name in HOUSES:
				paint_batches[batch] = transforms
			batch.material_override = finish
			if split_sectors:
				batch.set_meta(&"tomatina_sector", sector)
			if name in NO_SHADOW:
				batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if name in DISTANT_DETAILS:
				batch.visibility_range_end = 70.0
				batch.visibility_range_end_margin = 8.0
			root.add_child(batch)
			if name in ATTACK_AFTERMATH:
				_aftermath.append(batch)
	for chunk in frontage_surfaces:
		var surface := frontage_surfaces[chunk]
		surface.index()
		var batch := MeshInstance3D.new()
		batch.name = "StreetFrontage_%d_%d" % [chunk.x, chunk.y]
		batch.position = Vector3(chunk.x * CHUNK_SIZE, 0.0, chunk.y * CHUNK_SIZE)
		batch.mesh = surface.commit()
		batch.material_override = finish_for(MERGED_FRONTAGE_MODELS[0], finishes)
		if split_sectors:
			batch.set_meta(&"tomatina_sector", frontage_sectors[chunk])
		root.add_child(batch)
	if overview != null:
		_emit_overview(overview, overview_surfaces)
	_add_village_occluder(parent)
	# 습격 전/후를 바꿔 칠하는 벽 재질(집·교회, 길가 담장).
	_stained_materials.clear()
	for key in ["stained", "street"]:
		if finishes.get(key) is ShaderMaterial:
			_stained_materials.append(finishes[key])
	_batches.clear()
	_facades.clear()


## Bake structural meshes by material and spatial chunk, excluding small fixtures.
func _bake_overview_batch(surfaces: Dictionary, sector: int, finish: Material, mesh: Mesh,
		transforms: Array) -> void:
	for placement: Transform3D in transforms:
		var at := placement.origin
		var key := Vector3i(floori(at.x / OVERVIEW_CHUNK_SIZE), sector, floori(at.z / OVERVIEW_CHUNK_SIZE))
		var materials: Dictionary = surfaces.get_or_add(key, {})
		if not materials.has(finish):
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface.set_material(finish)
			materials[finish] = surface
		placement.origin -= Vector3(key.x * OVERVIEW_CHUNK_SIZE, 0.0, key.z * OVERVIEW_CHUNK_SIZE)
		materials[finish].append_from(mesh, 0, placement)


func _emit_overview(root: Node3D, surfaces: Dictionary) -> void:
	for key: Vector3i in surfaces:
		var sector := root.get_node_or_null("Sector%d" % key.y) as Node3D
		if sector == null:
			sector = Node3D.new()
			sector.name = "Sector%d" % key.y
			root.add_child(sector)
		for surface: SurfaceTool in surfaces[key].values():
			surface.index()
			var piece := MeshInstance3D.new()
			piece.mesh = surface.commit()
			piece.position = Vector3(key.x * OVERVIEW_CHUNK_SIZE, 0.0, key.z * OVERVIEW_CHUNK_SIZE)
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sector.add_child(piece)


func _batch_sector(transforms: Array) -> int:
	var origin: Vector3 = transforms[0].origin
	var sector := TomatinaMap.sector_at(origin)
	for placement: Transform3D in transforms:
		var at := placement.origin
		if TomatinaMap.safe_room_at(StreetMap.cell_at(at)) >= 0 or TomatinaMap.sector_at(at) != sector:
			return -1
	return sector


func _frontage_surfaces() -> Dictionary[Vector2i, SurfaceTool]:
	var surfaces: Dictionary[Vector2i, SurfaceTool] = {}
	var counts: Dictionary[Vector2i, int] = {}
	# The Press King entrance removes individual frontage pieces west of the plaza.
	var breach_area := TomatinaMap.plaza_rect().grow(2.0 * StreetMap.CELL)
	for name: String in MERGED_FRONTAGE_MODELS:
		for chunk: Vector2i in _batches.get(name, {}):
			var bounds := Rect2(Vector2(chunk) * CHUNK_SIZE, Vector2.ONE * CHUNK_SIZE)
			if not bounds.intersects(breach_area):
				counts[chunk] = counts.get(chunk, 0) + 1
	for chunk in counts:
		if counts[chunk] >= 2:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surfaces[chunk] = surface
	return surfaces


func _add_village_occluder(parent: Node3D) -> void:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	# Keep the proxy inside each solid panel. The houses have solid cores
	# behind their modeled trim, but roofs, arcade openings and props are omitted.
	for model: String in ["BoundaryWall"] + HOUSES:
		var chunks: Dictionary = _batches.get(model, {})
		if chunks.is_empty():
			continue
		var bounds: AABB = _meshes[model].get_aabb()
		var centre := bounds.get_center()
		var half_width := bounds.size.x * (0.48 if model == "BoundaryWall" else 0.32)
		var low := bounds.position.y + bounds.size.y * 0.03
		var high := bounds.position.y + bounds.size.y * (0.94 if model == "BoundaryWall" else 0.57)
		var left := centre.x - half_width
		var right := centre.x + half_width
		var corners := [Vector3(left, low, centre.z), Vector3(right, low, centre.z),
			Vector3(right, high, centre.z), Vector3(left, high, centre.z)]
		for placements: Array in chunks.values():
			for placement: Transform3D in placements:
				var start := vertices.size()
				for corner: Vector3 in corners:
					vertices.append(placement * corner)
				for offset in [0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2]:
					indices.append(start + offset)
	if vertices.is_empty():
		return
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(vertices, indices)
	var occluder := OccluderInstance3D.new()
	occluder.name = "TomatinaVillageOccluder"
	occluder.occluder = shape
	parent.add_child(occluder)



func set_before_attack(enabled: bool) -> void:
	for stall in _intact_stalls:
		stall.visible = enabled
	for batch in _aftermath:
		batch.visible = not enabled
	for node in aftermath_nodes:
		if is_instance_valid(node):
			node.visible = not enabled
	for material in _stained_materials:
		material.set_shader_parameter("festival_before_attack", enabled)


func film_prop(key: String, parent: Node3D, at: Vector3, size: Vector3,
		yaw := 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = key
	instance.mesh = _meshes[key]
	var bounds := instance.mesh.get_aabb()
	var dimensions := size / bounds.size
	var basis := Basis(Vector3.UP, yaw).scaled_local(dimensions)
	var base := bounds.get_center()
	base.y = bounds.position.y
	instance.transform = Transform3D(basis, at - basis * base)
	var material := ShaderMaterial.new()
	material.shader = TOON_SHADER
	instance.material_override = material
	parent.add_child(instance)
	return instance


func film_arcade(parent: Node3D, frontage: Transform3D) -> void:
	if _film_arcade_finish == null:
		_film_arcade_finish = ShaderMaterial.new()
		_film_arcade_finish.shader = TOON_SHADER
	for key in ["UrbanArcade", "UrbanArcadePier"]:
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = _meshes[key]
		instance.material_override = _film_arcade_finish
		instance.transform = frontage
		parent.add_child(instance)


const NO_SHADOW := ["BrokenBoards", "FestivalTrashPile", "CrushedTomatoes", "TomatoBasketSpill",
	"TornBuntingHeap", "FacadeWindow", "FacadeLantern", "FacadePots"]


## 모델 이름에 맞는 재질. 같은 `cache`를 쓰는 조각끼리 재질을 나눈다.
static func finish_for(name: String, cache: Dictionary) -> Material:
	var key := "toon"
	if STREET_ACCENTS.has(name):
		key = name
	elif name == "BoundaryWall":
		key = "street"
	elif name == "Church" or name in HOUSES:
		key = "stained"
	if cache.has(key):
		return cache[key]
	var finish: Material
	if STREET_ACCENTS.has(name):
		var accent := StandardMaterial3D.new()
		accent.albedo_color = STREET_ACCENTS[name].darkened(0.36)
		accent.roughness = 0.82
		finish = accent
	else:
		var toon := ShaderMaterial.new()
		toon.shader = TOON_SHADER
		if key != "toon":
			toon.set_shader_parameter("tomato_wall", true)
		if key == "street":
			toon.set_shader_parameter("boundary_wall", true)
		finish = toon
	cache[key] = finish
	return finish


## The curb is also the face of the collision. The visual panel sits just
## behind it so that the paint projected onto the collider has room to draw.
func _build_frontages() -> void:
	var floor := TomatinaMap.floor_cells()
	var blocked := TomatinaMap.blocked_cells()
	var street_profile := TomatinaMap.street_profile_enabled()
	var arcade_edges := {}
	if street_profile:
		for entry in TomatinaMap.ARCADES:
			arcade_edges[Vector4i(entry[0].x, entry[0].y, entry[1].x, entry[1].y)] = true
	for cell: Vector2i in floor:
		var open := not blocked.has(cell)
		var patch := posmod((cell.x * 73) ^ (cell.y * 157), 83)
		var at_entrance := TomatinaMap.FESTIVAL_ENTRANCE.has_point(cell)
		if open and patch < 9 and TomatinaMap.safe_room_at(cell) < 0 and not at_entrance:
			var at := TomatinaMap.at_cell(Vector2(cell) + Vector2(0.38, 0.62))
			_place_litter(at, cell, patch < 2, 1.38, floor)
		for step: Vector2i in CARDINAL:
			if floor.has(cell + step):
				continue
			var tangent := Vector2i(-step.y, step.x)
			var facing := Vector3(-step.x, 0.0, -step.y)
			var curb := Vector2(cell) + Vector2(0.5, 0.5) + Vector2(step) * 0.5
			var base := TomatinaMap.at_cell(curb)
			var wall_base := base - facing * (WALL_DEPTH * 0.5 + 0.016)
			var half_panel := Vector2(tangent) * 0.5
			wall_base.y = minf(base.y, minf(TomatinaMap.at_cell(curb - half_panel).y,
				TomatinaMap.at_cell(curb + half_panel).y)) - 0.25
			_place("BoundaryWall", wall_base, facing,
				Vector3(StreetMap.CELL + 0.06, TomatinaMap.BOUNDARY_HEIGHT + base.y - wall_base.y, WALL_DEPTH))
			var scatter := posmod(cell.x * 31 + cell.y * 47 + step.x * 13 + step.y * 7, 19)
			var edge_key := Vector4i(cell.x, cell.y, step.x, step.y)
			if street_profile and not at_entrance and scatter < 15 and not arcade_edges.has(edge_key):
				var panel := "UrbanUpperShutters" if scatter < 8 else "UrbanUpperCasements"
				add_placement(panel, Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.z)), base))
			var detail_base := base
			if cell.y >= 190 and TomatinaMap.safe_room_at(cell) >= 0:
				# Refuge plaster is centred on the curb, unlike the set-back street wall.
				detail_base += facing * (preload("res://scripts/tomatina_refuge.gd").WALL_DEPTH * 0.5)
			if scatter < 6:
				_place_street_front(detail_base, facing, cell)
			elif scatter < 15:
				_place_facade_detail(detail_base, facing, scatter)
			if scatter < 5 and open and not at_entrance:
				var at := base + facing * (0.82 + float(scatter) * 0.68)
				at += Vector3(tangent.x, 0.0, tangent.y) * 0.44
				_place_litter(at, cell, scatter == 2, 1.50 + float(scatter) * 0.29, floor)
			var house := house_behind(floor, cell, step)
			if house.is_empty():
				continue
			var behind: Vector3 = house["behind"]
			var house_size: Vector3 = house["size"]
			_place(HOUSES[int(house["variant"])], behind, facing, house_size)
			var anchor := behind + facing * (house_size.z * 0.46 + 0.07) + Vector3.UP * (house_size.y * 0.84)
			_facades.push_back(Transform3D(Basis.looking_at(-facing), anchor))

	_build_backlots(floor)


## The house standing behind one curb edge -- `cell` is the street cell, `step`
## the way out of the street -- or `{}` where that edge has none. One rule for
## the model placed there and for whatever jumps off its roof
## (`TomatinaSpawner`): "behind" is the middle of its footprint on the ground,
## "size" its width, height and depth, "facing" the way its front looks.
static func house_behind(floor: Dictionary, cell: Vector2i, step: Vector2i) -> Dictionary:
	var tangent := Vector2i(-step.y, step.x)
	var facing := Vector3(-step.x, 0.0, -step.y)
	var base := TomatinaMap.at_cell(Vector2(cell) + Vector2(0.5, 0.5) + Vector2(step) * 0.5)
	var outside := cell + step
	var across := cell.x if step.y != 0 else cell.y
	var paired := floor.has(cell + tangent) and not floor.has(outside + tangent)
	var previous_edge := floor.has(cell - tangent) and not floor.has(outside - tangent)
	if paired and posmod(across, 2) != 0:
		return {}
	if not paired and (previous_edge or posmod(cell.x * 37 + cell.y * 19, 3) == 0):
		return {}
	# Leave a clear backdrop for the extraction bay and the bell tower.
	if outside.y < 22 and outside.x >= 25 and outside.x <= 39:
		return {}
	var depth := 7.8
	if floor.has(outside + step) or floor.has(outside + step + tangent):
		depth = StreetMap.CELL * 0.45
	var shift := StreetMap.CELL * 0.5 if paired else 0.0
	var behind := base + Vector3(tangent.x, 0.0, tangent.y) * shift
	behind -= facing * (depth * 0.5 + 0.18)
	var height := 8.7 + 0.9 * float(posmod(cell.x * 17 + cell.y * 31, 6))
	if cell.y > 120 and cell.y < 185:
		height += 1.35
	elif cell.y < 48:
		height -= 0.85
	var width := StreetMap.CELL * (1.92 if paired else 0.94)
	return {"behind": behind, "facing": facing, "size": Vector3(width, height, depth),
		"variant": posmod(cell.x * 71 + cell.y * 29, HOUSES.size())}


func _place_facade_detail(base: Vector3, facing: Vector3, scatter: int) -> void:
	var front := base + facing * 0.23
	var along := facing.cross(Vector3.UP)
	if scatter < 9:
		_place("FacadeWindow", front + Vector3.UP * 3.45, facing)
	elif scatter < 12:
		_place("FacadeLantern", front + along * 1.25 + Vector3.UP * 2.65, facing)
	else:
		_place("FacadePots", front + along * 1.25 + Vector3.UP * 0.04, facing)


func _place_street_front(base: Vector3, facing: Vector3, cell: Vector2i) -> void:
	if cell.y >= 190:
		# Set the sill above the stone course and keep the window back against the wall.
		var frame := Basis(Vector3.UP, atan2(facing.x, facing.z)).scaled(Vector3.ONE * 1.2)
		add_placement("FacadeWindow", Transform3D(frame, base + Vector3.UP * 1.55))
		return
	var key := "MarketFront" if cell.y >= 120 else "FestivalFront"
	var front := base + facing * 0.10
	_place("TrimStone", front, facing, Vector3(2.65, 3.12, 0.22))
	_place(key, front + facing * 0.15 + Vector3.UP * 0.16, facing, Vector3(2.25, 2.72, 0.16))
	_place(key, front + Vector3.UP * 3.07, facing, Vector3(3.1, 0.22, 0.20))


static func shade_kit(root: Node3D) -> void:
	var finish := finish_for("toon", {})
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = finish


func _boundary_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var panel := BoxMesh.new()
	panel.size = Vector3(0.996, 0.96, 0.88)
	var coping := BoxMesh.new()
	coping.size = Vector3(1.0, 0.04, 1.0)
	for box: BoxMesh in [panel, coping]:
		var arrays := box.surface_get_arrays(0)
		var base := Vector3.UP * (0.48 if box == panel else 0.98)
		var tint := Color("b8a18a") if box == panel else Color("d5bb97")
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			surface.set_color(tint)
			surface.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
			surface.add_vertex(arrays[Mesh.ARRAY_VERTEX][index] + base)
	surface.index()
	return surface.commit()


func _arcade_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := StreetMap.CELL + 0.035
	var clearance := TomatinaMap.ARCADE_CLEARANCE
	var top := TomatinaMap.ARCADE_DECK_TOP
	var depth := TomatinaMap.ARCADE_DEPTH
	var stone := Color("c1a487")
	var trim := Color("dfc3a2")
	var iron := Color("394044")
	_append_box(surface, Vector3(0, (clearance + top) * 0.5, depth * 0.5),
		Vector3(width, top - clearance, depth + 0.08), stone)
	_append_box(surface, Vector3(0, top - 0.08, depth - 0.03), Vector3(width, 0.14, 0.25), trim)
	_append_box(surface, Vector3(0, clearance + 0.04, depth - 0.08), Vector3(width, 0.11, 0.30), trim)
	for level in [0.16, 0.91]:
		_append_box(surface, Vector3(0, top + level, depth - 0.13), Vector3(width, 0.06, 0.095), iron)
		for side in [-1.0, 1.0]:
			_append_box(surface, Vector3(side * (width - 0.10) * 0.5, top + level, depth * 0.5),
				Vector3(0.075, 0.06, depth - 0.14), iron)
	for index in 13:
		var x := lerpf(-width * 0.47, width * 0.47, float(index) / 12.0)
		_append_box(surface, Vector3(x, top + 0.50, depth - 0.13), Vector3(0.048, 0.82, 0.052), iron)
	for x in [-1.62, 0.0, 1.62]:
		_append_box(surface, Vector3(x, clearance - 0.066, depth * 0.48), Vector3(0.18, 0.15, depth), stone.darkened(0.18))
	surface.index()
	return surface.commit()


func _arcade_pier_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector3(TomatinaMap.ARCADE_PIER_X, 0.0, TomatinaMap.ARCADE_PIER_Z)
	var rise := TomatinaMap.ARCADE_CLEARANCE
	var stone := Color("b39980")
	_append_box(surface, centre + Vector3.UP * (rise * 0.5 - 0.20), Vector3(0.62, rise + 0.4, 0.62), stone)
	for side in [-1, 1]:
		_append_box(surface, centre + Vector3(side * 0.36, rise - 0.37, 0), Vector3(0.31, 0.23, 0.67), stone)
		_append_box(surface, centre + Vector3(side * 0.48, rise - 0.15, 0), Vector3(0.54, 0.24, 0.68), stone)
	for level in [0.08, 0.37, rise - 0.18]:
		_append_box(surface, centre + Vector3.UP * level, Vector3(0.81, 0.18, 0.81), stone.lightened(0.14))
	surface.index()
	return surface.commit()


## Build in metres. The saved shop markers scale a unit cube about its centre,
## while upper-floor markers already use metres from the foot of the wall.
func _street_window(style: String) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var upstairs := style.begins_with("UrbanUpper")
	var gallery := style == "UrbanUpperGallery"
	var vents := style == "UrbanUpperVents"
	var slats := style in ["TwinLouvers", "UrbanUpperBlind"]
	var twin := style == "TwinLouvers" or vents
	var stone := Color("e2c8a1")
	var wood := Color("623f2c")
	var iron := Color("202631")
	var green := Color("225855") if not upstairs else Color("8b4226")
	var width := .78 if twin else (2.48 if gallery else 1.85)
	var height := .66 if vents else (1.84 if gallery else 1.28)
	var sill := (5.05 if vents else 4.24) if upstairs else (1.72 if twin else 1.46)
	var centres := [-.93, .93] if twin else [0.0]
	for x: float in centres:
		var centre := Vector3(x, sill + height * .5, 0)
		_append_box(surface, centre, Vector3(width + .24, height + .22, .17), stone)
		_append_box(surface, centre + Vector3.BACK * .09, Vector3(width, height, .08), wood)
		_append_box(surface, centre + Vector3.BACK * .14, Vector3(width - .12, height - .12, .04), Color("182634"))
		_append_box(surface, Vector3(x, sill - .07, .12), Vector3(width + .42, .14, .4), stone.lightened(.15))
		if slats or vents:
			var rows := 4 if vents else 8
			for i in rows:
				var y := sill + .08 + (height - .16) * (i + .5) / rows
				_append_box(surface, Vector3(x, y, .18), Vector3(width - .12, (height - .16) / rows * .78, .08), green)
			if not twin:
				_append_box(surface, centre + Vector3.BACK * .22, Vector3(.085, height, .08), wood)
		else:
			for mullion in [-1, 0, 1]:
				_append_box(surface, centre + Vector3(mullion * width * .24, 0, .17), Vector3(.058, height, .06), stone)
			_append_box(surface, centre + Vector3(0, height * .18, .17), Vector3(width, .065, .06), stone)
	if gallery or style == "IronBay":
		var depth := .64 if gallery else .29
		var rail := sill + (.74 if gallery else .58)
		_append_box(surface, Vector3(0, sill - .08, depth * .5), Vector3(width + .38, .16, depth + .12), stone)
		for y in [sill + .06, rail]:
			_append_box(surface, Vector3(0, y, depth), Vector3(width + .18, .058, .062), iron)
		for i in range(-5, 6):
			_append_box(surface, Vector3(i * width / 10, (rail + sill) * .5, depth), Vector3(.036, rail - sill, .04), iron)
		for side in [-1, 1]:
			_append_box(surface, Vector3(side * width * .5, rail, depth * .5), Vector3(.06, .06, depth), iron)
	elif style == "CanvasWindow":
		for i in range(-4, 5):
			var tint := Color("c7832b") if i % 2 == 0 else Color("f1dfb4")
			var at := Vector3(i * .28, sill + height + .18, .36)
			_append_box(surface, at, Vector3(.28, .10, .8), tint)
			_append_box(surface, at + Vector3(0, -.12, .37), Vector3(.28, .22, .06), tint)
		for side in [-1, 1]:
			_append_box(surface, Vector3(side * 1.11, sill + height + .06, .24), Vector3(.09, .16, .52), wood)
	surface.index()
	var model := surface.commit()
	if upstairs:
		return model
	var panel := Transform3D(Basis.IDENTITY.scaled(Vector3(2.25, 2.72, .16)), Vector3(0, 1.52, .25))
	var fitted := SurfaceTool.new()
	fitted.begin(Mesh.PRIMITIVE_TRIANGLES)
	fitted.append_from(model, 0, panel.affine_inverse())
	return fitted.commit()


func _upper_storey_mesh(shutter: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var limestone := Color("d9baa0")
	var shade := Color("263441")
	var balcony := shutter.b > shutter.r
	var iron := Color("34323a")
	if balcony:
		_append_box(surface, Vector3(0, 4.31, 0.36), Vector3(3.8, 0.16, 0.81), limestone)
		for level in [4.50, 5.11]:
			_append_box(surface, Vector3(0, level, 0.72), Vector3(3.76, 0.067, 0.072), iron)
		for i in range(-6, 7):
			_append_box(surface, Vector3(i * 0.307, 4.8, 0.72), Vector3(0.044, 0.74, 0.047), iron)
		for side in [-1, 1]:
			_append_box(surface, Vector3(side * 1.84, 5.11, 0.35), Vector3(0.068, 0.07, 0.72), iron)
	else:
		_append_box(surface, Vector3(0, 6.32, 0.15), Vector3(4.6, 0.12, 0.36), Color("aa523c"))
		for i in range(-3, 4):
			_append_box(surface, Vector3(i * 0.65, 6.18, 0.13), Vector3(0.14, 0.21, 0.28), Color("734331"))
	_append_box(surface, Vector3(0, 3.77, 0.06), Vector3(StreetMap.CELL + 0.015, 0.16, 0.16), limestone)
	for x in [-1.06, 1.06]:
		_append_box(surface, Vector3(x, 5.18, 0.078), Vector3(1.05, 1.56, 0.16), limestone)
		_append_box(surface, Vector3(x, 5.19, 0.165), Vector3(0.74, 1.30, 0.04), shade)
		_append_box(surface, Vector3(x, 4.41, 0.20), Vector3(1.16, 0.15, 0.26), limestone.lightened(0.08))
		_append_box(surface, Vector3(x, 6.00, 0.13), Vector3(1.14, 0.13, 0.20), limestone)
		_append_box(surface, Vector3(x, 5.45, 0.204), Vector3(0.71, 0.062, 0.05), limestone)
		if not balcony:
			_append_box(surface, Vector3(x, 4.57, 0.28), Vector3(0.93, 0.21, 0.27), Color("97422e"))
			for i in range(-1, 2):
				_append_box(surface, Vector3(x + i * 0.27, 4.73, 0.27), Vector3(0.25, 0.19, 0.22), Color("567536"))
				_append_box(surface, Vector3(x + i * 0.27, 4.83, 0.36), Vector3(0.135, 0.14, 0.13), Color("f6ac51") if i == 0 else Color("d64740"))
		for side in [-1.0, 1.0]:
			var shutter_x: float = x + side * 0.48
			_append_box(surface, Vector3(shutter_x, 5.18, 0.15), Vector3(0.30, 1.26, 0.15), shutter)
			for level in [4.86, 5.17, 5.48]:
				_append_box(surface, Vector3(shutter_x, level, 0.24), Vector3(0.27, 0.035, 0.04), shutter.darkened(0.22))
	surface.index()
	return surface.commit()


func _append_box(surface: SurfaceTool, centre: Vector3, size: Vector3, tint: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var arrays := box.surface_get_arrays(0)
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		surface.set_color(tint)
		surface.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
		surface.add_vertex(arrays[Mesh.ARRAY_VERTEX][index] + centre)


## A second row of homes makes the winding roads read as lanes within a village.
## These homes live behind the street boundary and never obstruct a route.
func _build_backlots(floor: Dictionary) -> void:
	var previous_tag := record_tag
	record_tag = "backlot"
	var candidates := {}
	for cell: Vector2i in floor:
		for step: Vector2i in CARDINAL:
			for distance: int in [3, 4]:
				var site: Vector2i = cell + step * distance
				if posmod(site.x, 3) == 0 and posmod(site.y, 3) == 0:
					candidates[site] = true
	for site: Vector2i in candidates:
		if site.y < 19 or site.y > 221 or posmod(site.x * 31 + site.y * 19, 5) == 0:
			continue
		var near_road := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if floor.has(site + Vector2i(dx, dy)):
					near_road = true
					break
			if near_road:
				break
		if near_road:
			continue
		var variant := posmod(site.x * 71 + site.y * 29, HOUSES.size())
		var turn := float(posmod(site.x * 47 + site.y * 17, 37)) * 0.17
		var at := TomatinaMap.at_cell(Vector2(site) + Vector2(0.5, 0.5))
		var size := Vector3(8.8, 7.6 + float(variant) * 1.2, 8.1)
		_place(HOUSES[variant], at, Vector3(sin(turn), 0.0, cos(turn)), size)
	record_tag = previous_tag


func _place_litter(at: Vector3, cell: Vector2i, boards: bool, spread: float, floor: Dictionary) -> void:
	var angle := float(posmod(cell.x * 9 + cell.y * 17, 37)) * 0.17
	var facing := Vector3(sin(angle), 0.0, cos(angle))
	var model := "BrokenBoards" if boards else "CrushedTomatoes"
	_place_litter_piece(model, at, facing, spread, floor)
	# Every dirty patch gets a second, smaller festival-specific story beat.  The
	# offset keeps the two silhouettes readable while both remain collisionless.
	var variant: int = posmod(cell.x * 43 + cell.y * 67, 3)
	var accent: String = ["FestivalTrashPile", "TomatoBasketSpill", "TornBuntingHeap"][variant]
	var side := Vector3(facing.z, 0.0, -facing.x)
	var accent_at := at + side * (spread * (0.28 if variant != 1 else -0.31))
	accent_at += facing * spread * 0.16
	_place_litter_piece(accent, accent_at, -facing, spread * 0.72, floor)


func _place_litter_piece(key: String, at: Vector3, facing: Vector3, width: float, floor: Dictionary) -> void:
	var bounds := mesh_for(key).get_aabb()
	var scale := width / bounds.size.x
	var size := bounds.size * scale
	var side := Vector3.UP.cross(facing)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			var corner := at + side * (size.x * x) + facing * (size.z * z)
			if not floor.has(StreetMap.cell_at(corner)):
				return
	at.y = TomatinaMap.ground_height(at)
	_place(key, at, facing, size)


func _add_debris(box: Dictionary) -> void:
	var name: String = box["name"]
	var size: Vector3 = box["size"]
	var key := "Rubble"
	var facing := Vector3.BACK
	if TomatinaMap.is_rubble_gate(box):
		_add_rubble_gate(box)
		return
	if box.get("closed_passage", false):
		key = "BrokenFestivalBarrier" if name.ends_with("BrokenBarrier") else "CollapsedStoneWall"
	elif TomatinaMap.is_aftermath_prop(box):
		key = name
		facing = box["facing"]
		if absf(facing.x) > 0.5:
			size = Vector3(size.z, size.y, size.x)
	elif TomatinaMap.is_refill_crate(box):
		if name.ends_with("WreckCrate"):
			key = "TomatoCrateWreck"
		elif name.begins_with("TomatoCrateStack") and size.y > 1.4:
			key = "TomatoCrateStack"
		elif name.begins_with("TomatoCratesSupply"):
			key = "TomatoCrateRefuge"
		else:
			key = "TomatoCrate"
		_add_uniform_ground_prop(key, box.position, facing, size)
		return
	elif name == "CrushedTomatoes":
		_add_uniform_ground_prop(name, box.position, facing, size)
		return
	elif name == "MarketBarrels":
		key = name
	elif name in ["FestivalWaterTank", "FestivalTimberBarricade"]:
		key = name
	elif name.ends_with("WreckCanopy"):
		key = "BrokenBoards"
	elif name == "ParkedVan" or name == "LoadedTomatoTruck" or name == "OverturnedTomatoTruck":
		match name:
			"ParkedVan":
				key = box.get("model", "SauceVan")
			"LoadedTomatoTruck":
				key = "TomatoTruck"
			"OverturnedTomatoTruck":
				key = name
		facing = box["facing"]
		if absf(facing.x) > 0.5:
			size = Vector3(size.z, size.y, size.x)
		_add_vehicle(key, box.position, facing, size)
		return
	elif name == "RefugeTent":
		key = "RefugeTent"
	elif name == "RefugeBrazier":
		key = "Brazier"
	elif name.begins_with("PlazaTree"):
		key = "PlanterTree"
		size.y = 4.6
	elif name.begins_with("PlazaStall"):
		facing = Vector3.BACK if name == "PlazaStallVendor" else Vector3.FORWARD
		var at := Vector3(box.position) - Vector3.UP * size.y * 0.5
		if _prop_art_parent != null:
			var intact := film_prop("MarketStall", _prop_art_parent, Vector3.ZERO,
				Vector3(size.x, 3.05, size.z), atan2(facing.x, facing.z))
			intact.global_position += at - _prop_art_parent.global_position
			intact.hide()
			_intact_stalls.append(intact)
		_place("CollapsedStall", at, facing, size)
		return
	elif name == "SirenColumn":
		return # Replaced by the dedicated pump generator model.
	elif name.ends_with("WreckBody") or name.ends_with("WreckCab"):
		key = "WreckBody" if name.ends_with("WreckBody") else "WreckCab"
		facing = box.get("facing", Vector3.BACK)
		if absf(facing.x) > 0.5:
			size = Vector3(size.z, size.y, size.x)
		_add_vehicle(key, box.position, facing, size)
		return
	_add_box_model(key, box, facing, size)


## 1구간 끝의 잔해(`TomatinaMap.rubble_gate_box`): 길을 가로지른 돌무더기 다섯 덩이와
## 그 앞에 넘어진 돌담·축제 바리케이드. 상자는 동서 방향으로 얇고 남북으로 길다.
## 돌진 소품이라 이 조각들은 소품 노드 밑에 붙고, 무너지면 함께 사라진다.
const RUBBLE_GATE_PIECES := [
	# 모델, 상자 가운데에서 [동서, 남북] m, 크기 (가로, 높이, 깊이), 바라보는 쪽
	["Rubble", Vector2(0.15, -7.1), Vector3(4.5, 3.3, 3.0), Vector3.RIGHT],
	["Rubble", Vector2(-0.1, -3.5), Vector3(4.2, 3.6, 3.1), Vector3.LEFT],
	["Rubble", Vector2(0.1, 0.1), Vector3(4.4, 3.4, 3.0), Vector3.RIGHT],
	["Rubble", Vector2(-0.15, 3.7), Vector3(4.3, 3.7, 3.1), Vector3.LEFT],
	["Rubble", Vector2(0.1, 7.2), Vector3(4.4, 3.2, 3.0), Vector3.RIGHT],
	["CollapsedStoneWall", Vector2(-1.25, -5.2), Vector3(4.1, 1.5, 1.9), Vector3.RIGHT],
	["CollapsedStoneWall", Vector2(-1.3, 5.4), Vector3(4.1, 1.4, 1.9), Vector3.RIGHT],
	["BrokenFestivalBarrier", Vector2(-1.45, 1.6), Vector3(3.8, 1.6, 1.6), Vector3.LEFT],
]


func _add_rubble_gate(box: Dictionary) -> void:
	var middle: Vector3 = box["position"]
	var size: Vector3 = box["size"]
	var floor_y := middle.y - size.y * 0.5
	for piece: Array in RUBBLE_GATE_PIECES:
		var offset: Vector2 = piece[1]
		var at := Vector3(middle.x + offset.x, floor_y, middle.z + offset.y)
		_place(piece[0], at, piece[3], piece[2])


func _make_ember_mesh() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.09
	mesh.radial_segments = 8
	mesh.rings = 4
	var material := ShaderMaterial.new()
	material.shader = PARTICLE_FIRE
	mesh.material = material
	return mesh


func _make_ember_process() -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.19
	process.direction = Vector3.UP
	process.spread = 16.0
	process.initial_velocity_min = 0.95
	process.initial_velocity_max = 1.45
	process.gravity = Vector3.UP * 0.28
	process.scale_min = 0.38
	process.scale_max = 1.0

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.65))
	scale_curve.add_point(Vector2(0.24, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.03))
	var scale_texture := CurveTexture.new()
	scale_texture.curve = scale_curve
	process.scale_curve = scale_texture

	var colors := Gradient.new()
	colors.colors = PackedColorArray([Color("ffe487"), Color("ed4b18")])
	var color_texture := GradientTexture1D.new()
	color_texture.gradient = colors
	process.color_ramp = color_texture
	return process


func _add_fire(parent: Node3D, base: Vector3, size: Vector3, ember_mesh: Mesh,
		ember_process: ParticleProcessMaterial) -> void:
	var fire := Node3D.new()
	fire.position = base
	fire.add_to_group("tomatina_fire")
	parent.add_child(fire)

	var volume := MeshInstance3D.new()
	volume.name = "FlameVolume"
	volume.mesh = BoxMesh.new()
	volume.scale = size
	volume.position.y = size.y * 0.5
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	volume.visibility_range_end = 48.0
	volume.visibility_range_end_margin = 5.0
	var material := ShaderMaterial.new()
	material.shader = FLAME_VOLUME
	material.set_shader_parameter("phase", fposmod(base.x + base.z, 19.0))
	volume.material_override = material
	fire.add_child(volume)

	var embers := GPUParticles3D.new()
	embers.name = "Embers"
	embers.amount = 4
	embers.lifetime = 0.91
	embers.preprocess = 1.0
	embers.randomness = 0.62
	embers.local_coords = true
	embers.position.y = size.y * 0.27
	embers.visibility_aabb = AABB(Vector3(-0.8, -0.3, -0.8), Vector3(1.6, 2.7, 1.6))
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.visibility_range_end = 42.0
	embers.visibility_range_end_margin = 5.0
	embers.draw_pass_1 = ember_mesh
	embers.process_material = ember_process
	fire.add_child(embers)

	var light := OmniLight3D.new()
	light.name = "CampfireGlow"
	light.position.y = 0.72
	light.light_color = Color("ff9352")
	light.light_energy = 1.35
	light.omni_range = 7.5
	light.omni_attenuation = 1.45
	fire.add_child(light)


func _add_box_model(key: String, box: Dictionary, facing: Vector3, size := Vector3.ZERO) -> void:
	var at: Vector3 = box["position"]
	var footprint: Vector3 = box["size"]
	at.y -= footprint.y * 0.5
	_place(key, at, facing, footprint if size == Vector3.ZERO else size)


func _add_uniform_ground_prop(key: String, at: Vector3, facing: Vector3, size: Vector3) -> void:
	var native_size := mesh_for(key).get_aabb().size
	var uniform_scale := minf(size.x / native_size.x, size.z / native_size.z)
	at.y = TomatinaMap.ground_height(at)
	_place(key, at, facing, native_size * uniform_scale)


func _add_vehicle(key: String, at: Vector3, facing: Vector3, size: Vector3) -> void:
	var mesh := mesh_for(key)
	if mesh == null:
		return
	var bounds := mesh.get_aabb()
	var scale := minf(size.x / bounds.size.x, size.z / bounds.size.z)
	var half_track := bounds.size.x * scale * 0.42
	var half_wheelbase := bounds.size.z * scale * (0.38 if key == "WreckCab" else 0.30)
	var pose := TomatinaMap.vehicle_support(at, facing, half_track, half_wheelbase)
	pose.basis = pose.basis.scaled_local(Vector3.ONE * scale)
	var contact := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	pose.origin -= pose.basis * contact
	add_placement(key, pose)


## The festival-goers lying in the street, in the order every peer builds them
## -- the floor's own cell order -- so body N is the same body everywhere. Not
## batched with the scenery: each one is a body of its own, which the sauce can
## land on and a player can search. See `TomatinaVictims`.
##
## A map that is not Tomatina's (the office's practice range) has nobody lying in
## it. Until 2026-12-14 the scatter below ran on its floor too and left three
## invisible bodies to search in the office.
static func victim_placements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var map = TomatinaMap.authored
	if map != null and not (map is TomatinaAuthoredMap):
		return out
	if map != null and map.has_victims:
		out.assign(map.victims)
		return out
	var blocked := TomatinaMap.blocked_cells()
	for cell: Vector2i in TomatinaMap.floor_cells():
		var victim_mark := posmod((cell.x * 97) ^ (cell.y * 193), 113)
		if blocked.has(cell) or victim_mark >= 2 or TomatinaMap.safe_room_at(cell) >= 0 \
				or TomatinaMap.FESTIVAL_ENTRANCE.has_point(cell) \
				or TomatinaMap.START_PLAZA.has_point(cell) \
				or TomatinaMap.CAPRESE_RESCUE_BAY.has_point(cell) \
				or TomatinaMap.FIRE_BAY.has_point(cell):
			continue
		var victim_angle := float(posmod(cell.x * 31 + cell.y * 59, 41)) * 0.153
		out.push_back({
			"at": TomatinaMap.at_cell(Vector2(cell) + Vector2(
				0.34 + float(posmod(cell.x * 11, 29)) / 100.0,
				0.34 + float(posmod(cell.y * 13, 27)) / 100.0)),
			"facing": Vector3(sin(victim_angle), 0.0, cos(victim_angle)),
			"model": VICTIM_MODELS[posmod(cell.x * 7 + cell.y * 13, VICTIM_MODELS.size())],
		})
	return out


const VICTIM_SIZE := Vector3(1.65, 0.48, 2.15)


func mesh_for(key: String) -> Mesh:
	return _meshes.get(key)


## Bake each authored model's material palette into one vertex-colored surface
## for the village lighting and the sauce projection drawn over it.
func victim_mesh_for(key: String) -> Mesh:
	var source := mesh_for(key)
	if source == null:
		return source
	if not _merged_victim_meshes.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var colors := PackedColorArray()
		for index in source.get_surface_count():
			surface.append_from(source, index, Transform3D.IDENTITY)
			var arrays := source.surface_get_arrays(index)
			var material := source.surface_get_material(index) as BaseMaterial3D
			var surface_colors := PackedColorArray()
			if material == null and arrays[Mesh.ARRAY_COLOR] != null:
				surface_colors = arrays[Mesh.ARRAY_COLOR]
			else:
				surface_colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
				surface_colors.fill(material.albedo_color if material != null else Color.WHITE)
			colors.append_array(surface_colors)
		var arrays := surface.commit_to_arrays()
		arrays[Mesh.ARRAY_COLOR] = colors
		var merged := ArrayMesh.new()
		merged.resource_name = key
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_merged_victim_meshes[key] = merged
	return _merged_victim_meshes[key]


## Where `_place` puts a model: standing on `at`, turned to `facing`, stretched
## to `size` when one is given. Identity when the model is not in the kit.
func placement_transform(key: String, at: Vector3, facing := Vector3.BACK, size := Vector3.ZERO) -> Transform3D:
	var mesh: Mesh = _meshes.get(key)
	if mesh == null:
		return Transform3D.IDENTITY
	var bounds := mesh.get_aabb()
	var offset := bounds.get_center()
	offset.y = bounds.position.y
	if key == "RefugeShower":
		offset = Vector3.ZERO
	var scale := size / bounds.size if size != Vector3.ZERO else Vector3.ONE
	var basis := Basis(Vector3.UP, atan2(facing.x, facing.z)).scaled_local(scale)
	return Transform3D(basis, at - basis * offset)


func _place(key: String, at: Vector3, facing := Vector3.BACK, size := Vector3.ZERO) -> void:
	add_placement(key, placement_transform(key, at, facing, size))
