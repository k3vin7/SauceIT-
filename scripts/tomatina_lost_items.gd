class_name TomatinaLostItems
extends Node3D

## Stage 2, second leg: Inés, sat in the market refuge, dropped her wallet, her
## bag and her keys on the way there. The doctor radios it in as the party steps
## out of the water yard, and the three lie along the second leg beside its own
## dangers: the wallet on the long slippery stretch by a body, the bag at the
## back of the dead-end pocket, the keys in front of the market shutter the brute
## bursts out of. Hand them to her in the market refuge and the whole team is paid.
##
## Optional: nothing waits on it. What has been picked up is the team's, so it
## does not matter who carries what, and nothing is lost when somebody goes down.
##
## **The authority decides** (a pick-up, a hand-over). Each step is a combat cue,
## so every peer moves the same three bits the same way; the bits also ride the
## Tomatina status for a peer that joins late.

const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")

const ASK_CUE := 36
const PICK_CUE := 37
const RETURN_CUE := 38
const OWNER := "이네스"
## [이름, 셀]. 이름은 줍기 안내와 무전에 그대로 쓴다.
const ITEMS := [
	["지갑", Vector2(4.0, 181.5)],
	["가방", Vector2(41.3, 137.6)],
	["열쇠", Vector2(21.6, 162.4)],
]
const ALL := (1 << 3) - 1
## 하나에 이만큼, 셋째를 돌려주는 순간 `BONUS`를 더. 팀원 모두가 받는다.
const COINS_EACH := 5
const BONUS := 10
const PICK_REACH := 2.6
const ITEM_SCALE := 1.8
## 화면 크기로 고정한 반짝임(`fixed_size`): 1m 앞에 놓인 이만한 판과 같게 보인다.
const GLINT_SIZE := 0.12
const GLINT_HEIGHT := 0.9
const LEG := 1
const LINE_SECONDS := 7.0
const ASK_LINE := ["시장 피난처에서 무전 왔어요. 이네스 씨가 오는 길에 지갑이랑 가방, 열쇠를 흘렸대요. 보이면 주워다 줘요!",
	DoctorDialogue.VoiceCue.CURIOUS]
const FOUND_ALL_LINE := ["셋 다 찾았어요! 시장 피난처의 이네스 씨에게 돌려줘요.", DoctorDialogue.VoiceCue.CHUCKLE]

var world
var state_asked := false
## Bits by `ITEMS` index: picked up, and handed over.
var picked := 0
var returned := 0
## Inés's index among the refuge survivors, or -1 where there is none.
var owner_index := -1
var _views: Array[Node3D] = []
var _glints: Array[MeshInstance3D] = []
var _clock := 0.0
var _radio: Panel
var _radio_left := 0.0


func build() -> void:
	owner_index = -1
	var survivors = world._refuge_survivors
	if is_instance_valid(survivors):
		for index in survivors.people.size():
			if survivors.people[index].person.name == OWNER:
				owner_index = index
				break
	for index in ITEMS.size():
		var view := _make_view(index)
		add_child(view)
		var at := item_at(index)
		view.global_position = at
		view.rotation.y = [0.6, -0.9, 2.1][index]
		_views.push_back(view)


func item_at(index: int) -> Vector3:
	return TomatinaMap.at_cell(ITEMS[index][1])


func reset() -> void:
	state_asked = false
	picked = 0
	returned = 0
	_radio_left = 0.0
	if is_instance_valid(_radio):
		_radio.hide()
	_refresh_views()


func is_enabled() -> bool:
	return owner_index >= 0


static func count(bits: int) -> int:
	var total := 0
	for index in ITEMS.size():
		if bits & (1 << index):
			total += 1
	return total


## Picked up and not yet given back.
func pending() -> int:
	return picked & ~returned


## Inés has something to be given back.
func wants_return(survivor: int) -> bool:
	return is_enabled() and survivor == owner_index and pending() != 0


## The item this player could pick up now, or -1.
func item_in_reach(player: MayoPlayer) -> int:
	if not is_enabled():
		return -1
	for index in ITEMS.size():
		if picked & (1 << index):
			continue
		var offset := player.global_position - item_at(index)
		if Vector2(offset.x, offset.z).length_squared() < PICK_REACH * PICK_REACH and absf(offset.y) < 3.0:
			return index
	return -1


func prompt(index: int) -> String:
	return "잃어버린 %s 줍기" % ITEMS[index][0]


## " · 이네스의 물건 1/3" for the mission card: once asked, until all three are back.
func objective_suffix() -> String:
	if not is_enabled() or not state_asked or returned == ALL:
		return ""
	return " · 이네스의 물건 %d/%d" % [count(picked), ITEMS.size()]


## What Inés says as it is handed over: the count after this hand-over, and
## whether some came back before.
func return_line() -> String:
	var before := count(returned)
	var after := count(returned | picked)
	if after == ITEMS.size():
		if before == 0:
			return "어머, 셋 다 찾아왔네요? 관리자는 안 불러도 되겠어요. 이건 수고비예요."
		return "나머지도 찾아왔어요? 이번엔 관리자를 칭찬하라고 부를게요. 받아요."
	var names: Array[String] = []
	for index in ITEMS.size():
		if (returned | picked) & (1 << index):
			names.push_back(ITEMS[index][0])
	if after == 1:
		return "%s만요? 나머지는 토마토가 메고 갔나 보죠. 그래도 이건 받아요." % names[0]
	return "%s랑 %s! 하나 남았네요. 그건 토마토한테 이름표 붙여서 찾을게요." % [names[0], names[1]]


## One physics step, on the authority: the doctor's call, once somebody is out
## on the second leg.
func advance(_delta: float) -> void:
	if not is_enabled() or state_asked:
		return
	if not world._stage_input_enabled or world.is_cinematic_active():
		return
	for shooter in world._shooters.values():
		var player: MayoPlayer = shooter.player
		if player.state == MayoPlayer.State.DEAD:
			continue
		if TomatinaMap.encounter_at(StreetMap.cell_at(player.global_position)) == LEG:
			_send(ASK_CUE, Vector3.ZERO, 0.0)
			return


## Authority: picked up. The caller has checked the reach.
func pick(index: int) -> void:
	if index < 0 or index >= ITEMS.size() or picked & (1 << index):
		return
	_send(PICK_CUE, item_at(index), float(index))


## Authority: whatever the team carries goes back to Inés. Returns the coins
## each player was paid, 0 for nothing handed over.
func hand_over() -> int:
	var given := pending()
	if given == 0:
		return 0
	var coins := COINS_EACH * count(given) + (BONUS if (returned | given) == ALL else 0)
	_send(RETURN_CUE, Vector3.ZERO, float((returned | given) + 8 * coins))
	return coins


func _send(cue: int, at: Vector3, value: float) -> void:
	world.show_combat_warning(at, Vector3.ZERO, value, cue)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(at, Vector3.ZERO, value, cue)


## Every peer's side, the authority's included.
func receive(cue: int, value: float) -> void:
	if not is_enabled():
		return
	match cue:
		ASK_CUE:
			if state_asked:
				return
			state_asked = true
			_say(ASK_LINE)
		PICK_CUE:
			var index := int(value)
			if index < 0 or index >= ITEMS.size() or picked & (1 << index):
				return
			picked |= 1 << index
			state_asked = true
			_refresh_views()
			if picked == ALL and returned != ALL:
				_say(FOUND_ALL_LINE)
			else:
				_say(["%s 찾았어요! 이네스 씨에게 가져다줘요. (%d/%d)" % [ITEMS[index][0], count(picked), ITEMS.size()],
					DoctorDialogue.VoiceCue.AFFIRM])
		RETURN_CUE:
			var packed := int(value)
			var now := packed % 8
			var coins := packed / 8
			if now & ~returned == 0:
				return
			returned |= now
			picked |= now
			var survivors = world._refuge_survivors
			if is_instance_valid(survivors):
				var at: Vector3 = survivors.people[owner_index].talk_point()
				world._sauce_parts.note_burst(at)
				survivors.show_thanks(owner_index, "물건을 돌려줬어요  +%d원" % coins)
	world._update_stage_objective()


## A late joiner, or a resync.
func restore(packed: int) -> void:
	if not is_enabled():
		return
	state_asked = state_asked or (packed & 1) != 0
	picked |= (packed >> 1) & ALL
	returned |= (packed >> 4) & ALL
	_refresh_views()


func status_value() -> int:
	return int(state_asked) | (picked << 1) | (returned << 4)


# --- what is seen and heard -----------------------------------------------------

func _refresh_views() -> void:
	for index in _views.size():
		_views[index].visible = not (picked & (1 << index))


func _make_view(index: int) -> Node3D:
	var view := Node3D.new()
	view.name = "LostItem%d" % index
	match index:
		0: # 지갑: 반으로 접힌 검은 가죽 지갑, 지폐가 삐져나왔다. 빨간 주스 위에서도 보이게 어둡다.
			_part(view, Vector3(0.36, 0.06, 0.24), Vector3(0.0, 0.03, 0.0), Color("2b211c"))
			_part(view, Vector3(0.34, 0.012, 0.22), Vector3(0.0, 0.066, 0.0), Color("4a3a30"))
			_part(view, Vector3(0.2, 0.01, 0.12), Vector3(0.12, 0.05, 0.07), Color("8fbf78"))
		1: # 가방: 옆으로 쓰러진 하늘색 배낭.
			_part(view, Vector3(0.62, 0.3, 0.46), Vector3(0.0, 0.15, 0.0), Color("3f7896"))
			_part(view, Vector3(0.64, 0.12, 0.3), Vector3(0.0, 0.33, -0.05), Color("2f5d75"))
			_part(view, Vector3(0.3, 0.2, 0.06), Vector3(0.0, 0.14, 0.25), Color("e0b84a"))
			_part(view, Vector3(0.07, 0.05, 0.5), Vector3(-0.2, 0.32, 0.05), Color("1f3c4c"))
			_part(view, Vector3(0.07, 0.05, 0.5), Vector3(0.2, 0.32, 0.05), Color("1f3c4c"))
		2: # 열쇠: 고리에 열쇠 둘과 빨간 토마토 열쇠고리.
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.05
			torus.outer_radius = 0.075
			torus.material = _material(Color("d8b445"))
			ring.mesh = torus
			ring.position = Vector3(0.0, 0.015, 0.0)
			view.add_child(ring)
			_part(view, Vector3(0.24, 0.02, 0.04), Vector3(0.18, 0.015, 0.02), Color("d8b445"))
			_part(view, Vector3(0.04, 0.02, 0.06), Vector3(0.27, 0.015, 0.05), Color("d8b445"))
			_part(view, Vector3(0.2, 0.02, 0.035), Vector3(-0.06, 0.015, 0.16), Color("c9c9c9"))
			var tag := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = 0.07
			ball.height = 0.12
			ball.material = _material(Color("d0362b"))
			tag.mesh = ball
			tag.position = Vector3(-0.1, 0.06, -0.1)
			view.add_child(tag)
	# Bigger than life, like everything else on this street (the players are
	# 2.56 m tall).
	for part in view.get_children():
		(part as Node3D).position *= ITEM_SCALE
		(part as Node3D).scale = Vector3.ONE * ITEM_SCALE
	# A glint above it, the same size on screen near or far, so a small thing on
	# a wide street is seen from up the road.
	var glint := MeshInstance3D.new()
	glint.name = "Glint"
	var quad := QuadMesh.new()
	quad.size = Vector2(GLINT_SIZE, GLINT_SIZE)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.albedo_texture = _glint_texture()
	shine.albedo_color = Color(1.0, 0.93, 0.6, 0.9)
	shine.fixed_size = true
	shine.no_depth_test = false
	quad.material = shine
	glint.mesh = quad
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.position = Vector3(0.0, GLINT_HEIGHT, 0.0)
	view.add_child(glint)
	_glints.push_back(glint)
	return view


func _part(view: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = _material(color)
	part.mesh = box
	part.position = at
	view.add_child(part)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	return material


static var _glint_cache: ImageTexture


## A soft four-pointed star.
static func _glint_texture() -> ImageTexture:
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


func _say(line: Array) -> void:
	if not is_instance_valid(world._hud_layer):
		return
	if not is_instance_valid(_radio):
		_radio = DoctorDialogue.new()
		_radio.name = "LostItemsDoctorMessage"
		world._hud_layer.add_child(_radio)
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = _radio.get_viewport_rect()
	_radio.set_dialogue(line[0], minf(560.0, frame.size.x - 40.0))
	_place_radio()
	_radio.reveal_dialogue()
	_radio.play_voice(line[1])
	_radio_left = LINE_SECONDS


func _place_radio() -> void:
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = _radio.get_viewport_rect()
	var card: Control = world._objective_card
	if is_instance_valid(card) and card.visible:
		_radio.position = card.position + Vector2(0.0, card.size.y + 8.0)
	else:
		_radio.position = frame.position + Vector2(20.0, 18.0)


func _process(delta: float) -> void:
	_clock += delta
	var pulse := 0.75 + 0.25 * sin(_clock * 4.0)
	for index in _glints.size():
		var glint := _glints[index]
		if glint.is_visible_in_tree():
			glint.scale = Vector3.ONE * pulse
			glint.position.y = GLINT_HEIGHT + 0.06 * sin(_clock * 2.2 + float(index))
	if is_instance_valid(_radio) and _radio.visible:
		_radio_left -= delta
		if _radio_left <= 0.0 or world.is_cinematic_active():
			_radio.hide()
		else:
			_place_radio()
