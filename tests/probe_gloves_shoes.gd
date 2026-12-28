extends SceneTree

# 락커의 장갑과 신발(2026-12-14, `CosmeticShell`, `reports/luxury_economy_plan_2026_12_06.md`).
# 손발 범위는 검사가 뼈 무게에서 따로 잰다(고친 코드의 구역 나누기를 쓰지 않는다).
#   * 목록: 장갑 6, 신발 5, 값 $1,000~5,000, 모양표와 같은 id, 쓴 것은 가진 것만
#   * 입히기: 네 캐릭터 모두 껍질이 손발을 감싸고(부풀린 만큼 바깥), 신발은 바닥(y 0) 아래로 내려가지
#     않는다. 앞코는 발 앞, 손목은 손 위. 열린 가장자리의 띠가 살갗까지 내려온다. 몸 얼룩 덧칠에서
#     빠지고(`cosmetic`), 원래 메시와 같은 Skin·층이다. 벗기면 사라지고 바꾸면 하나만 남는다
#   * 덧붙이는 부품: 오리발과 토끼 슬리퍼의 부품은 바닥 위에 있고, 토끼 눈과 귀는 신발 겉면에 붙는다
#   * 1인칭 팔: 몸의 장갑과 같은 메시를 1인칭 층에 끼고, 장갑이 바뀌면 다시 짓는다
#   * 혼자하기: 락커 탭(모자/장갑/신발), 사기, 끼기, 잔액 부족, 맨손·맨발, 거울 층
#   * 같이하기: 팀원이 산 장갑이 방장 화면의 그 팀원 몸에 보이고, 가지지 않은 신발은 못 신는다
#     godot --headless --path . --script tests/probe_gloves_shoes.gd

const PORT := 24893
const HAND_BONES := ["Hand", "Mitten", "MittenTip", "Thumb", "ThumbPad"]

var failures: Array[String] = []
var finished: Array[String] = []


class FakeShooter:
	var player_visual: Node3D


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _until(condition: Callable, frames := 1200) -> bool:
	for _index in frames:
		if condition.call():
			return true
		await process_frame
	return false


func _run() -> void:
	_rules()
	await _dressing()
	await _arms()
	await _solo()
	await _party()
	for part in ["rules", "dressing", "arms", "solo", "party"]:
		_check(finished.has(part), "the %s part stopped part way" % part)
	if failures.is_empty():
		print("GLOVES_SHOES_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _rules() -> void:
	var gloves := Cosmetics.ids(Cosmetics.SLOT_HANDS)
	var shoes := Cosmetics.ids(Cosmetics.SLOT_FEET)
	_check(gloves.size() == 6 and shoes.size() == 5, "the catalogue size: %d gloves, %d shoes" % [gloves.size(), shoes.size()])
	for id in gloves + shoes:
		var price := Cosmetics.price_of(id)
		_check(price >= 1000 and price <= 5000, "%s costs %d" % [id, price])
		_check(Cosmetics.name_of(id) != "기본", "%s has no name" % id)
	for index in range(1, gloves.size()):
		_check(Cosmetics.price_of(gloves[index - 1]) <= Cosmetics.price_of(gloves[index]), "the gloves are not in price order")
	_check(gloves.has("gloves_boxing") and Cosmetics.slot_of("gloves_boxing") == Cosmetics.SLOT_HANDS
		and Cosmetics.slot_of("shoes_bunny") == Cosmetics.SLOT_FEET and Cosmetics.slot_of("hat_party") == Cosmetics.SLOT_HAT,
		"the slots are wrong")
	var styled: Array = CosmeticShell.GLOVES.keys() + CosmeticShell.SHOES.keys()
	var sold: Array = Cosmetics.GLOVES.keys() + Cosmetics.SHOES.keys()
	styled.sort()
	sold.sort()
	_check(styled == sold, "the shop and the shapes do not list the same things: %s vs %s" % [sold, styled])
	var outfits := Cosmetics.clean_outfits({0: {"hands": "gloves_boxing", "feet": "shoes_gold", "hat": "hat_party"},
		1: {"hands": "shoes_gold"}, 2: {"feet": "shoes_bunny"}},
		PackedStringArray(["gloves_boxing", "shoes_gold", "hat_party"]))
	_check(outfits == {0: {"hands": "gloves_boxing", "feet": "shoes_gold", "hat": "hat_party"}},
		"outfits were not cleaned: %s" % [outfits])
	var state := OfficeEconomy.normalized({"owned": PackedStringArray(["gloves_white"]),
		"outfits": {3: {"hands": "gloves_white", "feet": "shoes_flipper"}}})
	_check(state.outfits == {3: {"hands": "gloves_white"}}, "the team state keeps shoes it does not own")
	print("rules: 6 gloves and 5 shoes priced $1,000-5,000, only owned things worn OK")
	finished.push_back("rules")


# -- 입히기 ------------------------------------------------------------------------

## 메시의 면 0 정점마다 가장 크게 움직이는 뼈 이름(좌우 접두사 뺀 것).
func _strongest_names(skeleton: Skeleton3D, part: MeshInstance3D) -> PackedStringArray:
	var arrays := part.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vertices.size()
	var out := PackedStringArray()
	for vertex in vertices.size():
		var best := -1
		var best_weight := 0.0
		for slot in per:
			if weights[vertex * per + slot] > best_weight:
				best_weight = weights[vertex * per + slot]
				best = bones[vertex * per + slot]
		var bone := part.skin.get_bind_bone(best)
		var bone_name := skeleton.get_bone_name(bone) if bone >= 0 else String(part.skin.get_bind_name(best))
		out.push_back(bone_name.replace("mixamorig_", "").trim_prefix("Left").trim_prefix("Right"))
	return out


## 한쪽(x 부호)의 정점 범위. `names`에 든 뼈의 정점만.
func _side_box(vertices: PackedVector3Array, strongest: PackedStringArray, names: Array, side: float) -> AABB:
	var box := AABB()
	var first := true
	for vertex in vertices.size():
		if strongest[vertex] in names and signf(vertices[vertex].x) == side:
			box = AABB(vertices[vertex], Vector3.ZERO) if first else box.expand(vertices[vertex])
			first = false
	return box


## 껍질 메시의 정점 전부(한쪽, 모든 면 또는 이름이 `only`인 면).
func _shell_points(mesh: Mesh, side: float, only := "") -> PackedVector3Array:
	var out := PackedVector3Array()
	for surface in mesh.get_surface_count():
		if only != "" and (mesh as ArrayMesh).surface_get_name(surface) != only:
			continue
		for point: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if signf(point.x) == side:
				out.push_back(point)
	return out


func _box_of(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB()
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


## 상자 `outer`가 `inner`를 x, z와 아래쪽(y)으로 `margin`만큼 넉넉히 감싸는가.
func _wraps(outer: AABB, inner: AABB, margin: float, below := true) -> bool:
	return outer.position.x <= inner.position.x - margin and outer.end.x >= inner.end.x + margin \
		and outer.position.z <= inner.position.z - margin and outer.end.z >= inner.end.z + margin \
		and (not below or outer.position.y <= inner.position.y - margin)


## 점들 가운데 원래 살갗(`skin`)에서 3 mm 안에 든 것의 수: 열린 가장자리의 띠가 살갗까지 내려온 끝.
func _touching(points: PackedVector3Array, skin: PackedVector3Array) -> int:
	var cells := {}
	for point in skin:
		cells[Vector3i((point / 0.01).floor())] = true
	var count := 0
	var near := {}
	for point in skin:
		near[point.snappedf(0.001)] = true
	for point in points:
		var cell := Vector3i((point / 0.01).floor())
		var found := false
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					if cells.has(cell + Vector3i(dx, dy, dz)):
						found = true
		if not found:
			continue
		for other in skin:
			if point.distance_to(other) < 0.003:
				count += 1
				break
	return count


func _dressing() -> void:
	for index in TruckLobby.CHARACTER_SCENES.size():
		var visual := TruckLobby.CHARACTER_SCENES[index].instantiate() as Node3D
		root.add_child(visual)
		await process_frame
		var skeleton := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var arm := skeleton.get_node("ArmSkin") as MeshInstance3D
		var body := skeleton.get_node("Body") as MeshInstance3D
		var arm_points: PackedVector3Array = arm.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var body_points: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var arm_names := _strongest_names(skeleton, arm)
		var body_names := _strongest_names(skeleton, body)
		var tag := "character %d" % (index + 1)
		for id in Cosmetics.ids(Cosmetics.SLOT_HANDS):
			Cosmetics.dress(visual, {"hands": id})
			var shell := CosmeticShell.worn_gloves(skeleton)
			if shell == null:
				_check(false, "%s: %s is not on" % [tag, id])
				continue
			var style: Dictionary = CosmeticShell.GLOVES[id]
			_check(shell.skin == arm.skin and shell.layers == arm.layers and shell.has_meta("cosmetic")
				and shell.get_node(shell.skeleton) == skeleton, "%s: %s is not bound like the arms" % [tag, id])
			var named := {}
			for surface in shell.mesh.get_surface_count():
				var zone := (shell.mesh as ArrayMesh).surface_get_name(surface)
				named[zone] = true
				var paint := shell.mesh.surface_get_material(surface) as ShaderMaterial
				_check(paint != null and paint.get_shader_parameter("metal") ==
					(id == "gloves_boxing_gold" and zone == "hand"), "%s: %s %s finish" % [tag, id, zone])
				_check(paint != null and paint.shader == preload("res://assets/players/SquadRig/squad.gdshader")
					and Color(paint.get_shader_parameter("pigment")) == style[zone][0],
					"%s: %s %s is not painted in its colour" % [tag, id, zone])
			_check(named.has("hand") and named.has("cuff") and named.has("arm") == style.has("arm"),
				"%s: %s covers %s" % [tag, id, named.keys()])
			for side in [1.0, -1.0]:
				var hand := _side_box(arm_points, arm_names, HAND_BONES, side)
				var covering := _box_of(_shell_points(shell.mesh, side))
				var puff: float = style.hand[1]
				_check(_wraps(covering, hand, puff * 0.6), "%s: %s does not wrap the hand (side %d): %s vs %s" % [
					tag, id, side, covering, hand])
				var cuff := _box_of(_shell_points(shell.mesh, side, "cuff"))
				var palm := _box_of(_shell_points(shell.mesh, side, "hand"))
				_check(cuff.get_center().y > palm.get_center().y, "%s: %s has its cuff below the hand" % [tag, id])
				_check(_touching(_shell_points(shell.mesh, side), arm_points) >= 8,
					"%s: %s has no band down to the skin at the opening (side %d)" % [tag, id, side])
		for id in Cosmetics.ids(Cosmetics.SLOT_FEET):
			Cosmetics.dress(visual, {"feet": id})
			var shell := skeleton.get_node_or_null(CosmeticShell.SHOES_NODE) as MeshInstance3D
			if shell == null:
				_check(false, "%s: %s is not on" % [tag, id])
				continue
			var style: Dictionary = CosmeticShell.SHOES[id]
			_check(shell.skin == body.skin and shell.layers == body.layers and shell.has_meta("cosmetic"),
				"%s: %s is not bound like the body" % [tag, id])
			var lowest := INF
			for surface in shell.mesh.get_surface_count():
				var zone := (shell.mesh as ArrayMesh).surface_get_name(surface)
				var paint := shell.mesh.surface_get_material(surface) as ShaderMaterial
				_check(paint != null and paint.get_shader_parameter("metal") ==
					(id == "shoes_gold" and zone in ["upper", "toe"]), "%s: %s %s finish" % [tag, id, zone])
				for point: Vector3 in shell.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					lowest = minf(lowest, point.y)
			_check(lowest >= -0.001, "%s: %s goes %.3f m into the floor" % [tag, id, -lowest])
			for side in [1.0, -1.0]:
				var foot := _side_box(body_points, body_names, ["Foot"], side)
				var covering := _box_of(_shell_points(shell.mesh, side))
				_check(_wraps(covering, foot, float(style.upper[1]) * 0.5, false) and covering.end.y >= foot.end.y,
					"%s: %s does not wrap the foot (side %d): %s vs %s" % [tag, id, side, covering, foot])
				var toe := _box_of(_shell_points(shell.mesh, side, "toe"))
				var upper := _box_of(_shell_points(shell.mesh, side, "upper"))
				var sole := _box_of(_shell_points(shell.mesh, side, "sole"))
				_check(toe.get_center().z > upper.get_center().z and sole.position.y < upper.get_center().y,
					"%s: %s has its toe behind or its sole above the foot" % [tag, id])
				_check(_touching(_shell_points(shell.mesh, side), body_points) >= 8,
					"%s: %s has no band down to the skin at the ankle (side %d)" % [tag, id, side])
			_check(skeleton.get_node_or_null(CosmeticShell.SHOE_PARTS) != null == style.has("parts"),
				"%s: %s has wrong extra parts" % [tag, id])
			if style.has("parts"):
				_check_parts(skeleton, shell, id, tag)
		# 바꾸면 하나만, 벗기면 없음.
		Cosmetics.dress(visual, {"hands": "gloves_boxing", "feet": "shoes_bunny", "hat": "hat_party"})
		Cosmetics.dress(visual, {"hands": "gloves_white", "feet": "shoes_bunny"})
		var count := 0
		for child in skeleton.get_children():
			if child.name.begins_with("CosmeticGloves"):
				count += 1
		_check(count == 1 and CosmeticShell.worn_gloves(skeleton).mesh.surface_get_material(0) != null
			and Cosmetics.worn_hat(visual) == null, "%s: changing the gloves left %d pairs on" % [tag, count])
		Cosmetics.dress(visual, {})
		_check(CosmeticShell.worn_gloves(skeleton) == null
			and skeleton.get_node_or_null(CosmeticShell.SHOES_NODE) == null
			and skeleton.get_node_or_null(CosmeticShell.SHOE_PARTS) == null, "%s: taking things off left them on" % tag)
		visual.queue_free()
		await process_frame
	print("dressing: gloves and shoes wrap all four characters, stay above the floor, close at the opening, come off OK")
	finished.push_back("dressing")


## 덧붙이는 부품: 쉬는 자세에서 바닥 위이고, 토끼 눈은 앞코 겉면에, 귀는 발등 겉면에 붙는다.
func _check_parts(skeleton: Skeleton3D, shell: MeshInstance3D, id: String, tag: String) -> void:
	var holder := skeleton.get_node(CosmeticShell.SHOE_PARTS)
	var pieces := holder.find_children("*", "MeshInstance3D", true, false)
	_check(pieces.size() >= 2, "%s: %s has %d parts" % [tag, id, pieces.size()])
	for found in pieces:
		var piece := found as MeshInstance3D
		var mount := piece.get_parent() as BoneAttachment3D
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone(mount.bone_name)) * piece.transform
		var placed := rest * piece.mesh.get_aabb()
		_check(placed.position.y >= -0.005, "%s: a part of %s goes %.3f m into the floor" % [tag, id, -placed.position.y])
		_check(piece.has_meta("cosmetic") and piece.layers == shell.layers, "%s: a part of %s is not marked" % [tag, id])
		if id != "shoes_bunny":
			continue
		var pigment := Color((piece.material_override as ShaderMaterial).get_shader_parameter("pigment"))
		var centre := rest.origin
		var side := signf(centre.x)
		# 그 자리의 신발 겉면 높이(껍질 정점 가운데 xz 4 cm 안의 가장 높은 곳).
		var top := -INF
		for point in _shell_points(shell.mesh, side):
			if Vector2(point.x - centre.x, point.z - centre.z).length() < 0.04:
				top = maxf(top, point.y)
		if pigment == Color("2a2024"):
			_check(top > -INF and absf(centre.y - top) < 0.03,
				"%s: a bunny eye floats %.3f m off the slipper" % [tag, centre.y - top])
		elif pigment == Color(CosmeticShell.SHOES.shoes_bunny.upper[0]):
			var bottom := placed.position.y
			_check(top > -INF and bottom < top + 0.01 and bottom > top - 0.08,
				"%s: a bunny ear starts %.3f m from the slipper top" % [tag, bottom - top])


# -- 1인칭 팔 ------------------------------------------------------------------------

func _arms() -> void:
	var visual := TruckLobby.CHARACTER_SCENES[0].instantiate() as Node3D
	root.add_child(visual)
	await process_frame
	var skeleton := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	Cosmetics.dress(visual, {"hands": "gloves_boxing"})
	var arms = load("res://scripts/player_viewmodel_arms.gd").new()
	root.add_child(arms)
	var fake := FakeShooter.new()
	fake.player_visual = visual
	arms.shooter = fake
	arms._rebuild()
	var worn := CosmeticShell.worn_gloves(skeleton)
	var gloves := arms._rig.get_node_or_null("Gloves") as MeshInstance3D
	_check(gloves != null and gloves.mesh == worn.mesh and gloves.skin == worn.skin and gloves.skeleton == NodePath("..")
		and gloves.layers == 1 << (arms.VIEWMODEL_LAYER - 1)
		and gloves.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"the first-person arms do not wear the boxing gloves")
	# 몸의 장갑이 바뀌면 `refresh_pose`가 다시 짓는다(그 조건과 다시 지은 결과).
	Cosmetics.dress(visual, {"hands": "gloves_white"})
	_check(CosmeticShell.worn_gloves(skeleton).mesh != arms._gloves, "the arms would not notice the new gloves")
	arms._rebuild()
	var white := arms._rig.get_node_or_null("Gloves") as MeshInstance3D
	_check(white != null and white.mesh == CosmeticShell.worn_gloves(skeleton).mesh,
		"the first-person arms kept the old gloves")
	Cosmetics.dress(visual, {})
	_check(arms._gloves != null, "the arms would not notice the gloves came off")
	arms._rebuild()
	_check(arms._rig.get_node_or_null("Gloves") == null, "the first-person arms kept gloves after taking them off")
	arms.queue_free()
	visual.queue_free()
	await process_frame
	print("arms: first-person arms wear the same gloves, change and take them off OK")
	finished.push_back("arms")


# -- 혼자하기: 락커 ---------------------------------------------------------------------

func _make_app(view_name: String, money := 0) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/probe_gloves_shoes_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
	if money > 0:
		var store := SauceSaveStore.new(app.save_path_override)
		var state := store.team_state()
		OfficeEconomy.add_line(state, "검사 시작 돈", money)
		_check(store.set_team_state(state) == OK, "could not create temporary locker save")
	set_multiplayer(SceneMultiplayer.new(), NodePath("/root/%s/App" % view_name))
	viewport.add_child(app)
	return app


func _pick(app: SauceApp, index: int) -> void:
	var select: CanvasLayer = app._character_layer
	if select == null or not is_instance_valid(select):
		failures.push_back("no character select to pick %d on" % index)
		return
	select._select(index)
	select._confirm_pick()


func _button(office: OfficeLobby, name: String) -> Button:
	return office._panel_column.find_child(name, true, false) as Button


func _tab(office: OfficeLobby, slot: String) -> void:
	var tab := _button(office, "LockerTab_%s" % slot)
	_check(tab != null, "the locker has no %s tab" % slot)
	if tab != null and not tab.disabled:
		tab.pressed.emit()
	await process_frame


func _solo() -> void:
	var app := _make_app("SoloView", 6000)
	await process_frame
	app._start_solo()
	await process_frame
	_pick(app, 2)
	await process_frame
	var office := app.current_space as OfficeLobby
	var session := app.session
	office.open_locker()
	_check(office.panel_kind() == "locker" and office._panel_column.find_child("Hats", true, false) != null
		and _button(office, "LockerTab_hat") != null and _button(office, "LockerTab_hat").disabled,
		"the locker does not open on the hat tab")
	await _tab(office, "hands")
	var bare := _button(office, "Cosmetic_hands_none")
	var rubber := _button(office, "Cosmetic_gloves_rubber")
	_check(office._panel_column.find_child("Gloves", true, false) != null and office._panel_column.find_child("Hats", true, false) == null,
		"the gloves tab still shows the hats")
	_check(bare != null and bare.disabled and bare.text.contains("맨손") and bare.text.contains("지금 모습")
		and rubber != null and not rubber.disabled and rubber.text.contains("$1,000") and rubber.icon != null,
		"the glove buttons read wrong: %s / %s" % [bare.text if bare else "none", rubber.text if rubber else "none"])
	rubber.pressed.emit()
	await process_frame
	var visual := (office._occupants[1] as Node3D).get_node("Character") as Node3D
	var skeleton := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mirror := 1 << (preload("res://scripts/office_mirror.gd").AVATAR_LAYER - 1)
	var worn := CosmeticShell.worn_gloves(skeleton)
	_check(session.team_money == 5000 and Cosmetics.outfit_of(session.team, 2) == {"hands": "gloves_rubber"}
		and worn != null and worn.layers == mirror, "buying the rubber gloves: $%d, %s, %s" % [
		session.team_money, Cosmetics.outfit_of(session.team, 2), worn.layers if worn else "no gloves"])
	var rubber_mesh: Mesh = worn.mesh if worn != null else null
	var last: Dictionary = (app.save_store.team.ledger as Array).back()
	_check(str(last.text) == "고무장갑 구입" and int(last.amount) == -1000, "the purchase line: %s" % [last])
	_check(_button(office, "LockerTab_hands") != null and _button(office, "LockerTab_hands").disabled
		and _button(office, "Cosmetic_gloves_rubber").text.contains("지금 모습"), "the locker left the gloves tab")
	await _tab(office, "feet")
	var barefoot := _button(office, "Cosmetic_feet_none")
	_check(barefoot != null and barefoot.text.contains("맨발"), "the shoes tab has no bare feet")
	_button(office, "Cosmetic_shoes_sneaker").pressed.emit()
	await process_frame
	var shoes := skeleton.get_node_or_null(CosmeticShell.SHOES_NODE) as MeshInstance3D
	_check(session.team_money == 3500 and shoes != null and shoes.layers == mirror
		and Cosmetics.outfit_of(session.team, 2) == {"hands": "gloves_rubber", "feet": "shoes_sneaker"},
		"buying the sneakers: $%d, %s" % [session.team_money, Cosmetics.outfit_of(session.team, 2)])
	var golden := _button(office, "Cosmetic_shoes_gold")
	_check(golden != null and golden.disabled and golden.text.contains("잔액 부족"), "shoes the team cannot afford are for sale")
	await _tab(office, "hands")
	var gold := _button(office, "Cosmetic_gloves_boxing_gold")
	_check(gold != null and gold.disabled and gold.text.contains("잔액 부족"), "gloves the team cannot afford are for sale")
	_button(office, "Cosmetic_gloves_boxing").pressed.emit()
	await process_frame
	_check(session.team_money == 1000 and CosmeticShell.worn_gloves(skeleton) != null
		and CosmeticShell.worn_gloves(skeleton).mesh != rubber_mesh, "the boxing gloves did not replace the rubber ones")
	var again := _button(office, "Cosmetic_gloves_rubber")
	_check(again != null and again.text.contains("끼기") and not again.disabled, "owned gloves cannot be worn again")
	again.pressed.emit()
	await process_frame
	_check(session.team_money == 1000 and Cosmetics.outfit_of(session.team, 2).hands == "gloves_rubber",
		"putting owned gloves on charged again")
	_button(office, "Cosmetic_hands_none").pressed.emit()
	await process_frame
	_check(CosmeticShell.worn_gloves(skeleton) == null and Cosmetics.outfit_of(session.team, 2) == {"feet": "shoes_sneaker"},
		"taking the gloves off left them on")
	await _tab(office, "hat")
	_check(office._panel_column.find_child("Hats", true, false) != null and _button(office, "Cosmetic_hat_none") != null,
		"the hat tab did not come back")
	office.close_panel()
	_check(app.save_store.team.outfits == {2: {"feet": "shoes_sneaker"}}, "the outfit was not saved: %s" % [
		app.save_store.team.outfits])
	print("solo: locker tabs, buys gloves and shoes, refuses what the team cannot afford, takes gloves off OK")
	finished.push_back("solo")
	app._show_title()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(app.save_path_override))
	app.get_parent().queue_free()
	await process_frame


# -- 같이하기 --------------------------------------------------------------------------

func _party() -> void:
	var host := _make_app("HostView", 3000)
	var guest := _make_app("GuestView")
	await process_frame
	_check(host.session.begin_host_room(PORT, "", true, SauceApp.DEFAULT_STAGE), "host could not open a room")
	await process_frame
	_pick(host, 3)
	_check(guest.session.begin_join_room("127.0.0.1", PORT, ""), "guest could not begin joining")
	_check(await _until(func(): return guest.flow == SauceApp.Flow.OFFICE), "the guest did not reach the office")
	_pick(guest, 1)
	var guest_id := guest.session.local_id()
	_check(await _until(func(): return guest._character_layer == null and host.session.has_character(guest_id)),
		"the guest's pick did not settle")
	await process_frame
	var host_office := host.current_space as OfficeLobby
	_check(guest.session.request_cosmetic_buy("gloves_boxing"), "the guest could not ask to buy gloves")
	_check(await _until(func(): return host.session.team_money == 500 and guest.session.team_money == 500 \
		and Cosmetics.outfit_of(guest.session.team, 1) == {"hands": "gloves_boxing"}), "the guest's purchase did not land")
	var guest_body := host_office._occupants[guest_id] as Node3D
	var guest_skeleton := (guest_body.get_node("Character") as Node3D).find_children("*", "Skeleton3D", true, false)[0]
	var seen := CosmeticShell.worn_gloves(guest_skeleton as Skeleton3D)
	_check(seen != null and (seen.mesh as ArrayMesh).surface_get_name(0) != "", "the host does not see the guest's boxing gloves")
	guest.session._request_outfit.rpc_id(1, Cosmetics.SLOT_FEET, "shoes_gold")
	guest.session._request_cosmetic_buy.rpc_id(1, "shoes_gold")
	for _frame in 30:
		await process_frame
	_check(Cosmetics.outfit_of(host.session.team, 1) == {"hands": "gloves_boxing"} and host.session.team_money == 500,
		"the host let the guest wear or buy shoes the team cannot have")
	print("party: guest buys boxing gloves, host sees them, unowned shoes stay off OK")
	finished.push_back("party")
	guest.session.leave()
	host.session.leave()
	for app in [guest, host]:
		app._show_title()
		await process_frame
		DirAccess.remove_absolute(ProjectSettings.globalize_path(app.save_path_override))
		app.get_parent().queue_free()
		await process_frame
