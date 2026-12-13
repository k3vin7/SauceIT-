class_name TomatinaLostItems
extends Node3D

## Stage 2, second leg: Inés, sat in the market refuge at the end of the second
## leg, lost her wallet, her bag and her key necklace on the way there. She asks the
## party as soon as one of them comes into her refuge, and only then can the
## three be found, all of them back out on the second leg:
##
## - the wallet is on one of the bodies lying along it, picked at random from
##   those nobody has searched yet, and turns up when that body is searched
##   (`TomatinaVictims`). Where every one of them has been searched already, a
##   searched one is opened up again for the wallet alone.
## - the bag and the necklace are carried by its tomatoes: a tomato put down on the
##   second leg now and then drops one, and it lies where the tomato fell.
##
## Hand them to her in the market refuge and the whole team is paid.
##
## Optional: nothing waits on it. Since 2026-12-06 each one picked up takes a
## slot (2~5번 칸) of whoever picked it up, as `LuxuryItems.INES` -- a full set of
## slots picks nothing up -- and whoever talks to her hands over what they carry
## themselves. A player who goes down drops it where they fell (`FloorItems`).
## Carried out of the festival instead, it goes to the office case and sells:
## the wallet is real ($150), the bag and the necklace are fakes ($20, $10), a little
## less than she pays ($250). See `reports/luxury_economy_plan_2026_12_06.md`.
##
## **The authority decides** (the ask and the wallet's body, a drop, a pick-up,
## a hand-over). Each step is a combat cue, so every peer moves the same three
## bits the same way; the bits, the wallet's body and what lies in the street
## also ride the Tomatina status for a peer that joins late.

const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")

const ASK_CUE := 36
const PICK_CUE := 37
const RETURN_CUE := 38
const DROP_CUE := 39
const OWNER := "이네스"
## 이름은 줍기 안내와 무전, 이네스의 대사에 그대로 쓴다.
const ITEMS := ["지갑", "가방", "열쇠목걸이"]
const WALLET := 0
const ALL := (1 << 3) - 1
## 하나에 이만큼(달러), 셋째를 돌려주는 순간 `BONUS`를 더. 팀원 모두가 받는다. 합쳐 $250 --
## 셋을 가져가 박사에게 파는 것($180, `LuxuryItems`)보다 조금 많다.
const COINS_EACH := 50
const BONUS := 100
const PICK_REACH := 2.6
## 모형, 바닥 크기, 반짝임은 `LuxuryItemViews`가 정한다: 칸에 든 물건과 바닥에 놓인 물건이 같은 모양이다.
const GLINT_HEIGHT := LuxuryItemViews.GLINT_HEIGHT
const LEG := 1
## 2구간에서 쓰러진 토마토가 들고 있던 물건을 떨어뜨릴 확률. 떨어뜨리지 않은 채
## `DROP_PITY`마리째가 되면 반드시 떨어뜨린다.
const DROP_CHANCE := 0.34
const DROP_PITY := 4
## 떨어진 물건이 토마토 몸에서 튀어나와 바닥에 닿기까지.
const DROP_POP_SECONDS := 0.45
const DROP_POP_HEIGHT := 1.0
const LINE_SECONDS := 7.0
const ASK_LINE := "거기 소스 든 분들! 급수 마당에서 여기 오는 길에 지갑, 가방, 열쇠목걸이를 몽땅 잃어버렸어요. 지갑은 그 길에 쓰러진 사람들 틈에 떨어졌고, 가방이랑 열쇠목걸이는 토마토들이 들고 갔고요. 찾아다 주면 수고비 드릴게요."
const FOUND_ALL_LINE := ["셋 다 찾았군! 시장 피난처의 이네스 씨에게 돌려주게.", DoctorDialogue.VoiceCue.CHUCKLE]
## 늦게 들어온 피어에게 길에 떨어진 물건의 자리를 싣는 꼴(`drop_status`): 물건 번호 뒤에
## 칸 좌표 둘(0.01칸 단위)과 높이(0.01m 단위)를 다섯 자리씩 붙인 정수. 물건 번호가 2여도
## 3e15 아래라 float64에 정확히 담긴다. 칸 좌표와 높이에는 음수가 나오지 않게 이만큼을 더한다.
const PACK_OFFSET := 50.0
const PACK_FIELD := 100000
const PACK_STEPS := 100.0

var world
var state_asked := false
## Bits by `ITEMS` index: picked up, and handed over.
var picked := 0
var returned := 0
## Bits by `ITEMS` index: dropped by a tomato. Lying in the street while it is
## not also picked up.
var dropped := 0
## Where each dropped item lies, `Vector3.INF` for one that has not dropped.
var drop_at: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF]
## The body (a `TomatinaVictims` index) the wallet is on: -1 before the ask, or
## where the second leg has no bodies, and then a tomato carries the wallet too.
var wallet_body := -1
## Inés's index among the refuge survivors and her refuge, or -1 where there is none.
var owner_index := -1
var owner_room := -1
## Authority: tomatoes put down since the ask and not yet looked at, as
## [where it fell, its body's RID].
var _kills: Array[Array] = []
## Authority: tomatoes put down on the second leg since the last drop.
var _dry_kills := 0
var _rng := RandomNumberGenerator.new()
## This screen's player has heard Inés ask.
var _heard_ask := false
var _views: Array[Node3D] = []
var _glints: Array[MeshInstance3D] = []
## Item -> seconds into its fall from the tomato.
var _pops: Dictionary[int, float] = {}
var _clock := 0.0
var _radio: Panel
var _radio_left := 0.0


func build() -> void:
	owner_index = -1
	owner_room = -1
	_rng.randomize()
	var survivors = world._refuge_survivors
	if is_instance_valid(survivors):
		for index in survivors.people.size():
			if survivors.people[index].person.name == OWNER:
				owner_index = index
				owner_room = survivors.people[index].room_index
				break
	for index in ITEMS.size():
		var view := _make_view(index)
		add_child(view)
		view.rotation.y = [0.6, -0.9, 2.1][index]
		view.hide()
		_views.push_back(view)


## Where a dropped item lies, `Vector3.INF` for one that has not dropped.
func item_at(index: int) -> Vector3:
	return drop_at[index]


func reset() -> void:
	state_asked = false
	picked = 0
	returned = 0
	dropped = 0
	drop_at.fill(Vector3.INF)
	_release_wallet_body()
	wallet_body = -1
	_kills.clear()
	_dry_kills = 0
	_heard_ask = false
	_pops.clear()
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


## Picked up and not yet given back: in somebody's slots or on the ground.
func pending() -> int:
	return picked & ~returned


## The slot code of item `index`.
static func code_of(index: int) -> int:
	return LuxuryItems.INES[index]


## Her things in this peer's slots, as bits.
func carried_by(peer: int) -> int:
	if world == null or not world._shooters.has(peer):
		return 0
	var bits := 0
	var slots: Array = world.item_slots(peer)
	for slot in range(1, slots.size()):
		var index := LuxuryItems.INES.find(int(slots[slot]))
		if index >= 0:
			bits |= 1 << index
	return bits & ~returned


## What the mission card counts: in somebody's slots, or handed over. One put
## down again -- laid down by hand, or spilled by a player who went down -- lies
## among the world's `FloorItems` and does not count until it is picked up again.
## Every peer holds that list, so every card says the same.
func in_hand() -> int:
	var bits := picked
	if is_instance_valid(world._floor_items):
		for lying: Dictionary in world._floor_items.items.values():
			var index := LuxuryItems.INES.find(int(lying.kind))
			if index >= 0:
				bits &= ~(1 << index)
	return bits


## Inés has something to be given back by this peer.
func wants_return(survivor: int, peer: int) -> bool:
	return is_enabled() and survivor == owner_index and carried_by(peer) != 0


## Lying in the street: dropped and not picked up.
func is_lying(index: int) -> bool:
	return dropped & (1 << index) != 0 and picked & (1 << index) == 0


## What a tomato still carries: everything that is not on a body, not dropped
## and not picked up.
func carried() -> Array[int]:
	var out: Array[int] = []
	for index in ITEMS.size():
		if index == WALLET and wallet_body >= 0:
			continue
		if (dropped | picked) & (1 << index) == 0:
			out.push_back(index)
	return out


## The item this player could pick up now, or -1.
func item_in_reach(player: MayoPlayer) -> int:
	if not is_enabled():
		return -1
	for index in ITEMS.size():
		if not is_lying(index):
			continue
		var offset := player.global_position - drop_at[index]
		if Vector2(offset.x, offset.z).length_squared() < PICK_REACH * PICK_REACH and absf(offset.y) < 3.0:
			return index
	return -1


func prompt(index: int) -> String:
	return "이네스의 %s 줍기" % ITEMS[index]


## " · 이네스의 물건 1/3" for the mission card: once asked, until all three are back.
func objective_suffix() -> String:
	if not is_enabled() or not state_asked or returned == ALL:
		return ""
	var held := in_hand() & ~returned
	var status := "\n이네스의 물건 %d/3 · 반환 %d" % [count(in_hand()), count(returned)]
	for shooter in world._shooters.values():
		var carried := carried_by(shooter.peer_id) & held
		if carried:
			status += "  P%d " % (shooter.spawn_slot + 1)
			var names := PackedStringArray()
			for index in ITEMS.size():
				if carried & (1 << index):
					names.append(ITEMS[index])
			status += "·".join(names)
	var ground := count((pending() & ~held) | (dropped & ~picked))
	if ground > 0:
		status += "  바닥 %d" % ground
	return status


## What Inés says as `given` is handed over: the count after this hand-over, and
## whether some came back before.
func return_line(given: int) -> String:
	var before := count(returned)
	var after := count(returned | given)
	if after == ITEMS.size():
		if before == 0:
			return "어머, 셋 다 찾아왔네요? 관리자는 안 불러도 되겠어요. 이건 수고비예요."
		return "나머지도 찾아왔어요? 이번엔 관리자를 칭찬하라고 부를게요. 받아요."
	var names: Array[String] = []
	for index in ITEMS.size():
		if (returned | given) & (1 << index):
			names.push_back(ITEMS[index])
	if after == 1:
		return "%s만요? 나머지는 아직 토마토가 들고 다니나 보죠. 그래도 이건 받아요." % names[0]
	return "%s %s! 하나 남았네요. 그건 토마토한테 이름표 붙여서 찾을게요." % [with_and(names[0]), names[1]]


## "지갑이랑", "열쇠목걸이랑": the joining particle a word takes after its last syllable.
static func with_and(word: String) -> String:
	var last := word.unicode_at(word.length() - 1) - 0xAC00
	var closed := last >= 0 and last < 11172 and last % 28 != 0
	return word + ("이랑" if closed else "랑")


## One physics step, on the authority: Inés asks when somebody comes into her
## refuge, and after that the tomatoes put down are looked at for a drop.
func advance(_delta: float) -> void:
	if not is_enabled():
		return
	if not state_asked:
		_kills.clear()
		if not world._stage_input_enabled or world.is_cinematic_active():
			return
		for shooter in world._shooters.values():
			var player: MayoPlayer = shooter.player
			if player.state == MayoPlayer.State.DEAD:
				continue
			if TomatinaMap.safe_room_at(StreetMap.cell_at(player.global_position)) == owner_room:
				_send(ASK_CUE, Vector3.ZERO, float(_choose_wallet_body()))
				return
		return
	var kills := _kills.duplicate()
	_kills.clear()
	for kill: Array in kills:
		_consider_drop(kill[0], kill[1])


## Authority: a tomato was put down here. Looked at on the next step, after the
## hit that did it is over.
func queue_kill(at: Vector3, body := RID()) -> void:
	if is_enabled() and state_asked and not carried().is_empty():
		_kills.push_back([at, body])


## Authority: a body was searched by `peer`. The wallet is found on its own
## body, into the finder's slots, or beside the body when theirs are full.
func searched(body: int, peer: int) -> void:
	if not is_enabled() or not state_asked or body < 0 or body != wallet_body:
		return
	if picked & (1 << WALLET):
		return
	var at := Vector3.ZERO
	if is_instance_valid(world._victims):
		at = world._victims.positions[body]
	world.give_found_item(peer, code_of(WALLET), at)
	_send(PICK_CUE, at, float(WALLET))


## Authority: picked up off the street into `peer`'s first free slot. The
## caller has checked the reach; with every slot full nothing is picked up.
func pick(index: int, peer: int) -> void:
	if index < 0 or index >= ITEMS.size() or picked & (1 << index):
		return
	if not world.put_in_free_slot(peer, code_of(index)):
		return
	_send(PICK_CUE, drop_at[index], float(index))


## Authority: what `peer` carries of hers goes back to Inés, out of their
## slots. Returns the dollars each player was paid, 0 for nothing handed over.
func hand_over(peer: int) -> int:
	var given := carried_by(peer)
	if given == 0:
		return 0
	var slots: Array = world.item_slots(peer)
	for slot in range(1, slots.size()):
		var index := LuxuryItems.INES.find(int(slots[slot]))
		if index >= 0 and given & (1 << index):
			slots[slot] = 0
	var coins := COINS_EACH * count(given) + (BONUS if (returned | given) == ALL else 0)
	_send(RETURN_CUE, Vector3.ZERO, float((returned | given) + 8 * coins))
	return coins


## A random second-leg body nobody has searched yet, else a random searched one,
## else -1.
func _choose_wallet_body() -> int:
	var victims = world._victims
	if not is_instance_valid(victims):
		return -1
	var fresh: Array[int] = []
	var searched_already: Array[int] = []
	for index in victims.positions.size():
		if TomatinaMap.encounter_at(StreetMap.cell_at(victims.positions[index])) != LEG:
			continue
		if victims.is_awake(index):
			continue
		if victims.is_looted(index):
			searched_already.push_back(index)
		else:
			fresh.push_back(index)
	var pool := fresh if not fresh.is_empty() else searched_already
	if pool.is_empty():
		return -1
	return pool[_rng.randi_range(0, pool.size() - 1)]


func _consider_drop(at: Vector3, body: RID) -> void:
	var left := carried()
	if left.is_empty() or TomatinaMap.encounter_at(StreetMap.cell_at(at)) != LEG:
		return
	_dry_kills += 1
	if _dry_kills < DROP_PITY and _rng.randf() >= DROP_CHANCE:
		return
	_dry_kills = 0
	var item: int = left[_rng.randi_range(0, left.size() - 1)]
	_send(DROP_CUE, _landing(at, body), float(item))


## The ground under where the tomato fell.
func _landing(at: Vector3, body: RID) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at - Vector3.UP * 30.0, 1)
	if body.is_valid():
		query.exclude = [body]
	var ground: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	if not ground.is_empty():
		return ground.position
	return Vector3(at.x, TomatinaMap.ground_height(at), at.z)


func _send(cue: int, at: Vector3, value: float) -> void:
	world.show_combat_warning(at, Vector3.ZERO, value, cue)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(at, Vector3.ZERO, value, cue)


## Every peer's side, the authority's included.
func receive(cue: int, value: float, at := Vector3.ZERO) -> void:
	if not is_enabled():
		return
	match cue:
		ASK_CUE:
			if state_asked:
				return
			state_asked = true
			wallet_body = int(value)
			_hold_wallet_body()
		PICK_CUE:
			var index := int(value)
			if index < 0 or index >= ITEMS.size() or picked & (1 << index):
				return
			picked |= 1 << index
			state_asked = true
			if index == WALLET:
				_release_wallet_body()
			_refresh_views()
			# The one just found counts even where full slots left it on the ground.
			var found := in_hand() | (1 << index)
			if found == ALL and returned != ALL:
				_say(FOUND_ALL_LINE)
			else:
				_say(["%s 찾았군! 이네스 씨에게 가져다주게. (%d/%d)" % [ITEMS[index], count(found), ITEMS.size()],
					DoctorDialogue.VoiceCue.AFFIRM])
		DROP_CUE:
			var index := int(value)
			if index < 0 or index >= ITEMS.size() or (dropped | picked) & (1 << index):
				return
			dropped |= 1 << index
			drop_at[index] = at
			state_asked = true
			_pops[index] = 0.0
			_refresh_views()
			_say(["이네스 씨 %s일세! 토마토가 떨어뜨렸군. 어서 줍게." % ITEMS[index], DoctorDialogue.VoiceCue.STARTLED])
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
				var at_owner: Vector3 = survivors.people[owner_index].talk_point()
				world._sauce_parts.note_burst(at_owner)
				survivors.show_thanks(owner_index, "물건을 돌려줬어요  +%s" % LuxuryItems.money_text(coins))
	world._update_stage_objective()


## A late joiner, or a resync.
func restore(packed: int) -> void:
	if not is_enabled():
		return
	state_asked = state_asked or (packed & 1) != 0
	picked |= (packed >> 1) & ALL
	returned |= (packed >> 4) & ALL
	var body := ((packed >> 7) & 1023) - 1
	if body >= 0 and wallet_body < 0:
		wallet_body = body
		_hold_wallet_body()
	if picked & (1 << WALLET):
		_release_wallet_body()
	_refresh_views()


func status_value() -> int:
	return int(state_asked) | (picked << 1) | (returned << 4) | ((wallet_body + 1) << 7)


## What lies in the street, one number each (see `PACK_OFFSET`).
func drop_status() -> Array[float]:
	var out: Array[float] = []
	for index in ITEMS.size():
		if is_lying(index):
			out.push_back(pack_drop(index, drop_at[index]))
	return out


## A late joiner's side of `drop_status`.
func restore_drop(packed: float) -> void:
	if not is_enabled():
		return
	var unpacked := unpack_drop(packed)
	var index: int = unpacked[0]
	if index < 0 or index >= ITEMS.size() or (dropped | picked) & (1 << index):
		return
	dropped |= 1 << index
	drop_at[index] = unpacked[1]
	state_asked = true
	_refresh_views()


static func pack_drop(index: int, at: Vector3) -> float:
	var cell := TomatinaAuthoredMap.world_to_cell(at)
	var x := clampi(roundi((cell.x + PACK_OFFSET) * PACK_STEPS), 0, PACK_FIELD - 1)
	var z := clampi(roundi((cell.y + PACK_OFFSET) * PACK_STEPS), 0, PACK_FIELD - 1)
	var y := clampi(roundi((at.y + PACK_OFFSET) * PACK_STEPS), 0, PACK_FIELD - 1)
	return float(((index * PACK_FIELD + x) * PACK_FIELD + z) * PACK_FIELD + y)


## [item, where it lies].
static func unpack_drop(packed: float) -> Array:
	var whole := int(packed)
	var y := float(whole % PACK_FIELD) / PACK_STEPS - PACK_OFFSET
	whole /= PACK_FIELD
	var z := float(whole % PACK_FIELD) / PACK_STEPS - PACK_OFFSET
	whole /= PACK_FIELD
	var x := float(whole % PACK_FIELD) / PACK_STEPS - PACK_OFFSET
	var index := whole / PACK_FIELD
	var at := TomatinaMap.at_cell(Vector2(x, z))
	at.y = y
	return [index, at]


## The wallet's body can be searched again until the wallet is off it.
func _hold_wallet_body() -> void:
	if wallet_body >= 0 and picked & (1 << WALLET) == 0 and is_instance_valid(world._victims):
		world._victims.hold(wallet_body)


func _release_wallet_body() -> void:
	if wallet_body >= 0 and is_instance_valid(world._victims):
		world._victims.release(wallet_body)


# --- what is seen and heard -----------------------------------------------------

func _refresh_views() -> void:
	for index in _views.size():
		var view := _views[index]
		view.visible = is_lying(index)
		if view.visible and not _pops.has(index):
			view.global_position = drop_at[index]


func _make_view(index: int) -> Node3D:
	var view := LuxuryItemViews.build(LuxuryItems.INES[index])
	view.name = "LostItem%d" % index
	# Bigger than life, like everything else on this street (the players are
	# 2.56 m tall). A glint above it, the same size on screen near or far, so a
	# small thing on a wide street is seen from up the road.
	LuxuryItemViews.scale_for_floor(view)
	_glints.push_back(LuxuryItemViews.add_glint(view))
	return view


## Inés's ask, on this screen: when this screen's player is in her refuge, as
## the cue comes or on the first visit after it. Not while they are down or the
## game is not theirs to play (a menu, a cinematic): the dialogue would close
## before it was read.
func _hear_ask() -> void:
	if _heard_ask or not state_asked or world._local == null:
		return
	var player: MayoPlayer = world._local.player
	if player.state != MayoPlayer.State.NORMAL or not world.gameplay_input_enabled() \
			or world.is_cinematic_active() or world._refuge_shop_room >= 0 \
			or TomatinaMap.safe_room_at(StreetMap.cell_at(player.global_position)) != owner_room:
		return
	var survivors = world._refuge_survivors
	if not is_instance_valid(survivors):
		return
	_heard_ask = true
	survivors.say(owner_index, ASK_LINE, DoctorDialogue.VoiceCue.GRUMBLE, true)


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
	if is_enabled():
		_hear_ask()
	for index in _pops.keys():
		var seconds: float = _pops[index] + delta
		var view := _views[index]
		if seconds >= DROP_POP_SECONDS or not is_lying(index):
			_pops.erase(index)
			view.global_position = drop_at[index]
			continue
		_pops[index] = seconds
		# Out of the tomato with a little hop, then down to where it lies.
		var t := seconds / DROP_POP_SECONDS
		view.global_position = drop_at[index] + Vector3.UP * (DROP_POP_HEIGHT * (1.0 - t) + 0.5 * sin(PI * t))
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
