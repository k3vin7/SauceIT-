extends SceneTree

# 사무실 안의 사격 연습장을 확인한다(성능 측정 아님). 방 안에서 바로 쏘고, 어디로도 옮겨 가지 않는다.
#   혼자하기
#     * 캐릭터를 고르면 곧바로 병을 든 몸(연습장의 몸)이 된다. 사무실은 그대로 사무실이다(Flow.OFFICE)
#     * 앞벽 진열대에서 소스 세 가지를, 뒷벽 선택대에서 파츠 전부를 집는다(E 안내 그대로)
#     * 표적은 쓰러지고 같은 자리에 다시 선다. 플레이어는 다치지 않는다
#     * 병을 든 채 방 밖으로 나가 홀의 바닥과 벽에 쏘고, 물 호스로 씻고, 지도를 쓴다
#   같이하기 (127.0.0.1)
#     * 참가자의 몸이 방장의 연습장 월드에 서서 참가자가 하는 대로 움직인다
#     * 참가자가 쏜 소스가 방장의 화면에도 묻고, 팀원의 몸에도 소스가 묻는다

const PORT := 24861
const HOST_PICK := 3
const GUEST_PICK := 1

var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _until(condition: Callable, frames := 3600) -> bool:
	for _index in frames:
		if condition.call():
			return true
		await process_frame
	return false


func _make_app(view_name: String) -> SauceApp:
	var viewport := SubViewport.new()
	viewport.name = view_name
	viewport.own_world_3d = true
	root.add_child(viewport)
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.name = "App"
	app.save_path_override = "res://tmp/sauce_it_range_%s_%d.cfg" % [view_name, Time.get_ticks_usec()]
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


func _press(parent: Node, caption: String) -> void:
	for child in parent.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text == caption and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return
	failures.push_back("no available button: %s" % caption)


## 사무실의 몸을 홀의 문 앞에 세우고 방 안으로 걸어 들어간다. 참가자의 몸은 방장이 걷게
## 하므로(`TruckLobby.apply_occupant_pose`), 참가자일 때는 방장의 사무실(`authority`)에서도
## 같은 자리에 세운다 -- 참가자 화면에서만 옮기면 방장의 다음 자세가 곧바로 덮어쓴다.
func _walk_in(office: OfficeLobby, authority: OfficeLobby = null) -> bool:
	var id := office._local_id()
	var body := office._occupants[id] as CharacterBody3D
	body.position = Vector3(3.5, body.position.y, 15.0)
	body.velocity = Vector3.ZERO
	if authority != null and authority != office:
		var theirs := authority._occupants[id] as CharacterBody3D
		theirs.position = Vector3(3.5, theirs.position.y, 15.0)
		theirs.velocity = Vector3.ZERO
	office._yaw = -PI * 0.5
	office._apply_local_look()
	office.debug_input_override = true
	office.debug_move = Vector2(0.0, -1.0)
	var entered := false
	for _index in 600:
		await physics_frame
		if office.in_range():
			entered = true
			break
	office.debug_move = Vector2.ZERO
	return entered


## 연습장의 몸을 `at`(바닥)에 세우고 `look`를 보게 한다.
func _stand(world, at: Vector3, look: Vector3) -> void:
	world._local.player.global_position = at + Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * 0.5
	world._local.player.velocity = Vector3.ZERO
	for _index in 4:
		await physics_frame
	world.debug_aim_at(look)
	await physics_frame


## `from`(바닥)에 서서 `at`을 향해 `frames`만큼 눌렀다 떼며 쏜다.
func _spray(world, from: Vector3, at: Vector3, frames: int) -> void:
	await _stand(world, from, at)
	for index in frames:
		world.debug_aim_at(at)
		world.debug_set_input(Vector2.ZERO, false, index % 60 < 20)
		await physics_frame
	world.debug_set_input(Vector2.ZERO, false, false)
	for _index in 90:
		await physics_frame


func _wall_paint(world) -> int:
	var total := 0
	for wall in world._walls:
		total += wall.painted_cell_count()
	return total


func _run() -> void:
	await _solo()
	await _party()
	if failures.is_empty():
		print("SAUCE_PRACTICE_RANGE_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _solo() -> void:
	var app := _make_app("SoloView")
	await process_frame
	_press(app._title_layer, "혼자하기")
	await process_frame
	_pick(app, 2)
	await process_frame
	var office := app.current_space as OfficeLobby
	var world = office.range_world()
	_check(world != null and await _until(func(): return world.load_complete, 1200),
		"the office has no firing range world")
	# 캐릭터를 골랐으니 문을 지나지 않아도 병을 든 몸이다.
	_check(await _until(func(): return office.in_range(), 600), "picking a character did not hand over a bottle")
	_check(app.flow == SauceApp.Flow.OFFICE and app.current_space == office, "entering the range left the office")
	_check(world.is_embedded_active() and world.gameplay_input_enabled(), "the range did not take over")
	_check(world._enemies.size() == PracticeRange.TARGET_ROWS.size(), "the range has the wrong targets")
	_check(office.is_occupant_pinned(1), "the office body is not following the range body")

	# 진열대: 병마다 E 안내가 뜨고, 누르면 그 소스로 가득 찬다.
	for sauce in PracticeRange.SAUCE_SPOTS.size():
		var spot: Vector3 = PracticeRange.SAUCE_SPOTS[sauce]
		await _stand(world, Vector3(spot.x, 0.0, spot.z + 1.4), spot)
		# E 안내는 한번 잡은 대상을 0.3초 붙들고 있다(`TomatinaPlaySupport.context_target`).
		# 병은 1 m 간격이라 옆 병의 안내가 아직 남아 있을 수 있다: 그 시간이 지나기를 기다린다.
		var settled := Time.get_ticks_msec() + 400
		while Time.get_ticks_msec() < settled:
			await physics_frame
		var target: Dictionary = world.play_support.context_target(world._local)
		_check(not target.is_empty() and target.kind == "range_sauce" and int(target.id) == sauce,
			"bottle %d on the rack is not something to take" % sauce)
		world._local.sauce = 0.2
		world.perform_context_action(1, "range_sauce", sauce)
		_check(world._local.sauce_kind == world.STATION_SAUCES[sauce] and world._local.sauce > 0.99,
			"sauce %d was not handed over full" % sauce)
	# 선택대: 파츠마다.
	for part in range(world.SauceParts.CATALOG.size() - 1, -1, -1):
		var spot := PracticeRange.part_spot(part)
		await _stand(world, Vector3(spot.x, 0.0, spot.z - 1.4), spot)
		var target: Dictionary = world.play_support.context_target(world._local)
		_check(not target.is_empty() and target.kind == "range_part" and int(target.id) == part,
			"part %d on the table is not something to take" % part)
		world.perform_context_action(1, "range_part", part)
		_check(world._local.sauce_part == part, "part %d was not fitted" % part)

	# 토마토 상자: 집으면 손에 들리고, 힘을 모아 던지면 날아가 터진다.
	var crate: Vector3 = PracticeRange.TOMATO_SPOT
	await _stand(world, Vector3(crate.x, 0.0, crate.z + 1.4), crate)
	var settled_crate := Time.get_ticks_msec() + 400
	while Time.get_ticks_msec() < settled_crate:
		await physics_frame
	var crate_target: Dictionary = world.play_support.context_target(world._local)
	_check(not crate_target.is_empty() and crate_target.kind == "range_tomato", "the tomato crate is not something to take from")
	world.perform_context_action(1, "range_tomato", 0)
	_check(world.local_holds_tomato(), "the crate handed over no tomato")
	world.debug_aim_at(Vector3(PracticeRange.FIRING_X + 5.0, 1.0, 15.0))
	await physics_frame
	world.tomato_action(1, 3)
	for _index in 30:
		await physics_frame
	world.tomato_action(1, 1)
	_check(not world.local_holds_tomato() and world._thrown_tomatoes.size() == 1, "the tomato was not thrown")
	_check(await _until(func(): return world._thrown_tomatoes.is_empty(), 600), "the thrown tomato never landed")
	world._item_selected[1] = 0
	# 폭발에 깎인 허수아비의 체력이 돌아오기를 기다린다.
	_check(await _until(func(): return world._enemies[0].health >= world._enemies[0].max_health, 900),
		"a scarecrow hurt by the tomato did not recover")

	# 가까운 허수아비를 기본 줄기로 쏜다: 체력이 깎이지만 쓰러지지 않고, 밀리지 않고, 다시 찬다.
	var first = world._enemies[0]
	var stood: Vector3 = first.global_position
	_check(first.undying and first.health >= first.max_health, "the target is not a fresh scarecrow")
	await _stand(world, Vector3(PracticeRange.FIRING_X, 0.0, first.global_position.z), first.global_position)
	var lowest: float = first.health
	for index in 900:
		world.debug_aim_at(first.global_position)
		world.debug_set_input(Vector2.ZERO, false, index % 90 < 60)
		if world._local.sauce < 0.3:
			world.request_range_sauce(2)
		await physics_frame
		lowest = minf(lowest, first.health)
	world.debug_set_input(Vector2.ZERO, false, false)
	world.debug_clear_input_override()
	_check(lowest < first.max_health * 0.5, "the stream barely hurt the scarecrow (%.1f of %.1f)" % [lowest, first.max_health])
	_check(first.is_alive() and world._enemies[0] == first, "the scarecrow went down")
	_check(first.global_position.distance_to(stood) < 0.05, "the scarecrow was pushed off its post")
	_check(await _until(func(): return first.health >= first.max_health, 900), "the scarecrow's health did not come back")
	_check(world._local.player.health >= world._local.player.max_health - 0.01, "the range hurt the player")

	# 문으로 걸어 나온다: 병은 그대로 들고 있다.
	await _stand(world, Vector3(6.6, 0.0, 15.0), Vector3(0.0, 2.3, 15.0))
	world.debug_set_input(Vector2(0.0, -1.0), false, false)
	var body := office._occupants[1] as CharacterBody3D
	_check(await _until(func(): return body.position.x < 3.0, 600), "the range body could not walk out of the door")
	world.debug_set_input(Vector2.ZERO, false, false)
	_check(office.in_range() and world.is_embedded_active() and world.gameplay_input_enabled(),
		"walking out of the door took the bottle away")
	_check(app.flow == SauceApp.Flow.OFFICE, "leaving the range left the office")

	# 홀의 바닥과 벽에 쏜다: 사무실의 바닥과 벽에도 소스가 묻는다.
	world.perform_context_action(1, "range_part", 0)
	world._local.sauce = 1.0
	var floor_before: int = world._floor.grid.painted_count
	await _spray(world, Vector3(0.0, 0.0, 15.0), Vector3(-1.5, 0.0, 12.5), 240)
	_check(world._floor.grid.painted_count > floor_before, "sauce left no mark on the hall floor")
	var wall_before := _wall_paint(world)
	world._local.sauce = 1.0
	await _spray(world, Vector3(-2.0, 0.0, 12.5), Vector3(-4.8, 1.3, 12.0), 240)
	_check(_wall_paint(world) > wall_before, "sauce left no mark on the hall wall")

	# 자국은 맞은 조각의 가장자리에서 끊기지 않는다: 사물함 문짝 끝에 맞은 소스는 옆 문짝으로
	# 이어지고, 바닥에 그린 노란 줄에 맞은 소스는 바닥의 것이다.
	var doors: Array = []
	for wall in world._walls:
		if absf(wall.size.x - 0.74) < 0.03 and absf(wall.size.y - 2.72) < 0.03 and wall.size.z < 0.1:
			doors.push_back(wall)
	_check(doors.size() >= 2, "the lockers' doors are not there to stain (%d)" % doors.size())
	if doors.size() >= 2:
		doors.sort_custom(func(a, b): return a.global_position.distance_squared_to(doors[0].global_position) 			< b.global_position.distance_squared_to(doors[0].global_position))
		var door: ContaminableObject = doors[0]
		var beside: ContaminableObject = doors[1]
		var toward: Vector3 = (beside.global_position - door.global_position)
		toward.y = 0.0
		var face_out: Vector3 = door.global_basis.z.normalized()
		var edge: Vector3 = door.global_position + toward.normalized() * (door.size.x * 0.5 - 0.04) 			+ face_out * door.size.z * 0.5
		var beside_before: int = beside.painted_cell_count()
		world.sauce_wraps = false
		world._record_splat(door, edge + Vector3.UP * 0.6, face_out, world._local, true, ContaminationGrid.KIND_KETCHUP)
		_check(door.painted_cell_count() > 0, "a splat on a locker door left no mark")
		_check(beside.painted_cell_count() == beside_before, "the old cut-off behaviour marked the next door")
		world.sauce_wraps = true
		world._record_splat(door, edge + Vector3.DOWN * 0.6, face_out, world._local, true, ContaminationGrid.KIND_KETCHUP)
		_check(beside.painted_cell_count() > beside_before,
			"a splat on the edge of a locker door stopped at the door")
	# 옆 조각이 더 튀어나와 있을 때: 낮은 턱은 타고 넘어 그 앞면으로 이어지고, 넘친 길이보다
	# 높은 턱은 옆면까지만 묻는다. 뒤를 보는 면에는 묻지 않는다.
	var built: int = world._walls.size()
	var high := Vector3(40.0, 30.0, 40.0)
	world._create_wall("WrapHit", high, Vector3(1.0, 1.0, 0.2), Color.WHITE, false, true)
	world._create_wall("WrapLowStep", high + Vector3(0.8, 0.0, 0.03), Vector3(0.6, 1.0, 0.26), Color.WHITE, false, true)
	world._create_wall("WrapTallStep", high + Vector3(-0.8, 0.0, 0.7), Vector3(0.6, 1.0, 1.6), Color.WHITE, false, true)
	await physics_frame
	var hit_wall: ContaminableObject = world._walls[built]
	var low_step: ContaminableObject = world._walls[built + 1]
	var tall_step: ContaminableObject = world._walls[built + 2]
	# Faces: 0 +X, 1 -X, 4 +Z (the fronts here), 5 -Z (the backs).
	world._record_splat(hit_wall, high + Vector3(0.44, 0.0, 0.1), Vector3.BACK, world._local, true,
		ContaminationGrid.KIND_KETCHUP)
	_check(hit_wall.grids[4].painted_cell_count() > 0, "the test wall took no splat")
	_check(low_step.grids[4].painted_cell_count() > 0,
		"a splat did not carry over a low step onto the front of the neighbour that stands proud")
	_check(low_step.grids[5].painted_cell_count() == 0 and hit_wall.grids[5].painted_cell_count() == 0,
		"a splat was carried round onto a face that looks away from it")
	world._record_splat(hit_wall, high + Vector3(-0.44, 0.0, 0.1), Vector3.BACK, world._local, true,
		ContaminationGrid.KIND_KETCHUP)
	_check(tall_step.grids[0].painted_cell_count() > 0,
		"a splat did not run up the side of a neighbour that stands in its way")
	_check(tall_step.grids[4].painted_cell_count() == 0,
		"a splat reached the front of a neighbour standing a metre and a half proud")
	# 앞을 덮고 있는 조각: 벽 위쪽을 따라 붙은 띠처럼 맞은 면 앞에 다른 조각이 서 있으면, 그 아래로
	# 들어간 부분은 띠에 묻는다. 그리고 아랫면으로 접힌 자국은 모서리에서 바로 이어진다.
	built = world._walls.size()
	var higher := high + Vector3(0.0, 6.0, 0.0)
	world._create_wall("WrapFace", higher, Vector3(1.0, 1.0, 0.2), Color.WHITE, false, true)
	world._create_wall("WrapBand", higher + Vector3(0.0, 0.35, 0.13), Vector3(1.0, 0.3, 0.06), Color.WHITE, false, true)
	await physics_frame
	var face_wall: ContaminableObject = world._walls[built]
	var band: ContaminableObject = world._walls[built + 1]
	world._record_splat(face_wall, higher + Vector3(0.0, 0.12, 0.1), Vector3.BACK, world._local, true,
		ContaminationGrid.KIND_KETCHUP)
	_check(band.painted_cell_count() > 0,
		"a splat under a band that stands in front of the wall left the band clean")
	world._record_splat(face_wall, higher + Vector3(0.0, -0.42, 0.1), Vector3.BACK, world._local, true,
		ContaminationGrid.KIND_KETCHUP)
	# Face 3 looks down; its cells run across in x and from back to front in z.
	_check(face_wall.grids[3].is_painted(Vector2(0.0, 0.05)),
		"a splat folded onto the underside left a gap along the edge it came over")
	# 사물함: 문짝 사이로 보이는 몸통에 맞은 소스는 양옆 문짝에 묻는다.
	if doors.size() >= 2:
		var locker_body: ContaminableObject
		for wall in world._walls:
			if absf(wall.size.x - 2.42) < 0.05 and absf(wall.size.y - 3.02) < 0.05 and wall.size.z > 0.5:
				locker_body = wall
		_check(locker_body != null, "the locker's body is not there to stain")
		if locker_body != null:
			var one: ContaminableObject = doors[0]
			var two: ContaminableObject = doors[1]
			var out_of: Vector3 = locker_body.global_basis.z.normalized()
			var between: Vector3 = (one.global_position + two.global_position) * 0.5
			between += out_of * (locker_body.size.z * 0.5 - (between - locker_body.global_position).dot(out_of))
			for wall in [one, two]:
				for grid in wall.grids:
					grid.clear()
			world._record_splat(locker_body, between + Vector3.UP * 0.3, out_of, world._local, true,
				ContaminationGrid.KIND_MUSTARD)
			_check(one.painted_cell_count() > 0 and two.painted_cell_count() > 0,
				"sauce between two locker doors left the doors clean (%d and %d cells)"
				% [one.painted_cell_count(), two.painted_cell_count()])
	var decal: ContaminableObject
	for wall in world._walls:
		if world._is_floor_decal(wall) and (decal == null or wall.size.z > decal.size.z):
			decal = wall
	_check(decal != null, "the office floor has no painted line")
	if decal != null:
		var on_line: Vector3 = decal.global_position + Vector3.UP * decal.size.y * 0.5
		var line_floor: int = world._floor.grid.painted_count
		world._record_splat(decal, on_line, Vector3.UP, world._local, true, ContaminationGrid.KIND_KETCHUP)
		_check(decal.painted_cell_count() == 0, "sauce on a floor line was kept on the line, not the floor")
		_check(world._floor.grid.painted_count > line_floor, "sauce on a floor line left no mark on the floor")
		_check(world._floor.global_position.y > on_line.y, "the floor's sauce is drawn under the line")

	# 물 호스: 홀의 구석에서 잡고, 멀리 들고 가서도 바닥을 씻는다.
	var reel: Vector3 = PracticeRange.HOSES[0]
	await _stand(world, reel + Vector3(1.3, 0.0, -0.6), reel + Vector3.UP * 1.0)
	var grab: Dictionary = world.play_support.context_target(world._local)
	_check(not grab.is_empty() and grab.kind == "hose", "the hose reel is not something to take")
	world.perform_context_action(1, "hose", 0)
	_check(world._hose_slot_of(1) == 0, "the hose did not open")
	# 릴에서 먼 사무실 한가운데 바닥을 한 평 더럽히고, 거기까지 호스를 들고 가서 쓴다.
	var clean: int = world._floor.grid.painted_count
	world._floor.fill_rect(Vector3(-0.5, 0.0, 1.5), Vector3(0.5, 0.0, 2.5), 3, ContaminationGrid.KIND_KETCHUP)
	var dirty: int = world._floor.grid.painted_count
	_check(dirty > clean + 50, "the office floor took no sauce")
	world._local.player.global_position = Vector3(0.0, MayoPlayer.CAPSULE_HEIGHT * 0.5, 5.0)
	world._local.player.velocity = Vector3.ZERO
	var goal: int = clean + (dirty - clean) / 4
	var washed := false
	for index in 600:
		world.debug_aim_at(Vector3(0.4 * sin(float(index) * 0.07), 0.0, 2.0 + 0.4 * cos(float(index) * 0.05)))
		world.debug_set_input(Vector2.ZERO, false, false)
		await physics_frame
		if world._floor.grid.painted_count <= goal:
			washed = true
			break
	_check(world._hose_slot_of(1) == 0, "the hose shut itself off away from its reel")
	_check(washed, "the hose did not wash the office floor (%d clean, %d dirty, %d after)" 		% [clean, dirty, world._floor.grid.painted_count])
	# 물 호스는 허수아비에 묻은 소스도 씻는다: 때리지는 않는다.
	for cell_x in 6:
		first.contamination.paint_mayo_cell(Vector2i(cell_x * 3, 4), ContaminationGrid.KIND_KETCHUP)
	_check(first.contamination.painted_cell_count() > 0, "the scarecrow took no sauce")
	var scarecrow_health: float = first.health
	world._local.player.global_position = first.global_position + Vector3(-3.0, 0.0, 0.0)
	world._local.player.global_position.y = MayoPlayer.CAPSULE_HEIGHT * 0.5
	world._local.player.velocity = Vector3.ZERO
	var rinsed := false
	for index in 300:
		world.debug_aim_at(first.global_position)
		world.debug_set_input(Vector2.ZERO, false, false)
		await physics_frame
		if first.contamination.painted_cell_count() == 0:
			rinsed = true
			break
	_check(rinsed, "the hose did not wash the scarecrow (%d cells left)" % first.contamination.painted_cell_count())
	# 물줄기는 허수아비에서 멈춘다: 뚫고 지나가지 않는다.
	world.debug_aim_at(first.global_position)
	await physics_frame
	var jet: Dictionary = world._hose_path(world._local)
	_check(not jet.hit.is_empty() and jet.hit.collider == first,
		"the water went through the scarecrow (stopped at %s)" % [jet.hit.get("collider")])
	var jet_end: Vector3 = jet.points[jet.points.size() - 1]
	_check(Vector2(jet_end.x - first.global_position.x, jet_end.z - first.global_position.z).length() < first.radius + 0.4,
		"the water ends %.2f m from the scarecrow" % jet_end.distance_to(first.global_position))
	_check(first.health >= scarecrow_health - 0.01 and first.global_position.distance_to(stood) < 0.05,
		"the hose hurt or pushed the scarecrow")
	# 천장 조명처럼 작은 물건은 물이 닿지 않는 윗면과 뒷면까지 씻긴다.
	var shade: ContaminableObject
	for wall in world._walls:
		# The lamp over the hall the hose reel stands in.
		if absf(wall.size.x - 1.0) < 0.05 and absf(wall.size.y - 0.32) < 0.05 and wall.global_position.y > 4.0 				and (shade == null or wall.global_position.distance_to(reel)
					< shade.global_position.distance_to(reel)):
			shade = wall
	_check(shade != null, "the office has no ceiling lamp to stain")
	if shade != null:
		for n in 3:
			shade.paint_mayo(shade.global_position + Vector3(0.38, shade.size.y * 0.5, 0.38), Vector3.UP,
				ContaminationGrid.KIND_KETCHUP)
		var toward_reel := Vector3(reel.x - shade.global_position.x, 0.0, reel.z - shade.global_position.z).normalized()
		var under := Vector3(shade.global_position.x, MayoPlayer.CAPSULE_HEIGHT * 0.5,
			shade.global_position.z) + toward_reel * 2.4
		world._local.player.global_position = under
		world._local.player.velocity = Vector3.ZERO
		# The far side from where the player stands, and the top.
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			shade.paint_mayo(shade.global_position + side * shade.size.x * 0.5, side, ContaminationGrid.KIND_KETCHUP)
		_check(shade.grids[2].painted_cell_count() > 0 and shade.painted_cell_count() > shade.grids[2].painted_cell_count(),
			"the lamp took no sauce on its top and far side")
		rinsed = false
		var struck = null
		for index in 900:
			# The jet pushes whoever holds it backwards: stood back in place each step.
			world._local.player.global_position = under
			world._local.player.velocity = Vector3.ZERO
			# Waved about the lamp, as somebody hosing it down does: the nozzle is
			# at the hip, so the water lands beside where the eye is looking.
			var sweep := float(index) * 0.11
			world.debug_aim_at(shade.global_position + Vector3(cos(sweep), 0.0, sin(sweep)) * (0.4 + 1.3 * fmod(sweep * 0.07, 1.0)))
			world.debug_set_input(Vector2.ZERO, false, false)
			await physics_frame
			var lamp_jet: Dictionary = world._hose_path(world._local)
			if not lamp_jet.hit.is_empty() and lamp_jet.hit.collider == shade:
				struck = lamp_jet.hit.collider
			if shade.painted_cell_count() == 0:
				rinsed = true
				break
		_check(world._hose_slot_of(1) == 0, "the hose shut off under the lamp")
		var last_jet: Dictionary = world._hose_path(world._local)
		var jet_tip: Vector3 = last_jet.points[last_jet.points.size() - 1]
		_check(rinsed, "the hose left %d cells of sauce on the ceiling lamp (water %s the lamp itself; jet ended %.2f m from it)"
			% [shade.painted_cell_count(), "struck" if struck != null else "never struck", jet_tip.distance_to(shade.global_position)])
	# 그리고 다른 사람의 몸과 안경도.
	var guest_state: PackedFloat32Array = world.embedded_state()
	guest_state[0] = 0.0
	guest_state[1] = MayoPlayer.CAPSULE_HEIGHT * 0.5
	guest_state[2] = 2.0
	guest_state[18] = 0.0
	world.apply_embedded_peer(7, 1, guest_state)
	var guest = world._shooters[world.EMBEDDED_PEER_BASE + 7].player
	for _index in 6:
		world.apply_embedded_peer(7, 1, guest_state)
		await physics_frame
	for cell_x in 6:
		guest.contamination.paint_mayo_cell(Vector2i(cell_x * 3, 4), ContaminationGrid.KIND_KETCHUP)
	guest.visor.paint_cell(Vector2i(4, 4), ContaminationGrid.KIND_KETCHUP, ContaminationGrid.BRUSH_POOL)
	_check(guest.contamination.painted_cell_count() > 0 and guest.visor.painted_cell_count() > 0,
		"the other body took no sauce")
	world._local.player.global_position = Vector3(0.0, MayoPlayer.CAPSULE_HEIGHT * 0.5, 5.0)
	world._local.player.velocity = Vector3.ZERO
	rinsed = false
	for index in 300:
		world.apply_embedded_peer(7, 1, guest_state)
		world.debug_aim_at(guest.global_position)
		world.debug_set_input(Vector2.ZERO, false, false)
		await physics_frame
		if guest.contamination.painted_cell_count() == 0 and guest.visor.painted_cell_count() == 0:
			rinsed = true
			break
	_check(rinsed, "the hose did not wash the other player (%d body, %d glasses)"
		% [guest.contamination.painted_cell_count(), guest.visor.painted_cell_count()])
	# 물줄기는 다른 사람의 몸에서도 멈춘다.
	world.apply_embedded_peer(7, 1, guest_state)
	world.debug_aim_at(guest.global_position)
	await physics_frame
	jet = world._hose_path(world._local)
	_check(not jet.hit.is_empty() and jet.hit.collider == guest,
		"the water went through the other player (stopped at %s)" % [jet.hit.get("collider")])
	world.remove_embedded_peer(7)
	world.perform_context_action(1, "hose", 0)
	_check(world._hose_slot_of(1) < 0, "the hose did not close")
	world.debug_set_input(Vector2.ZERO, false, false)

	# 샤워기: 꺼져 있으면 그 아래에 서도 그대로이고, 틀면 몸과 안경이 씻긴다.
	var me = world._local.player
	for cell_x in 6:
		me.contamination.paint_mayo_cell(Vector2i(cell_x * 3, 4), ContaminationGrid.KIND_MAYO)
	me.visor.paint_cell(Vector2i(4, 4), ContaminationGrid.KIND_MAYO, ContaminationGrid.BRUSH_POOL)
	var under: Vector3 = office._shower_position
	await _stand(world, Vector3(under.x, 0.0, under.z), under + Vector3(0.0, 0.0, 2.0))
	for _index in 20:
		await physics_frame
	_check(me.contamination.painted_cell_count() > 0 and me.visor.painted_cell_count() > 0,
		"a shower that is off washed the player")
	office.toggle_prop(OfficeLobby.PROP_SHOWER)
	_check(await _until(func(): return me.contamination.painted_cell_count() == 0 \
		and me.visor.painted_cell_count() == 0, 300), "the running shower did not wash the player")
	office.toggle_prop(OfficeLobby.PROP_SHOWER)

	# 병을 든 채로 사무실의 지도를 쓴다.
	await _stand(world, Vector3(0.0, 0.0, -7.0), Vector3(0.0, 2.35, -8.65))
	for _index in 6:
		await physics_frame
	_check(office.interact_target() == OfficeLobby.Target.MAP, "the map is not something to use with a bottle in hand")
	office.open_map()
	for _index in 4:
		await physics_frame
	_check(office.is_map_open() and not world.gameplay_input_enabled(), "the range body kept moving behind the map")
	office.close_map()
	for _index in 4:
		await physics_frame
	_check(world.gameplay_input_enabled(), "closing the map did not give the bottle back")
	world.debug_clear_input_override()
	print("solo: walk in -> rack, table, targets -> walk out with the bottle -> hose -> map OK")


func _party() -> void:
	var host := _make_app("HostView")
	var guest := _make_app("GuestView")
	await process_frame
	_press(host._title_layer, "같이하기")
	host._port_field.text = str(PORT)
	host._code_field.text = "test-code"
	_press(host._party_layer, "방 만들기")
	await process_frame
	_pick(host, HOST_PICK)
	_press(guest._title_layer, "같이하기")
	guest._port_field.text = str(PORT)
	guest._code_field.text = "test-code"
	_press(guest._party_layer, "참여하기")
	_check(await _until(func(): return guest.flow == SauceApp.Flow.OFFICE and guest._character_layer != null),
		"joining did not lead to the office")
	var guest_id := guest.session.local_id()
	_pick(guest, GUEST_PICK)
	var host_office := host.current_space as OfficeLobby
	var guest_office := guest.current_space as OfficeLobby
	_check(await _until(func(): return host.session.can_start_stage() \
		and guest_office._occupants.has(guest_id) and host_office._occupants.has(guest_id)),
		"the party never settled in the office")
	var guest_world = guest_office.range_world()
	_check(await _until(func(): return guest_world.load_complete, 1200), "the guest has no range world")

	# 참가자가 들어간다: 방장의 사무실에는 방 안을 걷는 모습이 간다. 방장은 그대로다.
	_check(await _walk_in(guest_office, host_office), "the guest could not walk into the range")
	_check(guest_world.is_embedded_active() and guest_world._is_authority(),
		"the guest's range is not its own to run")
	await _stand(guest_world, Vector3(14.0, 0.0, 17.0), Vector3(30.0, 1.0, 17.0))
	var seen := host_office._occupants[guest_id] as CharacterBody3D
	_check(await _until(func(): return absf(seen.position.x - 14.0) < 0.3 and absf(seen.position.z - 17.0) < 0.3, 600),
		"the host does not see the guest standing in the range")
	# 방장의 월드에 참가자의 몸이 서 있고, 참가자가 선 곳에 있다. 사무실의 몸은 그리지 않는다.
	var host_world = host_office.range_world()
	_check(await _until(func(): return host_world.has_embedded_peer(guest_id), 600),
		"the host's range has no body for the guest")
	var proxy = host_world.shooter_for(host_world.EMBEDDED_PEER_BASE + guest_id)
	_check(proxy != null and await _until(func(): return absf(proxy.player.global_position.x - 14.0) < 0.4 \
		and absf(proxy.player.global_position.z - 17.0) < 0.4, 600),
		"the guest's body in the host's range is not where the guest stands")
	_check(not (seen.get_node("Character") as Node3D).visible, "the host draws the guest twice")
	# 참가자가 바닥에 쏜다: 방장의 화면에도 묻는다.
	var host_floor: int = host_world._floor.grid.painted_count
	var guest_floor: int = guest_world._floor.grid.painted_count
	guest_world._local.sauce = 1.0
	await _spray(guest_world, Vector3(14.0, 0.0, 17.0), Vector3(16.5, 0.0, 15.5), 240)
	_check(guest_world._floor.grid.painted_count > guest_floor, "the guest's own sauce left no mark")
	_check(await _until(func(): return host_world._floor.grid.painted_count > host_floor, 600),
		"the guest's sauce left no mark on the host's screen")
	# The guest faces away. Both copies of the body must receive the same rear hit.
	await _stand(guest_world, Vector3(14.0, 0.0, 17.0), Vector3(30.0, 1.0, 17.0))
	for frame in 12:
		await physics_frame
	proxy.player.contamination.clear()
	guest_world._local.player.contamination.clear()
	var body_before: int = proxy.player.contamination.painted_cell_count() if proxy != null else 0
	host_world._local.sauce = 1.0
	await _spray(host_world, Vector3(11.0, 0.0, 17.0), Vector3(14.0, 1.2, 17.0), 240)
	_check(proxy != null and proxy.player.contamination.painted_cell_count() > body_before,
		"sauce does not land on a teammate")
	var local_body: BodyContamination = guest_world._local.player.contamination
	_check(await _until(func(): return (local_body.painted_cell_count() > 0
		and local_body.cells_md5() == proxy.player.contamination.cells_md5()), 180),
		"the shooter and the guest's mirrored body do not share the same rear stain")
	var mirror_layer := preload("res://scripts/office_mirror.gd").AVATAR_LAYER
	var mirror_meshes: Array[Node] = guest_world._local.player_visual.find_children("*", "MeshInstance3D", true, false)
	var painted_mirror_mesh := false
	for mesh: MeshInstance3D in mirror_meshes:
		if mesh.visible and mesh.get_layer_mask_value(mirror_layer) and mesh.material_overlay is ShaderMaterial:
			painted_mirror_mesh = painted_mirror_mesh or mesh.material_overlay.get_shader_parameter("mask_texture") == local_body.grid.texture
	_check(painted_mirror_mesh and not guest_world._camera.get_cull_mask_value(mirror_layer),
		"the mirror does not render the local body and its own paint texture")
	# Exercise the client-to-host relay as well as the host's broadcast.
	await _stand(host_world, Vector3(11.0, 0.0, 17.0), Vector3(2.0, 1.0, 17.0))
	for frame in 12:
		await physics_frame
	var host_proxy = guest_world.shooter_for(guest_world.EMBEDDED_PEER_BASE + 1)
	var host_body: BodyContamination = host_world._local.player.contamination
	host_body.clear()
	host_proxy.player.contamination.clear()
	var rear: Vector3 = host_proxy.player.global_position + host_proxy.player.global_basis.z * 0.6
	guest_world._record_splat(host_proxy.player, rear, host_proxy.player.global_basis.z,
		guest_world._local, true, ContaminationGrid.KIND_MAYO, -1.0, -host_proxy.player.global_basis.z)
	_check(await _until(func(): return (host_body.painted_cell_count() > 0
		and host_body.cells_md5() == host_proxy.player.contamination.cells_md5()), 180),
		"the host did not receive the guest's rear hit")
	guest_world.perform_context_action(1, "range_part", 5)
	_check(guest_world._local.sauce_part == 0, "a part was fitted from across the room")

	# 늦게 들어온 사람: 그 전에 묻은 소스를 방장에게서 받는다. 참가자의 자국을 전부 지우고
	# (방금 들어온 화면처럼) 다시 청한다 -- 바닥도 벽도 방장의 것과 같아져야 한다.
	host_world._local.sauce = 1.0
	await _spray(host_world, Vector3(9.0, 0.0, 17.0), Vector3(9.0, 1.5, 19.7), 200)
	var host_walls := _wall_paint(host_world)
	_check(host_walls > 0, "the host's sauce left no mark on the range wall")
	guest_world._floor.grid.clear()
	for wall in guest_world._walls:
		for face in wall.face_count():
			wall.grids[face].clear()
	_check(guest_world._floor.grid.painted_count == 0 and _wall_paint(guest_world) == 0, "the guest's marks were not cleared")
	guest.session._range_snapshot_sent.clear()
	host.session._range_snapshot_sent.clear()
	guest.session.request_range_snapshot()
	_check(await _until(func(): return guest_world._floor.grid.painted_count == host_world._floor.grid.painted_count \
		and _wall_paint(guest_world) == _wall_paint(host_world), 900),
		"a late arrival was not sent the marks already there (floor %d/%d, walls %d/%d)" % [
			guest_world._floor.grid.painted_count, host_world._floor.grid.painted_count,
			_wall_paint(guest_world), _wall_paint(host_world)])

	# 참가자가 병을 든 채 홀로 나온다: 방장은 홀을 걷는 모습을 본다.
	await _stand(guest_world, Vector3(0.0, 0.0, 15.0), Vector3(0.0, 1.0, 0.0))
	_check(await _until(func(): return absf(seen.position.x) < 0.3 and absf(seen.position.z - 15.0) < 0.3, 600),
		"the host does not see the guest carrying the bottle out into the hall")
	_check(guest_office.in_range() and guest_world.is_embedded_active(), "the guest lost the bottle in the hall")
	_check(host.session.can_start_stage(), "the office is not ready to set out after the range")
	print("party: guest walks in -> host sees it -> guest walks out with the bottle OK")
