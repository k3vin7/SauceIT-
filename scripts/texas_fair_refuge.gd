extends Node3D

const HUMANS := preload("res://scripts/human_models.gd")
const Dialogue := preload("res://scripts/survivor_dialogue.gd")
const Turn := preload("res://scripts/texas_survivor_turn.gd")
const SHOP := Vector3(-15, 0, 130)
const SHOP_TOP := Vector3(8.8, .28, 2.1)
const SHOP_EDGE := SHOP.z - SHOP_TOP.z * .5
# A place to stand in front of the counter, independent of the reach test.
const SHOP_FRONT := Vector3(SHOP.x, MayoPlayer.CAPSULE_HEIGHT * .5, SHOP_EDGE - 1.0)
const SIGN := preload("res://scripts/world_sign.gd")
const Atlas := preload("res://scripts/texas_mission_atlas.gd")
const SHOP_REACH := 1.35
const TALK_REACH := 1.85
const BOARD_DESK := Vector3(7, 0, 111)
const BOARD_TOP := Vector3(6.5, .19, 2.35)
const BOARD_EDGE := BOARD_DESK.z + BOARD_TOP.z * .5
const BOARD_CENTER := BOARD_DESK + Vector3(0, 2.355, -1.42)
const BOARD_SIZE := Vector3(5.82, 1.95, .14)
const BOARD_TITLE := BOARD_DESK + Vector3(0, 4.29, -.19)
const BOARD_TITLE_SIZE := Vector2(5.6, 1.32)
# Printed pins and notices are in sector order, relative to the desk.
const BOARD_MAP := Rect2(-2.46, 1.485, 2.61, 1.74)
const PRINT_Z := -1.304
const PIN_Z := -1.25
const PIN_FACE_Z := PIN_Z + .043 + .014
const PIN_WIDTH := .247
const BOARD_NOTES := [Vector2(1.44, 2.89), Vector2(1.44, 2.35), Vector2(1.44, 1.81)]
const BOARD_NOTE_SIZE := Vector3(2.04, .415, .06)
const BOARD_CAPTION_SIZE := Vector2(1.92, .216)
const REPORT_TOP := Vector3(4.77, .17, 2)
const FRAME := Color("#3c5357")
const CANVAS := Color("#a9a082")
const WOOD := Color("#805e45")
const CRATE := Color("#9c754e")
const BLUE := Color("#526b74")
const MAROON := Color("#835049")
const VILLAGE := preload("res://scripts/tomatina_village_art.gd")
const RATIONS_KIT := "res://assets/props/Stage3_TexasFair/RationStation/Stage3_RationStation.glb"
const STEW_SHADER := preload("res://assets/props/Stage3_TexasFair/RationStation/stew_surface.gdshader")
const STEW_SIMMER := preload("res://assets/props/Stage3_TexasFair/RationStation/stew_simmer.wav")
const SERVING_COUNTER_TOP := .96
const SERVING_COUNTER_WIDTH := 7.75
const SERVING_COUNTER_DEPTH := 1.83
const SERVING_AT := Vector3(-7, 0, 111)
const SERVING_EDGE := SERVING_AT.z + SERVING_COUNTER_DEPTH * .5
const SERVING_STAFF := [4, 5]
const STOCKPOT_RADIUS := .80
const STOCKPOT_COUNTER_GAP := .06
const PEOPLE := [
	["정비 담당", "Vendor", 2, Vector3(-20.2, .095, 129.4), 144.0,
		"작업대에서 해금한 소스 파츠를 사거나 바꿔 끼울 수 있어요."],
	["구호 담당", "Woman", 3, Vector3(16.35, .095, 126.35), 180.0,
		"급수 설비만 돌아오면 이쪽 간이 침상부터 정리할 수 있어요."],
	["박람회 직원", "Man", 3, Vector3(-18.6, .095, 112.8), 23.0,
		"밖에 나갈 땐 팀원들과 같은 출입구 앞에 모이세요."],
	["대피한 관람객", "Grandfather", 2, Vector3(18.4, .095, 112.5), -18.0,
		"무전기가 돌아오면 코튼 볼 쪽에 구조 요청을 보낼 수 있을 겁니다."],
	["배식 담당", "Cook", 2, Vector3(-8.6, .095, 108.85), 0.0,
		"따뜻한 물이 얼마 안 남았어요. 먼저 아이들부터 챙길게요."],
	["주방 보조", "Vendor", 1, Vector3(-5, .095, 108.8), 13.0,
		"밖에서 쓸 수 있는 밀봉 물통을 찾으면 여기로 가져와 주세요."],
	["아이를 데려온 관람객", "Woman", 1, Vector3(-7.2, .095, 113.85), 180.0,
		"아이랑 안쪽에 있을게요. 입구를 비워둬야 다른 사람도 들어올 수 있어요."],
	["푯말을 보는 아이", "Boy", 2, Vector3(-5.2, .095, 113.45), -140.0,
		"저쪽에 종이로 만든 놀이공원 지도가 있어요."],
	["접수 담당", "Man", 2, Vector3(10.9, .095, 109.2), -15.0,
		"구역에서 돌아온 팀은 가운데 보급대에 보고해 주세요."],
	["지도 앞의 관람객", "Girl", 3, Vector3(10.5, .095, 113), -135.0,
		"빅 텍스 아저씨는 여기서도 보였으면 좋겠어요."],
	["수송 자원봉사자", "Man", 1, Vector3(-9.05, .095, 131.68), -26.0,
		"장비랑 응급 물품 사이에 통로를 남겨 뒀어요. 상자는 벽 쪽에 둘게요."],
	["응급 구호 자원봉사자", "Woman", 2, Vector3(12.7, .095, 126.9), 180.0,
		"침상 사이로는 천천히 지나가 주세요. 막 잠든 사람들이 있어요."],
	["기다리는 관람객", "Grandmother", 2, Vector3(22, .095, 125.8), -90.0,
		"밖이 잠잠해지면 먼저 가족들한테 연락하고 싶어요."],
	["앉아 쉬는 관람객", "Grandfather", 1, Vector3(-22, .095, 126.1), 90.0,
		"여기 들어와서야 한숨 돌리네요. 서쪽 길은 조심하세요."],
	["쉬고 있는 학생", "Girl", 1, Vector3(22, .095, 110.7), -90.0,
		"구조대가 오면 제일 먼저 부모님한테 전화할 거예요."],
	["매대 주인", "Vendor", 3, Vector3(-22, .095, 110.2), 90.0,
		"어제까지만 해도 저기 푸드트럭 앞에 줄이 길었는데 말이에요."],
	["물품 분류 담당", "Cook", 3, Vector3(8.3, .095, 130.9), 125.0,
		"담요는 안쪽에, 구급 상자는 침상 옆에 모아두고 있어요."],
	["대피한 아이", "Boy", 3, Vector3(-10.9, .095, 125.1), 24.0,
		"바깥에서 뛰어오다가 모자를 놓쳤는데, 여기 있는 게 더 안전하대요."],
]
const SEATED := [12, 13, 14, 15]
# The sorting volunteer (Cook 3) already wears a toque.
const VOLUNTEER_HELMETS := [0, 2, 10]

var board_pins := PackedVector2Array()
var _printed_atlas: Atlas
var _performers: Array[AnimationPlayer] = []
var _turns: Array[Turn] = []

var _talk: Dialogue
var _talk_left := 0.0
var _talking_to := -1


func build(fair) -> void:
	var furniture := StaticBody3D.new()
	furniture.name = "ShelterFurniture"
	furniture.collision_mask = 0
	add_child(furniture)
	var station := SHOP
	fair._box(furniture, station + Vector3.UP * 1.08, SHOP_TOP, WOOD, true)
	fair._box(furniture, station + Vector3(0, .51, 0), Vector3(8.4, 1.0, 1.75), FRAME, true)
	fair._box(furniture, station + Vector3(0, 2.205, .84), Vector3(SHOP_TOP.x, 2.03, .16), FRAME)
	for index in 5:
		var x := -3.4 + 1.7 * index
		var color := [Color("#e9d9a2"), Color("#a67632"), Color("#496e72")][index % 3] as Color
		fair._box(furniture, station + Vector3(x, 1.31, -.15), Vector3(.7, .23, 1.0), color)
		fair._box(furniture, station + Vector3(x, 1.54, .30), Vector3(.35, .45 + .09 * index, .43), color.darkened(.16))
		fair._box(furniture, station + Vector3(x, 1.69 + .09 * index, -.07),
			Vector3(.34, .34, .81), color)
		fair._box(furniture, station + Vector3(x, 2.58, .75), Vector3(.97, .18, .03), color)
	for x: float in [-18.5, -15, -11.5]:
		fair._box(furniture, Vector3(x, .82, 133.12), Vector3(3.1, 1.6, 1.65), FRAME, true)
		fair._box(furniture, Vector3(x, 1.68, 133.12), Vector3(3.25, .16, 1.75), WOOD)
		fair._box(furniture, Vector3(x, 2.05, 133.12), Vector3(1.2, .58, .82), CRATE)
	var sign := SIGN.mount(self, "소스 파츠 작업대", station + Vector3(0, 2.94, .75), Vector2(5.2, .43))
	sign.rotation.y = PI
	sign.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	for x: float in [10, 13.5, 17, 20.5]:
		var cot := Vector3(x, 0, 130)
		fair._box(furniture, cot + Vector3.UP * .56, Vector3(1.55, .20, 3.6), FRAME, true)
		fair._box(furniture, cot + Vector3.UP * .72, Vector3(1.48, .18, 3.35), CANVAS)
		fair._box(furniture, cot + Vector3(0, .86, 1.1), Vector3(1.25, .17, .67), Color("#dbcbb1"))
		var blanket := BLUE if x == 10 or x == 20.5 else Color("#747a61")
		fair._box(furniture, cot + Vector3(0, .85, -.48), Vector3(1.49, .11, 1.65), blanket)
		for side: float in [-1.0, 1.0]:
			fair._box(furniture, cot + Vector3(side * .66, .24, -1.45), Vector3(.12, .49, .16), FRAME)
			fair._box(furniture, cot + Vector3(side * .66, .24, 1.45), Vector3(.12, .49, .16), FRAME)
	_counter_sign(fair, furniture, "응급 처치 · 휴식", Vector3(14.5, 5.2, 133.7), Vector2(4.4, .77))
	fair._box(furniture, Vector3(15.25, 1.72, 132.96), Vector3(14.55, 2.4, .15), Color("#879588"))
	for x: float in [7.98, 12.83, 17.68, 22.52]:
		fair._box(furniture, Vector3(x, 1.48, 132.96), Vector3(.13, 2.96, .19), FRAME)
	for x: float in [10, 19.15]:
		fair._box(furniture, Vector3(x, .62, 127), Vector3(1.35, 1.23, 1.1), FRAME, true)
		fair._box(furniture, Vector3(x, 1.29, 127), Vector3(1.42, .12, 1.16), CANVAS)
		fair._box(furniture, Vector3(x, 1.505, 127), Vector3(.57, .31, .49), Color("#dbcbb1"))
		fair._box(furniture, Vector3(x, 1.668, 127), Vector3(.37, .016, .115), MAROON)
		fair._box(furniture, Vector3(x, 1.668, 127), Vector3(.115, .016, .37), MAROON)

	for side: float in [-1.0, 1.0]:
		for z: float in [110, 126]:
			fair._box(furniture, Vector3(side * 22, .60, z), Vector3(1.34, .22, 4.1), WOOD, true)
			fair._box(furniture, Vector3(side * 22.58, 1.11, z), Vector3(.18, .69, 4.1), WOOD)
			for tip: float in [-1.56, 1.56]:
				fair._box(furniture, Vector3(side * 22, .29, z + tip), Vector3(.98, .58, .16), FRAME)
		for index in 2:
			var at := Vector3(side * (18.88 + 2.17 * index), .645, 106.85)
			fair._box(furniture, at, Vector3(1.85, 1.1, 1.65), CRATE, true)
			fair._box(furniture, at + Vector3(0, .13, .835), Vector3(1.74, .13, .04), CANVAS)
			if index % 2 == 0:
				fair._box(furniture, at + Vector3.UP * .96, Vector3(1.52, .79, 1.43), WOOD, true)
		for z: float in [111, 131]:
			var light := OmniLight3D.new()
			light.position = Vector3(side * 7, 8.18, z)
			light.omni_range = 16.0
			light.light_energy = .44
			light.light_color = Color("#ffdfae")
			add_child(light)

	_build_common_area(fair, furniture)
	# The headless renderer discards MultiMesh instance transforms. Let the
	# paint baker read the original boxes before they become render batches.
	if not fair.has_meta(&"bake_prop_paint"):
		_batch_furniture(furniture)
	for index in PEOPLE.size():
		var entry: Array = PEOPLE[index]
		var guest := HUMANS.make(entry[1], entry[2])
		guest.name = "ShelterSurvivor%d" % index
		guest.position = entry[3]
		guest.rotation_degrees.y = entry[4]
		add_child(guest)
		var helmet := guest.find_child("FireHelmet", true, false) as Node3D
		if helmet != null:
			helmet.visible = index in VOLUNTEER_HELMETS
		var mug := guest.find_child("BeerMug", true, false) as Node3D
		if mug != null:
			mug.visible = index in [12, 13]
		var child := HUMANS.is_child(entry[1])
		if index in SEATED:
			# The bench top is at .71. Let the knees clear its front edge.
			guest.position.y = .81 - 1.26 * guest.scale.y if child else -.411
			guest.position.x += signf(-guest.position.x) * (.46 if child else .32)
		var player := guest.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_performers.append(player)
		var turn := Turn.new()
		turn.setup(guest, index in SEATED)
		_turns.append(turn)
		_play_survivor(index, false)
		player.advance(fmod(.83 * index, player.current_animation_length))


func _batch_furniture(furniture: StaticBody3D) -> void:
	var by_color := {}
	for child in furniture.get_children():
		var view := child as MeshInstance3D
		if view == null or not (view.mesh is BoxMesh):
			continue
		var tint: Color = view.material_override.albedo_color
		if not by_color.has(tint):
			by_color[tint] = []
		var box := view.mesh as BoxMesh
		by_color[tint].append(Transform3D(view.basis.scaled_local(box.size), view.position))
		view.free()
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	for tint: Color in by_color:
		var placements: Array = by_color[tint]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = unit_box
		batch.instance_count = placements.size()
		for index in placements.size():
			batch.set_instance_transform(index, placements[index])
		var material := StandardMaterial3D.new()
		material.albedo_color = tint
		material.roughness = 1.0
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = material
		furniture.add_child(view)


func _build_common_area(fair, furniture: StaticBody3D) -> void:
	var serving := SERVING_AT
	var worktop_thickness := .16
	var base_height := SERVING_COUNTER_TOP - worktop_thickness
	fair._box(furniture, serving + Vector3.UP * (base_height / 2.0),
		Vector3(7.5, base_height, 1.55), FRAME, true)
	fair._box(furniture, serving + Vector3.UP * (SERVING_COUNTER_TOP - worktop_thickness / 2.0),
		Vector3(SERVING_COUNTER_WIDTH, worktop_thickness, SERVING_COUNTER_DEPTH), WOOD, true)
	fair._box(furniture, serving + Vector3(0, .43, .8), Vector3(5.6, .49, .035), MAROON)
	_build_ration_station(fair, furniture, serving)
	_counter_sign(fair, furniture, "식수 · 배식", Vector3(-7, 3.82, 110.83), Vector2(6.4, 1.32))

	var coordination := BOARD_DESK
	fair._box(furniture, coordination + Vector3.UP * .93, BOARD_TOP, WOOD, true)
	for x: float in [-2.65, 2.65]:
		fair._box(furniture, coordination + Vector3(x, .44, 0), Vector3(.16, .86, 1.95), FRAME)
	fair._box(furniture, coordination + Vector3(-.55, 1.034, -.21), Vector3(3.4, .019, 1.27), CANVAS)
	fair._box(furniture, coordination + Vector3(2.43, 1.16, -.51), Vector3(.74, .26, .51), FRAME)
	fair._box(furniture, coordination + Vector3(2.69, 1.63, -.66), Vector3(.043, .79, .047), FRAME)
	for strip in 4:
		fair._box(furniture, coordination + Vector3(-1.65 + strip * .72, 1.050, -.21),
			Vector3(.041, .018, 1.13), BLUE)
	# A paper map and three notes sit behind the radio.
	for x: float in [-2.92, 2.92]:
		fair._box(furniture, coordination + Vector3(x, 1.67, -1.42), Vector3(.11, 3.33, .16), FRAME)
	fair._box(furniture, BOARD_CENTER, BOARD_SIZE, FRAME)
	if not fair.has_meta(&"bake_mission_board"):
		_build_print(fair, furniture)
	for i in BOARD_NOTES.size():
		var note := coordination + Vector3(BOARD_NOTES[i].x, BOARD_NOTES[i].y, -1.31)
		fair._box(furniture, note, BOARD_NOTE_SIZE, Color("f4dfbe"))
		fair._box(furniture, note + Vector3(0, .17, .06), Vector3(.16, .105, .025), MAROON)
		var caption := SIGN.mount(self, fair.mission_title(i + 1),
			note + Vector3(0, -.025, .038), BOARD_CAPTION_SIZE, Color("293e3b"))
		caption.visibility_range_end = 15.
		caption.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_counter_sign(fair, furniture, "텍사스 작전판", BOARD_TITLE, BOARD_TITLE_SIZE)
	_build_report_desk(fair, furniture)
	_build_supplies(furniture)


func _build_print(fair, furniture: StaticBody3D) -> void:
	_printed_atlas = load(Atlas.PRINT_PATH) as Atlas
	var center := BOARD_MAP.get_center()
	var at := BOARD_DESK + Vector3(center.x, center.y, -1.33)
	fair._box(furniture, at, Vector3(BOARD_MAP.size.x + .10, BOARD_MAP.size.y + .10, .04), Color("f4dfbe"))
	var poster := Sprite3D.new()
	poster.name = "TexasMissionPrint"
	poster.texture = _printed_atlas.map
	poster.pixel_size = BOARD_MAP.size.x / _printed_atlas.map.get_width()
	poster.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	poster.position = BOARD_DESK + Vector3(center.x, center.y, PRINT_Z)
	poster.visibility_range_end = 30.
	add_child(poster)
	for uv in _printed_atlas.pins:
		var pin := BOARD_MAP.position + Vector2(uv.x, 1. - uv.y) * BOARD_MAP.size
		board_pins.append(pin)
		var marker := BOARD_DESK + Vector3(pin.x, pin.y, PIN_Z)
		fair._box(furniture, marker, Vector3(PIN_WIDTH, PIN_WIDTH, .078), Color("f4dfbe"))
		fair._box(furniture, marker + Vector3.BACK * .043, Vector3(.212, .212, .028), Color("ae3725"))
		var number := SIGN.mount(self, str(board_pins.size()), marker + Vector3.BACK * .064, Vector2(.17, .19))
		number.visibility_range_end = 12.


func _counter_sign(fair, furniture: StaticBody3D, text: String, at: Vector3, size: Vector2) -> void:
	fair._box(furniture, at, Vector3(size.x, size.y, .39), Color("19363c"))
	fair._box(furniture, at + Vector3.DOWN * size.y * .5, Vector3(size.x + .06, .08, .43), CRATE)
	for side: float in [-1, 1]:
		var height := at.y - 1.02
		fair._box(furniture, at + Vector3(side * (size.x * .5 - .1), -height * .5, 0),
			Vector3(.092, height, .092), FRAME)
		var label := SIGN.mount(self, text, at + Vector3.BACK * side * .211, size - Vector2(.28, .13))
		label.rotation.y = PI if side < 0 else 0.0
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _build_report_desk(fair, furniture: StaticBody3D) -> void:
	var at: Vector3 = fair.art.get_node("HubSupply").position
	at.y = 0.0
	fair._box(furniture, at + Vector3.UP * .55, Vector3(4.5, 1.01, 1.81), BLUE, true)
	fair._box(furniture, at + Vector3.UP * 1.135, REPORT_TOP, WOOD, true)
	for side: float in [-1, 1]:
		fair._box(furniture, at + Vector3(0, .57, side * .92), Vector3(3.96, .6, .046), MAROON)
		fair._box(furniture, at + Vector3(0, .815, side * .95), Vector3(3.96, .07, .02), CRATE)
	fair._box(furniture, at + Vector3(-.22, 1.235, 0), Vector3(1.88, .03, 1.31), Color("efdbb5"))
	for i in 5:
		fair._box(furniture, at + Vector3(-.22, 1.26, -.42 + .19 * i), Vector3(1.56, .018, .036), BLUE)
	fair._box(furniture, at + Vector3(1.43, 1.35, .53), Vector3(.74, .26, .51), FRAME)
	fair._box(furniture, at + Vector3(1.63, 1.875, .41), Vector3(.054, .79, .054), FRAME)
	for i in 3:
		var x := -1.55 + .48 * i
		fair._box(furniture, at + Vector3(x, 1.38, -.5), Vector3(.35, .32, .35), [BLUE, CRATE, MAROON][i])
		fair._box(furniture, at + Vector3(x, 1.56, -.5), Vector3(.33, .044, .33), CANVAS)
	_counter_sign(fair, furniture, fair.TARGETS[fair.HUB_SUPPLY][1], at + Vector3.UP * 2.87, Vector2(2.92, .50))


func _build_ration_station(fair, furniture: StaticBody3D, serving: Vector3) -> void:
	var stockpot_at := serving + Vector3(
		-(SERVING_COUNTER_WIDTH / 2.0 + STOCKPOT_RADIUS + STOCKPOT_COUNTER_GAP), .052, 0)
	var kitchen := (load(RATIONS_KIT) as PackedScene).instantiate() as Node3D
	kitchen.name = "RationStation"
	furniture.add_child(kitchen)
	var positions := {
		&"Stockpot": stockpot_at,
		&"StewSurface": stockpot_at,
		&"StewGarnish": stockpot_at,
		&"CannedRations": serving + Vector3(-1.5, SERVING_COUNTER_TOP + .002, -.17),
		&"ServingTrays": serving + Vector3(2.24, SERVING_COUNTER_TOP + .002, .24),
	}
	for view: MeshInstance3D in kitchen.find_children("*", "MeshInstance3D", true, false):
		view.position = positions[view.name]
		fair._setup_mesh(view)
	var stew := kitchen.get_node("StewSurface") as MeshInstance3D
	var simmer := ShaderMaterial.new()
	simmer.shader = STEW_SHADER
	stew.material_override = simmer
	_add_kitchen_simmer(stew)

	var hit := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = STOCKPOT_RADIUS
	shape.height = 1.98
	hit.shape = shape
	hit.position = stockpot_at + Vector3.UP * (shape.height / 2.0)
	furniture.add_child(hit)
	_add_kitchen_steam(kitchen, stockpot_at + Vector3.UP * 1.90)


func _add_kitchen_simmer(stew: MeshInstance3D) -> void:
	var loop := STEW_SIMMER.duplicate() as AudioStreamWAV
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var voice := AudioStreamPlayer3D.new()
	voice.name = "StewSimmer"
	voice.position = stew.mesh.get_aabb().get_center()
	voice.stream = loop
	voice.bus = &"SFX"
	voice.volume_db = -7.0
	voice.unit_size = 1.65
	voice.max_distance = 8.0
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	stew.add_child(voice)
	stew.visibility_changed.connect(func(): voice.playing = stew.is_visible_in_tree())
	voice.playing = stew.is_visible_in_tree()


func _add_kitchen_steam(kitchen: Node3D, at: Vector3) -> void:
	var steam := CPUParticles3D.new()
	steam.name = "StewSteam"
	steam.position = at
	steam.amount = 14
	steam.lifetime = 2.8
	steam.preprocess = 2.8
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = .43
	steam.direction = Vector3(.16, 1, -.10)
	steam.spread = 19.0
	steam.gravity = Vector3(.04, .08, 0)
	steam.initial_velocity_min = .43
	steam.initial_velocity_max = .78
	steam.scale_amount_min = .45
	steam.scale_amount_max = 1.14
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0, .22, .68, 1])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, .64),
		Color(1, 1, 1, .32), Color(1, 1, 1, 0)])
	steam.color_ramp = fade
	var soften := Gradient.new()
	soften.colors = PackedColorArray([Color(1, 1, 1, .54), Color(1, 1, 1, 0)])
	var vapor := GradientTexture2D.new()
	vapor.gradient = soften
	vapor.fill = GradientTexture2D.FILL_RADIAL
	vapor.fill_from = Vector2(.5, .5)
	vapor.fill_to = Vector2(.99, .5)
	var finish := StandardMaterial3D.new()
	finish.albedo_texture = vapor
	finish.albedo_color = Color("#efe7d4")
	finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.vertex_color_use_as_albedo = true
	finish.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var puff := QuadMesh.new()
	puff.size = Vector2(.98, 1.38)
	puff.material = finish
	steam.mesh = puff
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kitchen.add_child(steam)
	steam.emitting = steam.is_visible_in_tree()
	steam.visibility_changed.connect(func(): steam.emitting = steam.is_visible_in_tree())


func _build_supplies(furniture: StaticBody3D) -> void:
	var props := [
		["MarketBarrels", Vector3(-21.55, .095, 132.5), Vector3(2.8, 1.52, 2.3), .2],
		["MarketBarrels", Vector3(21.4, .095, 114.28), Vector3(1.5, 1.17, 1.72), -.8],
		["TomatoCrateStack", Vector3(-21.4, .095, 114.28), Vector3(2.7, 1.57, 1.52), .05],
		["TomatoCrateStack", Vector3(6.6, .095, 106.5), Vector3(2.2, 1.23, 1.28), -.18],
		["FacadeLantern", Vector3(-18.88, 2.0, 106.85), Vector3(.43, .65, .46), 0.0],
		["FacadeLantern", Vector3(18.88, 2.0, 106.85), Vector3(.43, .65, .46), 0.0],
	]
	var kit := (load(VILLAGE.KIT_PATH) as PackedScene).instantiate()
	var finishes := {}
	for prop: Array in props:
		var source := kit.find_child(prop[0], true, false) as MeshInstance3D
		var mesh := source.mesh
		var bounds := mesh.get_aabb()
		var target_size: Vector3 = prop[2]
		var basis := Basis(Vector3.UP, prop[3]).scaled_local(target_size / bounds.size)
		var foot := bounds.get_center()
		foot.y = bounds.position.y
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = VILLAGE.finish_for(prop[0], finishes)
		instance.transform = Transform3D(basis, prop[1] - basis * foot)
		furniture.add_child(instance)
		if target_size.y > 1.0:
			var hit := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = target_size * Vector3(.85, 1.0, .85)
			hit.shape = shape
			hit.position = prop[1] + Vector3.UP * target_size.y * .5
			hit.rotation.y = prop[3]
			furniture.add_child(hit)
	kit.free()


func _play_survivor(index: int, speaking: bool) -> void:
	var player := _performers[index]
	if not speaking:
		_turns[index].release()
	var clip := "Talk" if speaking else "Idle"
	if index in SEATED:
		clip = "SeatedTalk" if speaking else "Seated"
	var speed := 1.0 if speaking else .90 + .043 * (index % 6)
	player.play(clip, .18 if player.is_playing() else 0.0, speed)


## Stand at the desk, then aim at either the paper map or the notices behind it.
## Measuring reach to the board itself would put the player inside the desk.
static func board_in_reach(at: Vector3) -> bool:
	var gap := at.z - BOARD_EDGE
	return gap >= 0.0 and gap <= SHOP_REACH and absf(at.x - BOARD_DESK.x) <= BOARD_TOP.x * .5 \
		and absf(at.y - MayoPlayer.CAPSULE_HEIGHT * .5) <= 1.0


func _pin_at(hit: Vector3) -> int:
	var point := Vector2(hit.x - BOARD_DESK.x, hit.y - BOARD_DESK.y)
	for i in board_pins.size():
		var offset: Vector2 = (point - board_pins[i]).abs()
		if maxf(offset.x, offset.y) <= PIN_WIDTH * .5 + .012:
			return i + 1
	return 0


func board_point(eye: Vector3, aim: Vector3) -> Vector3:
	if aim.z >= -.25:
		return Vector3.INF
	# Close to the table the map, the heading and the papers can each fill
	# the view. Test their own planes instead of widening the NPC aim cone.
	if aim.y < -.01:
		var top := eye + aim * ((1.05 - eye.y) / aim.y)
		if absf(top.x - BOARD_DESK.x) <= BOARD_TOP.x * .5 and absf(top.z - BOARD_DESK.z) <= BOARD_TOP.z * .5:
			return top
	elif aim.y > .01:
		var title := eye + aim * ((BOARD_TITLE.z - eye.z) / aim.z)
		if absf(title.x - BOARD_TITLE.x) <= BOARD_TITLE_SIZE.x * .5 and absf(title.y - BOARD_TITLE.y) <= BOARD_TITLE_SIZE.y * .5:
			return title
	# The raised number blocks and the paper are on distinct planes.
	# Even at the ends of the desk the exposed wheel belongs to Midway.
	var front := eye + aim * ((BOARD_DESK.z + PIN_FACE_Z - eye.z) / aim.z)
	if _pin_at(front) != 0:
		return front
	var paper := eye + aim * ((BOARD_DESK.z + PRINT_Z - eye.z) / aim.z)
	if BOARD_MAP.has_point(Vector2(paper.x - BOARD_DESK.x, paper.y - BOARD_DESK.y)):
		return paper
	var face_z := BOARD_DESK.z - 1.27
	var hit := eye + aim * ((face_z - eye.z) / aim.z)
	var half := BOARD_SIZE * .5
	if absf(hit.x - BOARD_CENTER.x) > half.x + .32 or hit.y > BOARD_CENTER.y + half.y + .55 \
			or hit.y < BOARD_CENTER.y - half.y - .9:
		return Vector3.INF
	return hit.clamp(BOARD_CENTER - half, BOARD_CENTER + half)


func board_sector(hit: Vector3) -> int:
	if is_equal_approx(hit.z, BOARD_DESK.z + PIN_FACE_Z):
		return _pin_at(hit)
	var point := Vector2(hit.x - BOARD_DESK.x, hit.y - BOARD_DESK.y)
	for i in BOARD_NOTES.size():
		var offset: Vector2 = (point - BOARD_NOTES[i]).abs()
		if offset.x <= BOARD_NOTE_SIZE.x * .5 + .04 and offset.y <= .23:
			return i + 1
	if _printed_atlas and is_equal_approx(hit.z, BOARD_DESK.z + PRINT_Z) and BOARD_MAP.has_point(point):
		var uv := (point - BOARD_MAP.position) / BOARD_MAP.size
		return _printed_atlas.sector_at(Vector2(uv.x, 1. - uv.y))
	return 0


static func shop_point(at: Vector3) -> Vector3:
	return Vector3(clampf(at.x, SHOP.x - SHOP_TOP.x * .5, SHOP.x + SHOP_TOP.x * .5), 1.65, SHOP_EDGE)


static func shop_in_reach(at: Vector3) -> bool:
	if at.z > SHOP_EDGE or absf(at.y - SHOP_FRONT.y) > 1.0:
		return false
	var delta := at - shop_point(at)
	return delta.x * delta.x + delta.z * delta.z <= SHOP_REACH * SHOP_REACH


func talk_point(index: int) -> Vector3:
	var point: Vector3 = PEOPLE[index][3]
	var child := HUMANS.is_child(PEOPLE[index][1])
	if index in SEATED:
		point.x += signf(-point.x) * (.46 if child else .32)
		point.y = 1.42 if child else 1.74
	else:
		point.y = 1.58 if child else 2.16
	return point


func nearby_survivor(at: Vector3, facing := Vector3.ZERO) -> int:
	if absf(at.y - SHOP_FRONT.y) > 1.0:
		return -1
	var target := -1
	var best := INF
	for index in PEOPLE.size():
		var offset := talk_point(index) - at
		offset.y = 0.0
		var gap := offset.length_squared()
		var reach := TALK_REACH
		# Visitors can stand at the serving counter without going into
		# the kitchen. Aim at the actual speaker across the worktop.
		if index in SERVING_STAFF and at.z >= SERVING_EDGE:
			gap = Vector2(offset.x, at.z - SERVING_EDGE).length_squared()
			reach = SHOP_REACH
		if gap > reach * reach:
			continue
		var alignment := 1.0 if facing == Vector3.ZERO or offset.is_zero_approx() else facing.dot(offset.normalized())
		if alignment < .58:
			continue
		var score := gap * .13 + 1.0 - alignment
		if score < best:
			best = score
			target = index
	return target


func build_dialogue(layer: CanvasLayer) -> void:
	_talk = Dialogue.new()
	_talk.mount(layer)


func talk(index: int) -> void:
	if not is_instance_valid(_talk) or index < 0 or index >= PEOPLE.size() or is_talking_to(index):
		return
	dismiss()
	_play_survivor(index, true)
	_talking_to = index
	_update_talk_text()
	_talk.show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _talking_to >= 0:
		_update_talk_text()


func _update_talk_text() -> void:
	var entry: Array = PEOPLE[_talking_to]
	_talk.speaker.text = tr(entry[0])
	_talk.line.text = tr(entry[5])
	_talk_left = clampf(3.4 + _talk.line.text.length() * .082, 4.0, 8.0)


func is_talking_to(index: int) -> bool:
	return _talking_to >= 0 and _talking_to == index


func is_visible_dialogue() -> bool:
	return _talking_to >= 0


func dialogue_top() -> float:
	return _talk.position.y if is_visible_dialogue() else INF


func dismiss() -> void:
	if _talking_to < 0:
		return
	_play_survivor(_talking_to, false)
	_talking_to = -1
	_talk_left = 0.0
	_talk.hide()


func leave_sector() -> void:
	dismiss()
	# Processing stops outside the shelter. Don't resume an old step on re-entry.
	for turn in _turns:
		if turn.active:
			turn.reset_pose()


func update_listener(at: Vector3, enabled: bool, eye_offset := 0.) -> void:
	if _talking_to < 0:
		return
	var offset := at - talk_point(_talking_to)
	if not enabled or offset.length_squared() > 4.5 ** 2:
		dismiss()
	else:
		_turns[_talking_to].face(offset + Vector3.UP * eye_offset)


func _process(delta: float) -> void:
	if _talking_to >= 0:
		_talk_left -= delta
		if _talk_left <= 0.0:
			dismiss()
