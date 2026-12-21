extends "res://tests/probe_practice_range.gd"

## Functional checks in the real office. The inherited helper gives each
## local connection its own scene, save and multiplayer API.
const Drink := preload("res://scripts/office_drink.gd")
const STAND := Vector3(-1.33, 0.0, 18.62)


func _click(world, button: int, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	world._unhandled_input(event)


func _look(office: OfficeLobby, at: Vector3, mark: Vector3) -> void:
	var world = office.range_world()
	await _stand(world, at, mark)
	world._local.player.reset_physics_interpolation()
	for j in 4:
		await physics_frame
		await process_frame


func _run() -> void:
	_test_masks()
	await _drinks()
	await _party_drinks()
	await create_timer(.15).timeout
	for failure in failures:
		push_error(failure)
	print("OFFICE_DRINKS ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)


func _drinks() -> void:
	var app := _make_app("DrinksSolo")
	await process_frame
	app._start_solo()
	await process_frame
	_pick(app, 2)
	await process_frame
	var office := app.current_space as OfficeLobby
	var world = office.range_world()
	var v = office.vending
	_check(await _until(func(): return office.in_range() and world.load_complete, 1600), "no range")
	if not world.load_complete:
		return
	world.debug_set_input(Vector2.ZERO, false, false)
	_check(PracticeRange.HOSES[0].x > 0 and PracticeRange.HOSES[0].z < 13.5, "hose must face left of range door")
	var hose: Vector3 = PracticeRange.HOSES[0]
	await _look(office, hose + Vector3(-1.4,0,0), hose + Vector3.UP)
	var grab: Dictionary = world.play_support.context_target(world._local)
	_check(grab.get("kind") == "hose", "new hose is unreachable")
	await _look(office, STAND, v.position(0))
	var player := world._local.player as MayoPlayer
	var centre := .5 * MayoPlayer.CAPSULE_HEIGHT + PracticeRange.FLOOR_LIFT + .04
	var collision := KinematicCollision3D.new()
	var start := Transform3D(Basis.IDENTITY, STAND + Vector3.UP * centre)
	_check(player.test_move(start, Vector3(-2.9,0,0), collision) \
		and collision.get_collider() == v.machine.get_node("Solid"), "cabinet does not stop the player")
	start.origin = Vector3(-6.3, centre, 15)
	_check(not player.test_move(start, Vector3(12.6,0,0)), "the route between the two doors is blocked")
	_check(office.interact_target() == OfficeLobby.Target.VENDING and not v.can_buy(), "insufficient funds hint")
	_check(not v.buy() and app.session.team_money == 0, "purchased without funds")
	app.session.add_team_money(9)
	for i in 4:
		await _look(office, STAND, v.position(i))
		_check(office.interact_target() == OfficeLobby.Target.VENDING and v.selected == i, "wrong flavour %d" % i)
		_check(v.buy(), "purchase %d failed" % i)
		_check(world.local_drink() == Drink.code(i), "wrong slot for %d" % i)
		_check(app.session.team_money == 8-i, "incorrect debit")
		_check(world._health_hud.shown_coins() == 8-i, "HUD did not show new account balance")
		await process_frame
		var held: Node3D = world.held_object(1)
		_check(held != null and held.get_meta(&"drink",-1) == i, "hand model missing for %d" % i)
		_check(world.held_object_on_body(1) != null and world.held_object_on_body(1) != held, "no milk in mirror")
	if world.local_drink() == 0:
		office.stop_music()
		app.get_parent().queue_free()
		await process_frame
		return
	_check(not v.buy() and app.session.team_money == 5, "full inventory charged")
	_check(app.session.team.ledger.back().text == "야쿠르트 구입", "ledger is missing the product")
	world.tomato_action(1, 11)
	_click(world, MOUSE_BUTTON_RIGHT)
	for frame in 38:
		await physics_frame
	_check(world.local_drink() == Drink.code(0,2), "pressed once must drink once")
	_check(world.held_object(1).get_meta(&"sips", 0) == 2, "missing opened milk model")
	_click(world, MOUSE_BUTTON_RIGHT, false)
	world.tomato_action(1, 13)
	_check(world.local_drink() == Drink.code(2), "changing slots lost another bottle")
	world.tomato_action(1, 11)
	_check(world.local_drink() == Drink.code(0,2), "lost sip count")
	_click(world, MOUSE_BUTTON_RIGHT)
	_check(world.local_drink() == Drink.code(0,1), "second sip")
	_click(world, MOUSE_BUTTON_RIGHT)
	_check(world.local_drink() == 0 and world.item_slots(1)[1] == 0, "third sip did not empty slot")
	await _look(office, STAND, v.position(0))
	_check(v.buy(), "could not reuse slot")
	for i in 4:
		world.tomato_action(1, 11+i)
		var mark := Vector3(-1.75 + 1.2*i,0,14.0)
		await _look(office, Vector3(0,0,17.6), mark)
		_click(world, MOUSE_BUTTON_LEFT)
		_check(world.item_slots(1)[i+1] == 0 and v.flight.bottles.size() == 1, "not thrown")
		_click(world, MOUSE_BUTTON_LEFT, false)
		_check(await _until(func(): return v.flight.bottles.is_empty(), 300), "bottle failed to burst")
		var floor_grid: ContaminationGrid = world._floor.grid
		print("FLOOR ",i," ", world._floor.sauce_kind_at(mark), " ",floor_grid.painted_count, " ", _wall_paint(world))
		_check(world._floor.sauce_kind_at(mark) == ContaminationGrid.KIND_DRINK + i, "wrong liquid on floor %d" % i)
		_check(not world._floor.is_slippery_at(mark), "drink became a sauce hazard")
	_check(app.session.team_money == 4, "using a drink changed balance")
	await _solids(office)
	office.stop_music()
	app.get_parent().queue_free()
	await process_frame


func _party_drinks() -> void:
	var host := _make_app("DrinkHost")
	var guest := _make_app("DrinkGuest")
	await process_frame
	_press(host._title_layer, "같이하기")
	host._port_field.text = "24876"
	host._code_field.text = "milk-test"
	_press(host._party_layer, "방 만들기")
	await process_frame
	_pick(host, HOST_PICK)
	_press(guest._title_layer, "같이하기")
	guest._port_field.text = "24876"
	guest._code_field.text = "milk-test"
	_press(guest._party_layer, "참여하기")
	if not await _until(func(): return guest.flow == SauceApp.Flow.OFFICE and guest._character_layer != null):
		_check(false, "guest could not join")
		return
	_pick(guest, GUEST_PICK)
	var guest_id := guest.session.local_id()
	var h := host.current_space as OfficeLobby
	var g := guest.current_space as OfficeLobby
	var hw = h.range_world()
	var gw = g.range_world()
	_check(await _until(func(): return h.in_range() and g.in_range() and hw.has_embedded_peer(guest_id) \
		and gw.has_embedded_peer(1)), "guest never entered the range")
	hw.debug_set_input(Vector2.ZERO, false, false)
	gw.debug_set_input(Vector2.ZERO, false, false)
	host.session.add_team_money(1)
	await _look(h, STAND + Vector3(0,0,-.96), h.vending.position(3))
	await _look(g, STAND + Vector3(0,0,.59), g.vending.position(2))
	_check(await _until(func(): return guest.session.team_money == 1), "starting funds were not shared")
	# Queue a guest request and spend the same last dollar locally before polling it.
	_check(g.vending.buy(), "guest could not try to vend")
	_check(h.vending.buy(), "host could not buy the last dollar drink")
	_check(await _until(func(): return g.vending.pending < 0 and guest.session.team_money == 0), "last dollar not settled")
	_check(host.session.team_money == 0 and hw.local_drink() == Drink.code(3) \
		and gw.item_slots(1)[1] == 0, "overdraft, duplicate sale, or leaked reservation")
	host.session.add_team_money(4)
	_check(await _until(func(): return guest.session.team_money == 4), "deposit not shared")
	_check(g.vending.buy(), "guest cannot buy")
	_check(await _until(func(): return gw.local_drink() == Drink.code(2) and guest.session.team_money == 3),
		"guest was not given strawberry milk")
	var proxy_id: int = hw.EMBEDDED_PEER_BASE + guest_id
	_check(h._occupants[guest_id].collision_layer == 0 and g._occupants[1].collision_layer == 0,
		"non-paintable lobby copies still block drinks")
	_check(await _until(func(): return hw.held_object(proxy_id) != null), "guest holding invisible")
	_check(hw._health_hud.shown_coins() == 3 and gw._health_hud.shown_coins() == 3, "co-op account on HUD")
	_click(gw, MOUSE_BUTTON_RIGHT)
	_check(await _until(func(): return gw.local_drink() == Drink.code(2,2)), "guest sip failed")
	_check(not host.session._resolve_office_drink(guest_id, Drink.Action.THROW, 1, Drink.code(2)),
		"stale quantity accepted")
	await _look(h, Vector3(2.35,0,15), Vector3(-1.4,1.5,15))
	await _look(g, Vector3(-1.4,0,15), Vector3(2.35,1.4,15))
	var hp: float = hw._local.player.health
	var remote = gw.shooter_for(gw.EMBEDDED_PEER_BASE + 1)
	var visitor = hw.shooter_for(proxy_id)
	_check(await _until(func(): return visitor.player.global_position.distance_to(gw._local.player.global_position) < .08 \
		and remote.player.global_position.distance_to(hw._local.player.global_position) < .08, 600), "stale guest or host pose")
	_check(not host.session._resolve_office_drink(guest_id, Drink.Action.BUY, 2, Drink.code(0)),
		"ranged purchase away from cabinet")
	# A click may arrive before the ordinary movement packet. Stale pose on
	# the host only, to exercise the reliable request's release position.
	visitor.player.global_position = Vector3(-1.4, 1.3, 18.7)
	_click(gw, MOUSE_BUTTON_LEFT)
	var hit := await _until(func(): return hw._local.player.contamination.painted_cell_count() > 0 \
		and remote.player.contamination.painted_cell_count() > 0, 600)
	print("GUEST_THROW ",hit," ",hw._local.player.contamination.painted_cell_count()," ",remote.player.contamination.painted_cell_count())
	_check(hit, "guest drink did not stick to host on both screens")
	_check(hw._local.player.health == hp, "milk damaged a teammate")
	_check(gw.item_slots(1)[1] == 0 and not h.vending.purchases[guest_id].has(1), "guest throw did not consume once")
	_check(hw._local.player.contamination.grid.snapshot() == remote.player.contamination.grid.snapshot(),
		"host and guest disagree about milk on player")
	_check(hw._local.player.contamination.grid.cells.has(ContaminationGrid._drink_byte(5)), "wrong liquid on host")
	_check(not host.session._resolve_office_drink(guest_id, Drink.Action.THROW, 1, Drink.code(2,2)),
		"already used bottle was thrown twice")
	await _look(h, Vector3(2.35,0,15), Vector3(1.69,0,17.8))
	_click(hw, MOUSE_BUTTON_LEFT)
	_check(await _until(func(): return gw._floor.sauce_kind_at(Vector3(1.69,0,17.8)) == 6, 600),
		"host drink missing from guest floor")
	_check(hw._floor.grid.snapshot() == gw._floor.grid.snapshot(), "guest and host floor masks differ")
	_check(gw._floor.grid.painted_count > 0 and guest.session.team_money == 3, "unexpected charge")
	await _look(h, STAND, h.vending.position(0))
	_check(h.vending.buy(), "missing return trip")
	# Return to the host's own mark. Swapping the players by teleporting
	# onto the last received pose can overlap a still-moving remote capsule.
	await _look(h, Vector3(2.35,0,15), Vector3(-1.4,2.1,15))
	_check(await _until(func(): return visitor.player.global_position.distance_to(gw._local.player.global_position) < .08 \
		and remote.player.global_position.distance_to(hw._local.player.global_position) < .08 \
		and absf(angle_difference(visitor.aim_yaw, gw._local.aim_yaw)) < .01 \
		and is_instance_valid(visitor.face_anchor), 600), "guest face not ready")
	if is_instance_valid(visitor.face_anchor):
		var frame: Transform3D = visitor.face_anchor.global_transform * visitor.face_frame
		var height: float = visitor.face_width * VisorContamination.LENS_SIZE.y / VisorContamination.LENS_SIZE.x
		var lens := frame * (Vector3.DOWN * height * .5)
		hw.debug_aim_at(lens)
		var eye: Vector3 = hw._local.aim_pivot.global_position
		var sight: Dictionary = h.vending.flight._ray(eye, eye.direction_to(lens) * 6.0 + eye,
			hw.sauce_self_exclusions(hw._local))
		_check(sight.get("collider") == visitor.player, "glasses are not under the crosshair")
		_click(hw, MOUSE_BUTTON_LEFT)
		_check(await _until(func(): return gw._local.player.visor.painted_cell_count() > 0, 300), "host throw missed glasses")
		_check(gw._local.player.visor.grid.snapshot() == visitor.player.visor.grid.snapshot() \
			and gw._local.player.visor.grid.cells.has(ContaminationGrid._drink_byte(3)), "wrong visor mask")
		_check(gw._local.player.contamination.grid.snapshot() == visitor.player.contamination.grid.snapshot(),
			"guest and host disagree on second body")
		gw._request_wipe()
		_check(await _until(func(): return gw._local.player.visor.painted_cell_count() == 0 \
			and visitor.player.visor.painted_cell_count() == 0, 360), "visor wipe did not replicate")
	guest.session.leave()
	host.session.leave()
	for app in [guest, host]:
		app.current_space.stop_music()
		app.get_parent().queue_free()
	await process_frame


func _test_masks() -> void:
	for sparse in [false,true]:
		var grid := ContaminationGrid.new()
		grid.sparse = sparse
		grid.configure(Vector2(3,3), .05, Color.GRAY, 16)
		grid.deep_threshold = 2
		for i in 4:
			var kind := ContaminationGrid.KIND_DRINK + i
			grid.paint(Vector2.ZERO, .16, 3, -1, 0)
			_check(grid.deep_count > 0, "thick mayo test setup")
			for j in 3:
				grid.paint(Vector2.ZERO, .38, 1, -1, kind)
			_check(grid.sauce_at(Vector2.ZERO) == Vector2i(1, kind) and grid.deep_count == 0, "drink depth")
			var saved := grid.snapshot()
			grid.clear()
			_check(grid.restore_cells(saved) and grid.sauce_at(Vector2.ZERO) == Vector2i(1,kind) \
				and grid.deep_count == 0, "late join colour/depth")
			_check(grid.erase_disc(grid.cell_of(Vector2.ZERO), 1.2) and grid.painted_cell_count() == 0,
				"drink did not wash off")
		grid.paint(Vector2.ZERO, .3, 1, -1, 6)
		grid.paint(Vector2.ZERO, .28, 1, -1, 2)
		_check(grid.sauce_at(Vector2.ZERO) == Vector2i(1,2), "sauce did not cover drink")
		grid.paint(Vector2.ZERO, .28, 63, -1, 2)
		_check(grid.sauce_at(Vector2.ZERO) == Vector2i(63,2), "sauce thickness bits changed")


func _solids(office: OfficeLobby) -> void:
	var world = office.range_world()
	var v = office.vending
	# A wall, the plant beside the range and the vending machine itself.
	var spots := [Vector3(4.88,1.62,17.33),Vector3(4.1,1.02,18.9),Vector3(-4.21,1.25,18.2)]
	for i in spots.size():
		await _look(office, STAND, v.position(i))
		_check(v.buy(), "could not buy for surface test")
		if i == 1:
			_click(world, MOUSE_BUTTON_RIGHT)
			_click(world, MOUSE_BUTTON_RIGHT)
			_check(world.local_drink() == Drink.code(i,1), "partial bottle")
		var origin := Vector3(.4,0,16.5) if i != 2 else STAND
		await _look(office, origin, spots[i])
		var hit: Dictionary = v.flight._ray(world._local.aim_pivot.global_position, spots[i],
			world.sauce_self_exclusions(world._local))
		var surface := hit.get("collider") as ContaminableObject
		_check(surface != null, "no paintable collider for %s" % spots[i])
		_click(world, MOUSE_BUTTON_LEFT)
		_check(await _until(func(): return v.flight.bottles.is_empty(), 300), "no surface impact")
		if surface == null:
			continue
		var count := surface.painted_cell_count()
		var has_color := false
		for grid in surface.grids:
			if grid != null:
				has_color = has_color or grid.cells.has(ContaminationGrid._drink_byte(3+i))
		print("SURFACE ", i, " ",hit.position," ",count," ", has_color)
		_check(count > 0 and has_color, "missing liquid on %s" % spots[i])
		world._wash_hose_surface(hit)
		_check(surface.painted_cell_count() < count, "hose missed %s" % spots[i])
