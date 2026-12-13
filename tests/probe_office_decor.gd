extends SceneTree

# 사무실 격자 꾸미기와 꾸미기 창고(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md` 8단계).
#   * 규칙: 값(소품 $200~800, 큰 가구 $1,000~3,000, 보상은 0), 0.5 m 칸에 맞춤, 벽에 붙임, 겹침·문 앞·
#     사람 선 곳은 안 됨, 납작한 러그 위에는 놓을 수 있음, 저장 파일의 배치 정리
#   * 혼자하기: 창고에서 사서 꺼내 들고, 돌려서 놓는다. 막힌 자리는 붉고 놓이지 않는다. 기본 가구
#     (물질전송기)를 옮기면 E 안내 자리와 몸을 막는 충돌, 연습장의 소스 면이 따라간다. 내 몸 위에
#     놓이면 밖으로 밀려난다. 놓인 꾸미기를 바라보고 E로 다시 든다. 창고에 넣고, 두 번 눌러 되돌린다
#   * 놓인 꾸미기에도 소스가 묻는다(2026-12-13): 소스 면이 꾸미기에 붙고, 줄기와 물은 몸만 막는 상자를
#     지나 그 면에 닿는다. 창고에 넣으면 면은 치워지고 묻은 자국은 남는다
#   * 같이하기: 팀원이 사고 놓고 옮기면 양쪽 화면이 같다. 방장은 사람 위와 가지지 않은 것을 거절한다
#     godot --headless --path . --script tests/probe_office_decor.gd

const PORT := 24901

var failures: Array[String] = []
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


func _make_app(view_name: String, money := 0, extra := {}) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_decor_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
	if money > 0 or not extra.is_empty():
		var store := SauceSaveStore.new(app.save_path_override)
		var state := store.team_state()
		if money > 0:
			OfficeEconomy.add_line(state, "검사 시작 돈", money)
		state.merge(extra, true)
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


func _on_grid(value: float) -> bool:
	return absf(value / OfficeDecor.GRID - roundf(value / OfficeDecor.GRID)) < 0.02


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _run() -> void:
	_rules()
	await _solo()
	await _party()
	for part in ["rules", "solo", "party"]:
		_check(finished.has(part), "the %s part stopped part way" % part)
	if failures.is_empty():
		print("SAUCE_OFFICE_DECOR_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _rules() -> void:
	var small := 0
	var big := 0
	for id in OfficeDecor.shop_ids():
		var price := OfficeDecor.price_of(id)
		if price >= 200 and price <= 800:
			small += 1
		elif price >= 1000 and price <= 3000:
			big += 1
		else:
			failures.push_back("%s costs %d, outside both bands" % [id, price])
	_check(small >= 3 and big >= 3, "the shop has %d small things and %d big ones" % [small, big])
	var rewards: Array[String] = []
	for row in TeamAchievements.LIST:
		if str(row[3]).begins_with("decor_"):
			rewards.push_back(str(row[3]))
	rewards.sort()
	var known := OfficeDecor.reward_ids()
	known.sort()
	_check(rewards == known, "the achievement decor %s is not what the storage knows %s" % [rewards, known])
	_check(OfficeDecor.furniture_ids().size() == 9, "furniture: %s" % [OfficeDecor.furniture_ids()])
	var locker := OfficeDecor.rect_at("Locker", -12.82, 3.0, 0)
	_check(locker.position.distance_to(Vector2(-12.84, 1.75)) < 0.05 and locker.size.distance_to(Vector2(1.77, 2.5)) < 0.05,
		"the locker covers %s at home" % locker)
	# 0.5 m 칸, 벽에 붙임, 90도.
	var spot := OfficeDecor.snap("decor_sofa", Vector2(-5.13, 1.41), 0)
	var rect := OfficeDecor.rect_at("decor_sofa", spot.x, spot.y, 0)
	_check(_on_grid(rect.position.x) and _on_grid(rect.position.y) and rect.size == Vector2(2.0, 1.0),
		"the sofa did not land on the grid: %s" % rect)
	var turned := OfficeDecor.rect_at("decor_sofa", spot.x, spot.y, 1)
	_check(turned.size.is_equal_approx(Vector2(1.0, 2.0)), "a quarter turn did not swap the sofa: %s" % turned)
	var wall := OfficeDecor.snap("Locker", Vector2(-12.6, -6.0), 0)
	_check(is_equal_approx(OfficeDecor.rect_at("Locker", wall.x, wall.y, 0).position.x, OfficeDecor.ROOM.position.x),
		"the locker did not go flush to the wall")
	# 무엇이 막는가.
	var state := OfficeEconomy.empty_state()
	state.owned = PackedStringArray(["decor_sofa", "decor_tomato_crate"])
	_check(OfficeDecor.blocked(state, "decor_sofa", spot.x, spot.y, 0) == "", "a free spot is blocked")
	_check(OfficeDecor.blocked(state, "decor_vending", spot.x, spot.y, 0) != "", "an item nobody owns can be placed")
	var on_locker := OfficeDecor.snap("decor_sofa", Vector2(-11.5, 3.0), 1)
	_check(OfficeDecor.blocked(state, "decor_sofa", on_locker.x, on_locker.y, 1).contains("락커와 겹쳐요"),
		"the sofa can sit inside the locker")
	var at_door := OfficeDecor.snap("decor_tomato_crate", Vector2(0.0, 9.3), 0)
	_check(OfficeDecor.blocked(state, "decor_tomato_crate", at_door.x, at_door.y, 0).contains("문 앞"),
		"the crate can block the door")
	_check(OfficeDecor.blocked(state, "decor_sofa", spot.x, spot.y, 0, [rect.get_center()]).contains("누가 서 있는"),
		"the sofa can land on somebody")
	var on_rug := OfficeDecor.snap("decor_sofa", Vector2(0.0, 0.0), 0)
	_check(OfficeDecor.blocked(state, "decor_sofa", on_rug.x, on_rug.y, 0) == "", "the rug blocks a sofa")
	# 놓고, 넣고, 되돌린다.
	_check(OfficeDecor.place(state, "decor_sofa", spot.x, spot.y, 0), "placing the sofa")
	var stored := OfficeDecor.stored_ids(state)
	_check(stored.size() == 1 and stored[0] == "decor_tomato_crate", "storage after placing the sofa: %s" % [stored])
	_check(not OfficeDecor.place(state, "decor_tomato_crate", spot.x, spot.y, 0), "the crate went on the sofa")
	_check(OfficeDecor.place(state, "Safe", -6.0, -6.0, 2) and (state.layout as Array).size() == 2, "moving the safe")
	_check(OfficeDecor.store(state, "decor_sofa") and not OfficeDecor.store(state, "Safe"), "storing")
	_check(OfficeDecor.reset(state) and (state.layout as Array).is_empty(), "resetting")
	var cleaned := OfficeDecor.clean_layout([{"id": "Safe", "x": -6.0, "z": -6.0, "rot": 6},
		{"id": "Safe", "x": 0.0, "z": 0.0, "rot": 0}, {"id": "decor_vending", "x": 1.0, "z": 1.0, "rot": 0},
		{"id": "Nope", "x": 1.0, "z": 1.0, "rot": 0}, {"id": "decor_sofa", "x": NAN, "z": 1.0, "rot": 0}, 7],
		PackedStringArray(["decor_sofa"]))
	_check(cleaned == [{"id": "Safe", "x": -6.0, "z": -6.0, "rot": 2}], "the layout was not cleaned: %s" % [cleaned])
	# 꾸미기마다 소스가 앉을 면이 있고, 그 면은 꾸미기가 덮는 바닥 위에 있다. 높이는 대강이다: 원탁 위의
	# 병처럼 올려 둔 것은 꾸미기의 높이보다 조금 솟는다.
	for id: String in OfficeDecor.ITEMS:
		var boxes := OfficeDecor.sauce_boxes(id)
		_check(not boxes.is_empty(), "%s has nothing for sauce to land on" % id)
		var floor := OfficeDecor.local_rect(id).grow(0.06)
		for box: Array in boxes:
			var centre: Vector3 = (box[0] as Transform3D).origin
			_check(floor.has_point(Vector2(centre.x, centre.z)) and centre.y > -0.01
				and centre.y < OfficeDecor.height_of(id) + 0.15, "%s has a sauce face outside itself at %s" % [id, centre])
	print("rules: prices, 0.5 m grid, walls, what blocks, place/store/reset, cleaning, sauce faces OK")
	_paths()
	finished.push_back("rules")


## 길: 가구와 꾸미기로 누군가를 가두거나 꾸미기 창고 앞을 둘러막을 수 없다(가구는 창고에서만 옮긴다).
func _paths() -> void:
	_check(is_equal_approx(OfficeDecor.BODY_RADIUS, MayoPlayer.CAPSULE_RADIUS), "the decor rules use a different body")
	var state := OfficeEconomy.empty_state()
	state.owned = PackedStringArray(OfficeDecor.ITEMS.keys())
	var spots := OfficeDecor.placements(state)
	var seen := OfficeDecor._reach(OfficeDecor._walkable(OfficeDecor.solid_rects(spots)), OfficeDecor._door_spot())
	for spot in OfficeDecor._path_spots([]):
		_check(OfficeDecor._near_seen(seen, spot), "the first layout already shuts %s off from the door" % spot)
	# 북동쪽 구석에 선 사람을 소파와 책장으로 가둔다.
	var body := Vector2(11.9, -9.0)
	var sofa := OfficeDecor.snap("decor_sofa", Vector2(11.82, -7.5), 0)
	_check(OfficeDecor.place(state, "decor_sofa", sofa.x, sofa.y, 0, [body]), "the sofa beside the corner was refused")
	var shelf := OfficeDecor.snap("decor_bookshelf", Vector2(10.3, -9.0), 1)
	_check(OfficeDecor.blocked(state, "decor_bookshelf", shelf.x, shelf.y, 1, [body]) == OfficeDecor.PATH_REASON,
		"the bookshelf can shut somebody in the corner")
	_check(OfficeDecor.blocked(state, "decor_bookshelf", shelf.x, shelf.y, 1) == "",
		"the empty corner cannot be closed off")
	# 꾸미기 창고 앞을 문 옆 화분부터 진열장까지 둘러막는다: 마지막 하나가 막힌다.
	var fresh := OfficeEconomy.empty_state()
	fresh.owned = PackedStringArray(OfficeDecor.ITEMS.keys())
	var fence := [["decor_bookshelf", Vector2(6.25, 9.05), 1], ["decor_sofa", Vector2(7.0, 7.23), 0],
		["decor_vending", Vector2(9.5, 7.23), 0], ["decor_doctor_statue", Vector2(11.5, 7.23), 0]]
	for index in fence.size():
		var entry: Array = fence[index]
		var spot := OfficeDecor.snap(entry[0], entry[1], entry[2])
		var why := OfficeDecor.blocked(fresh, entry[0], spot.x, spot.y, entry[2])
		if index < fence.size() - 1:
			_check(why == "" and OfficeDecor.place(fresh, entry[0], spot.x, spot.y, entry[2]),
				"fencing the storage, %s was refused: %s" % [entry[0], why])
		else:
			_check(why == OfficeDecor.PATH_REASON, "the storage can be fenced off: '%s'" % why)
	# 방 가운데에 놓는 것은 막지 않는다.
	var mid := OfficeDecor.snap("decor_round_table", Vector2(-6.0, 4.0), 0)
	_check(OfficeDecor.blocked(fresh, "decor_round_table", mid.x, mid.y, 0) == "", "a table in the open is refused")
	print("paths: nobody shut in, the storage cannot be fenced off OK")


func _solo() -> void:
	var app := _make_app("SoloView", 5000, {"owned": PackedStringArray(["decor_tomato_crate"])})
	await process_frame
	app._start_solo()
	await process_frame
	_pick(app, 0)
	await process_frame
	var office := app.current_space as OfficeLobby
	var session := app.session
	_check(await _until(func(): return office.in_range(), 3600), "the office never handed over to the range body")
	var world := office.range_world()
	# 창고 화면.
	office.open_storage()
	var column := office._panel_column
	var take := column.find_child("Take_decor_tomato_crate", true, false) as Button
	var buy := column.find_child("Buy_decor_sofa", true, false) as Button
	var statue := column.find_child("Buy_decor_doctor_statue", true, false) as Button
	var reward := column.find_child("Reward_decor_ines_card", true, false) as Button
	var reset := column.find_child("ResetLayout", true, false) as Button
	_check(office.panel_kind() == "storage" and take != null and buy != null and buy.text.contains("$1,500")
		and not buy.disabled and statue != null and statue.text.contains("$3,000") and not statue.disabled
		and reward != null and reward.disabled and reward.text.contains("도전과제 보상") and reset != null and reset.disabled,
		"the storage panel reads wrong")
	_check(column.find_child("Move_Transmitter", true, false) != null
		and column.find_child("Move_Decor_PlantCorner", true, false) != null, "the furniture cannot be moved from the panel")
	buy.pressed.emit()
	await process_frame
	var last: Dictionary = (session.team.ledger as Array).back()
	_check(session.team_money == 3500 and (session.team.owned as PackedStringArray).has("decor_sofa")
		and str(last.text) == "소파 구입" and int(last.amount) == -1500, "buying the sofa: $%d %s" % [session.team_money, last])
	var take_sofa := office._panel_column.find_child("Take_decor_sofa", true, false) as Button
	_check(take_sofa != null, "the bought sofa is not in storage")
	# 들고, 돌리고, 놓는다.
	take_sofa.pressed.emit()
	await process_frame
	var ghost := office.get_node_or_null("CarryGhost") as Node3D
	_check(office.is_carrying() and office.panel_kind() == "" and ghost != null and ghost.get_child_count() > 5
		and office.get_node_or_null("CarryGrid") != null, "taking the sofa out did not put it in hand")
	office.carry_aim = Vector2(-6.0, 0.0)
	office._update_carry()
	var held: Dictionary = office.carry_state()
	var before := OfficeDecor.rect_at("decor_sofa", held.spot.x, held.spot.y, held.rot)
	office.rotate_carry(1)
	held = office.carry_state()
	var after := OfficeDecor.rect_at("decor_sofa", held.spot.x, held.spot.y, held.rot)
	_check(held.reason == "" and after.size.is_equal_approx(Vector2(before.size.y, before.size.x))
		and _on_grid(after.position.x) and _on_grid(after.position.y), "the held sofa: %s %s -> %s" % [held, before, after])
	_check(ghost.global_position.distance_to(Vector3(held.spot.x, 0.0, held.spot.y)) < 0.01,
		"the ghost is not where the sofa would go")
	_check(office.place_carry() and not office.is_carrying(), "placing the sofa")
	await process_frame
	var sofa := office._pieces.get("decor_sofa") as Node3D
	_check(sofa != null and _flat(sofa.global_position).distance_to(held.spot) < 0.01
		and sofa.get_node_or_null("Solid") is StaticBody3D, "the placed sofa is not in the office")
	var saved: Array = app.save_store.team_state().layout
	_check(saved.size() == 1 and str(saved[0].id) == "decor_sofa", "the layout was not saved: %s" % [saved])
	await _sofa_takes_sauce(office, world, sofa, after)
	# 막힌 자리.
	office.start_carry("decor_tomato_crate")
	office.carry_aim = after.get_center()
	office._update_carry()
	_check(str(office.carry_state().reason).contains("소파와 겹쳐요") and not office.place_carry() and office.is_carrying(),
		"the crate went onto the sofa: %s" % office.carry_state())
	office.carry_aim = Vector2(0.0, 9.3)
	office._update_carry()
	_check(str(office.carry_state().reason).contains("문 앞"), "the crate can block the door: %s" % office.carry_state())
	office.cancel_carry()
	_check(not office.is_carrying() and (session.team.layout as Array).size() == 1, "cancelling changed the layout")
	print("solo: buy, take out, turn, place on the grid, refuse what overlaps OK")
	# 기본 가구 옮기기: 안내 자리, 몸을 막는 충돌, 연습장의 소스 면이 따라간다.
	var transmitter := office._furniture["Transmitter"] as Node3D
	var home := transmitter.global_position
	office.start_carry("Transmitter")
	office.carry_aim = Vector2(-6.0, -5.0)
	office._update_carry()
	var moved: Dictionary = office.carry_state()
	_check(moved.reason == "" and office.place_carry(), "moving the transmitter: %s" % moved)
	for _frame in 4:
		await physics_frame
	var spot := Vector2(moved.spot.x, moved.spot.y)
	_check(_flat(transmitter.global_position).distance_to(spot) < 0.01, "the transmitter did not move")
	_check(_flat(office._target_position(OfficeLobby.Target.TRANSMITTER)).distance_to(spot) < 0.2,
		"the transmitter's E prompt stayed behind")
	var base_body := office._room.get_node("Transmitter/Base").find_children("*", "StaticBody3D", true, false)
	_check(not base_body.is_empty() and _flat((base_body[0] as Node3D).global_position).distance_to(spot) < 0.2,
		"the transmitter's collision stayed behind")
	var riders := 0
	var astray := 0
	for entry: Array in office._range_followers:
		if entry[1] == transmitter:
			riders += 1
			if _flat((entry[0] as Node3D).global_position).distance_to(spot) > 1.5:
				astray += 1
	_check(riders >= 5 and astray == 0, "the transmitter's sauce faces: %d riding, %d left behind" % [riders, astray])
	print("solo: the transmitter moves with its prompt, collision and sauce faces OK")
	# 내 몸 위에 놓이면 밀려난다(부탁이 가는 사이에 걸어 들어온 경우).
	var pose: Array = world.embedded_pose()
	world.embedded_enter(Vector3(-6.0, (pose[0] as Vector3).y, 4.0), float(pose[1]), float(pose[2]))
	for _frame in 4:
		await physics_frame
	var feet: Vector3 = world.embedded_pose()[0]
	var crate_spot := OfficeDecor.snap("decor_tomato_crate", _flat(feet), 0)
	_check(OfficeDecor.place(session.team, "decor_tomato_crate", crate_spot.x, crate_spot.y, 0),
		"could not drop the crate on the player for the push test")
	session._team_changed()
	await process_frame
	var pushed: Vector3 = world.embedded_pose()[0]
	var crate_rect := OfficeDecor.rect_at("decor_tomato_crate", crate_spot.x, crate_spot.y, 0)
	_check(not crate_rect.grow(OfficeDecor.BODY_RADIUS * 0.8).has_point(_flat(pushed)),
		"the player stayed inside the crate: %s in %s" % [pushed, crate_rect])
	# 놓인 꾸미기를 바라보고 E로 다시 든다.
	var to_crate := crate_rect.get_center() - _flat(pushed)
	world.embedded_enter(pushed, atan2(-to_crate.x, -to_crate.y), -0.35)
	for _frame in 4:
		await physics_frame
	_check(office.interact_target() == OfficeLobby.Target.PIECE and office._aimed_piece == "decor_tomato_crate",
		"looking at the crate does not offer to move it: %d %s" % [office.interact_target(), office._aimed_piece])
	# 놓거나 그만둔 직후의 E는 막혀 있다(사람 손으로는 못 느낄 0.25초). 그 뒤에 누른다.
	await create_timer(0.3).timeout
	await physics_frame
	Input.action_press("interact")
	for _frame in 3:
		await physics_frame
	Input.action_release("interact")
	_check(office.is_carrying() and office.carry_state().id == "decor_tomato_crate", "E did not pick the crate up")
	office.cancel_carry()
	print("solo: a crate dropped on the player pushes them out, and E picks it back up OK")
	# 창고에 넣고, 두 번 눌러 되돌린다.
	_check(session.request_decor_store("decor_sofa"), "storing the sofa")
	await process_frame
	_check(not office._pieces.has("decor_sofa") and OfficeDecor.stored_ids(session.team).has("decor_sofa"),
		"the sofa did not go back to storage")
	# 창고에 든 소파의 면은 치워져 줄기가 닿지 않는다. 묻은 자국은 남아 있다.
	for _frame in 3:
		await physics_frame
	var put_away := 0
	var stain := 0
	var faces: Array = office._decor_faces.get("decor_sofa", [])
	for face: Array in faces:
		var wall := face[0] as ContaminableObject
		if wall.collision_layer == 0 and not wall.visible and wall.global_position.y < PracticeRange.DECOR_PARKED.y + 5.0:
			put_away += 1
		stain += wall.painted_cell_count()
	_check(not faces.is_empty() and put_away == faces.size() and stain > 0,
		"the stored sofa's sauce faces: %d of %d put away, %d cells kept" % [put_away, faces.size(), stain])
	office.open_storage()
	(office._panel_column.find_child("ResetLayout", true, false) as Button).pressed.emit()
	var armed := office._panel_column.find_child("ResetLayout", true, false) as Button
	_check(armed.text.contains("한 번 더") and not (session.team.layout as Array).is_empty(), "the reset did not ask first")
	armed.pressed.emit()
	await process_frame
	_check((session.team.layout as Array).is_empty() and transmitter.global_position.distance_to(home) < 0.01
		and office._pieces.is_empty() and OfficeDecor.stored_ids(session.team).size() == 2
		and _flat(office._target_position(OfficeLobby.Target.TRANSMITTER)).distance_to(_flat(home)) < 0.2,
		"the reset did not bring the office back")
	office.close_panel()
	print("solo: store and reset (asks twice) OK")
	finished.push_back("solo")
	app._show_title()
	await process_frame
	DirAccess.remove_absolute(app.save_path_override)
	app.get_parent().queue_free()
	await process_frame


## 꾸미기 `id`의 소스 면이 모두 놓인 자리(`rect`)에서 보이고 줄기를 받는가.
func _faces_ride(office: OfficeLobby, id: String, rect: Rect2) -> bool:
	var faces: Array = office._decor_faces.get(id, [])
	if faces.is_empty():
		return false
	for face: Array in faces:
		var wall := face[0] as CollisionObject3D
		if not wall.visible or wall.collision_layer == 0 or not rect.has_point(_flat(wall.global_position)):
			return false
	return true


## 놓인 소파에 소스가 묻는다. 소파의 면은 놓인 자리(`rect`)에 붙어 있고, 앞에서 쏜 줄기와 물은 몸만 막는
## 상자(`Solid`)에서 멈추지 않고 그 면에 닿는다. 실제로 쏘면 그 면에 자국이 남는다.
func _sofa_takes_sauce(office: OfficeLobby, world, sofa: Node3D, rect: Rect2) -> void:
	for _frame in 2:
		await physics_frame
	var faces: Array = office._decor_faces.get("decor_sofa", [])
	var riding := 0
	var own := {}
	for face: Array in faces:
		var wall := face[0] as ContaminableObject
		own[wall] = true
		if wall.visible and wall.collision_layer != 0 and rect.grow(0.1).has_point(_flat(wall.global_position)):
			riding += 1
	_check(not faces.is_empty() and faces.size() == OfficeDecor.sauce_boxes("decor_sofa").size() and riding == faces.size(),
		"the sofa's sauce faces: %d listed, %d riding on it" % [faces.size(), riding])
	var front := sofa.global_basis.z.normalized()
	# 오른쪽 방석 한가운데. 소파 한가운데는 두 방석 사이의 틈이다.
	var seat := sofa.global_transform * Vector3(0.43, 0.5, 0.08)
	var over := sofa.global_transform * Vector3(0.43, 1.1, 2.0)
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(over, seat, world.GAMEPLAY_RAY_MASK)
	query.collide_with_areas = true
	query.exclude = world.sauce_self_exclusions(world._local)
	var hit: Dictionary = world.cast_sauce_ray(space, query)
	_check(not hit.is_empty() and own.has(hit.collider), "sauce aimed at the sofa stops at %s" % [hit.get("collider")])
	var water := PhysicsRayQueryParameters3D.create(over, seat, world.HOSE_RAY_MASK)
	water.exclude = world.sauce_self_exclusions(world._local)
	var jet: Dictionary = world._hose_ray(space, water)
	_check(not jet.is_empty() and own.has(jet.collider), "water aimed at the sofa stops at %s" % [jet.get("collider")])
	# 실제로 쏜다: 앞 3 m에서 앉는 자리를 겨눈다.
	var pose: Array = world.embedded_pose()
	var stand := sofa.global_position + front * 3.0
	world.embedded_enter(Vector3(stand.x, (pose[0] as Vector3).y, stand.z), float(pose[1]), float(pose[2]))
	for _frame in 4:
		await physics_frame
	for index in 120:
		world._local.sauce = 1.0
		world.debug_aim_at(seat)
		world.debug_set_input(Vector2.ZERO, false, index % 60 < 40)
		await physics_frame
	world.debug_set_input(Vector2.ZERO, false, false)
	for _frame in 60:
		await physics_frame
	var cells := 0
	for wall in own:
		cells += (wall as ContaminableObject).painted_cell_count()
	_check(cells > 0, "spraying the sofa left no sauce on it")
	print("solo: a placed sofa takes sauce through its body-only box (%d faces, %d cells) OK" % [faces.size(), cells])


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
	var host_office := host.current_space as OfficeLobby
	var guest_office := guest.current_space as OfficeLobby
	_check(await _until(func(): return host_office.in_range() and guest_office.in_range(), 3600),
		"the two did not get their range bodies")
	_check(guest.session.request_decor_buy("decor_floor_lamp"), "the guest could not ask to buy")
	_check(await _until(func(): return host.session.team_money == 2600 and guest.session.team_money == 2600 \
		and OfficeDecor.owns(guest.session.team, "decor_floor_lamp")), "the guest's lamp purchase did not land")
	var lamp := OfficeDecor.snap("decor_floor_lamp", Vector2(-8.0, -6.0), 0)
	guest.session.request_decor_place("decor_floor_lamp", lamp.x, lamp.y, 0)
	_check(await _until(func(): return host_office._pieces.has("decor_floor_lamp") \
		and guest_office._pieces.has("decor_floor_lamp")), "the guest's lamp did not appear on both screens")
	if host_office._pieces.has("decor_floor_lamp") and guest_office._pieces.has("decor_floor_lamp"):
		_check((host_office._pieces["decor_floor_lamp"] as Node3D).global_transform.is_equal_approx(
			(guest_office._pieces["decor_floor_lamp"] as Node3D).global_transform), "the lamp stands apart on the two screens")
	# 두 화면의 연습장 월드 모두 램프의 소스 면이 램프에 붙는다. 면의 번호도 같다: 늦게 온 사람이 받는
	# 자국(`painted_grid_snapshot`)이 같은 면에 앉는다.
	var lamp_rect := OfficeDecor.rect_at("decor_floor_lamp", lamp.x, lamp.y, 0).grow(0.1)
	_check(await _until(func(): return _faces_ride(host_office, "decor_floor_lamp", lamp_rect) \
		and _faces_ride(guest_office, "decor_floor_lamp", lamp_rect), 240),
		"the lamp's sauce faces do not ride on it on both screens")
	var host_faces: Array = host_office._decor_faces.get("decor_floor_lamp", [])
	var guest_faces: Array = guest_office._decor_faces.get("decor_floor_lamp", [])
	var host_first: int = host_office.range_world()._walls.find(host_faces[0][0]) if not host_faces.is_empty() else -1
	var guest_first: int = guest_office.range_world()._walls.find(guest_faces[0][0]) if not guest_faces.is_empty() else -2
	_check(host_first >= 0 and host_first == guest_first,
		"the lamp's sauce faces are numbered %d and %d on the two screens" % [host_first, guest_first])
	var safe := OfficeDecor.snap("Safe", Vector2(-6.0, 6.0), 1)
	guest.session.request_decor_place("Safe", safe.x, safe.y, 1)
	_check(await _until(func(): return _flat((host_office._furniture["Safe"] as Node3D).global_position).distance_to(safe) < 0.01 \
		and _flat((guest_office._furniture["Safe"] as Node3D).global_position).distance_to(safe) < 0.01),
		"the moved safe did not move on both screens")
	# 방장은 사람이 선 곳에 놓지 않는다.
	var host_world := host_office.range_world()
	var pose: Array = host_world.embedded_pose()
	host_world.embedded_enter(Vector3(-7.0, (pose[0] as Vector3).y, -2.0), float(pose[1]), float(pose[2]))
	for _frame in 6:
		await physics_frame
	var host_feet := _flat(host_world.embedded_pose()[0])
	var onto := OfficeDecor.snap("decor_floor_lamp", host_feet, 0)
	_check(OfficeDecor.blocked(host.session.team, "decor_floor_lamp", onto.x, onto.y, 0) == "",
		"the spot under the host is blocked for another reason")
	guest.session.request_decor_place("decor_floor_lamp", onto.x, onto.y, 0)
	guest.session._request_decor_place.rpc_id(1, "decor_vending", -9.0, 6.0, 0)
	for _frame in 30:
		await process_frame
	var standing: Array = OfficeDecor.placements(host.session.team).get("decor_floor_lamp", [])
	_check(Vector2(standing[0], standing[1]).distance_to(lamp) < 0.01, "the host put the lamp on top of itself")
	_check(not OfficeDecor.placements(host.session.team).has("decor_vending"), "the host placed an item nobody owns")
	# 넣기와 되돌리기도 양쪽에.
	guest.session.request_decor_store("decor_floor_lamp")
	_check(await _until(func(): return not host_office._pieces.has("decor_floor_lamp") \
		and not guest_office._pieces.has("decor_floor_lamp")), "storing the lamp did not show on both screens")
	guest.session.request_layout_reset()
	var safe_home := _flat(OfficeDecor.home_of("Safe").origin)
	_check(await _until(func(): return (host.session.team.layout as Array).is_empty() \
		and _flat((guest_office._furniture["Safe"] as Node3D).global_position).distance_to(safe_home) < 0.01),
		"the guest's reset did not bring the safe home on both screens")
	_check((guest.save_store.team.layout as Array).is_empty() and guest.save_store.money == 0,
		"the team layout leaked into the guest's save")
	print("party: the guest buys, places and moves on both screens; the host refuses people and unowned items OK")
	finished.push_back("party")
	guest.session.leave()
	host.session.leave()
	for app in [guest, host]:
		app._show_title()
		await process_frame
		DirAccess.remove_absolute(app.save_path_override)
		app.get_parent().queue_free()
		await process_frame
