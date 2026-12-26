extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")
## Tomatina-only presentation, encounter budget and mission bookkeeping.
## Authority remains in the world; this node never decides hits on a client.

var world: Node3D
## 줍는 것이 들어갈 2~5번 칸이 꽉 찼을 때의 안내.
const FULL_SLOTS := "%s · 칸이 꽉 찼어요 · 2~5번 중 하나를 비우세요"
var elapsed := 0.0
var rows := {}
var counted := {}
var special_leases := {}
var contact_leases := {}
var market_bowling_ready_at := 0.0
var _scan_left := 0.0
var _duck_left := 0.0
var _last_down := false
var _distress := {}
var _seen_room := -1
var _seen_heal := -1
var _radio
var _radio_frame := Rect2()
var _radio_left := 0.0
var _armor_state := 0
var _signals := {}

# Short dry cracks for wood, two descending notes for a downed teammate.
func _signal_clip(wood: bool) -> AudioStreamWAV:
	if _signals.has(wood):
		return _signals[wood]
	var clip := AudioStreamWAV.new()
	clip.mix_rate = 22050
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var bytes := PackedByteArray()
	bytes.resize(22050)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1287
	var filtered := 0.0
	for i in 11025:
		var t := float(i) / clip.mix_rate
		var sample := 0.0
		if wood:
			filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), 0.55)
			for delay: float in [0.0, 0.037, 0.107, 0.19]:
				var age := t - delay
				if age >= 0.0:
					sample += (filtered * 0.8 + sin(age * 940.0) * 0.32) * exp(-age * 26.0)
		else:
			var phase := t if t < 0.2 else t - 0.2
			sample = sin(TAU * phase * (660.0 if t < 0.2 else 440.0)) * minf(phase * 160.0, 1.0) * exp(-phase * 17.0)
		bytes.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 29000))
	clip.data = bytes
	_signals[wood] = clip
	return clip

# The emitter rides on the simulated ball or its interpolated guest replica.
var _roll_clip: AudioStreamWAV

func _rolling_audio(delta: float) -> void:
	for ball: MayoEnemy in world._bowled_tomatoes:
		if not is_instance_valid(ball):
			continue
		var voice := ball.get_node_or_null("RollingAudio") as AudioStreamPlayer3D
		if world.muted or ball.global_position.y < -40 or not ball.is_visible_in_tree() or world.is_cinematic_active():
			if voice != null and voice.playing:
				voice.stop()
			continue
		if voice == null:
			if _roll_clip == null:
				_roll_clip = _make_roll()
			voice = AudioStreamPlayer3D.new()
			voice.name = "RollingAudio"
			voice.bus = "SFX"
			voice.max_distance = 30.0
			voice.unit_size = 5.0
			voice.volume_db = -10.0
			voice.stream = _roll_clip
			ball.add_child(voice)
		if not voice.playing:
			voice.set_meta("last", ball.global_position)
			voice.pitch_scale = 1.0
			voice.play()
		var previous: Vector3 = voice.get_meta("last")
		var speed := previous.distance_to(ball.global_position) / maxf(delta, 0.001)
		voice.set_meta("last", ball.global_position)
		voice.pitch_scale = lerpf(voice.pitch_scale, clampf(speed / MayoEnemy.BALL_SPEED, 0.78, 1.3), minf(1.0, delta * 8.0))

func _make_roll() -> AudioStreamWAV:
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 22050
	audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
	audio.loop_end = audio.mix_rate
	var data := PackedByteArray()
	data.resize(audio.loop_end * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1137
	var grit := 0.0
	for i in audio.loop_end:
		var t := float(i) / audio.mix_rate
		grit = lerpf(grit, rng.randf_range(-1.0, 1.0), 0.12)
		var bump := pow(0.5 - 0.5 * cos(TAU * 5.0 * t), 4.0)
		var sample := (grit + 0.32 * sin(TAU * 84.0 * t)) * (0.18 + bump * 0.65)
		data.encode_s16(i * 2, roundi(sample * 24000.0))
	audio.data = data
	return audio

enum Chime { CHECKPOINT, RESCUE, RARE }

func play_chime(event: int) -> void:
	if world.muted or world._local == null or not is_instance_valid(world._local.player):
		return
	var key := "chime_%d" % event
	if not _signals.has(key):
		var tones: Array = [[392, 523, 659], [440, 659, 880], [784, 988, 1175, 1568]][event]
		var wav := AudioStreamWAV.new()
		wav.mix_rate = 22050
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		var bytes := PackedByteArray()
		bytes.resize(33076)
		for i in 16538:
			var sample := 0.0
			for j in tones.size():
				var age := float(i) / wav.mix_rate - j * (0.065 if event == Chime.RARE else 0.11)
				if age > 0:
					var phase: float = TAU * tones[j] * age
					sample += (sin(phase) + 0.2 * sin(phase * 2.01)) * exp(-age * 11.5) * minf(age * 230, 1)
			bytes.encode_s16(i * 2, roundi(clampf(sample, -1, 1) * 18000))
		wav.data = bytes
		_signals[key] = wav
	world._play_combat_warning(world._local.player.global_position, 220.0, 0.75, _signals[key], -1.0)


func reset_party_alerts() -> void:
	_seen_room = -1
	_seen_heal = -1
	_armor_state = 0
	_radio_left = 0.0
	_distress.clear()
	special_leases.clear()
	if is_instance_valid(_radio):
		_radio.hide()


func rescue_radio_active() -> bool:
	return is_instance_valid(_radio) and _radio.visible and _radio_left > 0.0


func _watch_party(delta: float) -> void:
	if world.practice_range or world.is_cinematic_active() or not world._stage_input_enabled:
		if is_instance_valid(_radio):
			_radio.hide()
		return
	var room := TomatinaMap.safe_room_at(StreetMap.cell_at(world._local.player.global_position))
	if is_instance_valid(world._health_hud):
		if room > _seen_heal and room <= world._tomatina_healed_room:
			_seen_heal = room
			_seen_room = room
			play_chime(Chime.RESCUE)
			var services := ["세척과 보급 후 시장으로 이동하세요", "주민과 대화하고 장비를 정비하세요", "마지막 보급 지점 · 교회 광장 진입 준비"]
			world._health_hud.notify_action(L10n.t("%s · 회복 완료 · %s") % [L10n.t(TomatinaMap.safe_room_names()[room]), L10n.t(services[room])], Color("91e6d0"))
		elif room > _seen_room and room <= world._tomatina_checkpoint:
			_seen_room = room
			play_chime(Chime.CHECKPOINT)
			world._health_hud.notify_action(L10n.t("%s · 문을 닫으면 체력이 회복돼요") % L10n.t(TomatinaMap.safe_room_names()[room]), Color("91e6d0"))
	var boss = world._press_king
	var armor := 0
	if is_instance_valid(boss) and boss.is_alive():
		armor = 2 if boss.armor_broken else (1 if boss.exposed_left > 0.0 else 0)
		if armor > _armor_state:
			world._play_combat_warning(boss.global_position, 175.0 if armor == 2 else 245.0, 0.5, _signal_clip(true), 3.0)
			prioritize_sound(0.6)
	_armor_state = armor
	_radio_left -= delta
	for shooter in world._shooters.values():
		if shooter == world._local:
			continue
		if not world.is_tomatina_rescuable(shooter.player):
			_distress.erase(shooter.peer_id)
			continue
		if _distress.has(shooter.peer_id):
			continue
		if rescue_radio_active():
			continue
		_distress[shooter.peer_id] = true
		prioritize_sound(2.4)
		world._play_combat_warning(world._local.player.global_position, 220, 0.5, _signal_clip(false), 4)
		if world._local.player.state == MayoPlayer.State.DEAD or not is_instance_valid(world._hud_layer):
			continue
		if not is_instance_valid(_radio):
			_radio = preload("res://scripts/doctor_dialogue.gd").new()
			_radio.festival = not world.practice_range
			world._hud_layer.add_child(_radio)
		_radio.set_dialogue("P%d 대원이 쓰러졌네!\n어서 구해 주게!", 380.0, [shooter.spawn_slot + 1])
		_place_radio(world._view_layout)
		_radio.reveal_dialogue()
		if not world.muted:
			_radio.play_voice(_radio.VoiceCue.URGENT)
		_radio_left = 3.0
	if is_instance_valid(_radio) and (_radio_left <= 0 or _distress.is_empty()):
		_radio.hide()
	elif rescue_radio_active() and _radio_frame != world._view_layout:
		_place_radio(world._view_layout)


func _place_radio(view: Rect2) -> void:
	_radio_frame = view
	var factor := minf(1.0, view.size.x * 0.38 / _radio.size.x)
	_radio.scale = Vector2.ONE * factor
	_radio.position = view.end - _radio.size * factor - Vector2(24, 156)


var _context := {}
var _context_results := {}
var diagnostics_enabled := false
var hitches: Array[Dictionary] = []
var diagnostics_frames := 0
var diagnostics_frame_ms := 0.0
func _process(delta: float) -> void:
	if world._local == null:
		return
	_watch_party(delta)
	_rolling_audio(delta)
	_duck_left = maxf(0.0, _duck_left - delta)
	if is_instance_valid(world._stage_music):
		world._stage_music.set("priority_duck", _duck_left > 0.0)
	var down: bool = world._local.player.state == MayoPlayer.State.DEAD
	if down and not _last_down:
		prioritize_sound(1.2)
	_last_down = down
	if diagnostics_enabled and delta > 0.0334:
		hitches.append({"seconds": elapsed, "frame_ms": delta * 1000.0,
			"enemies": world.enemy_count(), "splats": world._pending_splats.size(),
			"ripples": world._splash_ripples.size(), "fuses": world._overripe_bursts.size()})
		if hitches.size() > 240:
			hitches.pop_front()
	if diagnostics_enabled:
		diagnostics_frames += 1
		diagnostics_frame_ms += delta * 1000.0

func advance(delta: float) -> void:
	if world._local == null:
		return
	if world._stage_input_enabled and not world.is_cinematic_active():
		elapsed += delta
	for shooter in world._shooters.values():
		shooter.player.recovery_protection = true
		if not rows.has(shooter.peer_id):
			rows[shooter.peer_id] = {"peer": shooter.peer_id, "seat": shooter.spawn_slot,
				"character": shooter.character_index, "kills": 0, "specials": 0,
				"rescues": 0, "damage_taken": 0.0, "downs": 0, "chain_kills": 0}
		rows[shooter.peer_id].character = shooter.character_index
	_scan_left -= delta
	if _scan_left > 0.0 or not world._is_authority():
		return
	_scan_left = 0.1
	for enemy in world._enemies:
		if not is_instance_valid(enemy) or enemy.is_alive() or counted.has(enemy.get_instance_id()) \
				or enemy.kind == MayoEnemy.EnemyKind.TOMATO_BALL:
			continue
		counted[enemy.get_instance_id()] = true
		if rows.has(enemy.hurt_by):
			rows[enemy.hurt_by].kills += 1
			if enemy.kind != MayoEnemy.EnemyKind.TOMATO_GRUNT:
				rows[enemy.hurt_by].specials += 1

func request_market_bowling() -> bool:
	if elapsed < market_bowling_ready_at:
		return false
	market_bowling_ready_at = elapsed + 1.8
	return true


func request_special(enemy: MayoEnemy, target: MayoPlayer) -> bool:
	if target == null or world.is_cinematic_active() or world._cheese_snag_sources.has(target.peer_id):
		return false
	var now := Time.get_ticks_msec()
	for id in special_leases.keys():
		if int(special_leases[id].until) <= now:
			special_leases.erase(id)
	var key := enemy.get_instance_id()
	if special_leases.has(key):
		return true
	var boss = world._press_king
	if is_instance_valid(boss) and boss.is_alive() and boss.act not in [0, 1, 2, 4, 5]:
		return false
	var per_target := 0
	for lease in special_leases.values():
		if int(lease.peer) == target.peer_id:
			per_target += 1
	var limit := 1 + int(world.party_size() / 2)
	if per_target >= 1 or special_leases.size() >= limit:
		return false
	special_leases[key] = {"peer": target.peer_id, "until": now + 1800}
	return true

func request_contact(_enemy: MayoEnemy, target: MayoPlayer) -> bool:
	if world.tomatina_supply_intro_active():
		return false
	var now := Time.get_ticks_msec()
	if now < int(contact_leases.get(target.peer_id, 0)):
		return false
	contact_leases[target.peer_id] = now + 200
	return true

func prioritize_sound(seconds := 0.9) -> void:
	_duck_left = maxf(_duck_left, seconds)

func sound_duck_db() -> float:
	return -7.0 if _duck_left > 0.0 else 0.0

func save_diagnostics(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"frames": diagnostics_frames,
			"elapsed_frame_ms": diagnostics_frame_ms, "hitches": hitches}, "\t"))

func note_damage(peer: int, amount: float, down: bool) -> void:
	if rows.has(peer):
		rows[peer].damage_taken += maxf(0.0, amount)
		if down:
			rows[peer].downs += 1

func note_rescue(peer: int) -> void:
	if rows.has(peer):
		rows[peer].rescues += 1

func note_chain(peer: int) -> void:
	if rows.has(peer):
		rows[peer].chain_kills += 1

func report() -> Dictionary:
	_scan_left = 0.0
	advance(0.0)
	var out: Array = []
	var damage: Array = world.damage_report()
	for row in rows.values():
		var copy: Dictionary = row.duplicate()
		copy.damage = 0
		for entry in damage:
			if int(entry[0]) == int(copy.peer):
				copy.damage = entry[2]
		out.append(copy)
	out.sort_custom(func(a, b): return a.seat < b.seat)
	return {"seconds": roundi(elapsed), "players": out}

func _hose_candidate(out: Array, shooter, hose: int, held: bool, at: Vector3) -> void:
	# 들고 멀리 간 호스는 감긴 자리가 아니라 내 손에 있다: 안내를 거기에 붙이지 않는다.
	var reel: Vector3 = world.hose_reel(hose)
	var mark: Vector3 = reel + Vector3.UP * 1.2
	if held and reel.distance_to(at) > 4.0:
		mark = Vector3.INF
	_candidate(out, shooter, "hose", 0, at,
		"물 호스 놓기" if held else ("물 호스 잡기" if world.practice_range else "소방 호스 잡기 / 놓기"),
		-1.0, mark)


func context_candidates(shooter, for_prompt := false) -> Array:
	var out: Array = []
	var player: MayoPlayer = shooter.player
	if player.state != MayoPlayer.State.NORMAL:
		return out
	# The HUD uses the anchor to check visibility. Candidate scoring uses at.
	for teammate in world._shooters.values():
		if world._can_rescue_teammate(player, teammate.player):
			var down: Vector3 = teammate.player.global_position
			_candidate(out, shooter, "rescue", teammate.peer_id, down, "동료 구조 · 1초간 움직이지 않기", -4.0,
				down + Vector3.UP * 0.7)
	# Bots and action validation still need every candidate. Only the HUD
	# can skip lower-priority proximity and sight checks.
	if for_prompt and not out.is_empty():
		return out
	var at := player.global_position
	var held_slot: int = world._hose_slot_of(shooter.peer_id)
	if for_prompt and held_slot >= 0:
		_hose_candidate(out, shooter, held_slot, true, at)
		return out
	for index in world._refuge_doors.size():
		var door = world._refuge_doors[index]
		if door.in_reach(at):
			var handle: Vector3 = door.interaction_point()
			var label := L10n.t("%s 문 %s") % [L10n.t(door.route_label()), L10n.t("닫기") if door.opened else L10n.t("열기")]
			if is_instance_valid(world._tomatina_sectors):
				label = world._tomatina_sectors.door_prompt(door)
			_candidate(out, shooter, "refuge_door", index, handle, label, 0.0, handle)
	if is_instance_valid(world._refuge_survivors):
		var survivors = world._refuge_survivors
		var room: int = world._nav.refuge_at(at)
		for index in survivors.people_in_room(room):
			var survivor = survivors.people[index]
			if survivor.in_reach(at):
				var point: Vector3 = survivor.talk_point()
				_candidate(out, shooter, "survivor", index, point, survivors.prompt(index, shooter.peer_id), 0.0, point)
	if is_instance_valid(world._truck_arrival) and is_instance_valid(world._press_king) \
			and not world._press_king.is_alive() and world._truck_arrival.in_reach(player) \
			and TomatinaMap.in_rect(world._fire_truck_zone, at):
		_candidate(out, shooter, "truck", 0, at, world.truck_prompt(), -3.0,
			world._truck_arrival.final_at + Vector3.UP * 2.2)
	if not world._horde_spawned and TomatinaMap.in_rect(world._siren_zone, at):
		var generator: Vector3 = world._pump_generator.global_position if is_instance_valid(world._pump_generator) \
			else TomatinaMap.at_cell(TomatinaMap.siren_cell())
		var prompt := "발전기 켜기 · 광장 방어 시작"
		for ally in world._shooters.values():
			if ally == shooter or not world.needs_regroup(ally.player):
				continue
			if not TomatinaMap.in_rect(world._plaza_rect, ally.player.global_position):
				prompt = L10n.t("P%d 광장 미도착 · 먼저 가동") % (ally.spawn_slot + 1)
				break
		_candidate(out, shooter, "generator", 0, at, prompt, -2.0, generator + Vector3.UP * 1.3)
	var hose := held_slot
	if hose < 0 and world._hose_ready():
		var nearby_hose: int = world._hose_slot(at)
		if not world._hose_users.has(nearby_hose):
			hose = nearby_hose
	if hose >= 0:
		_hose_candidate(out, shooter, hose, held_slot >= 0, at)
	var room: int = world._refuge_shower_in_reach(at)
	if room >= 0:
		_candidate(out, shooter, "shower", room, TomatinaMap.refuge_shower_at(room), "샤워로 소스 씻기", 0.0,
			TomatinaMap.refuge_shower_marker_at(room))
	room = world._refuge_shop_in_reach(at)
	if room >= 0:
		var shop := TomatinaMap.refuge_shop_at(room)
		_candidate(out, shooter, "shop", room, shop, "장비 개조", 0.0,
			TomatinaMap.refuge_counter_at(room) + Vector3.UP * 1.6)
	var room_in_slots: bool = world.item_slots(shooter.peer_id).find(0, 1) >= 0
	var station: int = world.station_in_reach(player)
	if station >= 0:
		var supply: Dictionary = world._refill_stations[station]
		var stall: Vector3 = supply.position
		if world.practice_range:
			_candidate(out, shooter, "range_supply", station, at, "소스 충전·교체", 0.5, stall + Vector3.UP * 0.80)
		elif shooter.sauce < 0.999 or world.STATION_SAUCES[supply.sauce] != shooter.sauce_kind:
			var loose_tomato := supply.has("drop")
			var label := "토마토 주워 케첩 보충" if loose_tomato else "케첩 보충"
			var lift := 0.38 if loose_tomato else 1.4
			_candidate(out, shooter, "refill", station, stall if loose_tomato else at,
				label, 0.5, stall + Vector3.UP * lift)
		elif supply.has("drop") and room_in_slots:
			_candidate(out, shooter, "crate_tomato", station, stall, "토마토 줍기", 0.5,
				stall + Vector3.UP * 0.38)
	if room_in_slots:
		for id in world._healing_tomatoes:
			if int(id) < 0 or int(id) >= 1000000:
				continue
			var node: Node3D = world._healing_tomatoes[id].node
			if is_instance_valid(node) and at.distance_squared_to(node.global_position) < 6.25:
				_candidate(out, shooter, "pickup", int(id), node.global_position, "토마토 줍기", 0.0,
					node.global_position + Vector3.UP * 0.35)
	# 사격 연습장: 진열대의 병과 선택대의 파츠.
	for pick: Array in world.range_picks(shooter):
		_candidate(out, shooter, pick[0], pick[1], pick[2], pick[3], 0.0, pick[2] + Vector3.UP * 0.35)
	if is_instance_valid(world._victims):
		var body: int = world._victims.in_reach(at, func(id): return _body_visible(shooter, id))
		if body >= 0:
			_add_loot_candidate(out, shooter, body)
	# A stranded van whose ring is gone, and the cargo door of a brute truck
	# that has not gone off: the first lets somebody out, the second does not.
	if is_instance_valid(world._truck_rescue):
		var van: int = world._truck_rescue.van_in_reach(player)
		if van >= 0:
			var door: Vector3 = world._truck_rescue.vans[van]["door"]
			_candidate(out, shooter, "van_rescue", van, door + Vector3.UP * 1.2, "문 열기 · 사람 구출", -1.5,
				door + Vector3.UP * 1.6)
		var truck: int = world.ambush_truck_in_reach(player)
		if truck >= 0:
			var cargo: Vector3 = world._street_breakouts[truck].global_position
			_candidate(out, shooter, "ambush_truck", truck, cargo, "짐칸 열어 보기", 0.5,
				cargo + Vector3.UP * 1.2)
	# 이네스가 흘린 물건과 바닥에 놓인 명품: 바닥에 있으니 내려다봐야 보인다. 줍는 것은 2~5번 칸에
	# 들어가므로 칸이 꽉 차 있으면 줍지 못한다고 알리고, 다른 할 일에 E를 양보한다.
	if is_instance_valid(world._lost_items):
		var item: int = world._lost_items.item_in_reach(player)
		if item >= 0:
			var lying: Vector3 = world._lost_items.item_at(item)
			_candidate(out, shooter, "lost_item", item, lying + Vector3.UP * 0.2,
				world._lost_items.prompt(item) if room_in_slots else L10n.t(FULL_SLOTS) % L10n.t(LuxuryItems.name_of(LuxuryItems.INES[item])),
				-0.5 if room_in_slots else 1.0, lying + Vector3.UP * 0.9)
	if is_instance_valid(world._floor_items):
		for id: int in world._floor_items.in_reach(at):
			var lying: Vector3 = world._floor_items.position_of(id)
			var name := L10n.t(LuxuryItems.name_of(world._floor_items.kind_of(id)))
			_candidate(out, shooter, "floor_item", id, lying + Vector3.UP * 0.2,
				L10n.t("%s 줍기") % name if room_in_slots else L10n.t(FULL_SLOTS) % name,
				-0.5 if room_in_slots else 1.0, lying + Vector3.UP * 0.9)
	return out


func _body_visible(shooter, body: int) -> bool:
	var candidates := []
	_add_loot_candidate(candidates, shooter, body)
	return not candidates.is_empty()


func can_search_body(shooter, body: int) -> bool:
	if not is_instance_valid(world._victims) or not world._victims.can_loot(body, shooter.player.global_position):
		return false
	var candidates: Array = []
	_add_loot_candidate(candidates, shooter, body)
	return not candidates.is_empty() and candidates[0].kind == "loot"


func _add_loot_candidate(out: Array, shooter, body: int) -> void:
	var lying: Vector3 = world._victims.positions[body] + Vector3.UP * 0.35
	var searching: int = world.searching_peer(body)
	if searching != 0 and searching != shooter.peer_id:
		_candidate(out, shooter, "busy", body, lying, "팀원이 수색 중", 2.0, lying + Vector3.UP * 0.3)
		return
	_candidate(out, shooter, "loot", body, lying, L10n.t("시체 수색 · %d초간 누르기") % TomatinaVictims.LOOT_TIME,
		0.2, lying + Vector3.UP * 0.3)

func _candidate(out: Array, shooter, kind: String, id: int, at: Vector3, text: String, priority: float,
		anchor := Vector3.INF) -> void:
	var eye: Vector3 = world.player_eye_position(shooter)
	var offset := at - eye
	var distance := offset.length()
	var facing: Vector3 = -world._aim_basis(shooter).z
	var alignment := facing.dot(offset.normalized()) if distance > 0.01 else 1.0
	if kind in ["pickup", "shop", "shower", "loot", "busy", "refuge_door", "survivor", "lost_item", "floor_item"]:
		if alignment < (0.35 if kind == "survivor" else -0.1):
			return
		var query := PhysicsRayQueryParameters3D.create(eye, at, 1)
		query.exclude = [shooter.player.get_rid()]
		var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.position.distance_to(at) > 0.65:
			return
	out.append({"kind": kind, "id": id, "text": text, "anchor": anchor,
		"score": priority + distance * 0.15 + (1.0 - alignment)})

func context_target(shooter) -> Dictionary:
	var frame := Engine.get_physics_frames()
	var cached: Dictionary = _context_results.get(shooter.peer_id, {})
	if not cached.is_empty() and int(cached.frame) == frame:
		return cached.target
	var candidates := context_candidates(shooter, true)
	if candidates.is_empty():
		_context.erase(shooter.peer_id)
		_context_results[shooter.peer_id] = {"frame": frame, "target": {}}
		return {}
	if candidates.size() > 1:
		candidates.sort_custom(func(a, b): return a.score < b.score)
	var previous: Dictionary = _context.get(shooter.peer_id, {})
	var now := Time.get_ticks_msec()
	if not previous.is_empty() and now < int(previous.until):
		for candidate in candidates:
			if candidate.kind == previous.kind and candidate.id == previous.id and candidate.score <= candidates[0].score + 0.7:
				_context_results[shooter.peer_id] = {"frame": frame, "target": candidate}
				return candidate
	var chosen: Dictionary = candidates[0]
	_context[shooter.peer_id] = {"kind": chosen.kind, "id": chosen.id, "until": now + 300}
	_context_results[shooter.peer_id] = {"frame": frame, "target": chosen}
	return chosen

func interaction_hint() -> String:
	var target := context_target(world._local)
	if target.is_empty():
		return ""
	# Same label as the key legend and the tutorial; InputEvent.as_text() reads
	# "E - Physical" for a physical binding.
	var key := preload("res://scripts/game_options.gd").key_label("interact", "E")
	return "[%s] %s" % [key, L10n.t(target.text)]
