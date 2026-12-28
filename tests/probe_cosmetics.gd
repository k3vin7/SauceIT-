extends SceneTree

# 꾸미기 상점(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`, `Cosmetics`).
#   * 규칙: 정가(모자 $1,000~5,000, 소스통 $500~2,500), 토마토 모자는 팔지 않음, 쓴 것은 가진 것만
#   * 입히기: 모자는 머리 꼭대기에 달리고 벗기면 사라진다. 소스통은 통 색만 바뀌고 반투명은 그대로
#   * 혼자하기: 락커에서 모자를 사면 통장에서 나가고 바로 쓴다. 다른 모자로 바꾸고 벗는다.
#     작업대의 소스통 칸은 잔액이 모자라면 사지 못한다. 축제에 가면 그 모습 그대로다
#   * 같이하기: 팀원이 산 소스통이 방장 화면의 그 팀원 몸에 보이고, 가지지 않은 것은 못 쓴다
#     godot --headless --path . --script tests/probe_cosmetics.gd

const PORT := 24891

var failures: Array[String] = []
## 끝까지 간 부분들. 스크립트 오류로 중간에 끊긴 부분은 여기에 없어 실패로 센다.
var finished: Array[String] = []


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


func _make_app(view_name: String, money := 0) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_cosmetics_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
	if money > 0:
		var store := SauceSaveStore.new(app.save_path_override)
		var state := store.team_state()
		OfficeEconomy.add_line(state, "검사 시작 돈", money)
		store.set_team_state(state)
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


func _run() -> void:
	_rules()
	await _dressing()
	await _solo()
	await _party()
	for part in ["rules", "dressing", "solo", "party"]:
		_check(finished.has(part), "the %s part stopped part way" % part)
	if failures.is_empty():
		print("SAUCE_COSMETICS_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _rules() -> void:
	for id in Cosmetics.ids(Cosmetics.SLOT_HAT):
		var price := Cosmetics.price_of(id)
		_check(id == "hat_tomato" and price == 0 or price >= 1000 and price <= 5000, "%s costs %d" % [id, price])
	for id in Cosmetics.ids(Cosmetics.SLOT_BOTTLE):
		var price := Cosmetics.price_of(id)
		_check(price >= 500 and price <= 2500, "%s costs %d" % [id, price])
	_check(Cosmetics.ids(Cosmetics.SLOT_HAT).size() == 7 and Cosmetics.ids(Cosmetics.SLOT_BOTTLE).size() == 6,
		"the catalogue size changed")
	var outfits := Cosmetics.clean_outfits({0: {"hat": "hat_party", "bottle": "bottle_gold"}, "2": {"hat": "hat_crown"},
		9: {"hat": "hat_party"}, 1: {"hat": "bottle_mint"}}, PackedStringArray(["hat_party", "hat_crown"]))
	_check(outfits == {0: {"hat": "hat_party"}, 2: {"hat": "hat_crown"}}, "outfits were not cleaned: %s" % [outfits])
	var state := OfficeEconomy.normalized({"owned": PackedStringArray(["bottle_mint"]),
		"outfits": {3: {"bottle": "bottle_mint", "hat": "hat_crown"}}})
	_check(state.outfits == {3: {"bottle": "bottle_mint"}}, "the team state keeps an outfit it does not own")
	print("rules: prices in their bands, only owned things worn OK")
	finished.push_back("rules")


# The character file no longer embeds a bottle. Attach the same separate
# model the game uses before exercising the outfit and replication paths.
func _equip_tube(visual: Node3D) -> MeshInstance3D:
	const Game := preload("res://scripts/mayo_prototype.gd")
	var rig := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var grip := BoneAttachment3D.new()
	grip.bone_name = Game.SAUCE_TUBE_SOCKET
	rig.add_child(grip)
	var tube := Game.SAUCE_TUBE_SCENE.instantiate()
	grip.add_child(tube)
	return tube.find_child("*SauceTube_Bottle*", true, false) as MeshInstance3D


func _dressing() -> void:
	var visual := TruckLobby.CHARACTER_SCENES[3].instantiate() as Node3D
	root.add_child(visual)
	var shell := _equip_tube(visual)
	Cosmetics.dress(visual, {"hat": "hat_crown", "bottle": "bottle_gold"})
	await process_frame
	await process_frame
	var hat := Cosmetics.worn_hat(visual)
	var skeleton := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_Head")).origin
	_check(hat != null and hat.name == "hat_crown" and hat.global_position.y > head.y,
		"the crown is not above the head: %s vs %s" % [hat.global_position if hat else "none", head])
	var cap := shell.get_surface_override_material(Cosmetics.CAP_SURFACE) as ShaderMaterial
	var tube := shell.get_surface_override_material(0) as StandardMaterial3D
	var source := shell.mesh.surface_get_material(0) as StandardMaterial3D
	_check(cap != null and cap.shader == Cosmetics.PropMetal.SHADER
		and cap.get_shader_parameter("base_color") == Cosmetics.BOTTLES.bottle_gold[3] and tube != null
		and is_equal_approx(tube.albedo_color.a, source.albedo_color.a), "the gold bottle was not painted, or lost its see-through")
	Cosmetics.dress(visual, {"hat": "hat_party"})
	await process_frame
	_check(Cosmetics.worn_hat(visual) != null and Cosmetics.worn_hat(visual).name == "hat_party"
		and shell.get_surface_override_material(Cosmetics.CAP_SURFACE) == null, "changing the outfit left the old one on")
	Cosmetics.dress(visual, {})
	await process_frame
	_check(Cosmetics.worn_hat(visual) == null, "taking the hat off left it on")
	visual.queue_free()
	print("dressing: crown on top of the head, gold bottle stays see-through, both come off OK")
	finished.push_back("dressing")


func _hat_button(office: OfficeLobby, id: String) -> Button:
	return office._panel_column.find_child("Cosmetic_%s" % id, true, false) as Button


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
	_check(office.panel_kind() == "locker" and office._panel_column.find_child("ChangeCharacter", true, false) != null,
		"the locker has no character button")
	var tomato := _hat_button(office, "hat_tomato")
	var party := _hat_button(office, "hat_party")
	var none := _hat_button(office, "hat_none")
	_check(tomato != null and tomato.disabled and tomato.text.contains("도전과제 보상"), "the tomato hat is for sale")
	_check(party != null and not party.disabled and party.text.contains("$1,000") and none != null and none.disabled
		and none.text.contains("지금 모습"), "the locker buttons read wrong")
	party.pressed.emit()
	await process_frame
	var body := office._occupants[1] as Node3D
	var visual := body.get_node("Character") as Node3D
	_check(session.team_money == 5000 and (session.team.owned as PackedStringArray).has("hat_party")
		and Cosmetics.outfit_of(session.team, 2) == {"hat": "hat_party"}, "buying the party hat: $%d, %s" % [
		session.team_money, Cosmetics.outfit_of(session.team, 2)])
	var hat := Cosmetics.worn_hat(visual)
	_check(hat != null and hat.name == "hat_party"
		and (hat.find_children("*", "GeometryInstance3D", true, false)[0] as GeometryInstance3D).layers \
			== 1 << (preload("res://scripts/office_mirror.gd").AVATAR_LAYER - 1),
		"the local body does not wear the hat in the mirror layer")
	var last: Dictionary = (app.save_store.team.ledger as Array).back()
	_check(str(last.text) == "고깔모자 구입" and int(last.amount) == -1000, "the purchase line: %s" % [last])
	_hat_button(office, "hat_crown").pressed.emit()
	await process_frame
	_check(session.team_money == 0 and Cosmetics.worn_hat(visual).name == "hat_crown", "the crown did not replace the party hat")
	var again := _hat_button(office, "hat_party")
	_check(again != null and again.text.contains("쓰기") and not again.disabled, "an owned hat cannot be worn again")
	var beret := _hat_button(office, "hat_beret")
	_check(beret != null and beret.disabled and beret.text.contains("잔액 부족"), "a hat the team cannot afford is for sale")
	again.pressed.emit()
	await process_frame
	_check(Cosmetics.worn_hat(visual).name == "hat_party" and session.team_money == 0, "putting an owned hat on charged again")
	_hat_button(office, "hat_none").pressed.emit()
	await process_frame
	_check(Cosmetics.worn_hat(visual) == null and Cosmetics.outfit_of(session.team, 2).is_empty(),
		"taking the hat off left it on")
	_hat_button(office, "hat_crown").pressed.emit()
	office.close_panel()
	office.open_bench()
	var skins := office._bench_skins.get_children()
	_check(skins.size() == 7 and (skins[0] as Button).text.contains("기본 병") and (skins[0] as Button).disabled
		and (skins[6] as Button).disabled and (skins[6] as Button).text.contains("잔액 부족")
		and (skins[1] as Button).icon != null, "the workbench bottle buttons read wrong")
	office.close_bench()
	print("solo: locker buys and swaps hats, bench refuses a skin the team cannot afford OK")
	# 축제에서도 그 모습 그대로: 왕관과 민트 병(1인칭 소스통도).
	var state: Dictionary = app.save_store.team_state()
	var owned: PackedStringArray = state.owned
	owned.push_back("bottle_mint")
	state.owned = owned
	state.outfits = {2: {"hat": "hat_crown", "bottle": "bottle_mint"}}
	session.set_team_progress(state)
	office.pick_stage("stage_2")
	office.request_start()
	_check(await _until(func(): return app.flow == SauceApp.Flow.STAGE or app.flow == SauceApp.Flow.LOADING \
		and app._arrival != null and is_instance_valid(app._arrival) and app._arrival.active, 3600),
		"the tomato festival did not load")
	session.request_intro_skip()
	_check(await _until(func(): return app.flow == SauceApp.Flow.STAGE, 3600), "the tomato festival did not begin")
	for _frame in 20:
		await physics_frame
	var world = app.current_space
	var shooter = world._local
	var worn := Cosmetics.worn_hat(shooter.player_visual)
	_check(worn != null and worn.name == "hat_crown", "the stage body does not wear the crown")
	var shell := shooter.weapon_sway.find_child("*SauceTube_Bottle*", true, false) as MeshInstance3D
	var cap := shell.get_surface_override_material(Cosmetics.CAP_SURFACE) as StandardMaterial3D if shell else null
	var mint: Color = Cosmetics.BOTTLES.bottle_mint[3]
	_check(cap != null and cap.albedo_color.is_equal_approx(Color(mint.darkened(0.42), mint.a)),
		"the first-person bottle is not mint: %s" % (cap.albedo_color if cap else "none"))
	print("solo: the festival wears the crown and the mint bottle OK")
	finished.push_back("solo")
	app._show_title()
	await process_frame
	DirAccess.remove_absolute(app.save_path_override)
	app.get_parent().queue_free()
	await process_frame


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
	var guest_body := host_office._occupants[guest_id] as Node3D
	var shell := _equip_tube(guest_body.get_node("Character") as Node3D)
	_check(guest.session.request_cosmetic_buy("bottle_glow"), "the guest could not ask to buy a bottle")
	_check(await _until(func(): return host.session.team_money == 1000 and guest.session.team_money == 1000 \
		and Cosmetics.outfit_of(guest.session.team, 1) == {"bottle": "bottle_glow"}), "the guest's purchase did not land")
	var cap := shell.get_surface_override_material(Cosmetics.CAP_SURFACE) as StandardMaterial3D
	_check(cap != null and cap.albedo_color == Cosmetics.BOTTLES.bottle_glow[3],
		"the host does not see the guest's glowing bottle")
	guest.session._request_outfit.rpc_id(1, Cosmetics.SLOT_HAT, "hat_tomato")
	guest.session._request_cosmetic_buy.rpc_id(1, "hat_tomato")
	for _frame in 30:
		await process_frame
	_check(Cosmetics.outfit_of(host.session.team, 1) == {"bottle": "bottle_glow"} and host.session.team_money == 1000,
		"the host let the guest wear or buy the reward hat")
	_check(host.save_store.team.outfits == {1: {"bottle": "bottle_glow"}} and guest.save_store.money == 0,
		"the outfit was not saved on the host, or leaked into the guest's save")
	print("party: guest buys the glow bottle, host sees it, the reward hat stays locked OK")
	finished.push_back("party")
	guest.session.leave()
	host.session.leave()
	for app in [guest, host]:
		app._show_title()
		await process_frame
		DirAccess.remove_absolute(app.save_path_override)
		app.get_parent().queue_free()
		await process_frame
