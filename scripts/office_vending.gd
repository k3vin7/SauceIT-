extends RefCounted
## Office only. This room runs one range per player, so payments, bottle
## ownership and impact stamps are resolved once, on the host's copy.
const Drink := preload("res://scripts/office_drink.gd")
const L10n := preload("res://scripts/i18n/language.gd")
const Flight := preload("res://scripts/office_drink_flight.gd")
const SPACING := .45
const FRONT := .86
const RESERVED := -7
var office
var world
var machine: Node3D
var focus: MeshInstance3D
var selected := -1
var pending := -1
var purchases: Dictionary = {}
var flight := Flight.new()


func setup(lobby, range_world, cabinet: Node3D) -> void:
	office = lobby
	world = range_world
	machine = cabinet
	flight.setup(office, world)
	world.drink_used.connect(_use)
	# A luminous rim on the physical button names the same bottle as the HUD.
	focus = MeshInstance3D.new()
	focus.name = "Selection"
	focus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color("fff5a3")
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for p in [Vector2(-1,-1), Vector2(-1,1), Vector2(1,1), Vector2(1,-1), Vector2(-1,-1)]:
		mesh.surface_add_vertex(Vector3(.196*p.x, .088*p.y, 0))
		mesh.surface_add_vertex(Vector3(.173*p.x, .066*p.y, 0))
	mesh.surface_end()
	focus.mesh = mesh
	machine.add_child(focus)
	focus.hide()


func highlight(active: bool) -> void:
	if focus == null:
		return
	focus.visible = active and selected >= 0
	if focus.visible:
		focus.position = Vector3((selected - 1.5) * SPACING, 1.684, FRONT + .012)


func position(index: int) -> Vector3:
	return machine.to_global(Vector3((index - 1.5) * SPACING, 2.04, FRONT))


func _flash_tray(index: int) -> void:
	# The colour of the dispensed drink flashes under the delivery flap.
	var bar := MeshInstance3D.new()
	bar.name = "DeliveryLight"
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var strip := BoxMesh.new()
	strip.size = Vector3(1.37, .03, .012)
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = Drink.COLORS[index]
	strip.material = light
	bar.mesh = strip
	bar.position = Vector3(0, .714, .707)
	machine.add_child(bar)
	var tween := bar.create_tween()
	tween.tween_property(bar, "scale:x", .01, Drink.RAISE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(bar.queue_free)


func _near(player: MayoPlayer, index: int, tolerance := 0.0) -> bool:
	var at := machine.to_local(player.global_position)
	var gap := Vector2(at.x - (index - 1.5) * SPACING, at.z - FRONT)
	return at.z > FRONT and absf(at.y - 1.5) < 2.1 and gap.length() <= office.OFFICE_REACH + tolerance


func aim() -> bool:
	selected = -1
	if not office.in_range() or not is_instance_valid(machine) or world._local == null \
			or world._hose_slot_of(1) >= 0:
		return false
	var camera := world._camera as Camera3D
	if camera == null:
		return false
	var eye := machine.to_local(camera.global_position)
	if eye.z <= FRONT or eye.z > FRONT + office.OFFICE_REACH + 4.0:
		return false
	var direction := machine.global_basis.inverse() * -camera.global_basis.z
	if direction.z >= -.03:
		return false
	var hit := eye + direction * ((FRONT - eye.z) / direction.z)
	if absf(hit.x) > SPACING * 2.0 or hit.y < 1.49 or hit.y > 2.51:
		return false
	var index := clampi(floori(hit.x / SPACING + 2.0), 0, 3)
	if not _near(world._local.player, index) or not office._in_sight(camera.global_position, position(index), machine):
		return false
	selected = index
	return true


func prompt() -> String:
	var name := L10n.t(Drink.NAMES[selected])
	var price := LuxuryItems.money_text(Drink.PRICE)
	if world.item_slots(1).find(0, 1) < 0 and pending < 0:
		return L10n.t("%s · 칸이 꽉 찼어요 · 2~5번 중 하나를 비우세요") % name
	if office.session == null or office.session.team_money < Drink.PRICE:
		return L10n.t("%s  ·  %s · 잔액 부족") % [name, price]
	return L10n.t("%s  ·  사기  %s") % [name, price]


func can_buy() -> bool:
	return pending < 0 and selected >= 0 and office.session != null \
		and office.session.team_money >= Drink.PRICE and world.item_slots(1).find(0, 1) >= 0


func buy() -> bool:
	if not aim() or not can_buy() or office._busy() or office.is_carrying():
		return false
	var slots: Array = world.item_slots(1)
	pending = slots.find(0, 1)
	# A pickup cannot take a guest's free slot during the round trip.
	slots[pending] = RESERVED
	if not office.session.request_office_drink(Drink.Action.BUY, pending, Drink.code(selected)):
		reject()
		return false
	return true


func _use(slot: int, value: int, action: int) -> void:
	if office.session == null or pending >= 0 or office._busy() or office.is_carrying():
		return
	pending = slot
	if not office.session.request_office_drink(action, slot, value):
		reject()


func reject() -> void:
	if pending >= 1:
		var slots: Array = world.item_slots(1)
		if slots[pending] == RESERVED:
			slots[pending] = 0
		pending = -1


func range_id(peer: int) -> int:
	return 1 if peer == office._local_id() else world.EMBEDDED_PEER_BASE + peer


func _after(action: int, value: int) -> int:
	if action == Drink.Action.BUY:
		return value
	return value - 1 if action == Drink.Action.SIP and Drink.sips(value) > 1 else 0


## Only the owner has all five inventory slots in the embedded range. The host
## keeps a matching receipt per drink slot, never trusting a submitted quantity.
func authorize(peer: int, action: int, slot: int, value: int) -> Array:
	if not world.load_complete or slot < 1 or slot > 4 or not Drink.is_drink(value) \
			or not office.session.has_character(peer):
		return []
	var id := range_id(peer)
	var shooter = world._shooters.get(id)
	if shooter == null or shooter.player.state != MayoPlayer.State.NORMAL or world._hose_slot_of(id) >= 0:
		return []
	var owned: Dictionary = purchases.get(peer, {})
	var origin := Vector3.ZERO
	var velocity := Vector3.ZERO
	var serial := 0
	match action:
		Drink.Action.BUY:
			var i := Drink.flavor(value)
			if Drink.sips(value) != Drink.SIPS or owned.has(slot) \
					or not _near(shooter.player, i, .35 if id != 1 else 0.0) \
					or not office._in_sight(shooter.aim_pivot.global_position, position(i), machine):
				return []
			if id == 1 and (world.item_slots(1)[slot] != RESERVED or pending != slot):
				return []
			if not OfficeEconomy.spend(office.session.team, "%s 구입" % Drink.NAMES[i], Drink.PRICE):
				return []
		Drink.Action.SIP, Drink.Action.THROW:
			if owned.get(slot, 0) != value or world._held_item_code(id) != value:
				return []
			if action == Drink.Action.THROW:
				var launch := flight.launch(shooter, -world._aim_basis(shooter).z)
				origin = launch[0]
				velocity = launch[1]
				serial = launch[2]
		_:
			return []
	var remaining := _after(action, value)
	if remaining == 0:
		owned.erase(slot)
	else:
		owned[slot] = remaining
	purchases[peer] = owned
	if action == Drink.Action.BUY:
		office.session._team_changed()
	return [origin, velocity, serial]


func accept(peer: int, action: int, slot: int, value: int, origin: Vector3, velocity: Vector3, serial: int) -> void:
	if not world.load_complete:
		return
	if action == Drink.Action.BUY:
		_flash_tray(Drink.flavor(value))
	var id := range_id(peer)
	if id == 1:
		world.item_slots(1)[slot] = _after(action, value)
		pending = -1
		if action == Drink.Action.BUY:
			world.tomato_action(1, 10 + slot)
	if world._shooters.has(id):
		world.play_drink_action(id, slot, value, action)
	if action == Drink.Action.THROW:
		flight.start(serial, id, value, origin, velocity)
