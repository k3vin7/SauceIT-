class_name TomatinaRubbleGate
extends Node3D

## Stage 2, first leg: the road into the water yard is buried under a collapsed
## heap (`TomatinaMap.rubble_gate_box`). Sauce does nothing to it; a brute's
## charge does. Walk up to it and two brutes come up the street behind the
## party. Stand with the heap at your back, step aside when one winds up, and
## it ploughs into the stone instead of you. Three charges and the road is open.
##
## A brute that dies before the heap is down is not the end of it: whenever none
## of them is left standing and the heap still is, another one comes.
##
## **The authority decides** (who came near, when a brute appears, when one is
## needed again). Each step is a combat cue, reliable like every cue, so every
## peer says the same lines in the same order. The hits themselves are the
## charge prop's (`TomatinaChargeProp.show_crack`, `MayoPrototype.crack_tomatina_prop`).

const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")
const GROWL := preload("res://assets/audio/tomatina_intro/tomato_growl.wav")
const CRACK_SOUND := preload("res://assets/audio/tomatina/rubble_crack.wav")
const COLLAPSE_SOUND := preload("res://assets/audio/tomatina/rubble_collapse.wav")

enum State { WAITING, ACTIVE, DONE }

const NOTICE_CUE := 32
const CRACK_CUE := 33
const REINFORCE_CUE := 34
const DONE_CUE := 35
const BRUTES := 2
## Seconds after the notice that each of the `BRUTES` appears.
const ARRIVALS := [0.6, 1.5]
## Seconds between the last of them going down and the next one coming.
const REINFORCE_DELAY := 3.5
## How near the heap, on the approach side, somebody has to come to set it off.
const NOTICE_RANGE := 14.0
## Where along the first leg the brutes come from: behind the party, round the
## bend. Tried from the far end of the band back towards the heap.
const ARRIVAL_BAND := [0.66, 0.48]
const ARRIVAL_STEP := 0.02
const ARRIVAL_ACROSS := [0.0, -1.3, 1.3]
## No brute appears closer than this to anybody.
const ARRIVAL_CLEARANCE := 8.0
const LINE_SECONDS := 7.0
const META := &"rubble_gate"
const LINES := {
	NOTICE_CUE: ["길이 잔해로 꽉 막혔군! …이런, 뒤에서 덩치 큰 토마토가 오네. 잔해를 등지고 섰다가 돌진하면 옆으로 피하게. 놈이 잔해를 대신 들이받을 걸세!", DoctorDialogue.VoiceCue.STARTLED],
	REINFORCE_CUE: ["또 한 마리 오는군! 이번엔 잔해 앞으로 유인하게!", DoctorDialogue.VoiceCue.URGENT],
	DONE_CUE: ["뚫렸군! 어서 급수 마당으로 들어가게!", DoctorDialogue.VoiceCue.CHUCKLE],
}
const CRACK_LINES := {
	2: ["금이 갔군! 두 번만 더!", DoctorDialogue.VoiceCue.AFFIRM],
	1: ["거의 다 됐네! 한 번만 더!", DoctorDialogue.VoiceCue.AFFIRM],
}

var world
## The heap's charge prop, or null where this map has no heap (the node-edited
## map, the practice range): then nothing here does anything.
var prop: Node3D
var state := State.WAITING
var _arrivals: Array[float] = []
var _brutes: Array[int] = []
var _reinforce_left := -1.0
var _target_sign: Label3D
var _notice_played := false
var _done_played := false
var _radio: Panel
var _radio_left := 0.0
## The heap's middle, and the way the road comes in to it (from the heap
## towards the party).
var _centre := Vector3.ZERO
var _approach := Vector3.LEFT


func build() -> void:
	prop = null
	for candidate in world._charge_props:
		if TomatinaMap.is_rubble_gate(candidate.box):
			prop = candidate
			break
	if prop == null:
		return
	_centre = prop.box["position"]
	_target_sign = Label3D.new()
	_target_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_target_sign.font_size = 42
	_target_sign.outline_size = 12
	_target_sign.pixel_size = 0.008
	_target_sign.modulate = Color("ffd188")
	_target_sign.visibility_range_end = 27.0
	prop.add_child(_target_sign)
	_target_sign.position = Vector3(-1.65, 1.95, 0)
	_target_sign.hide()
	var pose := TomatinaMap._route_pose(0, _fraction_at(_centre))
	var tangent: Vector2 = pose[1]
	_approach = Vector3(-tangent.x, 0.0, -tangent.y).normalized()


func reset() -> void:
	state = State.WAITING
	_notice_played = false
	_done_played = false
	_arrivals.clear()
	_brutes.clear()
	_reinforce_left = -1.0
	_radio_left = 0.0
	if is_instance_valid(_target_sign):
		_target_sign.hide()
	if is_instance_valid(_radio):
		_radio.hide()


func is_active() -> bool:
	return prop != null and state == State.ACTIVE


## How many of the heap's charges have landed.
func hits_taken() -> int:
	if prop == null:
		return 0
	return int(prop.box.get("hits", 1)) - (0 if prop.broken else int(prop.hits_left))


func hits_needed() -> int:
	return 0 if prop == null else int(prop.box.get("hits", 1))


## While the heap stands, nothing is summoned past it: a grunt there could not
## reach anybody. `along` is metres down the street (`TomatinaSpawner.along_street`).
func blocks_along(along: float, gate_along: float) -> bool:
	return prop != null and not prop.broken and along >= gate_along


## The mission card, while the party is at it.
func objective_text() -> String:
	return "브루트를 유인해 잔해 뚫기 %d/%d" % [hits_taken(), hits_needed()]


## One physics step, on the authority.
func advance(delta: float) -> void:
	if prop == null or state == State.DONE:
		return
	if not world._stage_input_enabled or world.is_cinematic_active():
		return
	if prop.broken:
		_send(DONE_CUE, 0.0)
		return
	var players: Array = []
	for shooter in world._shooters.values():
		if shooter.player.state != MayoPlayer.State.DEAD:
			players.push_back(shooter.player)
	if state == State.WAITING:
		for player: MayoPlayer in players:
			var offset: Vector3 = player.global_position - _centre
			offset.y = 0.0
			if offset.length_squared() < NOTICE_RANGE * NOTICE_RANGE and offset.dot(_approach) > 0.0:
				_send(NOTICE_CUE, 0.0)
				for wait: float in ARRIVALS:
					_arrivals.push_back(wait)
				break
		return
	for offset in range(_arrivals.size() - 1, -1, -1):
		_arrivals[offset] -= delta
		if _arrivals[offset] <= 0.0:
			_arrivals.remove_at(offset)
			_bring_brute(players)
	if not _arrivals.is_empty():
		return
	var standing := false
	for index in _brutes:
		var enemy: MayoEnemy = world._enemies[index]
		if is_instance_valid(enemy) and enemy.is_alive() and not enemy.vanished:
			standing = true
			break
	if standing:
		_reinforce_left = -1.0
		return
	if _reinforce_left < 0.0:
		_reinforce_left = REINFORCE_DELAY
		return
	_reinforce_left -= delta
	if _reinforce_left <= 0.0:
		_reinforce_left = -1.0
		if _bring_brute(players):
			_send(REINFORCE_CUE, 0.0)


## The authority's side of a charge that landed and left the heap standing.
func finish_break() -> void:
	if prop.broken and state != State.DONE:
		_send(DONE_CUE, 0.0)


func cracked(left: int) -> void:
	_send(CRACK_CUE, float(left))


func _bring_brute(players: Array) -> bool:
	var at := _arrival_spot(players)
	if at == Vector3.INF:
		return false
	var index: int = world.tutorial_spawn_enemy(MayoTutorial.KIND_TOMATO_BRUTE, at)
	if index < 0:
		return false
	var enemy: MayoEnemy = world._enemies[index]
	enemy.set_meta(META, true)
	# The first leg's party is who it comes for. Untagged, a body counts as the
	# plaza's (`_advance_enemies` defaults to leg 3) and stands waiting there.
	enemy.set_meta("encounter", 0)
	_brutes.push_back(index)
	# A brute left behind by a party that ran on is taken away like any street
	# summons, so it never holds up the plaza's count.
	if is_instance_valid(world._spawner):
		world._spawner.adopt(index)
	return true


func _arrival_spot(players: Array) -> Vector3:
	var floor := TomatinaMap.floor_cells()
	var nav: StreetNav = world._nav
	var fraction: float = ARRIVAL_BAND[0]
	while fraction >= float(ARRIVAL_BAND[1]) - 0.001:
		var pose := TomatinaMap._route_pose(0, fraction)
		var middle: Vector2 = pose[0]
		var tangent: Vector2 = pose[1]
		var side := tangent.orthogonal()
		for across: float in ARRIVAL_ACROSS:
			var cell := middle + side * across
			var at := TomatinaMap.at_cell(cell)
			var lattice := StreetMap.cell_at(at)
			if not floor.has(lattice) or int(floor[lattice]) != 0 or not nav.is_walkable(lattice):
				continue
			if _crowded(at, players):
				continue
			return at
		fraction -= ARRIVAL_STEP
	return Vector3.INF


func _crowded(at: Vector3, players: Array) -> bool:
	for player: MayoPlayer in players:
		if player.global_position.distance_squared_to(at) < ARRIVAL_CLEARANCE * ARRIVAL_CLEARANCE:
			return true
	for index in _brutes:
		var enemy: MayoEnemy = world._enemies[index]
		if is_instance_valid(enemy) and enemy.is_alive() and enemy.global_position.distance_squared_to(at) < 9.0:
			return true
	return false


func _fraction_at(at: Vector3) -> float:
	var best := 0.0
	var best_gap := INF
	for step in 101:
		var fraction := float(step) / 100.0
		var cell: Vector2 = TomatinaMap._route_pose(0, fraction)[0]
		var gap := TomatinaMap.at_cell(cell).distance_squared_to(at)
		if gap < best_gap:
			best_gap = gap
			best = fraction
	return best


func _send(cue: int, value: float) -> void:
	world.show_combat_warning(_centre, Vector3.ZERO, value, cue)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(_centre, Vector3.ZERO, value, cue)


## Every peer's side of a step, the authority's included.
func receive(cue: int, value: float) -> void:
	if prop == null:
		return
	match cue:
		NOTICE_CUE:
			if _notice_played or state == State.DONE or hits_taken() > 0:
				return
			_notice_played = true
			state = State.ACTIVE
			_say(LINES[cue])
			world._play_combat_warning(TomatinaMap.at_cell(TomatinaMap._route_pose(0, ARRIVAL_BAND[0])[0]),
				150.0, 1.0, GROWL, 4.0)
		CRACK_CUE:
			var left := int(value)
			prop.show_crack(left, -_approach, true)
			world._play_combat_warning(_centre, 220.0 * world._feel_rng.randf_range(0.95, 1.05), 0.6, CRACK_SOUND, 2.0)
			if CRACK_LINES.has(left):
				_say(CRACK_LINES[left])
		REINFORCE_CUE:
			if state == State.ACTIVE:
				_say(LINES[cue])
		DONE_CUE:
			if _done_played:
				return
			_done_played = true
			_open_passage(true)
			world._play_combat_warning(_centre, 220.0, 0.8, COLLAPSE_SOUND, 4.0)
			_say(LINES[cue])
	world._update_stage_objective()


# This gate has no drops. The last hit is sufficient to restore both physics
# and navigation even if the generic prop event arrives on another channel.
func _open_passage(animated: bool) -> void:
	if not prop.broken:
		world.apply_tomatina_prop_break(prop.index, -_approach, PackedVector3Array(), 0, animated)
	state = State.DONE


## A late joiner, or a resync: where things stand, without the lines.
func restore(active: bool, taken: int) -> void:
	if prop == null:
		return
	var live_event := _notice_played and state == State.ACTIVE
	if active and state == State.WAITING:
		state = State.ACTIVE
	if taken >= hits_needed():
		_open_passage(live_event)
	elif taken > 0 and not prop.broken:
		if taken > hits_taken():
			prop.show_crack(hits_needed() - taken, -_approach, live_event)
	if prop.broken:
		state = State.DONE


# --- what is seen and heard -----------------------------------------------------

func _say(line: Array) -> void:
	if not is_instance_valid(world._hud_layer):
		return
	if not is_instance_valid(_radio):
		_radio = DoctorDialogue.new()
		_radio.name = "RubbleDoctorMessage"
		world._hud_layer.add_child(_radio)
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = _radio.get_viewport_rect()
	_radio.set_dialogue(line[0], minf(560.0, frame.size.x - 40.0))
	_place_radio()
	_radio.reveal_dialogue()
	if not world.muted:
		_radio.play_voice(line[1])
	_radio_left = LINE_SECONDS


## On the left under the mission card, where the van rescue's lines also sit.
func _place_radio() -> void:
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = _radio.get_viewport_rect()
	_radio.position = Vector2(frame.end.x - _radio.size.x - 24, frame.position.y + 86.0)


func _process(delta: float) -> void:
	if is_instance_valid(_target_sign):
		_target_sign.visible = is_active() and not world.is_cinematic_active()
		if _target_sign.visible:
			var line := "돌진 유도   %d / %d" % [hits_taken(), hits_needed()]
			if _target_sign.text != line:
				_target_sign.text = line
	if is_instance_valid(_radio) and _radio.visible:
		_radio_left -= delta
		if _radio_left <= 0.0 or world.is_cinematic_active():
			_radio.hide()
		else:
			_place_radio()
