extends Node

const L10n := preload("res://scripts/i18n/language.gd")

const TomatinaRefuge := preload("res://scripts/tomatina_refuge.gd")

# The world owns paint, navigation, and network indices. These roots mount the
# street art for one leg, and inactive enemy nodes retain their state offscreen.
const DEBUG_REFUGE_TARGET := 16
const READY_TIMEOUT_MS := 15000
const FADE_SECONDS := 0.2
const DISTANT_PROPS: Array[String] = ["SlotFill", "ChargeProp", "HoseStand"]
const PROP_DISTANCE := 120.0
const PROP_STEP := 16.0
## Farther than that, but in sight down a straight street from somewhere in the leg (its index).
const LONG_VIEWS := {
	0: ["ChargeProp38", "ChargeProp46", "ChargeProp47", "ChargeProp59", "ChargeProp83", "ChargeProp115",
		"SlotFill072", "SlotFill073", "SlotFill076", "SlotFill077", "SlotFill093"],
	1: ["ChargeProp26", "ChargeProp42", "ChargeProp89", "ChargeProp120"],
	2: ["ChargeProp16", "ChargeProp48", "SlotFill013", "SlotFill016", "SlotFill042", "SlotFill044",
		"SlotFill045", "SlotFill046", "SlotFill047", "SlotFill064", "SlotFill089"],
}
const ARRIVAL_LANES := [-2.34, -0.78, 0.78, 2.34]
const ARRIVAL_DEPTHS := [2.4, 4.0, 5.6, 7.2]

var world
var briefing
var briefed := false
var active_sector := 0
var ticket := 0
# Snapshots must not acknowledge a begin RPC while the previous art is still mounted.
var committed_ticket := 0
var _pending := -1
var _prepared_sector := -1
var _ready_peers: Dictionary[int, bool] = {}
var _player_physics: Dictionary[MayoPlayer, bool] = {}
var _art: Node3D
var _overview: Node3D
var _sector_art: Array[Node3D] = []
## What stands in the street of each leg, and the legs it is drawn from.
var _props: Dictionary[Node3D, Array] = {}
var _door_arrivals: Dictionary[TomatinaRefuge.Door, PackedVector3Array] = {}
var _cover: ColorRect


func configure() -> void:
	_art = world.get_node_or_null("TomatinaVillageArt")
	if is_instance_valid(_art):
		_overview = _art.get_node_or_null("TomatinaOverview")
	for index in TomatinaMap.route_points().size():
		var root := Node3D.new()
		root.name = "TomatinaSector%d" % index
		_sector_art.append(root)
	if is_instance_valid(_art):
		for batch in _art.get_children():
			var sector := int(batch.get_meta(&"tomatina_sector", -1))
			if sector < 0:
				continue
			_art.remove_child(batch)
			_sector_art[sector].add_child(batch)
		_art.add_child(_sector_art[active_sector])
	_refresh_overview()
	_collect_props()
	_refresh_props()
	for enemy: MayoEnemy in world._enemies:
		register_enemy(enemy)
	for door: TomatinaRefuge.Door in world._refuge_doors:
		_door_arrivals[door] = _find_arrivals(door)


func _exit_tree() -> void:
	for root in _sector_art:
		if is_instance_valid(root) and root.get_parent() == null:
			root.free()


func register_enemy(enemy: MayoEnemy) -> void:
	var sector := TomatinaMap.sector_at(enemy.global_position)
	if is_instance_valid(enemy.ball_owner):
		sector = int(enemy.ball_owner.get_meta(&"tomatina_sector", sector))
	enemy.set_meta(&"tomatina_sector", sector)
	_update_enemy(enemy)


func _update_enemy(enemy: MayoEnemy) -> void:
	var suspended := int(enemy.get_meta(&"tomatina_sector", active_sector)) != active_sector
	if suspended == bool(enemy.get_meta(&"tomatina_suspended", false)):
		return
	enemy.set_meta(&"tomatina_suspended", suspended)
	if suspended:
		enemy.set_meta(&"tomatina_was_visible", enemy.visible)
		enemy.set_meta(&"tomatina_process_mode", enemy.process_mode)
		enemy.hide()
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		enemy.process_mode = int(enemy.get_meta(&"tomatina_process_mode", Node.PROCESS_MODE_INHERIT)) as Node.ProcessMode
		enemy.visible = bool(enemy.get_meta(&"tomatina_was_visible", true))
		enemy.remove_meta(&"tomatina_was_visible")
		enemy.remove_meta(&"tomatina_process_mode")


func _activate(sector: int) -> void:
	if sector == active_sector:
		return
	if is_instance_valid(_art):
		_art.remove_child(_sector_art[active_sector])
		if _sector_art[sector].get_parent() == null:
			_art.add_child(_sector_art[sector])
		_sector_art[sector].show()
	active_sector = sector
	_refresh_overview()
	_refresh_props()
	for enemy: MayoEnemy in world._enemies:
		_update_enemy(enemy)


func _refresh_overview() -> void:
	if not is_instance_valid(_overview):
		return
	for index in _sector_art.size():
		var sector := _overview.get_node_or_null("Sector%d" % index) as Node3D
		if sector != null:
			sector.visible = index != active_sector


## Filled slots, breakable props, hoses and the people in the refuges belong to
## the world, not to the leg's art, and were drawn from the far end of the town.
## They are left out when no step of the active leg comes near or sees them, and the
## people whenever their refuge cannot be entered.
func _collect_props() -> void:
	var steps: Array[Dictionary] = []
	for index in _sector_art.size():
		steps.append({})
	for cell: Vector2i in TomatinaMap.floor_cells():
		var at := TomatinaMap.at_cell(Vector2(cell) + Vector2.ONE * 0.5)
		if world._nav.is_walkable(StreetMap.cell_at(at)):
			steps[TomatinaMap.sector_at(at)][Vector2i((Vector2(at.x, at.z) / PROP_STEP).round())] = true
	for prop in world.get_children():
		var title := String(prop.name)
		if prop is Node3D and DISTANT_PROPS.any(func(kind: String): return title.begins_with(kind)):
			var at := Vector2(prop.global_position.x, prop.global_position.z)
			_props[prop] = range(_sector_art.size()).filter(func(sector: int):
				return title in LONG_VIEWS.get(sector, []) or steps[sector].keys().any(func(step: Vector2i):
					return at.distance_to(Vector2(step) * PROP_STEP) < PROP_DISTANCE))
	if is_instance_valid(world._refuge_survivors):
		for person in world._refuge_survivors.get_children():
			if person is Node3D:
				var room := TomatinaMap.safe_room_at(StreetMap.cell_at(person.global_position))
				if room >= 0:
					_props[person] = [room, room + 1]


## Render layers rather than `visible`: a broken prop hides itself, and showing
## the leg again must not bring it back.
func _refresh_props(everything := false) -> void:
	for prop in _props:
		if not is_instance_valid(prop):
			continue
		var drawn := everything or active_sector in _props[prop]
		if drawn == not prop.has_meta(&"tomatina_far"):
			continue
		if drawn:
			prop.remove_meta(&"tomatina_far")
		else:
			prop.set_meta(&"tomatina_far", true)
		for view: GeometryInstance3D in prop.find_children("*", "GeometryInstance3D", true, false):
			if not drawn:
				view.set_meta(&"tomatina_layers", view.layers)
				view.layers = 0
			elif view.has_meta(&"tomatina_layers"):
				view.layers = view.get_meta(&"tomatina_layers")
				view.remove_meta(&"tomatina_layers")


## The loading screen draws the refuges and the plaza once to build shaders.
func draw_everything(value: bool) -> void:
	_refresh_props(value)


func apply_snapshot(snapshot_ticket: int, sector: int) -> void:
	if _pending >= 0 or snapshot_ticket < ticket or sector < 0 or sector >= _sector_art.size():
		return
	ticket = snapshot_ticket
	committed_ticket = ticket
	_activate(sector)


func reset_for_join() -> void:
	briefed = false
	if is_instance_valid(briefing):
		_pending = -1
		briefing.stop()
	if is_instance_valid(_art) and _prepared_sector >= 0 and _prepared_sector != active_sector:
		_art.remove_child(_sector_art[_prepared_sector])
	_prepared_sector = -1
	_pending = -1
	ticket = 0
	committed_ticket = 0
	_ready_peers.clear()
	_player_physics.clear()
	if is_instance_valid(_cover):
		_cover.get_parent().queue_free()
		_cover = null
	_activate(0)


func is_transitioning() -> bool:
	return _pending >= 0


func _destination(door: TomatinaRefuge.Door) -> int:
	return door.room_index if door.is_entrance else door.room_index + 1


func _room_for(target: int) -> int:
	return target - DEBUG_REFUGE_TARGET if target >= DEBUG_REFUGE_TARGET else world._refuge_doors[target].room_index


func _sector_for(target: int) -> int:
	return _room_for(target) if target >= DEBUG_REFUGE_TARGET else _destination(world._refuge_doors[target])


func room_accessible(room: int) -> bool:
	return room == active_sector or room + 1 == active_sector


func opens_onto_active_sector(door: TomatinaRefuge.Door) -> bool:
	return _destination(door) == active_sector


func door_prompt(door: TomatinaRefuge.Door) -> String:
	if opens_onto_active_sector(door):
		return L10n.t("%s 문 %s") % [L10n.t(door.route_label()), L10n.t("닫기") if door.opened else L10n.t("열기")]
	if _door_arrivals[door].is_empty():
		return L10n.t("이동 지점이 막혀 있습니다")
	for other: TomatinaRefuge.Door in world._refuge_doors:
		if other != door and other.room_index == door.room_index and not other.is_fully_closed():
			return L10n.t("밖의 적이 따라오지 않게 반대편 문을 먼저 닫으세요")
	var inside := 0
	var living := 0
	for player: MayoPlayer in _players():
		if not _must_regroup(player):
			continue
		living += 1
		inside += int(_inside_room(player, door.room_index))
	if inside != living:
		return L10n.t("대피소 집결 %d/%d") % [inside, living]
	if door.is_entrance:
		return L10n.t("이전 구역 돌아가기")
	if is_instance_valid(world._lost_items) and world._lost_items.state_asked:
		var lost = world._lost_items
		var left := TomatinaLostItems.count((lost.pending() & ~lost.in_hand()) | (lost.dropped & ~lost.picked))
		if left > 0:
			return L10n.t("다음 구역으로 이동 · 바닥에 이네스의 물건 %d개") % left
	return L10n.t("다음 구역으로 이동")


func _players() -> Array[MayoPlayer]:
	var players: Array[MayoPlayer] = []
	for shooter in world._shooters.values():
		players.append(shooter.player)
	return players


func _inside_room(player: MayoPlayer, room: int) -> bool:
	return TomatinaMap.safe_room_at(StreetMap.cell_at(player.global_position)) == room


func _must_regroup(player: MayoPlayer) -> bool:
	return world.needs_regroup(player)


func can_enter(door: TomatinaRefuge.Door, player: MayoPlayer) -> bool:
	if _pending >= 0 or not room_accessible(door.room_index) or player.state != MayoPlayer.State.NORMAL \
			or not door.in_reach(player.global_position) or not _inside_room(player, door.room_index) \
			or _door_arrivals[door].is_empty():
		return false
	for other: TomatinaRefuge.Door in world._refuge_doors:
		if other.room_index == door.room_index and not other.is_fully_closed():
			return false
	for teammate in _players():
		if _must_regroup(teammate) and not _inside_room(teammate, door.room_index):
			return false
	return true


func use_door(index: int, player: MayoPlayer) -> void:
	var door: TomatinaRefuge.Door = world._refuge_doors[index]
	if opens_onto_active_sector(door):
		door.try_toggle()
	elif can_enter(door, player):
		_request_transition(index)


func debug_jump(room: int) -> bool:
	if _pending >= 0:
		return false
	_request_transition(DEBUG_REFUGE_TARGET + room)
	return true


func _request_transition(target: int) -> void:
	world._net.broadcast_fair_sector_begin(ticket + 1, target)
	receive_begin(ticket + 1, target)


func receive_begin(new_ticket: int, target: int) -> void:
	if new_ticket <= ticket or _pending >= 0 or target < 0:
		return
	if target >= world._refuge_doors.size() and (target < DEBUG_REFUGE_TARGET \
			or target - DEBUG_REFUGE_TARGET >= TomatinaMap.safe_rooms().size()):
		return
	ticket = new_ticket
	_pending = target
	_ready_peers.clear()
	world.set_gameplay_input_enabled(false)
	for player in _players():
		_player_physics[player] = player.is_physics_processing()
		player.set_physics_process(false)
	await _fade_out()
	if ticket != new_ticket or _pending != target:
		return
	_prepared_sector = _sector_for(target)
	if is_instance_valid(_art) and _prepared_sector != active_sector:
		var next_art := _sector_art[_prepared_sector]
		next_art.hide()
		_art.add_child(next_art)
	if not world._is_authority():
		world._net.report_fair_sector_ready(ticket, true)
		return
	# Offline avatars share this world and its prepared sector, including bots.
	if not world._net.is_online():
		receive_finish(ticket, _still_gathered())
		return
	_ready_peers[world._local.peer_id] = true
	var deadline := Time.get_ticks_msec() + READY_TIMEOUT_MS
	while ticket == new_ticket and _pending == target:
		if _finish_when_ready(Time.get_ticks_msec() >= deadline):
			return
		await get_tree().process_frame


func note_ready(peer: int, ready_ticket: int, loaded: bool) -> void:
	if _pending >= 0 and ready_ticket == ticket and world._shooters.has(peer):
		_ready_peers[peer] = loaded


func _still_gathered() -> bool:
	if _pending >= DEBUG_REFUGE_TARGET:
		return true
	var room := _room_for(_pending)
	var standing := false
	for player in _players():
		if _must_regroup(player) and not _inside_room(player, room):
			return false
		if player.state == MayoPlayer.State.NORMAL:
			standing = true
	return standing


func _finish_when_ready(timed_out: bool) -> bool:
	var loaded := not timed_out
	for peer in world._shooters:
		if not _ready_peers.has(peer) and loaded:
			return false
		loaded = loaded and bool(_ready_peers.get(peer, false))
	loaded = loaded and _still_gathered()
	world._net.broadcast_fair_sector_finish(ticket, loaded)
	receive_finish(ticket, loaded)
	return true


func receive_finish(finished_ticket: int, loaded: bool) -> void:
	if finished_ticket != ticket or _pending < 0:
		return
	committed_ticket = ticket
	if loaded:
		var room := _room_for(_pending)
		var door: TomatinaRefuge.Door = null if _pending >= DEBUG_REFUGE_TARGET else world._refuge_doors[_pending]
		_activate(_prepared_sector)
		for other: TomatinaRefuge.Door in world._refuge_doors:
			other.set_open(other == door, true)
		world._clear_tomatina_sector_effects()
		for shooter in world._shooters.values():
			var at: Vector3 = world._tomatina_refuge_spawn(room, shooter.spawn_slot)
			if door != null:
				at = _outside(door, shooter.spawn_slot)
				var facing := door.global_basis.z
				shooter.aim_yaw = atan2(-facing.x, -facing.z)
				shooter.aim_pitch = 0.0
				shooter.player.rotation.y = shooter.aim_yaw
			shooter.player.teleport_to(at)
		world._update_camera()
		world._update_stage_objective()
	elif is_instance_valid(_art) and _prepared_sector >= 0 and _prepared_sector != active_sector:
		_art.remove_child(_sector_art[_prepared_sector])
	if loaded and not briefed and active_sector == TomatinaMap.safe_rooms().size() \
			and _pending < DEBUG_REFUGE_TARGET and not world._horde_spawned:
		briefed = true
		briefing = preload("res://scripts/tomatina_plaza_briefing.gd").new()
		add_child(briefing)
		briefing.begin(world)
	_prepared_sector = -1
	await _fade_in()
	if is_instance_valid(briefing):
		await briefing.finished
		briefing = null
		world._sync_camera_viewmodel()
	if finished_ticket != ticket or _pending < 0:
		return
	_pending = -1
	for player in _player_physics:
		if is_instance_valid(player):
			player.set_physics_process(_player_physics[player])
	_player_physics.clear()
	world.set_gameplay_input_enabled(true)


func _outside(door: TomatinaRefuge.Door, slot: int) -> Vector3:
	return _door_arrivals[door][slot % 4]


func _find_arrivals(door: TomatinaRefuge.Door) -> PackedVector3Array:
	var positions := PackedVector3Array()
	for slot in 4:
		var preferred := Vector2(-0.78 if slot % 2 == 0 else 0.78, 2.4 if slot < 2 else 4.0)
		var best := Vector3.INF
		var distance := INF
		for depth: float in ARRIVAL_DEPTHS:
			for lane: float in ARRIVAL_LANES:
				var offset := Vector2(lane, depth)
				var gap := preferred.distance_squared_to(offset)
				if gap >= distance:
					continue
				var at := door.to_global(Vector3(lane, 0.0, depth))
				at.y = TomatinaMap.ground_height(at) + MayoPlayer.CAPSULE_HEIGHT * 0.5
				if not world._nav.is_walkable(StreetMap.cell_at(at)) or TomatinaMap.sector_at(at) != _destination(door):
					continue
				var overlaps := false
				for other in positions:
					if other.distance_squared_to(at) < 1.8:
						overlaps = true
						break
				if not overlaps:
					best = at
					distance = gap
		if not best.is_finite():
			return PackedVector3Array()
		positions.append(best)
	return positions


func _fade_out() -> void:
	if DisplayServer.get_name() != "headless":
		var layer := CanvasLayer.new()
		layer.layer = 90
		add_child(layer)
		_cover = ColorRect.new()
		_cover.color = Color.BLACK
		_cover.modulate.a = 0.0
		_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_cover)
		var label := Label.new()
		label.text = "구역 불러오는 중"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_cover.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var fade := create_tween()
		fade.tween_property(_cover, "modulate:a", 1.0, FADE_SECONDS)
		await fade.finished
	await get_tree().process_frame


func _fade_in() -> void:
	if is_instance_valid(_cover):
		var cover := _cover
		var fade := create_tween()
		fade.tween_property(cover, "modulate:a", 0.0, FADE_SECONDS)
		await fade.finished
		if is_instance_valid(cover):
			cover.get_parent().queue_free()
		if _cover == cover:
			_cover = null
