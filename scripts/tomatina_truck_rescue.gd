class_name TomatinaTruckRescue
extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")

## Stage 2's stranded vans. Some of the vans parked along the street have a
## festival-goer shut inside and a ring of grunts around them: the horn goes,
## somebody inside is screaming, the hazard lights blink. Clear the ring, open
## the door with the interact key, and they get out and run for the refuge the
## party last passed.
##
## They are all on one leg of the street, the third: two stranded vans, the
## two brute trucks, and two more vans. A brute truck goes off when the party walks past it, as it always
## did; somebody who walks up and tries its door instead gets the brute at
## arm's length (`TRAP_CUE` is only the doctor saying so).
##
## Optional: nothing waits on it and nothing is given for it. The mission card
## counts the people got out.
##
## **Each step is a combat cue from the authority** (reliable, like
## every cue), so every peer moves a van through the same states in the same
## order: noticed, cleared, opened. The grunts of a ring are ordinary placed
## bodies, built with the roster on every peer. The person is drawn by each
## peer for itself, along the leg's own route line -- the same line everywhere.

enum State { SIEGED, CLEARED, RESCUED }

const DoctorDialogue := preload("res://scripts/doctor_dialogue.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const HUMAN_CAST := preload("res://scripts/tomatina_human_cast.gd")
const HUMANS := preload("res://scripts/human_models.gd")
const SCREAM := preload("res://assets/audio/tomatina/trapped_cry.wav")
const RELIEF_BREATH := preload("res://assets/audio/tomatina_intro/panic_breath.wav")
const HORN := preload("res://assets/audio/tomatina/truck_horn.wav")
## The tomato spatter they come out wearing, as the refuges' people wear it.
const STAIN := preload("res://scripts/tomatina_survivor_stains.gdshader")
## The stain box that goes with a person once they are out: across, front to
## back, and head to foot. Its top face is their front; the stain is drawn on
## the back as well, since the back is what is seen as they run.
const SAUCE_BOX := Vector3(2.1, 1.65, 3.35)
const SAUCE_BOX_CENTRE := Vector3(0.0, 1.36, 0.0)
const PARKED := Vector3(0.0, -80.0, 0.0)
## Where each rescued person ends up in the refuge, in cells from its middle.
const REFUGE_SPOTS := [Vector2(-1.15, 0.9), Vector2(1.15, 0.9), Vector2(-1.15, -0.9), Vector2(1.15, -0.9)]

const NOTICE_CUE := 28
const CLEARED_CUE := 29
const OPEN_CUE := 30
const TRAP_CUE := 31
## Which vans: the parked van nearest each of these, a leg and how far along it.
## All on the third leg, the one between two refuges that is given over to
## trucks: the brute trucks stand between the second van and the third.
const SITES := [[2, 0.32], [2, 0.42], [2, 0.65], [2, 0.77]]
const RING_GRUNTS := 8
const RING_SIZES := [6, 7, 8, RING_GRUNTS]
const CRAWLER_VAN := 2
## From its middle to the end of its head, and a little over.
const CRAWLER_ROOM := 2.6
const SPAWN_RELIEF_RADIUS := 24.0
const SPAWN_RELIEF_SECONDS := 10.0
const RING_META := &"truck_siege"
## How near a player has to come for the doctor to point the van out, and how
## near the door has to be to open it.
const NOTICE_RANGE := 30.0
const NOTICE_INTERVAL := 4.0
const OPEN_RANGE := 4.6
const SIEGE_RADIUS := 22.0
const RUN_SPEED := 6.2
const HORN_EVERY := 2.6
const SCREAM_EVERY := 5.5
const HEARD_WITHIN := 48.0
const LINE_SECONDS := 7.0
const LINES := {
	NOTICE_CUE: ["저 승합차 안에 사람이 갇혔네! 둘러싼 토마토부터 처치하게!", DoctorDialogue.VoiceCue.STARTLED],
	CLEARED_CUE: ["좋아, 다 치웠군! 승합차 문을 열어서 꺼내 주게.", DoctorDialogue.VoiceCue.AFFIRM],
	OPEN_CUE: ["구조 완료! 지나온 피난처로 대피시켰네. 잘했어!", DoctorDialogue.VoiceCue.CHUCKLE],
	TRAP_CUE: ["아니, 그 트럭엔 사람이 없네! 피하게!", DoctorDialogue.VoiceCue.SCOLD],
}

var world
## One per van: "at" its middle, "door" where the person steps out, "leg",
## "state", "noticed", "ring" the indices of its grunts, and what is drawn.
var vans: Array[Dictionary] = []

var _radio: Panel
var _radio_left := 0.0
var _clock := 0.0
var _next_notice_at := 0.0


## The vans this stage strands, and the leg each stands on. Static and seedless:
## the same answer on every peer.
static func sites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken := {}
	var parked := TomatinaMap.parked_trucks()
	for site: Array in SITES:
		var leg: int = site[0]
		var want := TomatinaMap.at_cell(TomatinaMap._route_pose(leg, float(site[1]))[0])
		var best := -1
		var best_gap := INF
		for index in parked.size():
			var box: Dictionary = parked[index]
			if box["name"] != "ParkedVan" or taken.has(index):
				continue
			var middle: Vector3 = box["position"]
			if TomatinaMap.encounter_at(StreetMap.cell_at(middle)) != leg:
				continue
			var gap := Vector2(middle.x - want.x, middle.z - want.z).length_squared()
			if gap < best_gap:
				best_gap = gap
				best = index
		if best >= 0:
			taken[best] = true
			out.push_back({"box": parked[best], "leg": leg})
	return out


## Where a van's ring stands: around its nose and sides, on the street, clear
## of every other prop.
static func ring_spots(box: Dictionary, count: int) -> Array[Vector3]:
	var middle: Vector3 = box["position"]
	var size: Vector3 = box["size"]
	var nose := Vector3(box.get("facing", Vector3.BACK))
	nose.y = 0.0
	nose = nose.normalized()
	var floor := TomatinaMap.floor_cells()
	var props: Array[Dictionary] = TomatinaMap.debris_boxes() + TomatinaMap.parked_trucks()
	var open: Array[Vector3] = []
	for step in 21:
		var turn := deg_to_rad(lerpf(-110.0, 110.0, float(step) / 20.0))
		var out := nose.rotated(Vector3.UP, turn)
		# The edge of the box in this direction, and a body's width beyond it.
		var reach := 1.0 / maxf(absf(out.x) / (size.x * 0.5), absf(out.z) / (size.z * 0.5))
		for extra: float in [1.25, 2.6]:
			var spot := middle + out * (reach + extra)
			if not floor.has(StreetMap.cell_at(spot)) or int(floor[StreetMap.cell_at(spot)]) < 0:
				continue
			var clear := true
			for other in props:
				var at: Vector3 = other["position"]
				var extent: Vector3 = other["size"]
				if other.get("jumpable", false) or at.distance_squared_to(middle) < 0.01:
					continue
				if absf(spot.x - at.x) < extent.x * 0.5 + 0.7 and absf(spot.z - at.z) < extent.z * 0.5 + 0.7:
					clear = false
					break
			if clear:
				spot.y = TomatinaMap.ground_height(spot)
				open.push_back(spot)
	var picked: Array[Vector3] = []
	count = mini(count, open.size())
	for index in count:
		picked.push_back(open[int((float(index) + 0.5) * open.size() / count)])
	return picked


## A crawler is five metres long, so a grunt's place in the ring put it through
## the van and the wall behind, and the solver pushed it out under the street.
## The nearest place to the van with room for it to turn right round, off the
## rest of the ring; INF if there is none.
static func crawler_spot(box: Dictionary, ring: Array[Vector3]) -> Vector3:
	var middle: Vector3 = box["position"]
	var size: Vector3 = box["size"]
	var nose := Vector3(box.get("facing", Vector3.BACK))
	nose.y = 0.0
	nose = nose.normalized()
	var floor := TomatinaMap.floor_cells()
	var solids: Array[Dictionary] = TomatinaMap.debris_boxes() + TomatinaMap.parked_trucks() + TomatinaMap.boundary_boxes()
	for extra: float in [2.8, 3.4, 4.0, 4.6, 5.2, 5.8]:
		for step in 21:
			# Straight ahead of the van first, then further and further round it.
			var out := nose.rotated(Vector3.UP, deg_to_rad(11.0 * ceilf(step * 0.5) * (1.0 if step % 2 else -1.0)))
			var reach := 1.0 / maxf(absf(out.x) / (size.x * 0.5), absf(out.z) / (size.z * 0.5))
			var spot := middle + out * (reach + extra)
			if int(floor.get(StreetMap.cell_at(spot), -1)) < 0:
				continue
			if ring.any(func(other: Vector3): return Vector2(other.x - spot.x, other.z - spot.z).length() < CRAWLER_ROOM + 0.8):
				continue
			if solids.any(func(other: Dictionary):
				var past: Vector3 = (spot - (other["position"] as Vector3)).abs() - (other["size"] as Vector3) * 0.5
				return Vector2(maxf(past.x, 0.0), maxf(past.z, 0.0)).length() < CRAWLER_ROOM):
				continue
			spot.y = TomatinaMap.ground_height(spot)
			return spot
	return Vector3.INF


## With the roster, on every peer: the vans, their rings, and what is drawn.
func build() -> void:
	vans.clear()
	for site in sites():
		var box: Dictionary = site["box"]
		var middle: Vector3 = box["position"]
		var size: Vector3 = box["size"]
		var nose := Vector3(box.get("facing", Vector3.BACK))
		nose.y = 0.0
		nose = nose.normalized()
		var reach := 1.0 / maxf(absf(nose.x) / (size.x * 0.5), absf(nose.z) / (size.z * 0.5))
		var door := middle + nose * (reach + 1.0)
		door.y = TomatinaMap.ground_height(door)
		var ring: Array[int] = []
		var number := vans.size()
		var spots := ring_spots(box, RING_SIZES[number])
		if number == CRAWLER_VAN and not spots.is_empty():
			var room := crawler_spot(box, spots.slice(1))
			if room != Vector3.INF:
				spots[0] = room
		for spot_index in spots.size():
			var spot := spots[spot_index]
			var kind := MayoTutorial.KIND_CAPRESE_CRAWLER if number == CRAWLER_VAN and spot_index == 0 \
				else MayoTutorial.KIND_TOMATO_GRUNT
			var index: int = world._add_tomatina_enemy(kind, spot)
			if index < 0:
				continue
			var enemy: MayoEnemy = world._enemies[index]
			enemy.set_meta("encounter", int(site["leg"]))
			enemy.set_meta(RING_META, vans.size())
			enemy.facing_yaw = atan2(-(middle.x - spot.x), -(middle.z - spot.z))
			enemy.rotation.y = enemy.facing_yaw
			ring.push_back(index)
		var van := {"at": middle, "door": door, "nose": nose, "leg": int(site["leg"]),
			"state": State.SIEGED, "noticed": false, "ring": ring, "lamps": [] as Array[MeshInstance3D],
			"person": null, "path": PackedVector3Array(), "walked": 0.0,
			"horn_left": 0.6 + 0.7 * number, "scream_left": 2.0 + 0.9 * number, "relief_until": 0.0}
		_build_lamps(van, size)
		# What sauce lands on once the person is out: a stain box like any
		# other, built now with the roster so its wall index is the same on
		# every peer, and kept under the floor until there is somebody to wear it.
		var stain := TomatinaVictimCorpse.new()
		stain.name = "RescuedSauce%d" % vans.size()
		stain.size = SAUCE_BOX
		stain.paint_only = true
		stain.lazy_paint = true
		stain.visible_surface = false
		stain.cell_size = world.grid_cell_size
		stain.brush_radius = world.contamination_brush_radius
		stain.collision_layer = world.CORPSE_LAYER
		stain.collision_mask = 0
		add_child(stain)
		stain.global_position = middle + PARKED
		world._walls.push_back(stain)
		van["stain"] = stain
		var voice := AudioStreamPlayer3D.new()
		voice.bus = "SFX"
		voice.max_distance = HEARD_WITHIN
		voice.unit_size = 9.0
		add_child(voice)
		voice.global_position = middle
		van["voice"] = voice
		vans.push_back(van)


func _build_lamps(van: Dictionary, size: Vector3) -> void:
	var nose: Vector3 = van["nose"]
	# All three van models share a cab roof 2.78 m high at the street's
	# 3 m vehicle width. Follow the same wheel contacts as the parked art.
	var scale := (size.x if absf(nose.z) > 0.5 else size.z) / 3.0
	var cab := TomatinaMap.vehicle_support(van["at"], nose, 1.26 * scale, 1.80 * scale)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.26, 0.2, 0.26)
	for side: float in [-1.0, 1.0]:
		var light := MeshInstance3D.new()
		light.name = "HazardLamp"
		light.mesh = lamp
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color("ffb02e")
		glow.emission_enabled = true
		glow.emission = Color("ff9a1f")
		glow.emission_energy_multiplier = 2.4
		light.material_override = glow
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(light)
		var mount := Vector3(side * 0.82, 2.78, 1.62) * scale
		mount.y += lamp.size.y * 0.5 - 0.01
		light.global_transform = Transform3D(cab.basis, cab * mount)
		# A fixed lens remains on the van even when its bulb is off.
		world._add_mesh_paint(light)
		(van["lamps"] as Array[MeshInstance3D]).push_back(light)


func reset() -> void:
	for van in vans:
		van["state"] = State.SIEGED
		van["noticed"] = false
		van["relief_until"] = 0.0
		if is_instance_valid(van["person"]):
			(van["person"] as Node3D).queue_free()
		van["person"] = null
		var stain := van["stain"] as TomatinaVictimCorpse
		if is_instance_valid(stain):
			stain.global_position = (van["at"] as Vector3) + PARKED
			stain.restore_cells(stain.TOP_FACE, PackedByteArray())
	_radio_left = 0.0
	_next_notice_at = 0.0
	if is_instance_valid(_radio):
		_radio.hide()


func rescued_count() -> int:
	var done := 0
	for van in vans:
		if int(van["state"]) == State.RESCUED:
			done += 1
	return done


## " · 구조 1/3" for the mission card, or nothing where no van is stranded.
func objective_suffix() -> String:
	if vans.is_empty():
		return ""
	var line := L10n.t("\n주민 구조 %d/%d") % [rescued_count(), vans.size()]
	if rescued_count() == vans.size():
		return line + L10n.t(" · 전원 대피")
	if world._local == null:
		return line
	for van in vans:
		if van.state == State.RESCUED or world._local.player.global_position.distance_to(van.at) > NOTICE_RANGE:
			continue
		var left := 0
		for index: int in van.ring:
			var enemy: MayoEnemy = world._enemies[index]
			if enemy.is_alive() and enemy.global_position.distance_to(van.at) < SIEGE_RADIUS:
				left += 1
		return line + (L10n.t(" · 차량 주변 %d마리") % left if left else L10n.t(" · 승합차 문 열기"))
	return line


func has_spawn_relief(at: Vector3) -> bool:
	for van in vans:
		if _clock < float(van["relief_until"]) \
				and at.distance_squared_to(van["at"]) < SPAWN_RELIEF_RADIUS * SPAWN_RELIEF_RADIUS:
			return true
	return false


## Which van this player could open now, or -1: its ring gone, nobody out yet,
## and the door within reach.
func van_in_reach(player: MayoPlayer) -> int:
	for number in vans.size():
		var van := vans[number]
		if int(van["state"]) == State.CLEARED and _within([player], van["door"], OPEN_RANGE):
			return number
	return -1


## The door, opened. Authority only; the validity is the caller's
## (`perform_context_action` checks the same reach every prompt is offered on).
func open(number: int) -> void:
	if number >= 0 and number < vans.size() and int(vans[number]["state"]) == State.CLEARED:
		_send(vans[number], OPEN_CUE)


## Somebody tried the door of a brute truck. Said once per truck, by the doctor.
func warn_of_trap(at: Vector3) -> void:
	world.show_combat_warning(at, Vector3.ZERO, 0.0, TRAP_CUE)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(at, Vector3.ZERO, 0.0, TRAP_CUE)


## One physics step, on the authority: who has come near, which ring is gone.
func advance(_delta: float) -> void:
	if not world._stage_input_enabled or world.is_cinematic_active():
		return
	var players: Array = []
	for shooter in world._shooters.values():
		if shooter.player.state != MayoPlayer.State.DEAD:
			players.push_back(shooter.player)
	if players.is_empty():
		return
	for van in vans:
		var state := int(van["state"])
		if state == State.RESCUED:
			continue
		if state == State.SIEGED:
			if _clock >= _next_notice_at and not bool(van["noticed"]) and _within(players, van["at"], NOTICE_RANGE):
				_next_notice_at = _clock + NOTICE_INTERVAL
				_send(van, NOTICE_CUE)
			var standing := false
			for index: int in van["ring"]:
				var enemy: MayoEnemy = world._enemies[index]
				if enemy.is_alive() and enemy.global_position.distance_squared_to(van["at"]) < SIEGE_RADIUS * SIEGE_RADIUS:
					standing = true
					break
			if not standing and (bool(van["noticed"]) or _within(players, van["at"], NOTICE_RANGE)):
				_send(van, CLEARED_CUE)


func _within(players: Array, at: Vector3, reach: float) -> bool:
	for player: MayoPlayer in players:
		if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length_squared() \
				< reach * reach:
			return true
	return false


func _send(van: Dictionary, cue: int) -> void:
	var at: Vector3 = van["at"]
	world.show_combat_warning(at, Vector3.ZERO, 0.0, cue)
	if is_instance_valid(world._net) and world._net.is_online():
		world._net.broadcast_combat_warning(at, Vector3.ZERO, 0.0, cue)


## Every peer's side of a step, the authority's included.
func receive(cue: int, at: Vector3) -> void:
	if cue == TRAP_CUE:
		_say(cue)
		return
	var van := {}
	for candidate in vans:
		if (candidate["at"] as Vector3).distance_squared_to(at) < 1.0:
			van = candidate
			break
	if van.is_empty():
		return
	match cue:
		NOTICE_CUE:
			if bool(van["noticed"]):
				return
			van["noticed"] = true
			van["relief_until"] = _clock + SPAWN_RELIEF_SECONDS
		CLEARED_CUE:
			if int(van["state"]) != State.SIEGED:
				return
			van["noticed"] = true
			van["state"] = State.CLEARED
		OPEN_CUE:
			if int(van["state"]) == State.RESCUED:
				return
			van["state"] = State.RESCUED
			_let_out(van)
			world._update_stage_objective()
	if cue == OPEN_CUE and rescued_count() == vans.size() and is_instance_valid(world._health_hud):
		world._health_hud.notify_action("모든 승합차의 주민을 구조했어요", UI.GOLD)
	if world._local != null and _within([world._local.player], at, HEARD_WITHIN):
		_say(cue)


# --- what is seen and heard -----------------------------------------------------

func _say(cue: int) -> void:
	if not is_instance_valid(world._hud_layer):
		return
	if not is_instance_valid(_radio):
		_radio = DoctorDialogue.new()
		_radio.name = "RescueDoctorMessage"
		world._hud_layer.add_child(_radio)
	var line: Array = LINES[cue]
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = _radio.get_viewport_rect()
	_radio.set_dialogue(line[0], minf(560.0, frame.size.x - 40.0))
	_place_radio()
	_radio.reveal_dialogue()
	_radio.play_voice(line[1])
	_radio_left = LINE_SECONDS


## On the left under the mission card, where the boss briefing also sits.
func _place_radio() -> void:
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = _radio.get_viewport_rect()
	_radio.position = Vector2(frame.end.x - _radio.size.x - 24, frame.position.y + 86.0)


func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_radio) and _radio.visible:
		_radio_left -= delta
		if _radio_left <= 0.0 or world.is_cinematic_active():
			_radio.hide()
		else:
			_place_radio()
	var ear := Vector3.INF
	if world._local != null:
		ear = world._local.player.global_position
	var distress_van: Dictionary = {}
	var closest_distress := HEARD_WITHIN * HEARD_WITHIN
	for van in vans:
		var state := int(van["state"])
		# Hazard lights: blinking while somebody is inside, out once they are not.
		var lit := state != State.RESCUED and (state == State.CLEARED or fmod(_clock, 0.9) < 0.45)
		for lamp: MeshInstance3D in van["lamps"]:
			var lens := lamp.material_override as StandardMaterial3D
			if lens.emission_enabled != lit:
				lens.emission_enabled = lit
				lens.albedo_color = Color("ffb02e") if lit else Color("764632")
		if state == State.SIEGED and ear != Vector3.INF and not world.muted \
				and world._stage_input_enabled and not world.is_cinematic_active():
			var distance := ear.distance_squared_to(van["at"])
			if distance < closest_distress:
				closest_distress = distance
				distress_van = van
		_advance_person(van, delta)
	if not distress_van.is_empty():
		_advance_distress(distress_van, delta)


## The horn in two short blasts, and now and then the person inside.
func _advance_distress(van: Dictionary, delta: float) -> void:
	var voice: AudioStreamPlayer3D = van["voice"]
	van["horn_left"] = float(van["horn_left"]) - delta
	van["scream_left"] = float(van["scream_left"]) - delta
	if float(van["scream_left"]) <= 0.0 and not voice.playing:
		van["scream_left"] = SCREAM_EVERY
		voice.stream = SCREAM
		voice.pitch_scale = world._feel_rng.randf_range(0.96, 1.04)
		voice.volume_db = -3.0
		voice.play()
	elif float(van["horn_left"]) <= 0.0 and not voice.playing:
		van["horn_left"] = HORN_EVERY
		voice.stream = HORN
		voice.pitch_scale = 1.0
		voice.volume_db = -5.0
		voice.play()


## Out of the door, a start, and then down the leg's route line to the refuge
## at its beginning.
func _let_out(van: Dictionary) -> void:
	var number := maxi(0, vans.find(van))
	var person := HUMANS.make(HUMAN_CAST.RESCUE_CAST[number % HUMAN_CAST.RESCUE_CAST.size()],
		1 + number % 3)
	person.name = "RescuedGuest"
	add_child(person)
	for hidden: String in ["FireHelmet", "BeerMug"]:
		var prop := person.find_child(hidden, true, false) as Node3D
		if prop != null:
			prop.hide()
	# Shut in a van with tomatoes bursting on it: they come out already
	# spattered. What the party then puts on them is real sauce, where it hit.
	var body := person.find_child("GuestBody", true, false) as MeshInstance3D
	if body != null:
		# Own the stained surfaces for the lifetime of this guest, leaving the shared cast mesh intact.
		body.mesh = body.mesh.duplicate() as Mesh
		for surface in body.mesh.get_surface_count():
			var original := body.mesh.surface_get_material(surface) as StandardMaterial3D
			if original == null:
				continue
			var zone: int = {"Shirt": 0, "Trousers": 1, "Skin": 2, "Cheeks": 2}.get(original.resource_name, -1)
			if zone < 0:
				continue
			var stained := ShaderMaterial.new()
			stained.shader = STAIN
			stained.set_shader_parameter("base_color", original.albedo_color)
			stained.set_shader_parameter("zone", zone)
			stained.set_shader_parameter("pattern", float(number + 1) * 2.17)
			body.mesh.surface_set_material(surface, stained)
	var door: Vector3 = van["door"]
	person.global_position = door
	var nose: Vector3 = van["nose"]
	person.rotation.y = atan2(nose.x, nose.z)
	var stain := van["stain"] as TomatinaVictimCorpse
	if body != null and is_instance_valid(stain):
		stain.attach_view(body)
		var skeleton := person.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		stain.use_character_collision(skeleton)
		stain.show_both_sides(true)
		# Their clothes and skin wear the spatter shader too: see the survivors.
		stain.lift_stain(0.006)
		stain.move_to(_stain_place(person))
	van["person"] = person
	van["walked"] = -0.7
	van["path"] = escape_path(door, int(van["leg"]), number)
	var animation := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation != null:
		for clip: String in ["Panic", "Cheer"]:
			if animation.has_animation(clip):
				animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		animation.play("Startle" if animation.has_animation("Startle") else "Panic")
	if not world.muted:
		var voice: AudioStreamPlayer3D = van["voice"]
		# 풀려난 사람이 숨을 몰아쉰다.
		voice.stream = RELIEF_BREATH
		voice.pitch_scale = 1.1
		voice.volume_db = -4.0
		voice.play()


## From a van's door back down its leg to the refuge the leg starts from:
## across to the route line, along it, and into the middle of the room.
func escape_path(door: Vector3, leg: int, number := 0) -> PackedVector3Array:
	var path := PackedVector3Array([door])
	var curve: PackedVector2Array = TomatinaMap._routes[leg]
	var here := AuthoredMap.world_to_cell(door)
	var closest := INF
	var segment := 1
	var joined := curve[0]
	for index in range(1, curve.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(here, curve[index - 1], curve[index])
		var gap := here.distance_squared_to(nearest)
		if gap < closest:
			closest = gap
			segment = index
			joined = nearest
	path.push_back(TomatinaMap.at_cell(joined))
	for index in range(segment - 1, -1, -1):
		path.push_back(TomatinaMap.at_cell(curve[index]))
	var rooms := TomatinaMap.safe_rooms()
	if leg - 1 >= 0 and leg - 1 < rooms.size():
		var room: Rect2i = rooms[leg - 1]
		# Each to a corner of their own: the middle of the room is the brazier,
		# and four people on one spot are one person with eight arms.
		var corner: Vector2 = REFUGE_SPOTS[number % REFUGE_SPOTS.size()]
		path.push_back(TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5 + corner))
	return path


## Where a person's stain box sits: round them, its top face to their front.
func _stain_place(person: Node3D) -> Transform3D:
	return person.global_transform * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), SAUCE_BOX_CENTRE)


func _advance_person(van: Dictionary, delta: float) -> void:
	var person := van["person"] as Node3D
	if not is_instance_valid(person):
		return
	var stain := van["stain"] as TomatinaVictimCorpse
	var path: PackedVector3Array = van["path"]
	var before := float(van["walked"])
	van["walked"] = before + delta * (1.0 if before < 0.0 else RUN_SPEED)
	var walked := float(van["walked"])
	if walked < 0.0:
		stain.move_to(_stain_place(person))
		return
	var animation := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if before < 0.0 and animation != null and animation.has_animation("Panic"):
		animation.play("Panic", 0.15, HUMANS.panic_speed(person, RUN_SPEED))
	var left := walked
	for index in range(1, path.size()):
		var span := path[index - 1].distance_to(path[index])
		if left <= span and span > 0.0:
			var at := path[index - 1].lerp(path[index], left / span)
			at.y = TomatinaMap.ground_height(at)
			var heading := path[index] - path[index - 1]
			person.global_position = at
			person.rotation.y = lerp_angle(person.rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 9.0))
			stain.move_to(_stain_place(person))
			return
		left -= span
	# Arrived: safe, and glad of it.
	var last := path[path.size() - 1]
	last.y = TomatinaMap.ground_height(last)
	if person.global_position.distance_squared_to(last) > 0.0001 or not person.has_meta("safe"):
		person.global_position = last
		person.set_meta("safe", true)
		if animation != null and animation.has_animation("Cheer"):
			animation.play("Cheer", 0.2, 0.8 + 0.09 * vans.find(van))
		if world._local != null and is_instance_valid(world._health_hud) \
				and world._local.player.global_position.distance_squared_to(last) < 18.0 ** 2:
			world._health_hud.notify_action("구조한 주민이 피난처에 도착했어요", UI.GOLD)
	stain.move_to(_stain_place(person))
