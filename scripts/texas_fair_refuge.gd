extends Node3D

const HUMANS := preload("res://scripts/human_models.gd")
const SHOP_FRONT := Vector3(-24, 1.28, 101)
const SHOP_REACH := 2.6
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
const STOCKPOT_RADIUS := .80
const STOCKPOT_COUNTER_GAP := .06
const PEOPLE := [
	["정비 담당", "Vendor", 2, Vector3(-29.3, .05, 103.8), 180.0,
		"작업대에서 해금한 소스 파츠를 사거나 바꿔 끼울 수 있어요."],
	["구호 담당", "Woman", 3, Vector3(27, .05, 104.6), 180.0,
		"급수 설비만 돌아오면 이쪽 간이 침상부터 정리할 수 있어요."],
	["박람회 직원", "Man", 3, Vector3(-28, .05, 77), 0.0,
		"밖에 나갈 땐 팀원들과 같은 출입구 앞에 모이세요."],
	["대피한 관람객", "Grandfather", 2, Vector3(28, .05, 78), 0.0,
		"무전기가 돌아오면 코튼 볼 쪽에 구조 요청을 보낼 수 있을 겁니다."],
	["배식 담당", "Cook", 2, Vector3(-11, .05, 74.5), 0.0,
		"따뜻한 물이 얼마 안 남았어요. 먼저 아이들부터 챙길게요."],
	["주방 보조", "Vendor", 1, Vector3(-7, .05, 74.2), 13.0,
		"밖에서 쓸 수 있는 밀봉 물통을 찾으면 여기로 가져와 주세요."],
	["아이를 데려온 관람객", "Woman", 1, Vector3(-9, .05, 81.7), 180.0,
		"아이랑 안쪽에 있을게요. 입구를 비워둬야 다른 사람도 들어올 수 있어요."],
	["푯말을 보는 아이", "Boy", 2, Vector3(-6.5, .05, 81.0), -140.0,
		"저쪽에 종이로 만든 놀이공원 지도가 있어요."],
	["접수 담당", "Man", 2, Vector3(10.1, .05, 76.0), 0.0,
		"구역에서 돌아온 팀은 가운데 보급대에 보고해 주세요."],
	["지도 앞의 관람객", "Girl", 3, Vector3(13.7, .05, 79.5), -135.0,
		"빅 텍스 아저씨는 여기서도 보였으면 좋겠어요."],
	["수송 자원봉사자", "Man", 1, Vector3(-17.9, .05, 109.0), -26.0,
		"장비랑 응급 물품 사이에 통로를 남겨 뒀어요. 상자는 벽 쪽에 둘게요."],
	["응급 구호 자원봉사자", "Woman", 2, Vector3(19, .05, 102.7), 180.0,
		"침상 사이로는 천천히 지나가 주세요. 막 잠든 사람들이 있어요."],
	["기다리는 관람객", "Grandmother", 2, Vector3(35, .05, 97), -90.0,
		"밖이 잠잠해지면 먼저 가족들한테 연락하고 싶어요."],
	["앉아 쉬는 관람객", "Grandfather", 1, Vector3(-35, .05, 97.8), 90.0,
		"여기 들어와서야 한숨 돌리네요. 서쪽 길은 조심하세요."],
	["쉬고 있는 학생", "Girl", 1, Vector3(35, .05, 78.7), -90.0,
		"구조대가 오면 제일 먼저 부모님한테 전화할 거예요."],
	["매대 주인", "Vendor", 3, Vector3(-35, .05, 78.5), 90.0,
		"어제까지만 해도 저기 푸드트럭 앞에 줄이 길었는데 말이에요."],
	["물품 분류 담당", "Cook", 3, Vector3(13.2, .05, 106), -90.0,
		"담요는 안쪽에, 구급 상자는 침상 옆에 모아두고 있어요."],
	["대피한 아이", "Boy", 3, Vector3(-14, .05, 96.4), 24.0,
		"바깥에서 뛰어오다가 모자를 놓쳤는데, 여기 있는 게 더 안전하대요."],
]
const SEATED := [12, 13, 14, 15]
# The sorting volunteer (Cook 3) already wears a toque.
const VOLUNTEER_HELMETS := [0, 2, 10]

var _performers: Array[AnimationPlayer] = []

var _talk: Label3D
var _talk_left := 0.0
var _talking_to := -1


func build(fair) -> void:
	var furniture := StaticBody3D.new()
	furniture.name = "ShelterFurniture"
	furniture.collision_mask = 0
	add_child(furniture)
	var station := Vector3(-24, 0, 104.3)
	fair._box(furniture, station + Vector3.UP * 1.08, Vector3(8.8, .28, 2.1), WOOD, true)
	fair._box(furniture, station + Vector3(0, .51, 0), Vector3(8.4, 1.0, 1.75), FRAME, true)
	fair._box(furniture, station + Vector3(0, 2.04, .84), Vector3(8.8, 1.7, .16), FRAME)
	for index in 5:
		var x := -3.4 + 1.7 * index
		var color := [Color("#e9d9a2"), Color("#a67632"), Color("#496e72")][index % 3] as Color
		fair._box(furniture, station + Vector3(x, 1.31, -.15), Vector3(.7, .23, 1.0), color)
		fair._box(furniture, station + Vector3(x, 1.54, .30), Vector3(.35, .45 + .09 * index, .43), color.darkened(.16))
	for x: float in [-27.5, -24.0, -20.5]:
		fair._box(furniture, Vector3(x, .82, 110.4), Vector3(3.1, 1.6, 1.65), FRAME, true)
		fair._box(furniture, Vector3(x, 1.68, 110.4), Vector3(3.25, .16, 1.75), WOOD)
		fair._box(furniture, Vector3(x, 1.92, 110.2), Vector3(1.2, .32, .82), CRATE)
	_sign("소스 파츠 작업대", Vector3(-24, 3.35, 103.4), .48)

	for x: float in [19.0, 23.3, 27.6, 31.9]:
		var cot := Vector3(x, 0, 107.1)
		fair._box(furniture, cot + Vector3.UP * .56, Vector3(1.55, .20, 3.6), FRAME, true)
		fair._box(furniture, cot + Vector3.UP * .72, Vector3(1.48, .18, 3.35), CANVAS)
		fair._box(furniture, cot + Vector3(0, .86, 1.1), Vector3(1.25, .17, .67), Color("#dbcbb1"))
		fair._box(furniture, cot + Vector3(0, .85, -.48), Vector3(1.49, .11, 1.65), Color("#747a61"))
		for side: float in [-1.0, 1.0]:
			fair._box(furniture, cot + Vector3(side * .66, .24, -1.45), Vector3(.12, .49, .16), FRAME)
			fair._box(furniture, cot + Vector3(side * .66, .24, 1.45), Vector3(.12, .49, .16), FRAME)
	_sign("응급 처치 · 휴식", Vector3(26.5, 3.1, 108.6), .43)
	fair._box(furniture, Vector3(25.4, 1.72, 110.1), Vector3(19.4, 2.4, .15), Color("#879588"))
	for x: float in [15.7, 22.2, 28.6, 35.1]:
		fair._box(furniture, Vector3(x, 1.48, 110.12), Vector3(.13, 2.96, .16), FRAME)
	for x: float in [17.2, 33.5]:
		fair._box(furniture, Vector3(x, .62, 104.8), Vector3(1.35, 1.23, 1.1), FRAME, true)
		fair._box(furniture, Vector3(x, 1.29, 104.8), Vector3(1.42, .12, 1.16), CANVAS)
		fair._box(furniture, Vector3(x, 1.47, 104.8), Vector3(.57, .31, .49), Color("#dbcbb1"))

	for side: float in [-1.0, 1.0]:
		for z: float in [77.7, 97.4]:
			fair._box(furniture, Vector3(side * 35.0, .60, z), Vector3(1.34, .22, 4.1), WOOD, true)
			fair._box(furniture, Vector3(side * 35.58, 1.11, z), Vector3(.18, .69, 4.1), WOOD)
			for tip: float in [-1.56, 1.56]:
				fair._box(furniture, Vector3(side * 35.0, .29, z + tip), Vector3(.98, .58, .16), FRAME)
		for index in 4:
			var at := Vector3(side * (30.5 + 2.2 * (index % 2)), .55, 72 + 2.0 * (index / 2))
			fair._box(furniture, at, Vector3(1.85, 1.1, 1.65), CRATE, true)
			fair._box(furniture, at + Vector3(0, .13, .835), Vector3(1.74, .13, .04), CANVAS)
			if index % 2 == 0:
				fair._box(furniture, at + Vector3.UP * .96, Vector3(1.52, .79, 1.43), WOOD, true)
		for z: float in [79.0, 104.0]:
			fair._box(furniture, Vector3(side * 16, 6.4, z), Vector3(7.0, .14, .22), Color("#e8d5a8"))
			var light := OmniLight3D.new()
			light.position = Vector3(side * 16, 6.0, z)
			light.omni_range = 13.0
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
		_play_survivor(index, false)
		player.advance(fmod(.83 * index, player.current_animation_length))
	_talk = _sign("", Vector3.ZERO, .28)
	_talk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_talk.width = 920
	_talk.modulate = Color("#f7e5b3")
	_talk.hide()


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
	var serving := Vector3(-9.3, 0, 77.8)
	var worktop_thickness := .16
	var base_height := SERVING_COUNTER_TOP - worktop_thickness
	fair._box(furniture, serving + Vector3.UP * (base_height / 2.0),
		Vector3(7.5, base_height, 1.55), FRAME, true)
	fair._box(furniture, serving + Vector3.UP * (SERVING_COUNTER_TOP - worktop_thickness / 2.0),
		Vector3(SERVING_COUNTER_WIDTH, worktop_thickness, 1.83), WOOD, true)
	fair._box(furniture, serving + Vector3(0, .43, .8), Vector3(5.6, .49, .035), MAROON)
	_build_ration_station(fair, furniture, serving)
	_sign("식수 · 배식", serving + Vector3.UP * 2.8, .40)

	var coordination := Vector3(10.1, 0, 79)
	fair._box(furniture, coordination + Vector3.UP * .93, Vector3(6.5, .19, 2.35), WOOD, true)
	for x: float in [-2.65, 2.65]:
		fair._box(furniture, coordination + Vector3(x, .44, 0), Vector3(.16, .86, 1.95), FRAME)
	fair._box(furniture, coordination + Vector3(-.55, 1.034, -.21), Vector3(3.4, .019, 1.27), CANVAS)
	fair._box(furniture, coordination + Vector3(1.94, 1.16, -.51), Vector3(.74, .26, .51), FRAME)
	fair._box(furniture, coordination + Vector3(2.13, 1.63, -.66), Vector3(.043, .79, .047), FRAME)
	for strip in 4:
		fair._box(furniture, coordination + Vector3(-1.65 + strip * .72, 1.050, -.21),
			Vector3(.041, .018, 1.13), BLUE)
	_sign("대피 현황", coordination + Vector3.UP * 2.7, .34)

	for x: float in [-11.5, 11.5]:
		fair._box(furniture, Vector3(x, .065, 106), Vector3(5.4, .02, 6.5), BLUE)
		for side: float in [-1.0, 1.0]:
			fair._box(furniture, Vector3(x + side * 2.39, .077, 106), Vector3(.16, .014, 6.2), CANVAS)
		fair._box(furniture, Vector3(x, .62, 108.7), Vector3(4.1, .2, 1.12), WOOD, true)
		for side: float in [-1.0, 1.0]:
			fair._box(furniture, Vector3(x + side * 1.7, .28, 108.7), Vector3(.21, .55, .87), FRAME)
	_add_bunting(furniture)
	_build_supplies(furniture)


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


func _add_bunting(furniture: StaticBody3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors := [MAROON, CANVAS, BLUE, CRATE]
	for z: float in [80.4, 102.8]:
		for x: float in [-29.5, 29.5]:
			_cable(surface, Vector3(x, 6.99, z), Vector3(x, 17.5, z))
		for index in 20:
			var left := -29.5 + index * 2.95
			var right := left + 2.95
			_cable(surface, Vector3(left, 5.9 + absf(left) * .035, z),
				Vector3(right, 5.9 + absf(right) * .035, z))
		for index in 19:
			var x := -28.0 + index * 3.0
			var height := 5.9 + absf(x) * .035
			var tint: Color = colors[index % colors.size()]
			for point in [Vector3(x - 1.1, 5.9 + absf(x - 1.1) * .035, z),
					Vector3(x + 1.1, 5.9 + absf(x + 1.1) * .035, z),
					Vector3(x + .14, height - 1.04, z + .12)]:
				surface.set_color(tint)
				surface.add_vertex(point)
	surface.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	var flags := MeshInstance3D.new()
	flags.name = "ShelterPennants"
	flags.mesh = surface.commit()
	flags.material_override = material
	furniture.add_child(flags)


func _cable(surface: SurfaceTool, start: Vector3, end: Vector3) -> void:
	var edge := (end - start).normalized().cross(Vector3.BACK) * .018
	for point in [start - edge, end - edge, start + edge, start + edge, end - edge, end + edge]:
		surface.set_color(Color("#533d30"))
		surface.add_vertex(point)


func _build_supplies(furniture: StaticBody3D) -> void:
	var props := [
		["MarketBarrels", Vector3(-15.7, .07, 73.5), Vector3(2.8, 1.52, 2.3), .2],
		["MarketBarrels", Vector3(34.8, .07, 105), Vector3(1.5, 1.17, 1.72), -.8],
		["TomatoCrateStack", Vector3(-16.2, .07, 110.3), Vector3(2.7, 1.57, 1.52), .05],
		["TomatoCrateStack", Vector3(14.2, .07, 83.6), Vector3(2.2, 1.23, 1.28), -.18],
		["FacadeLantern", Vector3(-13.3, .74, 108.7), Vector3(.43, .65, .46), 0.0],
		["FacadeLantern", Vector3(13, .74, 108.7), Vector3(.43, .65, .46), 0.0],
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
	var clip := "Talk" if speaking else "Idle"
	if index in SEATED:
		clip = "SeatedTalk" if speaking else "Seated"
	var speed := 1.0 if speaking else .90 + .043 * (index % 6)
	player.play(clip, .18 if player.is_playing() else 0.0, speed)


func _sign(text: String, at: Vector3, height: float) -> Label3D:
	var sign := Label3D.new()
	sign.position = at
	sign.text = text
	sign.font_size = 44
	sign.pixel_size = height / sign.font_size
	sign.outline_size = 8
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(sign)
	return sign


func nearby_survivor(at: Vector3) -> int:
	var target := -1
	var distance := 2.9 ** 2
	for index in PEOPLE.size():
		var position: Vector3 = PEOPLE[index][3]
		var gap := at.distance_squared_to(position + Vector3.UP * 1.28)
		if gap < distance:
			distance = gap
			target = index
	return target


func talk(index: int) -> void:
	if _talking_to >= 0 and _talking_to != index:
		_play_survivor(_talking_to, false)
	_play_survivor(index, true)
	_talking_to = index
	_talk_left = 5.0
	_update_talk_text()
	_talk.position = PEOPLE[index][3] + Vector3.UP * 3.2
	_talk.show()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _talking_to >= 0:
		_update_talk_text()


func _update_talk_text() -> void:
	var entry: Array = PEOPLE[_talking_to]
	_talk.text = "%s\n%s" % [tr(entry[0]), tr(entry[5])]


func is_talking_to(index: int) -> bool:
	return _talk.visible and _talking_to == index


func _process(delta: float) -> void:
	if _talk_left <= 0.0:
		return
	_talk_left -= delta
	if _talk_left <= 0.0:
		_talk.hide()
		_play_survivor(_talking_to, false)
		_talking_to = -1
