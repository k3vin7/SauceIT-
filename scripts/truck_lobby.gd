class_name TruckLobby
extends Node3D

const UI := preload("res://scripts/sauce_ui.gd")

signal start_requested
signal leave_requested

const CHARACTER_SCENES: Array[PackedScene] = [
	preload("res://assets/players/Character_1/Character_1.glb"),
	preload("res://assets/players/Character_2/Character_2.glb"),
	preload("res://assets/players/Character_3/Character_3.glb"),
	preload("res://assets/players/Character_4/Character_4.glb"),
]
const CHARACTER_HEIGHTS := [8.94, 9.513729, 7.888794, 5.453089]
## 캐릭터마다 키를 얼마나 줄여 쓰는가. 스테이지의 `PLAYER_CHARACTER_SIZE_MULTIPLIERS`와 같다(4번은 키에
## 비해 넓어서 72%로 쓴다). 사무실의 몸도 연습장의 몸과 키가 같아야 거울과 팀원의 화면에서 어긋나지 않는다.
const CHARACTER_SIZE_MULTIPLIERS := [1.0, 1.0, 1.0, 0.72]
## The walk clip each character file calls its own, in the same order. These are
## the names `mayo_prototype.gd` already looks up for the stage; a character
## whose file is missing one simply stands still here rather than failing.
const CHARACTER_WALKS := ["Weapon_Walk", "Walk_WeaponHold",
	"Character_3_Armed_Walk", "Walk_Weapon"]
## Standing height and width, kept at the stage's so a player who fits down the
## aisle here fits between two stalls there.
const OCCUPANT_HEIGHT := 2.56
const OCCUPANT_RADIUS := 0.64
const EYE_ABOVE_CENTRE := 0.62
## A truck in motion is no place to sprint, so there is one speed rather than
## the stage's walk and run, and it is below the stage's 5.2: the aisle is 3.9 m
## across and arriving at the far wall should take a moment.
const WALK_SPEED := 3.4
const ACCELERATION := 24.0
const GRAVITY := 20.0
## A hop rather than the stage's 8 m/s: the roof is 4.1 m up and a body is
## 2.56 m tall, so a jump that tops out around a metre clears it with room.
const JUMP_SPEED := 6.5
## How many physics ticks a pin holds without being renewed.
const PIN_TICKS := 8
## Where each seat is, and which way the player riding in it faces. Occupants
## stand in the aisle in front of their seat rather than on the bench -- there
## is still no sitting clip, and a character that can walk away from a pose it
## is not really in reads worse than one simply standing up. The benches reach
## x = +/-1.95 and a body is 0.64 across, so the aisle station is 1.25 rather
## than something that starts 4 cm inside the woodwork and gets shoved out of
## it on the first frame.
const SEATS := [
	{"position": Vector3(-1.25, 0.0, -1.8), "yaw": -PI * 0.5},
	{"position": Vector3(-1.25, 0.0, 1.2), "yaw": -PI * 0.5},
	{"position": Vector3(1.25, 0.0, -1.8), "yaw": PI * 0.5},
	{"position": Vector3(1.25, 0.0, 1.2), "yaw": PI * 0.5},
]

var session: MayoNet
var mouse_sensitivity := 0.09
var view_fov := 78.0:
	set(value):
		view_fov = value
		for pivot in [_idle_camera, _camera_pivot]:
			if is_instance_valid(pivot) and pivot.get_child_count() > 0:
				(pivot.get_child(0) as Camera3D).fov = value
## How fast a body walks here. The office (`OfficeLobby`) is this same space
## with more floor, and sets its own.
var walk_speed := WALK_SPEED
## Top speed with the run key held. Zero means this space has no running (the
## truck's bed is too small for it); the office sets it to the stage's.
var run_speed := 0.0
var input_locked := false
## Tests drive the local occupant through these instead of the keyboard, the
## same seam `debug_clear_enemies` opens in the stage. `Input` is global and a
## headless check has no keys to press.
var debug_input_override := false
var debug_move := Vector2.ZERO
var debug_jump := false
var debug_run := false

var _occupants: Dictionary = {}
var _animators: Dictionary = {}
## Which character each occupant is currently drawn as, peer id -> index, so a
## pick that arrives after the body was built can be told from one that has
## not changed.
var _worn: Dictionary = {}
var _yaws: Dictionary = {}
## Occupants somebody else is placing for the moment, peer id -> [position,
## yaw, ticks left]. The office uses it for a player inside its firing range:
## there the body is walked by the range, and this space only shows where it
## is. A pin that is not renewed lapses after `PIN_TICKS`, so a dropped packet
## or a player who left the range hands the body back to the keys.
var _pinned: Dictionary = {}
var _roster_label: Label
var _stage_label: Label
var _status_label: Label
var _start_button: Button
var _hint_label: Label
var _camera_pivot: Node3D
var _idle_camera: Node3D
var _yaw := 0.0
var _pitch := 0.0
var _cursor_free := false


func _ready() -> void:
	_build_truck()
	_build_idle_camera()
	_build_ui()
	_ensure_jump_action()
	if session != null:
		if not session.roster_changed.is_connected(_refresh_roster):
			session.roster_changed.connect(_refresh_roster)
		if not session.status_changed.is_connected(_on_status):
			session.status_changed.connect(_on_status)
		session.bind_lobby(self)
	_refresh_roster()
	if session == null:
		# Opened on its own with `F6`. One occupant, so the space is still
		# something you can walk around while working on it.
		_spawn_occupant(1, 0)
	_apply_mouse_mode()


func _exit_tree() -> void:
	if session != null:
		if session.roster_changed.is_connected(_refresh_roster):
			session.roster_changed.disconnect(_refresh_roster)
		if session.status_changed.is_connected(_on_status):
			session.status_changed.disconnect(_on_status)
		session.unbind_lobby(self)


## The host walks every body from `MayoNet.run_lobby`, and so does a peer with
## no session at all. What is left for a guest is to put its keys on the wire;
## where they take it comes back in the pose packet.
func _physics_process(delta: float) -> void:
	if session == null:
		# No session means no authority but this one, so the truck walks its
		# own bodies. With a session, `MayoNet.run_lobby` does it instead.
		step_occupants({}, delta)
		return
	if not session.is_online() or session.is_server():
		return
	if _sends_lobby_input():
		session.send_lobby_input(_local_move(), _yaw, _local_jump(), _local_run())


func _unhandled_input(event: InputEvent) -> void:
	# The host buttons need a cursor and walking needs the mouse, so the truck
	# holds both and `Tab` moves between them. Walking is locked out while the
	# cursor is free, so a click on `시작하기` cannot also be a step sideways.
	if event.is_action_pressed("ui_focus_next"):
		_cursor_free = not _cursor_free
		_apply_mouse_mode()
		_refresh_hint()
		get_viewport().set_input_as_handled()
		return
	if input_locked or _cursor_free:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw = wrapf(_yaw - deg_to_rad(mouse_sensitivity) * motion.relative.x, -PI, PI)
		_pitch = clampf(_pitch - deg_to_rad(mouse_sensitivity) * motion.relative.y,
			deg_to_rad(-70.0), deg_to_rad(70.0))
		_apply_local_look()


## The pause menu and the options panel both want the cursor back, and neither
## wants the player to keep walking behind them.
func set_input_locked(locked: bool) -> void:
	input_locked = locked
	if locked:
		for peer_id in _occupants:
			var body: CharacterBody3D = _occupants[peer_id]
			body.velocity.x = 0.0
			body.velocity.z = 0.0
	else:
		# `AppRoot` recaptures the cursor for this flow on its way out of a
		# panel. Leaving `_cursor_free` set would hand the mouse back to looking
		# around while walking stayed locked out, with nothing on screen saying
		# why.
		_cursor_free = false
	_apply_mouse_mode()
	_refresh_hint()


# -- what MayoNet drives -------------------------------------------------------

## Every occupant in a stable order, so the pose packet's slots mean the same
## thing on the peer unpacking it as they did on the host filling it.
func occupant_ids() -> PackedInt32Array:
	var ids := PackedInt32Array(_occupants.keys())
	ids.sort()
	return ids


func occupant_pose(peer_id: int) -> Array:
	var body = _occupants.get(peer_id)
	if body == null:
		return [Vector3.ZERO, 0.0]
	return [body.position, float(_yaws.get(peer_id, 0.0))]


## Walk every body one tick. `client_input` is peer id -> [move, yaw] from the
## guests; this peer's own keys are read here rather than passed in, so it does
## not matter whether the truck's `_physics_process` or the session's runs first.
func step_occupants(client_input: Dictionary, delta: float) -> void:
	for peer_id in _occupants:
		var body: CharacterBody3D = _occupants[peer_id]
		if _pinned.has(peer_id):
			_hold_pinned(int(peer_id), body)
			continue
		var move := Vector2.ZERO
		var yaw: float = _yaws.get(peer_id, body.rotation.y)
		var jump := false
		var run := false
		if int(peer_id) == _local_id():
			move = _local_move()
			yaw = _yaw
			jump = _local_jump()
			run = _local_run()
		elif client_input.has(peer_id):
			# [move, yaw, jump, when it arrived, run]
			var packet: Array = client_input[peer_id]
			move = packet[0]
			yaw = packet[1]
			jump = packet.size() > 2 and bool(packet[2])
			run = packet.size() > 4 and bool(packet[4])
		_yaws[peer_id] = yaw
		_step_body(body, move, yaw, jump, delta, run)
		_update_walk_animation(int(peer_id),
			Vector2(body.velocity.x, body.velocity.z).length_squared() > 0.04)


## Holds an occupant at `at` (the body's centre) facing `yaw`, instead of
## walking it from its keys. Call again every tick to keep it there.
func pin_occupant(peer_id: int, at: Vector3, yaw: float) -> void:
	if _occupants.has(peer_id):
		_pinned[peer_id] = [at, yaw, PIN_TICKS]


func unpin_occupant(peer_id: int) -> void:
	_pinned.erase(peer_id)


func is_occupant_pinned(peer_id: int) -> bool:
	return _pinned.has(peer_id)


func _hold_pinned(peer_id: int, body: CharacterBody3D) -> void:
	var pin: Array = _pinned[peer_id]
	var at: Vector3 = pin[0]
	var travelled := Vector2(at.x - body.position.x, at.z - body.position.z)
	body.position = at
	body.velocity = Vector3.ZERO
	body.rotation.y = float(pin[1])
	_yaws[peer_id] = float(pin[1])
	_update_walk_animation(peer_id, travelled.length_squared() > 0.0001)
	pin[2] = int(pin[2]) - 1
	if int(pin[2]) <= 0:
		_pinned.erase(peer_id)


## A pose from the host. The local occupant takes the position -- the host is
## the authority on where everyone ended up, here as in the stage, and there is
## no prediction to reconcile -- but not the yaw: the mouse already turned the
## view, and taking the yaw back would drag it round by the round trip.
func apply_occupant_pose(peer_id: int, at: Vector3, yaw: float) -> void:
	var body = _occupants.get(peer_id)
	if body == null:
		return
	# A client simulates nobody, so its bodies carry no velocity to read a walk
	# cycle off. How far this pose moved since the last one is the only thing
	# here that knows whether that character is walking.
	var travelled := Vector2(at.x - body.position.x, at.z - body.position.z)
	body.position = at
	body.velocity = Vector3.ZERO
	if int(peer_id) == _local_id():
		body.rotation.y = _yaw
		_yaws[peer_id] = _yaw
	else:
		body.rotation.y = yaw
		_yaws[peer_id] = yaw
	_update_walk_animation(int(peer_id), travelled.length_squared() > 0.0001)


# -- internals -----------------------------------------------------------------

## Whether this peer's keys go to the host this tick. A space that is placing
## the local body some other way (the office's firing range) says no.
func _sends_lobby_input() -> bool:
	return true


func _local_id() -> int:
	return session.local_id() if session != null else 1


func _local_move() -> Vector2:
	if debug_input_override:
		return debug_move
	if input_locked or _cursor_free:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_backward")


func _local_jump() -> bool:
	if debug_input_override:
		return debug_jump
	if input_locked or _cursor_free:
		return false
	return Input.is_action_pressed("jump")


## Held to run, where the space allows it (`run_speed`). The stage registers
## the action for itself; a space reached straight from the title adds it here.
func _local_run() -> bool:
	if run_speed <= 0.0:
		return false
	if debug_input_override:
		return debug_run
	if input_locked or _cursor_free:
		return false
	if not InputMap.has_action("run"):
		InputMap.add_action("run")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_SHIFT
		InputMap.action_add_event("run", key)
	return Input.is_action_pressed("run")


## The stage registers this action for itself; opened on its own, or reached
## straight from the title, the truck is the first space that wants it.
func _ensure_jump_action() -> void:
	if InputMap.has_action("jump"):
		return
	InputMap.add_action("jump")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	InputMap.action_add_event("jump", key)


func _step_body(body: CharacterBody3D, move: Vector2, yaw: float, jump: bool, delta: float,
		run := false) -> void:
	body.rotation.y = yaw
	var forward := -Basis(Vector3.UP, yaw).z
	var right := Basis(Vector3.UP, yaw).x
	# Limited rather than normalised: `Input.get_vector` already shortens a
	# diagonal to a full stick and leaves a partial deflection partial, and
	# normalising would turn every nonzero input, however small, into a run.
	var wish := (right * move.x + forward * -move.y).limit_length(1.0)
	if body.is_on_floor():
		# Held, not pressed, as in the stage: the key down on a frame with the
		# feet on the floor is a jump, so a landing with it still held hops again.
		body.velocity.y = JUMP_SPEED if jump else 0.0
	else:
		body.velocity.y -= GRAVITY * delta
	# Running is for the floor, as in the stage: a jump keeps the speed it left with.
	var top := run_speed if run and run_speed > 0.0 and body.is_on_floor() else walk_speed
	if not body.is_on_floor():
		top = maxf(walk_speed, Vector2(body.velocity.x, body.velocity.z).length())
	body.velocity.x = move_toward(body.velocity.x, wish.x * top, ACCELERATION * delta)
	body.velocity.z = move_toward(body.velocity.z, wish.z * top, ACCELERATION * delta)
	body.move_and_slide()


## The walk clips are authored in place, so the body's own speed stays the
## source of truth -- the same arrangement the stage uses. With no idle clip in
## these files, standing still is the walk held at its first frame.
func _update_walk_animation(peer_id: int, walking: bool) -> void:
	var entry = _animators.get(peer_id)
	if entry == null:
		return
	var player: AnimationPlayer = entry[0]
	var clip: StringName = entry[1]
	if not is_instance_valid(player) or clip.is_empty():
		return
	if walking == bool(entry[2]):
		return
	entry[2] = walking
	if walking:
		player.play(clip)
	else:
		player.play(clip)
		player.seek(0.0, true)
		player.pause()


func _apply_local_look() -> void:
	var body = _occupants.get(_local_id())
	if body != null:
		body.rotation.y = _yaw
		_yaws[_local_id()] = _yaw
	if _camera_pivot != null:
		_camera_pivot.rotation.x = _pitch


func _apply_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE \
		if (input_locked or _cursor_free) else Input.MOUSE_MODE_CAPTURED


func _build_truck() -> void:
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("10130f")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("c4c8b2")
	settings.ambient_light_energy = 0.58
	environment.environment = settings
	add_child(environment)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, 3.0, 0.0)
	lamp.light_color = Color("ffe7af")
	lamp.light_energy = 5.0
	lamp.omni_range = 12.0
	add_child(lamp)
	# Every one of these is solid now. They were decoration while the players
	# were parked on their seats; the moment one can walk, an open tailgate is
	# a hole in a moving truck.
	_box("Floor", Vector3(0.0, -0.15, 0.0), Vector3(6.4, 0.3, 9.0), Color("30382e"))
	_box("Roof", Vector3(0.0, 4.1, 0.0), Vector3(6.4, 0.25, 9.0), Color("293126"))
	_box("LeftHull", Vector3(-3.1, 2.0, 0.0), Vector3(0.25, 4.0, 9.0), Color("394535"))
	_box("RightHull", Vector3(3.1, 2.0, 0.0), Vector3(0.25, 4.0, 9.0), Color("394535"))
	_box("CabWall", Vector3(0.0, 2.0, -4.4), Vector3(6.4, 4.0, 0.25), Color("252d23"))
	_box("TailGate", Vector3(0.0, 1.6, 4.4), Vector3(6.4, 3.2, 0.25), Color("465641"))
	_box("LeftBench", Vector3(-2.45, 0.55, 0.0), Vector3(1.0, 0.35, 7.2), Color("6c5941"))
	_box("RightBench", Vector3(2.45, 0.55, 0.0), Vector3(1.0, 0.35, 7.2), Color("6c5941"))


## Where the view sits before this peer has an occupant of its own -- a roster
## that has not arrived yet, or a session that has already emptied. Without it
## the truck renders from nowhere for those frames.
func _build_idle_camera() -> void:
	_idle_camera = Node3D.new()
	_idle_camera.name = "IdleView"
	_idle_camera.position = Vector3(0.0, 2.25, 3.4)
	add_child(_idle_camera)
	var camera := Camera3D.new()
	camera.current = true
	camera.fov = view_fov
	camera.near = 0.05
	_idle_camera.add_child(camera)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UI.theme()
	panel.position = Vector2(20.0, 20.0)
	panel.custom_minimum_size = Vector2(340.0, 0.0)
	layer.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	column.add_child(UI.eyebrow("출격 대기"))
	var title := Label.new()
	title.text = "수송 트럭"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	_stage_label = Label.new()
	column.add_child(_stage_label)
	_roster_label = Label.new()
	column.add_child(_roster_label)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)
	_start_button = Button.new()
	_start_button.text = "시작하기"
	UI.primary(_start_button)
	# Neither button takes keyboard focus. They are clicked with the cursor the
	# `Tab` toggle frees, and a focused Button swallows `Tab` as focus
	# navigation -- which is the key that frees the cursor in the first place,
	# so one click would strand the player with no way back to walking.
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.pressed.connect(func(): start_requested.emit())
	column.add_child(_start_button)
	var leave := Button.new()
	leave.text = "세션 나가기"
	leave.focus_mode = Control.FOCUS_NONE
	leave.pressed.connect(func(): leave_requested.emit())
	column.add_child(leave)
	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_color_override("font_color", UI.MUTED)
	column.add_child(_hint_label)
	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 24)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-8.0, -16.0)
	layer.add_child(cross)
	_refresh_hint()


func _restore_idle_camera() -> void:
	if _idle_camera == null or _idle_camera.get_child_count() == 0:
		return
	var camera := _idle_camera.get_child(0) as Camera3D
	if camera != null:
		camera.current = true


func _refresh_hint() -> void:
	if _hint_label == null:
		return
	_hint_label.text = "WASD 이동 · Space 점프 · 마우스 시점 · Tab 커서 전환 (버튼 조작)" \
		if not _cursor_free else "커서 사용 중 · Tab 으로 다시 걷기"


func _refresh_roster() -> void:
	if session == null:
		return
	var assignments := session.seat_assignments()
	_sync_occupants(assignments)
	_refresh_panel(assignments)


## Where seat `seat` stands and which way it faces: {"position", "yaw"}.
func _seat_pose(seat: int) -> Dictionary:
	return SEATS[seat % SEATS.size()]


## Bodies in step with the roster: one for everybody seated, none for anybody
## who has left, each wearing what its player picked.
func _sync_occupants(assignments: Dictionary) -> void:
	for peer_id in _occupants.keys():
		if not assignments.has(peer_id):
			if int(peer_id) == _local_id():
				_camera_pivot = null
				_restore_idle_camera()
			_occupants[peer_id].queue_free()
			_occupants.erase(peer_id)
			_animators.erase(peer_id)
			_yaws.erase(peer_id)
			_worn.erase(peer_id)
			_pinned.erase(peer_id)
	for peer_id in assignments:
		var seat := int(assignments[peer_id])
		if not _occupants.has(peer_id):
			_spawn_occupant(int(peer_id), seat)
		elif int(_worn.get(peer_id, -1)) != _character_for(int(peer_id), seat):
			# They picked after this body was built -- a guest still at the
			# character select is already on the roster, in the look its seat
			# gave it. Same body, same place, new character.
			_dress_occupant(int(peer_id), _occupants[peer_id], _character_for(int(peer_id), seat))


func _refresh_panel(assignments: Dictionary) -> void:
	if _roster_label == null:
		return
	var lines: Array[String] = []
	var ids: Array = assignments.keys()
	ids.sort_custom(func(a, b): return int(assignments[a]) < int(assignments[b]))
	for peer_id in ids:
		lines.push_back("좌석 %d · 플레이어 %d%s" % [int(assignments[peer_id]) + 1, peer_id,
			" (방장)" if int(peer_id) == 1 else ""])
	_roster_label.text = "참가자 %d / 4\n%s" % [assignments.size(), "\n".join(lines)]
	_stage_label.text = "선택: %s" % StageRegistry.display_name(session.selected_stage)
	var host := session.is_server()
	_status_label.text = "%s\n%s" % [session.connection_summary(), session.status()] \
		if host and session.is_online() else session.status()
	_start_button.visible = host
	_start_button.disabled = not host or not session.all_lobby_ready()
	_start_button.tooltip_text = "모든 참가자의 로비 초기화를 기다리는 중" \
		if _start_button.disabled else "1~4인으로 시작"


## Who this occupant is drawn as: the character they picked on the way in, which
## the session carries, or the one their seat decides when there is no session
## to ask (the truck opened on its own).
func _character_for(peer_id: int, seat: int) -> int:
	if session != null:
		return posmod(session.character_of(peer_id), CHARACTER_SCENES.size())
	return seat % CHARACTER_SCENES.size()


func _spawn_occupant(peer_id: int, seat: int) -> void:
	var body := CharacterBody3D.new()
	body.name = "Occupant_%d" % peer_id
	var pose := _seat_pose(seat)
	var spawn: Vector3 = pose["position"]
	body.position = Vector3(spawn.x, OCCUPANT_HEIGHT * 0.5, spawn.z)
	body.rotation.y = pose["yaw"]
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = OCCUPANT_RADIUS
	capsule.height = OCCUPANT_HEIGHT
	collision.shape = capsule
	body.add_child(collision)
	add_child(body)
	_dress_occupant(peer_id, body, _character_for(peer_id, seat))
	_occupants[peer_id] = body
	_yaws[peer_id] = float(pose["yaw"])
	if peer_id == _local_id():
		_adopt_local(body, seat)
	else:
		var tag := Label3D.new()
		tag.text = "P%d" % peer_id
		tag.font_size = 54
		tag.pixel_size = 0.008
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0.0, OCCUPANT_HEIGHT * 0.5 + 0.45, 0.0)
		body.add_child(tag)


## Puts character `index` on a body, replacing whatever it was wearing.
func _dress_occupant(peer_id: int, body: CharacterBody3D, index: int) -> void:
	var old := body.get_node_or_null("Character")
	if old != null:
		body.remove_child(old)
		old.queue_free()
	_animators.erase(peer_id)
	var visual := CHARACTER_SCENES[index].instantiate() as Node3D
	visual.name = "Character"
	visual.scale = Vector3.ONE * (OCCUPANT_HEIGHT / CHARACTER_HEIGHTS[index]
		* float(CHARACTER_SIZE_MULTIPLIERS[index]))
	visual.position = Vector3(0.0, -OCCUPANT_HEIGHT * 0.5, 0.0)
	# The GLBs face +Z; the body walks and looks along -Z. Same half-turn the
	# stage gives them in `_build_player_visual`.
	visual.rotation.y = PI
	# Hidden on the screen of the player wearing it, exactly as the stage hides
	# it in first person: the camera sits at eye height inside this mesh, and
	# an unhidden one is the inside of a head filling the view. Every other
	# peer is looking at a remote occupant and sees it.
	visual.visible = peer_id != _local_id()
	body.add_child(visual)
	# 캐릭터마다 고른 꾸미기(`Cosmetics`): 모자와 소스통 색.
	Cosmetics.dress(visual, _outfit(index))
	_bind_animator(peer_id, visual, index)
	_worn[peer_id] = index


func _outfit(index: int) -> Dictionary:
	return Cosmetics.outfit_of(session.team, index) if session != null else {}


## 팀 진행의 꾸미기가 바뀌었다: 모두를 지금 고른 대로 다시 입힌다.
func refresh_outfits() -> void:
	for peer_id in _occupants:
		var body := _occupants[peer_id] as Node3D
		if body == null or not _worn.has(peer_id):
			continue
		var visual := body.get_node_or_null("Character") as Node3D
		if visual != null:
			Cosmetics.dress(visual, _outfit(int(_worn[peer_id])))


func _bind_animator(peer_id: int, visual: Node3D, index: int) -> void:
	var players := visual.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player := players[0] as AnimationPlayer
	var suffix: String = CHARACTER_WALKS[index]
	var clip := StringName()
	for candidate in player.get_animation_list():
		# By suffix, as the stage finds them. Two of the files prefix their clips
		# with the character's name (`Character_2_Walk_WeaponHold`), and an exact
		# match left those two standing in their bind pose with their arms out.
		if String(candidate).ends_with(suffix):
			clip = StringName(candidate)
			break
	if clip.is_empty():
		return
	player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play(clip)
	player.seek(0.0, true)
	player.pause()
	# [the player, the clip, whether it is currently running]
	_animators[peer_id] = [player, clip, false]


## This peer's own body carries the camera, so the view walks with it.
func _adopt_local(body: CharacterBody3D, seat: int) -> void:
	_yaw = float(_seat_pose(seat)["yaw"])
	_pitch = 0.0
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "ViewPivot"
	_camera_pivot.position = Vector3(0.0, EYE_ABOVE_CENTRE, 0.0)
	body.add_child(_camera_pivot)
	var camera := Camera3D.new()
	camera.current = true
	camera.fov = view_fov
	camera.near = 0.05
	_camera_pivot.add_child(camera)
	_apply_local_look()


func _on_status(message: String) -> void:
	if _status_label != null:
		_status_label.text = "%s\n%s" % [session.connection_summary(), message] \
			if session != null and session.is_server() and session.is_online() else message


func _box(node_name: String, at: Vector3, size: Vector3, color: Color) -> void:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = at
	add_child(holder)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh.material_override = material
	holder.add_child(mesh)
	var solid := StaticBody3D.new()
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	shape_node.shape = shape
	solid.add_child(shape_node)
	holder.add_child(solid)
