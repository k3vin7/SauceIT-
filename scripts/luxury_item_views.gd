class_name LuxuryItemViews
extends RefCounted

## 명품과 이네스 물건의 작은 모형(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 바닥에 놓인 물건(`FloorItems`), 손에 든 물건(`MayoPrototype._update_held_item_view`), 거리에
## 떨어진 이네스 물건(`TomatinaLostItems`)이 같은 모형을 쓴다. 상자 몇 개로 만든 각진 모양이다.
## 크기는 이 거리의 다른 것처럼 실물보다 조금 크고(사람 키가 2.56 m), 거리 바닥에 놓을 때는
## `FLOOR_SCALE`만큼 더 키운다. 원점은 물건의 바닥 가운데다.

const FLOOR_SCALE := 1.8
## 물건 위에서 반짝이는 별. 화면에서 늘 같은 크기라 넓은 거리 끝에서도 보인다.
const GLINT_SIZE := 0.12
const GLINT_HEIGHT := 0.9

const PropMetal := preload("res://scripts/prop_metal.gd")
const GOLD := Color("d8b445")


static func build(kind: int) -> Node3D:
	var view := Node3D.new()
	view.name = "Item%d" % kind
	var main := LuxuryItems.color_of(kind)
	match kind:
		LuxuryItems.Kind.BAG:
			# 손잡이가 달린 가죽 핸드백, 덮개와 금색 잠금쇠.
			_box(view, Vector3(0.5, 0.34, 0.2), Vector3(0.0, 0.17, 0.0), main)
			_box(view, Vector3(0.52, 0.13, 0.22), Vector3(0.0, 0.29, 0.0), main.darkened(0.25))
			_box(view, Vector3(0.08, 0.06, 0.03), Vector3(0.0, 0.24, 0.115), GOLD, true)
			var strap := main.darkened(0.4)
			_box(view, Vector3(0.035, 0.16, 0.035), Vector3(-0.14, 0.43, 0.0), strap)
			_box(view, Vector3(0.035, 0.16, 0.035), Vector3(0.14, 0.43, 0.0), strap)
			_box(view, Vector3(0.315, 0.035, 0.035), Vector3(0.0, 0.51, 0.0), strap)
		LuxuryItems.Kind.NECKLACE:
			# 바닥에 둥글게 놓인 금목걸이와 초록 보석 펜던트.
			_ring(view, 0.15, 0.18, Vector3(0.0, 0.02, 0.0), main)
			_box(view, Vector3(0.05, 0.03, 0.06), Vector3(0.0, 0.02, 0.19), main, true)
			_ball(view, 0.05, Vector3(0.0, 0.05, 0.24), Color("2fa36b"))
		LuxuryItems.Kind.EARRINGS:
			# 뚜껑 열린 남색 보석함에 귀걸이 한 쌍.
			_box(view, Vector3(0.26, 0.1, 0.2), Vector3(0.0, 0.05, 0.0), Color("2b2f4a"))
			_box(view, Vector3(0.26, 0.18, 0.03), Vector3(0.0, 0.18, -0.11), Color("343a5c"))
			_box(view, Vector3(0.22, 0.01, 0.16), Vector3(0.0, 0.105, 0.0), Color("e8e2d0"))
			_ball(view, 0.04, Vector3(-0.06, 0.14, 0.0), main)
			_ball(view, 0.04, Vector3(0.06, 0.14, 0.0), main)
			_ring(view, 0.015, 0.025, Vector3(-0.06, 0.19, 0.0), GOLD)
			_ring(view, 0.015, 0.025, Vector3(0.06, 0.19, 0.0), GOLD)
		LuxuryItems.Kind.SHOES:
			# 나란히 놓인 하이힐 한 켤레.
			for side in [-1.0, 1.0]:
				var x: float = side * 0.1
				_box(view, Vector3(0.13, 0.03, 0.36), Vector3(x, 0.015, 0.0), Color("1d1b1c"))
				_box(view, Vector3(0.13, 0.09, 0.16), Vector3(x, 0.07, 0.1), main)
				_box(view, Vector3(0.13, 0.1, 0.08), Vector3(x, 0.08, -0.13), main)
				_box(view, Vector3(0.04, 0.14, 0.04), Vector3(x, 0.07, -0.17), Color("1d1b1c"))
		LuxuryItems.Kind.CLOTHES:
			# 곱게 갠 셔츠, 깃과 단추 줄.
			_box(view, Vector3(0.46, 0.08, 0.36), Vector3(0.0, 0.04, 0.0), main)
			_box(view, Vector3(0.18, 0.03, 0.07), Vector3(0.0, 0.095, -0.13), main.lightened(0.35))
			_box(view, Vector3(0.03, 0.012, 0.26), Vector3(0.0, 0.086, 0.04), main.darkened(0.3))
			_box(view, Vector3(0.48, 0.02, 0.06), Vector3(0.0, 0.07, 0.15), main.darkened(0.15))
		LuxuryItems.Kind.WALLET:
			# 반으로 접힌 장지갑, 금색 로고.
			_box(view, Vector3(0.36, 0.06, 0.2), Vector3(0.0, 0.03, 0.0), main)
			_box(view, Vector3(0.34, 0.012, 0.18), Vector3(0.0, 0.066, 0.0), main.lightened(0.15))
			_box(view, Vector3(0.06, 0.014, 0.06), Vector3(0.0, 0.074, 0.0), GOLD, true)
		LuxuryItems.Kind.INES_WALLET:
			# 이네스의 지갑: 반으로 접힌 검은 가죽 지갑, 지폐가 삐져나왔다. 빨간 주스 위에서도 보이게 어둡다.
			_box(view, Vector3(0.36, 0.06, 0.24), Vector3(0.0, 0.03, 0.0), Color("2b211c"))
			_box(view, Vector3(0.34, 0.012, 0.22), Vector3(0.0, 0.066, 0.0), Color("4a3a30"))
			_box(view, Vector3(0.2, 0.01, 0.12), Vector3(0.12, 0.05, 0.07), Color("8fbf78"))
		LuxuryItems.Kind.INES_BAG:
			# 이네스의 가방: 옆으로 쓰러진 하늘색 배낭.
			_box(view, Vector3(0.62, 0.3, 0.46), Vector3(0.0, 0.15, 0.0), Color("3f7896"))
			_box(view, Vector3(0.64, 0.12, 0.3), Vector3(0.0, 0.33, -0.05), Color("2f5d75"))
			_box(view, Vector3(0.3, 0.2, 0.06), Vector3(0.0, 0.14, 0.25), Color("e0b84a"))
			_box(view, Vector3(0.07, 0.05, 0.5), Vector3(-0.2, 0.32, 0.05), Color("1f3c4c"))
			_box(view, Vector3(0.07, 0.05, 0.5), Vector3(0.2, 0.32, 0.05), Color("1f3c4c"))
		LuxuryItems.Kind.INES_KEYS:
			# 이네스의 열쇠목걸이: 둥글게 놓인 은색 줄 앞에 매달린 금색 열쇠와 작은 토마토 장식.
			_ring(view, 0.145, 0.163, Vector3(0.0, 0.012, -0.02), Color("d5d8dc"))
			_ring(view, 0.022, 0.05, Vector3(0.0, 0.03, 0.17), GOLD)
			_box(view, Vector3(0.17, 0.03, 0.028), Vector3(0.125, 0.03, 0.17), GOLD, true)
			_box(view, Vector3(0.024, 0.03, 0.055), Vector3(0.198, 0.03, 0.205), GOLD, true)
			_box(view, Vector3(0.024, 0.03, 0.042), Vector3(0.152, 0.03, 0.2), GOLD, true)
			_ball(view, 0.036, Vector3(-0.075, 0.034, 0.15), Color("d0362b"))
		_:
			_box(view, Vector3(0.3, 0.2, 0.3), Vector3(0.0, 0.1, 0.0), main)
	return view


## 모형 하나를 거리 바닥 크기로 키운다(`FLOOR_SCALE`). 반짝이는 별은 키우지 않는다.
static func scale_for_floor(view: Node3D) -> void:
	for part in view.get_children():
		if part is Node3D and part.name != "Glint":
			(part as Node3D).position *= FLOOR_SCALE
			(part as Node3D).scale = Vector3.ONE * FLOOR_SCALE


## 토마티나에서는 물건 자체의 윤곽과 재질로 줍는 물건을 구분한다.
## 각 모형의 재질은 build()에서 따로 만들므로 손에 든 물건과 공유되지 않는다.
static func highlight_floor_item(view: Node3D) -> void:
	for part: MeshInstance3D in view.get_children():
		var finish := part.get_active_material(0)
		if finish is ShaderMaterial and finish.shader == PropMetal.SHADER:
			finish.set_shader_parameter("pickup", true)
			continue
		var material := finish as StandardMaterial3D
		material.rim_enabled = true
		material.rim = 0.85
		material.rim_tint = 0.35
		material.emission_enabled = true
		material.emission = material.albedo_color.lightened(0.12)
		material.emission_energy_multiplier = 0.42


## 물건 위에 반짝이는 별을 단다. 돌려주는 것은 흔들어 줄 별(`pulse_glint`).
static func add_glint(view: Node3D) -> MeshInstance3D:
	var glint := MeshInstance3D.new()
	glint.name = "Glint"
	var quad := QuadMesh.new()
	quad.size = Vector2(GLINT_SIZE, GLINT_SIZE)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.albedo_texture = glint_texture()
	shine.albedo_color = Color(1.0, 0.93, 0.6, 0.9)
	shine.fixed_size = true
	shine.no_depth_test = false
	quad.material = shine
	glint.mesh = quad
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.position = Vector3(0.0, GLINT_HEIGHT, 0.0)
	view.add_child(glint)
	return glint


## 별이 커졌다 작아지며 살짝 오르내린다. `phase`로 물건마다 박자를 어긋나게 한다.
static func pulse_glint(glint: MeshInstance3D, clock: float, phase: float) -> void:
	glint.scale = Vector3.ONE * (0.75 + 0.25 * sin(clock * 4.0 + phase))
	glint.position.y = GLINT_HEIGHT + 0.06 * sin(clock * 2.2 + phase)


static var _glint_cache: ImageTexture


## 부드러운 네 갈래 별.
static func glint_texture() -> ImageTexture:
	if _glint_cache != null:
		return _glint_cache
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / size * 2.0 - 1.0
			var v := (float(y) + 0.5) / size * 2.0 - 1.0
			var core := clampf(1.0 - Vector2(u, v).length() * 2.2, 0.0, 1.0)
			var arms := maxf(clampf(1.0 - absf(u) * 9.0, 0.0, 1.0) * clampf(1.0 - absf(v), 0.0, 1.0),
				clampf(1.0 - absf(v) * 9.0, 0.0, 1.0) * clampf(1.0 - absf(u), 0.0, 1.0))
			var alpha := clampf(maxf(core, arms * 0.9), 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_glint_cache = ImageTexture.create_from_image(image)
	return _glint_cache


static func _box(view: Node3D, size: Vector3, at: Vector3, color: Color, metal := false) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = PropMetal.solid(color) if metal else _material(color)
	part.mesh = box
	part.position = at
	view.add_child(part)


static func _ball(view: Node3D, radius: float, at: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 1.7
	ball.radial_segments = 12
	ball.rings = 6
	ball.material = _material(color, true)
	part.mesh = ball
	part.position = at
	view.add_child(part)


static func _ring(view: Node3D, inner: float, outer: float, at: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 24
	torus.ring_segments = 6
	torus.material = PropMetal.solid(color)
	part.mesh = torus
	part.position = at
	view.add_child(part)


static func _material(color: Color, shiny := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.35 if shiny else 0.8
	return material
