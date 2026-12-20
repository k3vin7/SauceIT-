extends CanvasLayer

const L10n := preload("res://scripts/i18n/language.gd")

const UI := preload("res://scripts/sauce_ui.gd")
const Controls := preload("res://scripts/game_options.gd")
const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")
const DoctorVoice := DoctorDialogue.VoiceCue
const TextAdvance := preload("res://scripts/cutscene_text_advance.gd")
const CRATE_PHOTO := preload("res://assets/tomatina_supply/tomato_crate.png")
const TRUCK_PHOTO := preload("res://assets/tomatina_supply/tomato_truck.png")

const ARRIVAL_DELAY := 0.1
const ARRIVAL_END := ARRIVAL_DELAY + 4.6
const ZOOM_DURATION := 0.85
const REBUKE_LINE := 3.4
const SHOUT_LINE := 6.45
const SHOUT_SHAKE_DURATION := 0.42
const SEARCH_LINE := 8.55
const SEARCH_TEXT := "소스를 어디서 채워야 하는데 어디보자"
const SEARCH_DOT_COUNT := 4
const SEARCH_DOT_INTERVAL := 0.28
const FIRST_SEARCH_DOT := SEARCH_LINE + 1.65
const LAST_SEARCH_DOT := FIRST_SEARCH_DOT + (SEARCH_DOT_COUNT - 1) * SEARCH_DOT_INTERVAL
const FOUND_LINE := LAST_SEARCH_DOT + 0.60
const PAN_START := FOUND_LINE + 0.5
const PAN_DURATION := 1.35
## A camera move under a page that has been advanced plays this many times faster.
const CAMERA_ADVANCE_SPEED := 4.0
const CRATE_LINE := PAN_START + PAN_DURATION
const GUIDE_START := CRATE_LINE + 2.5
const RETURN_START := GUIDE_START + 5.0
const RETURN_DURATION := 0.65
const GATE_OPENING_HALF_WIDTH := 5.0
const PROTECTED_GRUNT_COUNT := 3
const ENEMY_FOV := 39.0
const ENEMY_CAMERA_OFFSET := Vector3(1.65, 1.42, 6.9)
const CRATE_FOV := 50.0
enum Page { OPENING, REBUKE, SHOUT, SEARCH, FOUND, CRATE, GUIDE }
const PAGE_END := [REBUKE_LINE, SHOUT_LINE, SEARCH_LINE, FOUND_LINE, CRATE_LINE, GUIDE_START, RETURN_START]

var world: Node3D
var active := false
var _played := false
var _arrival_elapsed := 0.0
var _elapsed := 0.0
var _last_positions: Dictionary[int, Vector3] = {}
var _protected_grunts: Array[MayoEnemy] = []
var _camera: Camera3D
var _start_view: Transform3D
var _start_fov: float
var _enemy: MayoEnemy
var _enemy_focus: Vector3
var _enemy_view: Transform3D
var _crate_view: Transform3D
var _crate_reveal: Transform3D
var _crate_insert: Transform3D
var _hud_was_visible: bool
var _radio: DoctorDialogue
var _line := ""
var _advance: TextAdvance
var _page := -1
var _advance_votes: Dictionary[int, bool] = {}
var _confirmed_page := -1
var _guide: Panel
var _instruction: Label
var _action: Label
var _photos: Array[TextureRect] = []
var _captions: Array[Label] = []


func _ready() -> void:
	name = "TomatinaSupplyIntro"
	layer = 6
	var authority: bool = world._is_authority()
	set_physics_process(authority)
	if authority:
		# Arm before anyone walks up to the arch, so the closest grunts cannot
		# acquire a target while the party is still approaching the trigger.
		for index in _closest_grunts(TomatinaMap.entrance_position(), PROTECTED_GRUNT_COUNT):
			var grunt: MayoEnemy = world._enemies[index]
			grunt.set_player_detection_blocked(true)
			_protected_grunts.append(grunt)
	for peer_id in world.shooter_ids():
		_last_positions[peer_id] = world.shooter_for(peer_id).player.global_position
	_radio = DoctorDialogue.new()
	add_child(_radio)
	_radio.hide()
	_build_guide()
	_advance = TextAdvance.new()
	_advance.advance_requested.connect(_request_advance)
	add_child(_advance)


func _physics_process(_delta: float) -> void:
	if not world._stage_input_enabled or world.is_cinematic_active():
		return
	var gate := TomatinaMap.entrance_position()
	for peer_id in world.shooter_ids():
		var player: MayoPlayer = world.shooter_for(peer_id).player
		var current := player.global_position
		var previous: Vector3 = _last_positions.get(peer_id, current)
		_last_positions[peer_id] = current
		if player.state != MayoPlayer.State.NORMAL or previous.z <= gate.z or current.z > gate.z:
			continue
		var crossing := previous.lerp(current, inverse_lerp(previous.z, current.z, gate.z))
		if absf(crossing.x - gate.x) < GATE_OPENING_HALF_WIDTH and crossing.y < gate.y + 4.3:
			_start_for_party(gate)
			return


func _start_for_party(gate: Vector3) -> void:
	var closest := _closest_grunts(gate, 1)
	var best := closest[0] if not closest.is_empty() else -1
	var focus := TomatinaMap.at_cell(Vector2(29.25, 222.25)) + Vector3.UP
	if best >= 0:
		focus = world._enemies[best].global_position
	begin(best, focus)
	world._net.broadcast_tomatina_supply_intro(best, focus)


func _closest_grunts(gate: Vector3, count: int) -> Array[int]:
	var nearest: Array[int] = []
	var distances: Array[float] = []
	for index in world._enemies.size():
		var candidate: MayoEnemy = world._enemies[index]
		if not is_instance_valid(candidate) or candidate.kind != MayoEnemy.EnemyKind.TOMATO_GRUNT \
				or not candidate.is_alive() or candidate.hidden_in_breakout:
			continue
		var at := candidate.global_position
		if at.z >= gate.z:
			continue
		var gap := at.distance_squared_to(gate)
		var rank := distances.bsearch(gap, false)
		if rank < count:
			nearest.insert(rank, index)
			distances.insert(rank, gap)
			if nearest.size() > count:
				nearest.pop_back()
				distances.pop_back()
	return nearest


func _process(delta: float) -> void:
	if not active:
		_arrival_elapsed += delta
		if _arrival_elapsed >= ARRIVAL_DELAY and _arrival_elapsed - delta < ARRIVAL_DELAY:
			_say("음, 이곳에서 분명 구조 요청이 왔는데… 아, 저 앞에 토마토들이 있네. 어서 가보세!",
				DoctorVoice.CURIOUS)
		if _arrival_elapsed >= ARRIVAL_END:
			_radio.hide()
			set_process(false)
		_layout()
		return
	if world._local == null or not world._stage_input_enabled:
		finish()
		return
	var previous := _elapsed
	_elapsed += delta
	_apply_page_advance(delta)
	_advance_dialogue(previous)
	if previous < GUIDE_START and _elapsed >= GUIDE_START:
		_radio.hide()
		_guide.show()
		_present_page(Page.GUIDE, "안내 닫기")
	if _elapsed >= RETURN_START:
		_guide.hide()
		_advance.close_page()
		var blend := smoothstep(RETURN_START, RETURN_START + RETURN_DURATION, _elapsed)
		var player_camera: Camera3D = world._camera
		_camera.global_transform = _crate_view.interpolate_with(player_camera.global_transform, blend)
		_camera.fov = lerpf(CRATE_FOV - 4.0, player_camera.fov, blend)
		if _elapsed >= RETURN_START + RETURN_DURATION:
			finish()
			return
	elif _elapsed >= PAN_START:
		var blend := smoothstep(PAN_START, PAN_START + PAN_DURATION, _elapsed)
		var rack := smoothstep(CRATE_LINE, GUIDE_START, _elapsed)
		_crate_view = _crate_reveal.interpolate_with(_crate_insert, rack)
		_camera.global_transform = _enemy_view.interpolate_with(_crate_view, blend)
		_camera.fov = lerpf(ENEMY_FOV, CRATE_FOV - rack * 4.0, blend)
	else:
		var target := _enemy_focus
		if is_instance_valid(_enemy) and _enemy.is_alive():
			target = _enemy.global_position
		var drift := smoothstep(ZOOM_DURATION, FOUND_LINE, _elapsed)
		var approach := target + ENEMY_CAMERA_OFFSET + Vector3(-.95,-.24,-.45) * drift
		_enemy_view = Transform3D(Basis.IDENTITY, approach).looking_at(target + Vector3.UP * .14)
		var blend := smoothstep(0.0, ZOOM_DURATION, _elapsed)
		_camera.global_transform = _start_view.interpolate_with(_enemy_view, blend)
		_camera.fov = lerpf(_start_fov, ENEMY_FOV, blend)
	if _elapsed >= SHOUT_LINE and previous < SHOUT_LINE + SHOUT_SHAKE_DURATION:
		_apply_shout_shake(_elapsed - SHOUT_LINE)
	_layout()


func _advance_dialogue(previous: float) -> void:
	if previous < REBUKE_LINE and _elapsed >= REBUKE_LINE:
		_say_page(Page.REBUKE, "잠깐, 자네. 소스통이 비어 있잖나.", DoctorVoice.GRUMBLE)
	if previous < SHOUT_LINE and _elapsed >= SHOUT_LINE:
		_say_page(Page.SHOUT, "아주 폐급이구만!!", DoctorVoice.SCOLD)
	if previous < SEARCH_LINE and _elapsed >= SEARCH_LINE:
		_say_page(Page.SEARCH, SEARCH_TEXT, DoctorVoice.CURIOUS)
	if _elapsed >= SEARCH_LINE and _elapsed < FOUND_LINE:
		var dot_count := clampi(1 + floori((_elapsed - FIRST_SEARCH_DOT) / SEARCH_DOT_INTERVAL),
			0, SEARCH_DOT_COUNT)
		_line = L10n.t(SEARCH_TEXT) + ".".repeat(dot_count)
	if previous < FOUND_LINE and _elapsed >= FOUND_LINE:
		_say_page(Page.FOUND, "길가 상자! 저기에 토마토가 남아 있군.", DoctorVoice.URGENT)
	if previous < CRATE_LINE and _elapsed >= CRATE_LINE:
		_say_page(Page.CRATE, "상자에서 케찹을 채우고 광장으로 가세.", DoctorVoice.AFFIRM)


func _apply_page_advance(delta: float) -> void:
	if not _advance_votes.is_empty() and _confirmed_page == -1 and _page_is_open(_page) \
			and _party_voted_to_advance():
		confirm_page_advance(_page)
		world._net.broadcast_tomatina_text_advance(_page)
	if _confirmed_page == -1 or _confirmed_page != _page:
		return
	# The three camera moves are hurried rather than cut; every other page goes at once.
	var hurried := delta * (CAMERA_ADVANCE_SPEED - 1.0)
	if _page == Page.OPENING and _elapsed < ZOOM_DURATION:
		_elapsed += hurried
		return
	if _page == Page.FOUND:
		_elapsed = minf(maxf(_elapsed, PAN_START) + hurried, CRATE_LINE)
		return
	if _page == Page.GUIDE:
		_elapsed = maxf(_elapsed, RETURN_START) + hurried
		return
	_elapsed = maxf(_elapsed, PAGE_END[_page])
	_confirmed_page = -1
	_advance_votes.clear()


func _request_advance(page: int) -> void:
	if world._is_authority():
		vote_to_advance(world._local.peer_id, page)
	else:
		world._net.request_tomatina_text_advance(page)


func vote_to_advance(peer_id: int, page: int) -> void:
	if _page_is_open(page) and world.shooter_for(peer_id) != null:
		_advance_votes[peer_id] = true


func confirm_page_advance(page: int) -> void:
	if _page_is_open(page):
		_confirmed_page = page
		_advance.close_page()


func _page_is_open(page: int) -> bool:
	return active and page >= 0 and page == _page and _elapsed < PAGE_END[page]


func _party_voted_to_advance() -> bool:
	if not world._net.is_online():
		return true
	for peer_id in world.shooter_ids():
		if not _advance_votes.has(peer_id):
			return false
	return true


func _apply_shout_shake(time: float) -> void:
	var fade := smoothstep(0.0, 0.04, time) * (1.0 - smoothstep(0.04, SHOUT_SHAKE_DURATION, time))
	var strength: float = fade * world.camera_motion_scale
	_camera.h_offset = 0.07 * sin(time * 48.0) * strength
	_camera.v_offset = 0.04 * sin(time * 62.0) * strength


func begin(enemy_index: int, focus: Vector3) -> void:
	if _played or world._local == null or not world._stage_input_enabled:
		return
	_played = true
	set_physics_process(false)
	set_process(true)
	var player_camera: Camera3D = world._camera
	_start_view = player_camera.global_transform
	_start_fov = player_camera.fov
	_hud_was_visible = world._hud_layer.visible
	if enemy_index >= 0 and enemy_index < world._enemies.size():
		_enemy = world._enemies[enemy_index]
	_enemy_focus = focus
	_enemy_view = Transform3D(Basis.IDENTITY, focus + ENEMY_CAMERA_OFFSET).looking_at(focus)
	_camera = Camera3D.new()
	_camera.name = "SupplyFilmCamera"
	_camera.near = player_camera.near
	_camera.far = player_camera.far
	_camera.cull_mask = player_camera.cull_mask
	_camera.fov = _start_fov
	add_child(_camera)
	_camera.global_transform = _start_view
	_camera.make_current()
	var crate := TomatinaMap.at_cell(TomatinaMap.ENTRANCE_REFILL_CRATE_CELL)
	var reveal := Transform3D(Basis.IDENTITY, crate + Vector3(2.85, 2.15, 4.0))
	var insert := Transform3D(Basis.IDENTITY, crate + Vector3(2.19, 1.68, 3.23))
	_crate_reveal = reveal.looking_at(crate + Vector3.UP * .66)
	_crate_insert = insert.looking_at(crate + Vector3.UP * .59)
	_crate_view = _crate_reveal
	active = true
	world.set_menu_input_enabled(world._menu_input_enabled)
	world._hud_layer.hide()
	world._sync_camera_viewmodel()
	_say_page(Page.OPENING, "광장 쪽에서 움직이는군. 저 토마토들을 보게!", DoctorVoice.STARTLED)


func finish() -> void:
	if is_instance_valid(_camera):
		world._camera.make_current()
		world._hud_layer.visible = _hud_was_visible
		_camera.queue_free()
	for grunt in _protected_grunts:
		if is_instance_valid(grunt):
			grunt.set_player_detection_blocked(false)
	_protected_grunts.clear()
	active = false
	_radio.hide()
	_advance.close_page()
	if world._local != null:
		world._local.player.wait_for_jump_release()
	world.set_menu_input_enabled(world._menu_input_enabled)
	world._sync_camera_viewmodel()
	hide()
	set_process(false)


func _say(line: String, cue: DoctorDialogue.VoiceCue) -> void:
	_line = line
	_radio.reveal_dialogue()
	_layout()
	_radio.play_voice(cue)


func _present_page(page: int, action := "다음") -> void:
	_page = page
	_advance_votes.clear()
	_confirmed_page = -1
	_advance.present(page, action, world._net.is_online() and world.shooter_ids().size() > 1)


func _say_page(page: int, line: String, cue: DoctorDialogue.VoiceCue) -> void:
	_present_page(page)
	_say(line, cue)


func _build_guide() -> void:
	_guide = Panel.new()
	_guide.theme = UI.theme()
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.add_theme_stylebox_override("panel", UI.box(Color("172a32f5"), UI.EDGE, 12))
	add_child(_guide)
	_instruction = _centered_label("해당 축제에서는 토마토 박스와 트럭에서 케찹을 보급할 수 있습니다", 25)
	_guide.add_child(_instruction)
	_add_photo(CRATE_PHOTO, "토마토 박스")
	_add_photo(TRUCK_PHOTO, "토마토 트럭")
	_action = _centered_label("", 19)
	_action.add_theme_color_override("font_color", UI.GOLD)
	_guide.add_child(_action)
	_guide.hide()


func _add_photo(photo: Texture2D, caption: String) -> void:
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture = photo
	_guide.add_child(picture)
	_photos.append(picture)
	var label := _centered_label(caption, 17)
	_guide.add_child(label)
	_captions.append(label)


func _centered_label(line: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = line
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _layout() -> void:
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = get_viewport().get_visible_rect()
	if _radio.visible:
		var width := minf(665.0 if active else 545.0, frame.size.x - 48.0)
		_radio.set_dialogue(_line, width)
		if active:
			_radio.position = Vector2(frame.get_center().x - width * 0.5, frame.end.y - _radio.size.y - 38.0)
			# The dots the search line trails off into are not waited for.
			if _radio.is_reveal_complete():
				_advance.mark_text_complete()
			_advance.place_below(_radio)
		else:
			_radio.position = frame.end - _radio.size - Vector2(28.0, 46.0)
	if _guide.visible:
		_action.text = L10n.t("가까이 다가가 [%s] 키를 눌러 보급") % Controls.key_label("interact", "E")
		var width := minf(1060.0, minf(frame.size.x * 0.87, frame.size.y * 1.8))
		const PADDING := 22.0
		const GAP := 14.0
		var inner_width := width - PADDING * 2.0
		_instruction.position = Vector2(PADDING, 17)
		var photo_top := _instruction.position.y + _fit_label(_instruction, inner_width) + 14.0
		var photo_width := (inner_width - GAP) * 0.5
		var photo_height := photo_width * 9.0 / 16.0
		var caption_top := photo_top + photo_height + 8.0
		var caption_height := 0.0
		for index in _photos.size():
			var x := PADDING + index * (photo_width + GAP)
			_photos[index].position = Vector2(x, photo_top)
			_photos[index].size = Vector2(photo_width, photo_height)
			_captions[index].position = Vector2(x, caption_top)
			caption_height = maxf(caption_height, _fit_label(_captions[index], photo_width))
		_action.position = Vector2(PADDING, caption_top + caption_height + 12.0)
		_guide.size = Vector2(width, _action.position.y + _fit_label(_action, inner_width) + 17.0)
		_guide.position = frame.get_center() - _guide.size * 0.5
		_advance.mark_text_complete()
		_advance.place_below(_guide)


func _fit_label(label: Label, width: float) -> float:
	label.size.x = width
	var height := label.get_line_height() * label.get_line_count()
	label.size.y = height
	return height
