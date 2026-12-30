extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")
const SignArt := preload("res://scripts/texas_sign_art.gd")
const Lettering := preload("res://scripts/fair_lettering.gd")
const FittedLabel := preload("res://scripts/i18n/fitted_label_3d.gd")

## Names in the baked vendor resource are asset identifiers. Translate the captions only.
const MENU_CAPTIONS := {
	"HOT DOGS": "핫도그",
	"GARDEN SALAD": "가든 샐러드",
	"KETTLE POPCORN": "솥 팝콘",
	"CINNAMON CHURROS": "시나몬 추로스",
	"FAIR BURGERS": "박람회 버거",
	"PIZZA SLICES": "조각 피자",
	"FRIED OREOS": "오레오 튀김",
	"FRIED PICKLES": "피클 튀김",
	"PICKLE ICE CREAM": "피클 아이스크림",
	"COLD BEER": "시원한 맥주",
	"CORNY DOGS": "콘도그",
	"FUNNEL CAKES": "퍼널 케이크",
}

const ART_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair.glb"
const DRESSING_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_Dressing.glb"
const SIDE_SPACES_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_SideSpaces.glb"
const AFTERMATH_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_Aftermath.glb"
const PAINT_DATA_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_paint.tres"
const FAIR_PAINT_MESH := preload("res://scripts/texas_fair_paint_mesh.gd")
const PropPaint := preload("res://scripts/texas_prop_paint.gd")
const LooseProp := preload("res://scripts/texas_loose_prop.gd")
const PropFaces := preload("res://scripts/texas_prop_faces.gd")
const FAIR_SURFACE := preload("res://assets/props/Stage3_TexasFair/texas_fair_surfaces.gdshader")
const GROUND_WEIGHTS := preload("res://assets/props/Stage3_TexasFair/Stage3_TexasFair_ground_weights.png")
const FAIR_SUN_DEPTH := preload("res://assets/props/Stage3_TexasFair/Sectors/FairSunDepth.png")
const FAIR_SUN_COVERAGE := preload("res://assets/props/Stage3_TexasFair/Sectors/FairSunCoverage.png")
const FAIRGROUND_SHADE := preload("res://assets/props/Stage3_TexasFair/FairgroundShade.res")
const COURT_EDGE_SHADE := preload("res://assets/props/Stage3_TexasFair/CourtEdgeShade.res")
const GRASS_WIND := preload("res://assets/props/Stage3_TexasFair/texas_fair_grass.gdshader")
const FAIR_BUTTERFLIES := preload("res://scripts/texas_fair_butterflies.gd")
const FAIR_MEADOW := preload("res://scripts/texas_fair_meadow.gd")
const FAIR_WOODLAND := preload("res://scripts/texas_fair_woodland.gd")
const FAIR_REFUGE := preload("res://scripts/texas_fair_refuge.gd")
const MEADOW_PATH := "res://assets/props/Stage3_TexasFair/Stage3_TexasFair_meadow.tres"
const FAIR_LIVESTOCK := preload("res://scripts/texas_fair_livestock.gd")
const MISSION_ROUTES := preload("res://scripts/texas_fair_routes.gd")
const Layout := preload("res://scripts/texas_fair_layout.gd")
const SECTORS := preload("res://scripts/texas_fair_sectors.gd")
const SHARED_MAP := SECTORS.MAP_SCENES + "shared.tscn"
const GARDEN_FENCE := preload("res://scripts/texas_fair_garden_fence.gd")
const CURBS := preload("res://scripts/texas_fair_curbs.gd")
const PlazaFlags := preload("res://scripts/texas_fair_plaza_flags.gd")
const PlazaProps := preload("res://scripts/texas_fair_plaza_props.gd")
const FAIRGROUNDS := preload("res://maps/texas_fair/fairgrounds.tscn")
const STREETS := preload("res://maps/texas_fair/service_roads.tscn")
const SHORTCUTS := preload("res://maps/texas_fair/shortcuts.tscn")
const WOODLAND_TINT := Color("#667950")
const WORLD_SIZE := Vector2(1880.0, 1340.0)
const WORLD_CENTER := Vector3(20.0, 0.12, 0.0)
# Two normal 10 m floor tiles per side, aligned to the world origin.
const PAINT_BUCKET_SIZE := 20.0
const LOAD_BATCH_SIZE := 128
const COUNTER_REACH := 1.5
const PICKUP_REACH := 1.65
const PORTAL_AREA := Vector2(SECTORS.FRAME_WIDTH - .82, .84)
const Objectives := preload("res://scripts/texas_objectives.gd")
const HUB_SUPPLY := Objectives.HUB_SUPPLY
const EXTRACTION := 7
const MISSION_DIRECTIONS := ["서쪽 · 급수 설비", "북쪽 · 발전기", "동쪽 · 휴대 무전기"]
const MISSION_COUNT := Objectives.MISSION_COUNT
const ALL_MISSIONS := (1 << MISSION_COUNT) - 1
const REFUGE_INTERIOR := AABB(Vector3(-23.5, -0.5, 105.5), Vector3(47.0, 7.0, 29.0))
const TARGETS := [
	["WaterObjective", "급수 설비 복구"],
	["PowerObjective", "발전기 가동"],
	["RadioObjective", "휴대 무전기 회수"],
	["StadiumHotDogs", "핫도그 매대 상자 수색"],
	["StadiumDrinks", "맥주 매대 아이스박스 수색"],
	["StadiumCart", "판매 카트 아이스박스 수색"],
	["HubSupply", "마요네즈 보충"],
	["StadiumExit", "코튼 볼에서 구조 요청"],
]

var objectives: Objectives
var art: Node3D
var paint_targets: Array[ContaminableObject] = []
var loose_props: Array[LooseProp] = []
var _sector_paint: Array[Array] = []
var _prop_paint: Array[PropPaint] = []
var _next_prop_faces: PropFaces
var refill_stations: Array[Dictionary] = []
## Food stall hatches that send vendors but serve no sauce.
var vendor_windows: Array[Dictionary] = []
var _floor_splats: PackedFloat32Array
var paint_cell_size := 0.05
var paint_brush_radius := 0.4
var _raised_faces: PackedVector3Array
var _ground_faces: PackedVector3Array
var _raised_buckets: Dictionary[Vector2i, PackedInt32Array] = {}
var _ground_buckets: Dictionary[Vector2i, PackedInt32Array] = {}
var points: Array[Vector3] = []
var _entrance_spawn: Vector3
var missions := 0
var pending_mission := -1
## A personal wayfinding choice. Never part of progress_state() or a door vote.
var tracked_sector := 0
var searched := 0
var _gate: AnimatableBody3D
var _gate_y := 0.0
var _paint: Dictionary[String, ShaderMaterial] = {}
var _art_resources: Dictionary[String, Resource] = {}
var staged_loading := false
var stream_sectors := false
var active_sector := 0
var _woodland: Node3D
var _refuge_interior: FAIR_REFUGE
var guest_slots := 0
var _sector_art: Node3D
var _overview_districts: Array[Node3D] = []
var _sector_entries: Node3D
var _refuge_doors: StaticBody3D
var _livestock: Node3D
var _meadow_root: Node3D
var _curbs := CURBS.new()
var _portal_labels: Array[Label3D] = []
var _vendor_labels: Array[Label3D] = []
var _stadium_vendor_signs: Array[Label3D] = []
var _stands: Node3D
var _details: Node3D
var _streets: Node3D
var _shortcuts: Node3D


func prepare_art() -> void:
	# The dummy renderer shares these mesh handles with the main scene
	# throughout headless tests. Let it create them on the main thread.
	if DisplayServer.get_name() == "headless":
		return
	if not has_meta(&"bake_prop_paint"):
		_next_prop_faces = await _load_district_resource(PropFaces.PATH % 0) as PropFaces
	var paths := [SHARED_MAP, SECTORS.asset(0)]
	for sector in range(1, SECTORS.NAMES.size()):
		paths.append(SECTORS.OVERVIEW % sector if stream_sectors else SECTORS.asset(sector))
	for path: String in paths:
		var resource := await _load_district_resource(path)
		if resource:
			_art_resources[path] = resource


func _art_scene(path: String) -> PackedScene:
	if _art_resources.has(path):
		return _art_resources[path] as PackedScene
	return load(path) as PackedScene


func _ready() -> void:
	if not staged_loading:
		build()


func build() -> void:
	var packed := _art_scene(SHARED_MAP)
	assert(packed != null, "Texas Fair Blender export could not be loaded.")
	art = packed.instantiate()
	if has_meta(&"bake_prop_paint"):
		art.set_meta(&"bake_prop_paint", true)
	add_child(art)
	guest_slots = roundi(_marker("FairGuestSlots").position.y)
	if stream_sectors:
		_attach_sector(_art_scene(SECTORS.asset(0)))
	else:
		# The editor and full-map diagnostics use the same authored placements.
		for sector in SECTORS.NAMES.size():
			art.add_child(_art_scene(SECTORS.asset(sector)).instantiate())
	var pieces := art.find_children("*", "MeshInstance3D", true, false)
	for index in pieces.size():
		if staged_loading and index > 0 and index % LOAD_BATCH_SIZE == 0:
			await get_tree().process_frame
		_setup_mesh(pieces[index] as MeshInstance3D)
	_streets = STREETS.instantiate()
	add_child(_streets)
	Layout.read_streets(_streets)
	_woodland = FAIR_WOODLAND.new()
	_woodland.name = "FairWoodland"
	add_child(_woodland)
	_woodland.build(_paint["fair_palette"], FAIR_SUN_DEPTH)
	if stream_sectors:
		_attach_overview()
	_art_resources.clear()
	for street in _streets.get_children():
		street.register_surfaces(self)
	art.get_node("Refuge").register_surfaces(self)
	_ground_faces.append_array(art.get_node("BigTexPlaza").ground_faces)
	# Index the nine patio tops once, before any sector changes. Their
	# actual corners differ slightly from the old, quantised paint proxy.
	for piece in pieces:
		if piece is PlazaFlags:
			_ground_faces.append_array(piece.global_transform * piece.patio_faces)
	for sector in range(1, SECTORS.NAMES.size()):
		var paving := load(SECTORS.SCENES + "CourtPaving%d.res" % sector) as ArrayMesh
		_ground_faces.append_array(paving.get_faces())
	_ground_buckets = _index_paint_faces(_ground_faces)
	_raised_buckets = _index_paint_faces(_raised_faces)
	await _build_authored_surfaces()
	MISSION_ROUTES.build_refills(self, refill_stations, vendor_windows)
	_stands = get_node("MissionRouteRefills")
	if not stream_sectors:
		_build_livestock()
		if DisplayServer.get_name() != "headless":
			_build_meadow()

	for entry in TARGETS:
		points.push_back(_marker(entry[0]).global_position)
	_entrance_spawn = _marker("EntranceSpawn").global_position
	_add_sign("텍사스 주 박람회", _marker("GateSign").global_position, 1.85, 0., Vector2(46., 2.62))
	_add_sign("박람회 먹거리", _marker("FoodRowSign").global_position, .69, 0., Vector2(15.9, .865))
	_add_sign("텍사스 주 박람회", _marker("FairEntranceSign").global_position, .69, 0., Vector2(15.9, .865))
	var hub := _add_sign("대피소", _marker("HubSign").global_position + Vector3.RIGHT * 1.18,
		1.55, 0., Vector2(7.9, 2.52))
	SignArt.mount(hub, SignArt.DISTRICT, -5.31, 2.12)
	var bowl := _add_sign("코튼 볼", _marker("StadiumSign").global_position, 1.43, -28., Vector2(9., 1.89))
	bowl.position += bowl.basis * Vector3(0, -.245, -.414)
	SignArt.landmark(bowl, 4, Vector2(12.04, 2.51))
	_stadium_vendor_signs.append(_add_sign("핫도그", _marker("HotDogSign").global_position, 0.51, 63., Vector2(5.15, .57)))
	_stadium_vendor_signs.append(_add_sign("시원한 맥주", _marker("BeerSign").global_position, 0.48, -121., Vector2(5.15, .57)))
	var barn := _add_sign("가축관", _marker("LivestockSign").global_position + Vector3(0, .39, -.355),
		1.16, 0., Vector2(5.88, 1.54))
	SignArt.landmark(barn, 2, Vector2(8.9, 2.05))
	_build_gate()
	_refuge_interior = FAIR_REFUGE.new()
	_refuge_interior.name = "CentralRefugeInterior"
	add_child(_refuge_interior)
	_refuge_interior.build(self)
	if stream_sectors:
		_build_refuge_doors()
		_build_barricade_paint()
	_shortcuts = SHORTCUTS.instantiate()
	add_child(_shortcuts)
	for gate in _shortcuts.get_children():
		gate.register_surfaces(self)
	_details = FAIRGROUNDS.instantiate()
	if has_meta(&"bake_prop_paint"):
		_details.set_meta(&"bake_prop_paint", true)
	add_child(_details)
	for district in _details.get_children():
		district.register_surfaces(self)
	objectives = Objectives.new()
	add_child(objectives)
	objectives.setup(self, _details.get_node("EsplanadeDetails"))
	for toy in objectives._props._works.toys:
		toy.register_paint(self, 1)
	if not has_meta(&"bake_prop_paint"):
		_register_prop_paint()
	# One roll per counter for the whole visit. Sector filtering keeps
	# references to these dictionaries, including after a shutter breaks.
	# Ranked windows take their sauce from one shuffled order instead.
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var order := range(MISSION_ROUTES.FLAVOURS.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	for station in refill_stations:
		if not station.get("choice", false):
			var rank: int = station.get("sauce_rank", -1)
			station["sauce"] = order[rank] if rank >= 0 else rng.randi_range(0, order.size() - 1)
	if stream_sectors:
		_index_sector_paint()
		_activate_sector()
	else:
		_update_shortcuts()
		_build_boundary()


func _setup_mesh(piece: MeshInstance3D) -> void:
	# The source course still carries the authored trunks for paint collision.
	# Only the shared MultiMeshes draw their tree canopies.
	if piece.name.begins_with("ParkGround__") and piece.name != &"ParkGround__Wide":
		piece.queue_free()
		return
	if piece.name == &"PaintGroundSurface":
		var faces := piece.mesh.get_faces()
		for offset in range(0, faces.size(), 3):
			var a: Vector3 = piece.to_global(faces[offset])
			var b: Vector3 = piece.to_global(faces[offset + 1])
			var c: Vector3 = piece.to_global(faces[offset + 2])
			var center := (a + b + c) / 3.0
			# Only the park plane and retained planting islands use this proxy.
			if center.y > 0.01 and (not is_equal_approx(center.y, .084) or Layout.removed(center) \
					or PlazaProps.replaced_bed(center)):
				continue
			_ground_faces.push_back(a)
			_ground_faces.push_back(b)
			_ground_faces.push_back(c)
		piece.hide()
		return
	if piece.name.begins_with("PaintWalk_"):
		for vertex in piece.mesh.get_faces():
			_raised_faces.push_back(piece.to_global(vertex))
		piece.hide()
		return
	if piece.name == &"Solid_BigTex":
		# The figure now uses its own solid paint mesh. The plinth still
		# uses the separate authored cylinders.
		piece.hide()
		return
	if not (piece.name.begins_with("Walk_") or piece.name.begins_with("Solid_")):
		var local_after := piece.name.begins_with("FairGuest_") \
			or String(piece.name).get_slice("__", 0).ends_with("Aftermath") \
			or piece.name.begins_with("LocalMeshAftermath")
		_style_surfaces(piece, local_after)
		if piece.name == &"BigTex" and not has_node("BigTexPaint"):
			register_mesh_paint(piece, 0, true)
		return
	piece.create_trimesh_collision()
	var collider := piece.get_child(0) as StaticBody3D
	if piece.name.begins_with("Walk_"):
		collider.add_to_group("mayo_floor")
	else:
		# Keep conservative movement hulls out of spray casts. The painted
		# geometry follows the visible props including their openings.
		collider.set_meta(&"sauce_pass_through", true)
	piece.visible = false


func _attach_sector(packed: PackedScene) -> void:
	_sector_art = packed.instantiate() as Node3D
	art.add_child(_sector_art)


func _attach_overview() -> void:
	# Distant districts keep their ground and landmarks. Full detail,
	# collision, actors and paint belong to the streamed scene.
	var overview := Node3D.new()
	overview.name = "FairOverview"
	add_child(overview)
	for sector in SECTORS.NAMES.size():
		var district := Node3D.new()
		district.name = "District%d" % sector
		overview.add_child(district)
		_overview_districts.append(district)
		if sector > 0:
			var piece := MeshInstance3D.new()
			piece.name = "FarCourt"
			piece.material_override = _paint["fair_palette"]
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			district.add_child(piece)
			_restore_overview(sector)


func _restore_overview(sector: int) -> void:
	var path := SECTORS.OVERVIEW % sector
	var piece := _overview_districts[sector].get_node("FarCourt") as MeshInstance3D
	piece.mesh = _art_resources.get(path) as ArrayMesh
	_art_resources.erase(path)
	if not piece.mesh:
		piece.mesh = load(path) as ArrayMesh


func prepare_sector(sector: int) -> PackedScene:
	if not _prop_paint.is_empty():
		_next_prop_faces = await _load_district_resource(PropFaces.PATH % sector) as PropFaces
		if not _next_prop_faces:
			return null
	# Read the previous district's skyline during the door transition.
	if active_sector > 0 and sector != active_sector:
		var path := SECTORS.OVERVIEW % active_sector
		_art_resources[path] = await _load_district_resource(path)
	return await _load_district_resource(SECTORS.asset(sector)) as PackedScene


func _load_district_resource(path: String) -> Resource:
	if DisplayServer.get_name() == "headless" or ResourceLoader.has_cached(path):
		return load(path)
	var result := ResourceLoader.load_threaded_request(path)
	if result != OK and result != ERR_BUSY:
		return null
	var status := ResourceLoader.load_threaded_get_status(path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(path)
	return ResourceLoader.load_threaded_get(path) if status == ResourceLoader.THREAD_LOAD_LOADED else null


func change_sector(sector: int, packed: PackedScene) -> void:
	var previous := active_sector
	_sector_art.free()
	_sector_entries.free()
	if is_instance_valid(_livestock):
		_livestock.free()
	if is_instance_valid(_meadow_root):
		_meadow_root.free()
	active_sector = sector
	_attach_sector(packed)
	for piece: MeshInstance3D in _sector_art.find_children("*", "MeshInstance3D", true, false):
		_setup_mesh(piece)
	_activate_sector(previous)


func _build_livestock() -> void:
	_livestock = FAIR_LIVESTOCK.new()
	_livestock.name = "LivestockAnimals"
	_livestock.position = to_local(_marker("LivestockOrigin").global_position)
	add_child(_livestock)


func _register_prop_paint() -> void:
	# One persistent address per district, independent of visit order. Keep
	# the masks on return journeys but release the previous collision data.
	for sector in SECTORS.NAMES.size():
		var layer := PropPaint.new()
		layer.sector = sector
		_register_paint_target(self, layer, false)
		layer.set_meta(&"fair_sector", sector)
		layer.name = "PropPaint%d" % sector
		_prop_paint.append(layer)
		if sector == active_sector and _next_prop_faces:
			layer.activate(_next_prop_faces)
			_next_prop_faces = null
		elif not stream_sectors or sector == active_sector:
			layer.activate(load(PropFaces.PATH % sector))
	_refuge_interior.get_node("ShelterFurniture").set_meta(&"sauce_pass_through", true)


func _index_sector_paint() -> void:
	# Streets, shortcuts and props assign their final sector after registering.
	# Keep paint_targets in network order and only switch the two districts
	# involved in a crossing. The stadium gate controls its own children.
	for sector in SECTORS.NAMES.size():
		_sector_paint.append([])
	var refuge := art.get_node("Refuge")
	for target in paint_targets:
		if target.get_parent() == _gate or target.get_parent() == refuge:
			continue
		var sector := int(target.get_meta(&"fair_sector"))
		_sector_paint[sector].append(target)
		if sector != active_sector:
			_set_scene_piece_active(target, false)


func _activate_sector(previous := -1) -> void:
	# The west and east courts adjoin hub-only market stalls. Their
	# shadows must leave with the hub when the player passes the doors.
	_paint["fair_palette"].set_shader_parameter("in_side_court", active_sector in [1, 3])
	if previous >= 0 and previous != active_sector:
		if not _prop_paint.is_empty():
			_prop_paint[previous].activate(null)
			_prop_paint[active_sector].activate(_next_prop_faces)
			_next_prop_faces = null
		for target: ContaminableObject in _sector_paint[previous]:
			_set_scene_piece_active(target, false)
		for target: ContaminableObject in _sector_paint[active_sector]:
			_set_scene_piece_active(target, true)
	for district in _details.get_children():
		_set_scene_piece_active(district, active_sector == district.sector)
	for street in _streets.get_children():
		_set_scene_piece_active(street, active_sector == street.sector)
	_woodland.set_midway_active(active_sector == 3)
	if active_sector != 0:
		_refuge_interior.leave_sector()
	_set_scene_piece_active(_refuge_interior, active_sector == 0)
	if previous > 0 and previous != active_sector:
		_restore_overview(previous)
	for sector in _overview_districts.size():
		_overview_districts[sector].visible = sector != active_sector
	if active_sector > 0:
		var far := _overview_districts[active_sector].get_node("FarCourt") as MeshInstance3D
		far.mesh = null
	for stand: Node3D in _stands.get_children():
		_set_scene_piece_active(stand, SECTORS.at_position(stand.position) == active_sector)
	for label in _vendor_labels:
		label.visible = SECTORS.at_position(label.position) == active_sector
	# District names also identify the distant buildings. The two vendor
	# signs belong to the detailed Cotton Bowl interior.
	for sign in _stadium_vendor_signs:
		sign.visible = active_sector == 4
	_update_gate()
	_update_shortcuts()
	if active_sector == 2:
		_build_livestock()
	if active_sector == 0 and DisplayServer.get_name() != "headless":
		_build_meadow()
	_build_sector_entries()
	objectives.refresh()


func write_props(refresh: bool) -> PackedFloat32Array:
	var packet := PackedFloat32Array()
	for i in loose_props.size():
		var prop := loose_props[i]
		if prop.can_process():
			prop.write_pose(packet, i, refresh)
	return packet


func read_props(data: PackedFloat32Array) -> void:
	if data.size() % LooseProp.STATE_WIDTH != 0:
		return
	for offset in range(0, data.size(), LooseProp.STATE_WIDTH):
		var index := int(data[offset])
		if index >= 0 and index < loose_props.size() and loose_props[index].can_process():
			loose_props[index].read_pose(data, offset)


func _set_scene_piece_active(piece: Node3D, enabled: bool) -> void:
	piece.visible = enabled
	piece.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED


func sector_door_near(at: Vector3) -> int:
	if not stream_sectors:
		return -1
	if active_sector > 0:
		return 0 if SECTORS.can_use_door(active_sector, 0, at) else -1
	for id in range(1, SECTORS.NAMES.size()):
		if SECTORS.can_use_door(0, id, at):
			return id
	return -1


func _build_refuge_doors() -> void:
	_refuge_doors = StaticBody3D.new()
	_refuge_doors.name = "RefugeDoors"
	_refuge_doors.set_meta(&"sauce_pass_through", true)
	add_child(_refuge_doors)
	var wall_color := Color("#a89472")
	for id in range(1, SECTORS.NAMES.size()):
		var frame := Node3D.new()
		_refuge_doors.add_child(frame)
		frame.position = SECTORS.door(0, id)
		var inward := SECTORS.inside(0, id)
		frame.rotation.y = atan2(inward.x, inward.z)
		for x in [-1.99, 1.99]:
			_box(frame, Vector3(x, 1.89, 0), Vector3(.42, 3.78, 1.22), wall_color)
		_box(frame, Vector3(0, 3.56, 0), Vector3(SECTORS.FRAME_WIDTH, .44, 1.22), wall_color)
		_box(frame, Vector3(0, 1.67, 0), Vector3(3.56, 3.34, 1.04), Color("#444038"))
		if id == 4:
			var lock := Node3D.new()
			lock.name = "FinalSectorLock"
			frame.add_child(lock)
			_box(lock, Vector3(0, 1.52, 0), Vector3(3.58, 3.04, 1.12), Color("#5d443e"))
			_add_paint_target(lock, Vector3(0, 1.52, 0), Vector3(3.58, 3.04, 1.12), 0., false)


func _build_sector_entries() -> void:
	_sector_entries = Node3D.new()
	_sector_entries.name = "SectorEntrances"
	add_child(_sector_entries)
	_portal_labels.clear()
	for id: int in [1, 2, 3, 4] if active_sector == 0 else [0]:
		var inward := SECTORS.inside(active_sector, id)
		var at := to_global(SECTORS.door(active_sector, id) + inward * .72 + Vector3.UP * 4.25)
		var label := _add_sign(SECTORS.NAMES[id], at, .43, rad_to_deg(atan2(inward.x, inward.z)), PORTAL_AREA)
		label.double_sided = false
		label.position += label.basis.x * .29
		SignArt.mount(label, SignArt.DISTRICT + id, -2.23, .665)
		label.reparent(_sector_entries)
		_portal_labels.append(label)
	_refresh_sector_lock()
	GARDEN_FENCE.build(_sector_entries, active_sector, _paint["fair_palette"])
	if active_sector == 0:
		_curbs.build(_sector_entries, active_sector, art.get_node("BigTexPlaza").curb_paths)
		_sector_entries.get_node("PlantingCurbs").material_override = _paint["fair_palette"]


func _refresh_sector_lock() -> void:
	if not is_instance_valid(_refuge_doors):
		return
	var unlocked := missions == ALL_MISSIONS
	var lock := _refuge_doors.find_child("FinalSectorLock", true, false) as Node3D
	lock.visible = not unlocked
	lock.process_mode = Node.PROCESS_MODE_DISABLED if unlocked else Node.PROCESS_MODE_INHERIT
	if active_sector != 0 or _portal_labels.size() != 4:
		return
	_portal_labels[3].text = L10n.t(SECTORS.NAMES[4]) + ("" if unlocked else L10n.t("\n잠김 · 1~3구역 완료 보고 필요"))
	FittedLabel.fit_within(_portal_labels[3], PORTAL_AREA)
	for i in _portal_labels.size():
		var tint := Color("#fff2cf")
		if i == 3:
			tint = Color("#e5edba") if unlocked else Color("#ffbf99")
		_portal_labels[i].modulate = Color("#ffda54") if tracked_sector == i + 1 else tint


func _build_meadow() -> void:
	var path := SECTORS.SCENES + "Meadow%d.tres" % active_sector if stream_sectors else MEADOW_PATH
	var layout := load(path) as Resource
	var packed := Marshalls.base64_to_raw(layout.get_meta("sites"))
	var raw := packed.decompress(layout.get_meta("site_bytes"), FileAccess.COMPRESSION_DEFLATE)
	var values := raw.to_float32_array()
	var tuft_end := int(layout.get_meta("tuft_count")) * 3
	assert(tuft_end > 0 and tuft_end < values.size() and values.size() % 3 == 0)
	var meadow := FAIR_MEADOW.new()
	meadow.name = "FairMeadow"
	var butterflies := FAIR_BUTTERFLIES.new()
	butterflies.name = "FairButterflies"
	# Both sets use the same authored coordinates. Compact the decoded data
	# before either the grass or butterfly cells are built in _ready().
	var write := 0
	var lane_tiles := {}
	for i in range(0, values.size(), 3):
		var at := FAIR_WOODLAND.planting_at(Vector3(values[i], values[i + 1], values[i + 2]), lane_tiles)
		if not at.is_finite():
			continue
		if i >= tuft_end:
			butterflies.meadow_sites.append(at)
			continue
		values[write] = at.x
		values[write + 1] = at.y
		values[write + 2] = at.z
		write += 3
	values.resize(write)
	meadow.sites = values
	_meadow_root = Node3D.new()
	_meadow_root.name = "Meadow"
	add_child(_meadow_root)
	_meadow_root.add_child(meadow)
	art.get_node("BigTexPlaza").bind_grass(meadow._material)
	meadow.include_beds(art)
	_meadow_root.add_child(butterflies)


func register_mesh_paint(view: MeshInstance3D, sector: int, shared := false) -> void:
	var target := FAIR_PAINT_MESH.new()
	var bounds := view.mesh.get_aabb()
	target.position = bounds.get_center()
	target.size = bounds.size + Vector3.ONE * .005
	target.triangles = view.mesh.get_faces()
	for i in target.triangles.size():
		target.triangles[i] -= target.position
	if shared and stream_sectors:
		target.position = to_local(view.to_global(target.position))
		_register_paint_target(self, target, true)
		target.name = "BigTexPaint"
	else:
		_register_paint_target(view, target, true)
	target.set_meta(&"fair_sector", sector)


func _build_authored_surfaces() -> void:
	var data = load(PAINT_DATA_PATH)
	assert(data != null, "Missing the authored Texas Fair paint surfaces")
	_floor_splats = data.floor_splats
	var boxes: PackedFloat32Array = data.boxes
	var arch := art.get_node("FoodStreetArch")
	for offset in range(0, boxes.size(), 8):
		if staged_loading and offset > 0 and offset % (8 * LOAD_BATCH_SIZE) == 0:
			await get_tree().process_frame
		var at := Vector3(boxes[offset], boxes[offset + 1], boxes[offset + 2])
		at = arch.align_pillar(at)
		var dimensions := Vector3(boxes[offset + 3], boxes[offset + 4], boxes[offset + 5])
		if Layout.removed(at):
			continue
		_add_paint_target(self, at + Layout.prop_shift(at), dimensions, boxes[offset + 6], boxes[offset + 7] > 0.5)
	var payload := Marshalls.base64_to_raw(data.mesh_payload)
	var meshes := payload.decompress_dynamic(32 * 1024 * 1024, FileAccess.COMPRESSION_DEFLATE).to_float32_array()
	assert(not meshes.is_empty(), "Missing the authored Texas Fair prop collision meshes")
	var cursor := 0
	var mesh_index := 0
	var lane_tiles := {}
	while cursor < meshes.size():
		if staged_loading and mesh_index > 0 and mesh_index % LOAD_BATCH_SIZE == 0:
			await get_tree().process_frame
		mesh_index += 1
		var solid := meshes[cursor] > 0.5
		var count := int(meshes[cursor + 1])
		cursor += 2
		var points := PackedVector3Array()
		points.resize(count)
		var low := Vector3.INF
		var high := -Vector3.INF
		for i in count:
			var point := Vector3(meshes[cursor], meshes[cursor + 1], meshes[cursor + 2])
			points[i] = point
			low = low.min(point)
			high = high.max(point)
			cursor += 3
		var center := (low + high) * 0.5
		var delta := Layout.prop_shift(center)
		if count == 144 and high.y > 5.0 and low.y < 0.0:
			delta = FAIR_WOODLAND.trunk_shift(points, lane_tiles)
			if not delta.is_finite():
				continue
		elif Layout.removed(center):
			continue
		var target := FAIR_PAINT_MESH.new()
		target.position = center + delta
		target.size = (high - low).max(Vector3.ONE * 0.05) + Vector3.ONE * 0.002
		for i in points.size():
			points[i] -= center
		target.triangles = points
		_register_paint_target(self, target, solid)
	var vendors: PackedFloat32Array = data.vendors
	var menu_names: PackedStringArray = data.menu_names
	for offset in range(0, vendors.size(), 11):
		var at := Vector3(vendors[offset], vendors[offset + 1], vendors[offset + 2])
		if Layout.removed(at):
			continue
		if (absf(at.x) < 65.0 and at.z > 346.0) or not GARDEN_FENCE.contains(SECTORS.at_position(at), at):
			continue
		var yaw := vendors[offset + 3]
		var sign_at := Vector3(vendors[offset + 7], vendors[offset + 8], vendors[offset + 9])
		var facing := global_basis * Vector3.BACK.rotated(Vector3.UP, yaw)
		var kiosk := sign_at.y - at.y > 2.4
		var truck := vendors[offset + 4] > 2.1
		refill_stations.append({
			"position": to_global(at),
			"facing": facing,
			"service_half_width": vendors[offset + 4],
			"kiosk": kiosk,
			"vendor_type": &"truck" if truck else (&"stall" if kiosk else &"cart"),
			"spawn_window": to_global(at) - facing * (.20 if truck else .43)
				+ Vector3.UP * (-.05 if truck else .18),
		})
		var menu := menu_names[int(vendors[offset + 6])]
		# The three vendor_sign boards in Stage3_TexasFair_build.py are 6.62 m,
		# at least 5.45 m and 2.65 m wide. Keep a margin inside their trim.
		var board_width := 6.35 if truck else (5.15 if kiosk else 2.40)
		var sign := _add_sign(MENU_CAPTIONS.get(menu, menu), to_global(sign_at),
			vendors[offset + 10], rad_to_deg(yaw), Vector2(board_width, .57))
		sign.visibility_range_end = 74.0
		_vendor_labels.append(sign)


func seed_floor_stains(floor: FloorContamination) -> void:
	# Bootstrap the same state on every peer. Later snapshots replace it,
	# including any cells washed by a player.
	const STRIDE := 7
	# Do not repeatedly upload partial masks as the loader yields.
	var was_processing := floor.is_processing()
	floor.set_process(false)
	for offset in range(0, _floor_splats.size(), STRIDE):
		if staged_loading and offset > 0 and offset % (STRIDE * LOAD_BATCH_SIZE) == 0:
			await get_tree().process_frame
		var at := Vector3(_floor_splats[offset], _floor_splats[offset + 1], _floor_splats[offset + 2])
		if Layout.removed(at):
			continue
		var sauce := int(_floor_splats[offset + 3])
		var brush := int(_floor_splats[offset + 4])
		if brush == ContaminationGrid.BRUSH_STROKE:
			var travel := Vector2(_floor_splats[offset + 5], _floor_splats[offset + 6])
			brush = ContaminationGrid.stroke_brush(travel)
		floor.paint_impact(to_global(at), -1, sauce, brush)
	# Finish the authored tiles behind the loading screen. Once input is
	# enabled, the single-tile budget belongs entirely to player impacts.
	while floor.grid.dirty:
		floor.grid.upload_if_dirty(16 if staged_loading else 0)
		if staged_loading and floor.grid.dirty:
			await get_tree().process_frame
	floor.set_process(was_processing)


func _add_paint_target(parent: Node3D, at: Vector3, dimensions: Vector3, yaw: float,
		solid: bool) -> void:
	var target := ContaminableObject.new()
	target.size = dimensions
	target.position = at
	target.rotation.y = yaw
	_register_paint_target(parent, target, solid)


func _build_barricade_paint() -> void:
	var root := Node3D.new()
	root.name = "BarricadePaint"
	add_child(root)
	# Keep the wall indices fixed across district transitions and reconnects.
	for sector in SECTORS.NAMES.size():
		var batches := GARDEN_FENCE.barricade_placements(sector)
		for mesh: Mesh in batches:
			var faces := mesh.get_faces()
			for pose: Transform3D in batches[mesh]:
				var target := FAIR_PAINT_MESH.new()
				target.position = pose * mesh.get_aabb().get_center()
				var bounds := AABB()
				for point in faces:
					var local := pose * point - target.position
					target.triangles.append(local)
					bounds = bounds.expand(local)
				target.size = (bounds.position.abs().max(bounds.end.abs()) * 2.0).max(Vector3.ONE * .05) + Vector3.ONE * .002
				_register_paint_target(root, target, false)
				target.set_meta(&"fair_sector", sector)


func _register_paint_target(parent: Node3D, target: ContaminableObject, solid: bool) -> void:
	target.name = "FairPaint%d" % paint_targets.size()
	target.paint_only = true
	target.lazy_paint = true
	target.cell_size = paint_cell_size
	target.brush_radius = paint_brush_radius
	if not solid:
		# Spray can hit a carton or a narrow trim without blocking walking.
		target.collision_layer = 2
		target.collision_mask = 0
	parent.add_child(target)
	target.set_meta(&"fair_sector", SECTORS.at_position(to_local(target.global_position)))
	paint_targets.append(target)


func raised_paint_tile(region: Rect2, origin: Vector3) -> ArrayMesh:
	return _paint_tile(region, origin, _raised_faces, _raised_buckets, 0.014)


func ground_paint_tile(region: Rect2, origin: Vector3) -> ArrayMesh:
	return _paint_tile(region, origin, _ground_faces, _ground_buckets, 0.003)


func _paint_bucket(at: Vector2) -> Vector2i:
	return Vector2i(floorf(at.x / PAINT_BUCKET_SIZE), floorf(at.y / PAINT_BUCKET_SIZE))


func _index_paint_faces(faces: PackedVector3Array) -> Dictionary[Vector2i, PackedInt32Array]:
	var bins: Dictionary[Vector2i, PackedInt32Array] = {}
	for i in range(0, faces.size(), 3):
		var a := Vector2(faces[i].x, faces[i].z)
		var b := Vector2(faces[i + 1].x, faces[i + 1].z)
		var c := Vector2(faces[i + 2].x, faces[i + 2].z)
		var low := _paint_bucket(a.min(b).min(c))
		var high := _paint_bucket(a.max(b).max(c))
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if not bins.has(cell):
					bins[cell] = PackedInt32Array()
				bins[cell].push_back(i)
	return bins


func _paint_tile(region: Rect2, origin: Vector3, faces: PackedVector3Array,
		bins: Dictionary[Vector2i, PackedInt32Array], lift: float) -> ArrayMesh:
	var world_bounds := Rect2(region.position + Vector2(origin.x, origin.z), region.size)
	var border := PackedVector2Array([world_bounds.position,
		Vector2(world_bounds.end.x, world_bounds.position.y), world_bounds.end,
		Vector2(world_bounds.position.x, world_bounds.end.y)])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_faces := false
	var low_cell := _paint_bucket(world_bounds.position)
	# The upper edge is exclusive. A tile ending exactly on a bin boundary
	# needs no candidates from the neighbouring row or column.
	var high_cell := Vector2i(ceili(world_bounds.end.x / PAINT_BUCKET_SIZE) - 1,
			ceili(world_bounds.end.y / PAINT_BUCKET_SIZE) - 1)
	var candidates: PackedInt32Array
	if low_cell == high_cell:
		candidates = bins.get(low_cell, PackedInt32Array())
	else:
		var seen := {}
		for x in range(low_cell.x, high_cell.x + 1):
			for z in range(low_cell.y, high_cell.y + 1):
				for i: int in bins.get(Vector2i(x, z), PackedInt32Array()):
					if not seen.has(i):
						seen[i] = true
						candidates.push_back(i)
		candidates.sort()
	for i in candidates:
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var pa := Vector2(a.x, a.z)
		var pb := Vector2(b.x, b.z)
		var pc := Vector2(c.x, c.z)
		var low := pa.min(pb).min(pc)
		var high := pa.max(pb).max(pc)
		if not world_bounds.intersects(Rect2(low, high - low)):
			continue
		var surf_normal := (b - a).cross(c - a).normalized()
		if absf(surf_normal.y) < 0.1:
			continue
		if surf_normal.y < 0.0:
			surf_normal = -surf_normal
		# An interior triangle needs neither polygon clipping nor triangulation.
		if low.x >= world_bounds.position.x and low.y >= world_bounds.position.y \
				and high.x <= world_bounds.end.x and high.y <= world_bounds.end.y:
			var points := [a, b, c] if (pb - pa).cross(pc - pa) > 0.0 else [a, c, b]
			for point: Vector3 in points:
				surface.set_normal(surf_normal)
				surface.set_uv((Vector2(point.x, point.z) - world_bounds.position) / world_bounds.size)
				surface.add_vertex(point + Vector3.UP * lift - origin)
			has_faces = true
			continue
		var projected := PackedVector2Array([pa, pb, pc])
		for patch: PackedVector2Array in Geometry2D.intersect_polygons(projected, border):
			for index in Geometry2D.triangulate_polygon(patch):
				var point := patch[index]
				var height := a.y - (surf_normal.x * (point.x - a.x) +
					surf_normal.z * (point.y - a.z)) / surf_normal.y
				surface.set_normal(surf_normal)
				surface.set_uv((point - world_bounds.position) / world_bounds.size)
				surface.add_vertex(Vector3(point.x, height + lift, point.y) - origin)
				has_faces = true
	return surface.commit() if has_faces else null


func _style_surfaces(piece: MeshInstance3D, aftermath: bool) -> void:
	var balloon_breeze := piece.name.begins_with("EntranceBalloons")
	var grass_blades := piece.name.begins_with("GrassBlades_")
	var compact_grass := piece.name.begins_with("GrassBlades_EntranceUnderstory")
	if aftermath or grass_blades:
		# Include the bounds so the nearest edge stays visible at the draw distance.
		var size := piece.get_aabb().size * piece.global_basis.get_scale().abs()
		var draw_distance := 30.0 if grass_blades else 65.0
		piece.visibility_range_end = draw_distance + size.length() * 0.5
		piece.visibility_range_end_margin = 5.0
	if balloon_breeze:
		piece.extra_cull_margin = 1.0
	elif grass_blades:
		piece.extra_cull_margin = 0.6
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var grass_key := "wind_understory" if compact_grass else "wind_grass"
		if not _paint.has(grass_key):
			var grass_material := ShaderMaterial.new()
			grass_material.shader = GRASS_WIND
			art.get_node("BigTexPlaza").bind_grass(grass_material)
			grass_material.set_shader_parameter("ground_weights", GROUND_WEIGHTS)
			grass_material.set_shader_parameter("wind_strength", 0.67 if compact_grass else 1.0)
			grass_material.set_shader_parameter("woodland_tint", WOODLAND_TINT)
			grass_material.set_shader_parameter("woodland_blend", 0.74 if compact_grass else 0.54)
			_paint[grass_key] = grass_material
		piece.material_override = _paint[grass_key]
		return
	if not balloon_breeze and piece.name != &"BigTex":
		piece.lod_bias = 0.45
	for surface in piece.mesh.get_surface_count():
		var base := piece.mesh.surface_get_material(surface) as StandardMaterial3D
		if base == null:
			continue
		var key := "balloon" if balloon_breeze else "fair_palette"
		if not _paint.has(key):
			var material := ShaderMaterial.new()
			material.shader = FAIR_SURFACE
			material.set_shader_parameter("balloon_breeze", balloon_breeze)
			material.set_shader_parameter("fair_sun_depth", FAIR_SUN_DEPTH)
			material.set_shader_parameter("fair_sun_coverage", FAIR_SUN_COVERAGE)
			material.set_shader_parameter("fairground_shade", FAIRGROUND_SHADE)
			var crop := Layout.SHADE_BOUNDS
			material.set_shader_parameter("shade_rect", Vector4(crop.position.x, crop.position.y,
					crop.size.x, crop.size.y))
			if not balloon_breeze:
				var strip := Layout.COURT_EDGE_BOUNDS
				material.set_shader_parameter("court_edge_shade", COURT_EDGE_SHADE)
				material.set_shader_parameter("court_edge_rect", Vector4(strip.position.x, strip.position.y,
						strip.size.x, strip.size.y))
			material.set_shader_parameter("woodland_tint", WOODLAND_TINT)
			_paint[key] = material
		piece.set_surface_override_material(surface, _paint[key])


func spawn_position(slot: int) -> Vector3:
	if stream_sectors and active_sector != 0:
		return SECTORS.arrival(active_sector, 0, slot)
	const STARTS := [Vector2.ZERO, Vector2(-3, 0), Vector2(3, 0), Vector2(0, 3)]
	var offset: Vector2 = STARTS[slot % 4]
	return _entrance_spawn + Vector3(offset.x, MayoPlayer.CAPSULE_HEIGHT * 0.5, offset.y)


func _marker(marker_name: String) -> Node3D:
	var node := art.find_child(marker_name, true, false) as Node3D
	assert(node != null, "Missing Texas Fair marker %s" % marker_name)
	return node


func _add_sign(text: String, at: Vector3, height: float, heading := 0.0, area := Vector2.ZERO) -> Label3D:
	var sign: Label3D = Label3D.new() if area == Vector2.ZERO else FittedLabel.new()
	if sign is FittedLabel:
		sign.area = area
	sign.text = text
	Lettering.print_on(sign)
	sign.outline_size = 6
	sign.pixel_size = height / (Lettering.PRINT_SIZE * .88)
	sign.modulate = Color("fff2cf")
	sign.rotation_degrees.y = heading
	sign.double_sided = true
	add_child(sign)
	sign.global_position = at
	return sign


func _build_gate() -> void:
	_gate = AnimatableBody3D.new()
	_gate.name = "CottonBowlServiceGate"
	# Mission state moves this gate directly. Physics synchronization would
	# reset the authored transform to the body's previous physics position.
	_gate.sync_to_physics = false
	_gate.position = to_local(_marker("StadiumGate").global_position)
	_gate_y = _gate.position.y
	_gate.rotation_degrees.y = -27.6
	add_child(_gate)
	_box(_gate, Vector3(0, 4, 0), Vector3(19, 8, 1.08), Color("414b4d"), true)
	_add_paint_target(_gate, Vector3(0, 4, 0), Vector3(19, 8, 1.51), 0.0, false)
	for section in 4:
		var x := -7.125 + 4.75 * section
		_box(_gate, Vector3(x, 4, 0.62), Vector3(4.54, 7.7, 0.18), Color("667071"))
		for wing in [-1, 1]:
			var brace := _box(_gate, Vector3(x, 4, 0.75), Vector3(8.8, 0.31, 0.28),
				Color("454d4c"))
			brace.rotation_degrees.z = 59.0 * wing
	_update_gate()


func _build_boundary() -> void:
	for side in [-1, 1]:
		var wall := StaticBody3D.new()
		add_child(wall)
		_box(wall, Vector3(20.0 + side * 933.0, 10, 0), Vector3(2, 24, 1330),
			Color.TRANSPARENT, true)
		_box(wall, Vector3(20.0, 10, side * 663.0), Vector3(1870, 24, 2),
			Color.TRANSPARENT, true)


func _box(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color,
		collides := false) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	visual.mesh = shape
	visual.material_override = material
	visual.visible = color.a > 0.0
	parent.add_child(visual)
	visual.position = at
	if collides:
		var hit := CollisionShape3D.new()
		var solid := BoxShape3D.new()
		solid.size = dimensions
		hit.shape = solid
		parent.add_child(hit)
		hit.position = at
	return visual


func near_target(at: Vector3) -> int:
	var special := objectives.near_action(at)
	if special >= 0:
		return special
	var near := -1
	var limit := INF
	for index in points.size():
		if not target_available(index) or not objectives.can_use(index) or not objectives.in_reach(index, at):
			continue
		var distance := at.distance_squared_to(objectives.action_point(index, at))
		if distance < limit:
			limit = distance
			near = index
	return near


func target_available(index: int) -> bool:
	if index < 0 or index >= points.size():
		return false
	if stream_sectors:
		var sector := index + 1 if index < MISSION_COUNT else (0 if index == HUB_SUPPLY else 4)
		if sector != active_sector:
			return false
	if index < MISSION_COUNT:
		return pending_mission < 0 and (missions & (1 << index)) == 0
	if index < HUB_SUPPLY:
		return (searched & (1 << (index - 3))) == 0
	return index != EXTRACTION or missions == ALL_MISSIONS


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_sector_lock()


static func _interact_text(source: String) -> String:
	var key := preload("res://scripts/game_options.gd").key_label("interact")
	return L10n.t(source).replace("[E]", "[%s]" % key)


## Text for the same target as the interact key. These go through the
## fixed HUD action strip, never the 3D sign renderer.
func action_prompt(kind: String, index: int, co_op := false, confirmed := false) -> String:
	match kind:
		"fair_sector":
			if index == 4 and missions != ALL_MISSIONS:
				return L10n.t("잠김 · 1~3구역 완료 보고 필요")
			if confirmed:
				return L10n.t("이동 확인 완료 · 팀원 확인 대기 중")
			if co_op:
				return _interact_text("[E]  이동 확인 · 팀원 모두 이곳에서 확인")
			return _interact_text("[E]  ") + L10n.t(SECTORS.NAMES[index])
		"shop":
			return _interact_text("[E]  소스 파츠 바꾸기")
		"fair_board":
			return _interact_text("[E]  작전판 보기")
		"fair_report":
			return _interact_text("[E]  미션 완료 보고")
		"fair_wait":
			return L10n.t("생존 팀원 복귀 대기 중")
		"fair_stew":
			return _interact_text("[E]  스튜 먹기 · 체력 모두 회복")
		"stew_full":
			return L10n.t("체력이 가득 찼어요")
		"texas_fair":
			if index >= TARGETS.size():
				return objectives.prompt(index)
			return _interact_text("[E]  %s") % L10n.t(TARGETS[index][1])
		"survivor":
			return _interact_text("[E]  대화 · %s") % L10n.t(FAIR_REFUGE.PEOPLE[index][0])
	return ""


func shop_point(at: Vector3) -> Vector3:
	return to_global(FAIR_REFUGE.shop_point(to_local(at)))


func refuge_shop_in_reach(at: Vector3) -> bool:
	return active_sector == 0 and contains_refuge_player(at) and FAIR_REFUGE.shop_in_reach(to_local(at))


func board_in_reach(at: Vector3) -> bool:
	return active_sector == 0 and contains_refuge_player(at) and FAIR_REFUGE.board_in_reach(to_local(at))


## The three return missions use targets 0..2. Supply and loot occupy the
## intervening slots before the stadium transmitter.
static func mission_target(sector: int) -> int:
	return EXTRACTION if sector == MISSION_COUNT + 1 else sector - 1


static func mission_title(sector: int) -> String:
	return TARGETS[mission_target(sector)][1]


func can_track_sector(sector: int) -> bool:
	if sector < 1 or sector > 4 or pending_mission >= 0:
		return false
	return missions == ALL_MISSIONS if sector == 4 else (missions & (1 << (sector - 1))) == 0


func track_sector(sector: int) -> void:
	if sector == 0 or can_track_sector(sector):
		tracked_sector = sector
		_refresh_sector_lock()


func refuge_survivor_near(at: Vector3, facing := Vector3.ZERO) -> int:
	if active_sector != 0 or not contains_refuge_player(at):
		return -1
	return _refuge_interior.nearby_survivor(to_local(at), facing)


func talk_to_refuge_survivor(index: int) -> void:
	_refuge_interior.talk(index)


func contains_refuge_player(at: Vector3) -> bool:
	return REFUGE_INTERIOR.has_point(to_local(at))


func progress_state() -> Vector3i:
	var steps := objectives.bits if is_instance_valid(objectives) else 0
	var stock: int = objectives.stock if is_instance_valid(objectives) else 0
	return Objectives.snapshot(missions, pending_mission, searched, steps, stock)


## Complete the field work and the report together. A different mission can
## still be waiting at the board, and stadium loot is independent of reports.
func debug_mission_state(mission: int, complete: bool) -> Vector3i:
	var reported := missions
	var pending := pending_mission
	var steps := objectives.bits
	var mask: int = Objectives.MISSION_STEPS[mission]
	var stock := objectives.stock
	if mission == 0:
		steps &= ~(Objectives.OIL_MASK | Objectives.WHEEL_MASK)
	elif mission == 1:
		steps &= ~Objectives.PIG_MASK
		if not complete:
			stock = 0
	if complete:
		reported |= 1 << mission
		if pending == mission:
			pending = -1
		steps |= mask
	else:
		reported &= ~(1 << mission)
		# Removing a prerequisite also cancels the stadium transmission.
		steps &= ~(mask | Objectives.RADIO | Objectives.TRANSMITTING | Objectives.BAR_MASK)
	return Objectives.snapshot(reported, pending, searched, steps, stock)


func apply_state(new_progress: int, new_searched: int, wheel := 0) -> void:
	var previous := missions
	missions = new_progress & ALL_MISSIONS
	var awaiting := ((new_progress & Objectives.PENDING_MASK) >> MISSION_COUNT) - 1
	pending_mission = awaiting if awaiting >= 0 and awaiting < MISSION_COUNT \
			and (missions & (1 << awaiting)) == 0 else -1
	if not can_track_sector(tracked_sector):
		tracked_sector = 0
	searched = new_searched & ((1 << Objectives.SEARCH_BITS) - 1)
	if is_instance_valid(objectives):
		objectives.apply_stock(Objectives.unpack_stock(new_progress, new_searched))
		objectives.apply(Objectives.unpack_steps(new_progress, new_searched, wheel), previous != missions)
	_update_gate()
	_update_shortcuts()
	_refresh_sector_lock()


func _update_shortcuts() -> void:
	if not is_instance_valid(_shortcuts):
		return
	for gate in _shortcuts.get_children():
		var mission: int = gate.mission
		_set_scene_piece_active(gate, not stream_sectors or active_sector == mission + 1)
		# Returning to report must already be possible via the new passage.
		var opened := pending_mission == mission or (missions & (1 << mission)) != 0
		gate.set_open(opened)


func _update_gate() -> void:
	# The shelter door, this collider and extraction all use the same reports.
	if not is_instance_valid(_gate):
		return
	var open := missions == ALL_MISSIONS
	_gate.position.y = _gate_y + (8.35 if open else 0.0)
	# Keep the old, closed physics body out of the newly loaded district even
	# before the physics server processes the lift on the next tick.
	_set_scene_piece_active(_gate, not open and (not stream_sectors or active_sector == 4))


## The board stays readable after returning to the shelter mid-transmission.
## Once the radio is on, the next live action replaces the gate announcement.
func extraction_hint(in_shelter := false) -> String:
	var sector := MISSION_COUNT + 1
	var step := objectives.next_step(sector) if is_instance_valid(objectives) else ""
	if not step.is_empty():
		return L10n.t(SECTORS.NAMES[sector]) + "\n" + step
	if in_shelter:
		return L10n.t("중앙 대피소\n4구역 · 코튼 볼 출입구 개방")
	return L10n.t("코튼 볼 서비스 게이트 개방\n경기장 안쪽으로 이동해 구조 요청")


func objective_text() -> String:
	if is_instance_valid(objectives):
		var task_hint := objectives.hint()
		if not task_hint.is_empty():
			return task_hint
	if active_sector == 0 and can_track_sector(tracked_sector):
		var task := objectives.next_step(tracked_sector) if is_instance_valid(objectives) else ""
		if task.is_empty():
			task = L10n.t(mission_title(tracked_sector))
		var direction := L10n.t(SECTORS.NAMES[tracked_sector])
		if tracked_sector <= MISSION_COUNT:
			direction += "\n" + L10n.t(MISSION_DIRECTIONS[tracked_sector - 1])
		return direction + "\n" + task
	if missions == ALL_MISSIONS:
		return extraction_hint(stream_sectors and active_sector == 0)
	if pending_mission >= 0:
		return _interact_text("%s 완료\n생존 팀원 전원 중앙 대피소 복귀\n작전판에서 [E] 보고") % L10n.t(mission_title(pending_mission + 1))
	if stream_sectors and active_sector > 0:
		var mission := active_sector - 1
		var task: String = L10n.t(mission_title(active_sector)) if (missions & (1 << mission)) == 0 else L10n.t("완료 · 중앙 대피소로 돌아가기")
		return L10n.t(SECTORS.NAMES[active_sector]) + "\n" + task
	var open := PackedStringArray()
	for i in MISSION_COUNT:
		if (missions & (1 << i)) == 0:
			open.append(L10n.t(MISSION_DIRECTIONS[i]))
	var hub := L10n.t("중앙 대피소") if stream_sectors else L10n.t("빅 텍스 광장 · 중앙 대피소")
	return hub + "\n" + "\n".join(open)
