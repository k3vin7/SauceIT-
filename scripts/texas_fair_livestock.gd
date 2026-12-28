extends Node3D

const ASSET_ROOT := "res://assets/characters/Stage3_FairLivestock/"
const Motion := preload("res://scripts/cast_motion.gd")
const Order := preload("res://scripts/texas_pig_order.gd")
const Chicks := preload("res://scripts/texas_chicks.gd")
# The cattle make a one-way trip on three separate tracks through the gate.
# The smaller animals keep walking their own paddock loops.
## The dinner bell sends them in one at a time (2026-12-29): the cow nearest
## the gate first, the one beside the generator last, so it stays blocked
## for HERD_SECONDS while the bell's horde comes in. Cow 0's track crosses
## cow 1's start, so cow 1 always leaves before it.
const COW_GAP := 7.5
const COW_WALK := 15.0
const HERD_SECONDS := COW_GAP * 2. + COW_WALK
const PENS := {
	"Cow": [
		[Vector2(-29, 32), Vector2(-40, 24), Vector2(-40.2, 18.5)],
		[Vector2(-33, 29), Vector2(-43.1, 24), Vector2(-42.7, 18.5)],
		[Vector2(-37, 33), Vector2(-46, 24), Vector2(-45.5, 18.5)],
	],
	"Pig": [
		[Vector2(-96, 52), Vector2(-97, 67), Vector2(-94, 69), Vector2(-93, 53)],
		[Vector2(-83, 55), Vector2(-78, 54), Vector2(-77, 66), Vector2(-81, 68)],
		[Vector2(-91, 67), Vector2(-86, 68), Vector2(-86, 56), Vector2(-91, 54)],
	],
	"Chicken": [
		[Vector2(-25, -4), Vector2(-25, 10), Vector2(-23, 12), Vector2(-23, -3)],
		[Vector2(-19, -2), Vector2(-14, -3), Vector2(-14, 4), Vector2(-17, 5)],
		[Vector2(-17, 16), Vector2(-12, 17), Vector2(-13, 11), Vector2(-16, 10)],
		[Vector2(-21, 6), Vector2(-19, 2), Vector2(-20, -3), Vector2(-22, -1)],
	],
}
const WALK_SPEED := {"Cow": 1.13, "Pig": 1.08, "Chicken": 0.84}
const FORAGE_TIME := {"Cow": 2.7, "Pig": 2.1, "Chicken": 1.45}
const TURN_TIME := 0.42
## One talking leader per species wears a show rosette (2026-12-28). The pig
## leader sits at its trough instead of walking its paddock loop, and the hen
## leader waits at the yard fence for her lost chicks (2026-12-29).
const LEADERS := {"Cow": 0, "Pig": 1, "Chicken": 0}
const ROSETTES := {
	"Cow": [Vector3(.645, 1.55, .7), 1.3, Color("6c3d8f")],
	"Pig": [Vector3(.5, .85, .45), 1., Color("2f5fae")],
	"Chicken": [Vector3(.34, .62, .05), .75, Color("c2362b")],
}
## Leader gestures on top of the clips, while a line of theirs plays. The
## pig nods on each grunt of its talking voice and spits on the burst of its
## refusal (tools/sfx/livestock.py: GRUNTS_A, GRUNTS_B, SPIT_AT).
const GESTURES := {
	&"talk_a": ["Pig", .8], &"talk_b": ["Pig", 1.], &"refuse": ["Pig", 1.1], &"burp": ["Pig", 1.2],
	&"flap": ["Chicken", 2.4], &"moo": ["Cow", 1.75], &"moo_short": ["Cow", 1.15],
}
const TALK_BEATS := {&"talk_a": [0., .31], &"talk_b": [0., .24, .5]}
const SPIT_AT := .28
const SPIT_DROPS := 7
const ANIMATE_DISTANCE_SQUARED := 135.0 ** 2

class Animal:
	var cow := false
	var model: Node3D
	var player: AnimationPlayer
	var points: PackedVector2Array
	var speed: float
	var pause: float
	var phase: float
	var elevation: float
	var duration := 0.0
	var leg_durations := PackedFloat32Array()
	var individuality := 0
	var next_gesture := 0.
	var resting := false
	var leader := false
	var seated := false
	var perched := false
	var species := ""
	var rig: Skeleton3D
	var bones := {}
	var gesture := &""
	var gesture_at := -INF
	var spat := false
	var eat_plate := -1
	var eat_at := -INF
	var stepping := false

var _animals: Array[Animal] = []
var _seat := Vector3.ZERO
var _seat_heading := 0.
var _perch := Vector3.ZERO
var _eat_spots: Array[Vector3] = []
var _drops: Array[Array] = []
var _drop_mesh: SphereMesh
var _drop_finish: StandardMaterial3D
var _elapsed := 0.0
var _feed_at := INF


## The pig leader steps over to a plate, eats it and steps back to its seat
## (timings in texas_pig_order.gd).
func pig_eat(plate: int) -> void:
	for animal in _animals:
		if animal.seated:
			animal.eat_plate = plate
			animal.eat_at = _elapsed
			animal.stepping = false


## A leader's gesture for the line it is saying (GESTURES).
func gesture(kind: StringName) -> void:
	if not GESTURES.has(kind):
		return
	for animal in _animals:
		if animal.leader and animal.species == GESTURES[kind][0]:
			animal.gesture = kind
			animal.gesture_at = _elapsed
			animal.spat = false


func _gesturing(animal: Animal, kind := &"") -> bool:
	return animal.gesture != &"" and (kind == &"" or animal.gesture == kind) \
		and _elapsed - animal.gesture_at < float(GESTURES[animal.gesture][1])


## The tip of the pig leader's snout, for the spit.
func _snout(animal: Animal) -> Vector3:
	var muzzle: int = animal.bones.get("Muzzle", -1)
	if muzzle < 0:
		return animal.model.global_transform * Vector3(0, .8, 1.4)
	return animal.rig.global_transform * animal.rig.get_bone_global_pose(muzzle) * Vector3(0, 0, .17)


func feed_cows(instant: bool) -> void:
	_feed_at = _elapsed - (HERD_SECONDS if instant else 0.)
	_update_cows()


func reset_cows() -> void:
	_feed_at = INF
	_update_cows()


func _update_cows() -> void:
	for animal in _animals:
		if animal.cow:
			_place_cow(animal)


func _ready() -> void:
	var fair := get_parent() as Node3D
	var space := func(at: Vector3) -> Vector3: return to_local(fair.to_global(at)) if fair != null else at
	_seat = space.call(Order.SEAT)
	var ahead: Vector3 = space.call(Order.SEAT + Vector3(sin(Order.SEAT_HEADING), 0, cos(Order.SEAT_HEADING))) - _seat
	_seat_heading = atan2(ahead.x, ahead.z)
	_perch = space.call(Chicks.REP)
	for plate in Order.PLATES:
		_eat_spots.append(space.call(Order.eat_point(plate)))
	for species: String in PENS:
		var scene := load(ASSET_ROOT + "Stage3_" + species + ".glb") as PackedScene
		assert(scene != null, "Missing Texas Fair livestock scene: " + species)
		for index in PENS[species].size():
			var animal := Animal.new()
			animal.cow = species == "Cow"
			var waypoints: Array = PENS[species][index]
			animal.points = PackedVector2Array(waypoints)
			if animal.points[0].is_equal_approx(animal.points[-1]):
				animal.points.remove_at(animal.points.size() - 1)
			animal.model = scene.instantiate() as Node3D
			animal.model.name = "%s_%02d" % [species, index + 1]
			add_child(animal.model)
			animal.player = animal.model.find_children("*", "AnimationPlayer", true, false)[0]
			var bank := Motion.library("Fair_"+species) as Motion
			bank.install(animal.model,animal.player,{
				&"Idle": bank.get_animation(Motion.REST),
				&"Forage": bank.get_animation(Motion.ACTION)
			})
			animal.individuality = index
			animal.species = species
			animal.leader = LEADERS[species] == index
			animal.seated = animal.leader and species == "Pig"
			animal.perched = animal.leader and species == "Chicken"
			if animal.leader:
				_rosettes(animal.model, ROSETTES[species])
				animal.rig = animal.model.find_children("*", "Skeleton3D", true, false)[0]
				for bone in ["Head", "Muzzle", "Ear.L", "Ear.R", "Wing.L", "Wing.R", "Tail"]:
					var found := animal.rig.find_bone(bone)
					if found >= 0:
						animal.bones[bone] = found
				animal.player.mixer_applied.connect(_overlay.bind(animal))
			animal.next_gesture = 1. + .73 * index
			animal.player.animation_set_next(&"Forage",&"Idle")
			animal.player.playback_default_blend_time = .13
			animal.speed = float(WALK_SPEED[species]) * (1.0 - .07 * (index % 3))
			animal.pause = float(FORAGE_TIME[species]) * (1.0 + .09 * index)
			animal.elevation = .022 if species == "Chicken" else .045
			animal.player.get_animation(&"Walk").loop_mode = Animation.LOOP_LINEAR
			for point in animal.points.size():
				var distance := animal.points[point].distance_to(animal.points[(point + 1) % animal.points.size()])
				var duration := distance / animal.speed
				animal.leg_durations.append(duration)
				animal.duration += duration + animal.pause + TURN_TIME
			animal.phase = animal.duration * fposmod(.09 + index * .31, 1.0)
			_animals.append(animal)
			_place(animal)


func _process(delta: float) -> void:
	_elapsed += delta
	_fly_drops(delta)
	var camera := get_viewport().get_camera_3d()
	var eye := to_local(camera.global_position) if camera != null else Vector3.INF
	for animal in _animals:
		var near := camera == null or eye.distance_squared_to(animal.model.position) <= ANIMATE_DISTANCE_SQUARED
		if animal.player.active != near:
			animal.player.active = near
		if not near:
			continue
		_place(animal)


func _place(animal: Animal) -> void:
	if animal.cow:
		_place_cow(animal)
		return
	if animal.seated:
		_place_seated(animal)
		return
	if animal.perched:
		_place_perched(animal)
		return
	var time := fposmod(_elapsed + animal.phase, animal.duration)
	var leg := 0
	while leg < animal.points.size() - 1:
		var duration := animal.leg_durations[leg] + animal.pause + TURN_TIME
		if time < duration:
			break
		time -= duration
		leg += 1
	var current := animal.points[leg]
	var next := animal.points[(leg + 1) % animal.points.size()]
	var heading := atan2(next.x - current.x, next.y - current.y)
	var walking := time < animal.leg_durations[leg]
	var progress := minf(time / animal.leg_durations[leg], 1.0)
	var ground := current.lerp(next, progress)
	var rest := time - animal.leg_durations[leg] - animal.pause
	if rest > 0.0:
		var afterward := animal.points[(leg + 2) % animal.points.size()]
		var turn := atan2(afterward.x - next.x, afterward.y - next.y)
		heading = lerp_angle(heading, turn, smoothstep(0.0, TURN_TIME, rest))
	animal.model.position = Vector3(ground.x, animal.elevation, ground.y)
	animal.model.rotation.y = heading
	if _gesturing(animal, &"flap"):
		# Little angry jumps on the spot, turning this way and that.
		var since := _elapsed - animal.gesture_at
		var fade := 1. - smoothstep(1.9, 2.4, since)
		animal.model.position.y += .2 * absf(sin(since * 8.)) * fade
		animal.model.rotation.y += .4 * sin(since * 5.3) * fade
		if animal.player.current_animation != &"Walk":
			animal.player.play(&"Walk", .08, 2.)
		animal.resting = false
		return
	if walking:
		animal.resting = false
		if animal.player.current_animation != &"Walk":
			animal.player.play(&"Walk", .16,1.-.07*(animal.individuality%3))
	elif not animal.resting:
		animal.resting = true
		var notice := (leg+animal.individuality)%3 != 1
		var length := animal.pause + TURN_TIME
		animal.player.play(&"Forage" if notice else &"Idle",.16,maxf(1.,2./length))
		if not notice:
			animal.player.seek(fposmod(animal.phase,4.))


## At the fence, facing the plaza: pecking now and then, hopping about
## while she squawks.
func _place_perched(animal: Animal) -> void:
	animal.model.position = Vector3(_perch.x, animal.elevation, _perch.z)
	animal.model.rotation.y = 0.
	if _gesturing(animal, &"flap"):
		var since := _elapsed - animal.gesture_at
		var fade := 1. - smoothstep(1.9, 2.4, since)
		animal.model.position.y += .2 * absf(sin(since * 8.)) * fade
		animal.model.rotation.y = .4 * sin(since * 5.3) * fade
		if animal.player.current_animation != &"Walk":
			animal.player.play(&"Walk", .08, 2.)
		return
	if animal.player.current_animation == &"Walk":
		animal.player.play(&"Idle", .16)
	if _elapsed >= animal.next_gesture:
		animal.player.play(&"Forage", .16)
		animal.next_gesture = _elapsed + 5.5
	elif not animal.player.is_playing():
		animal.player.play(&"Idle", .16)


## At the trough, facing the aisle, between the two plates. To eat, the pig
## steps over to the plate (a few walking strides, turning into the step),
## takes its two bites in one Forage clip, chews and steps back.
func _place_seated(animal: Animal) -> void:
	var since := _elapsed - animal.eat_at
	var eating := animal.eat_plate >= 0 and since < Order.EAT_SECONDS
	var out := 0.
	var turning := 0.
	if eating:
		var back := Order.EAT_SECONDS - Order.EAT_STEP
		out = smoothstep(0., Order.EAT_STEP, since) * (1. - smoothstep(back, Order.EAT_SECONDS, since))
		var stride := clampf(since / Order.EAT_STEP, 0., 1.) if since < back else \
			clampf((since - back) / Order.EAT_STEP, 0., 1.)
		# Turn into the step: toward the plate going out, back toward the seat
		# on the return.
		var move := _eat_spots[animal.eat_plate] - _seat
		var side := signf(wrapf(atan2(move.x, move.z) - _seat_heading, -PI, PI))
		var toward := 1. if since < back else -1.
		turning = side * toward * .32 * sin(PI * stride)
	var spot := _eat_spots[maxi(animal.eat_plate, 0)]
	var ground := _seat.lerp(spot, out)
	animal.model.position = Vector3(ground.x, animal.elevation, ground.z)
	animal.model.rotation.y = _seat_heading + turning
	if eating:
		var stepping := since < Order.EAT_STEP or since > Order.EAT_SECONDS - Order.EAT_STEP
		if stepping:
			if animal.player.current_animation != &"Walk":
				animal.player.play(&"Walk", .1, 1.3)
		elif animal.stepping or animal.player.current_animation == &"Walk":
			# One Forage clip from the end of the step: its dips are the bites.
			animal.player.play(&"Forage", .1)
		elif not animal.player.is_playing():
			animal.player.play(&"Idle", .2)
		animal.stepping = stepping
		return
	if animal.player.current_animation == &"Walk":
		animal.player.play(&"Idle", .2)
	if _gesturing(animal):
		if not animal.player.is_playing():
			animal.player.play(&"Idle", .16)
		return
	if _elapsed >= animal.next_gesture:
		animal.player.play(&"Forage", .16)
		animal.next_gesture = _elapsed + 7.5
	elif not animal.player.is_playing():
		animal.player.play(&"Idle", .16)


## Bone turns on top of the clip, after the mixer has posed the rig. The
## clips key every bone this touches, so each frame starts from the clip again;
## the chicken's wings are set from their rest pose, which works either way.
func _overlay(animal: Animal) -> void:
	var since := _elapsed - animal.gesture_at
	var head := 0.
	var turn := 0.
	var snout := 0.
	var ears := 0.
	var wings := 0.
	if _gesturing(animal):
		match animal.gesture:
			&"talk_a", &"talk_b":
				for beat: float in TALK_BEATS[animal.gesture]:
					var u := (since - beat) / .24
					if u > 0. and u < 1.:
						var lift := sin(PI * u)
						head -= .21 * lift
						snout += .15 * lift
						ears += .3 * lift
			&"refuse":
				# Head jerks back on the grunt, thrusts on the spit, then a
				# firm shake of the head.
				head = -.26 * smoothstep(0., .14, since) * (1. - smoothstep(.2, SPIT_AT, since))
				head += .2 * smoothstep(.2, SPIT_AT, since) * (1. - smoothstep(.36, .55, since))
				var shake := clampf((since - .4) / .65, 0., 1.)
				turn = .36 * sin(TAU * 4. * (since - .4)) * (1. - shake) if since > .4 else 0.
				ears = .4 * sin(TAU * 4. * (since - .4)) * (1. - shake) if since > .4 else 0.
				if not animal.spat and since >= SPIT_AT:
					animal.spat = true
					_spit(animal)
			&"burp":
				var up := smoothstep(0., .18, since) * (1. - smoothstep(.75, 1.2, since))
				head = -.3 * up
				snout = .22 * up
			&"flap":
				var fade := 1. - smoothstep(1.9, 2.4, since)
				wings = (.3 + .7 * absf(sin(PI * 6. * since))) * fade
				head = .28 * sin(since * 31.) * fade
			&"moo", &"moo_short":
				var length := float(GESTURES[animal.gesture][1])
				var up := smoothstep(0., .3, since) * (1. - smoothstep(length - .45, length, since))
				head = -.34 * up
				snout = .16 * up
	var eating := animal.seated and animal.eat_plate >= 0 \
		and _elapsed - animal.eat_at > Order.SWALLOW + .05 and _elapsed - animal.eat_at < Order.EAT_SECONDS - Order.EAT_STEP
	if eating:
		snout += .1 * sin(TAU * 3.3 * (_elapsed - animal.eat_at - Order.SWALLOW))
	var rig := animal.rig
	if animal.bones.has("Head") and (head != 0. or turn != 0.):
		var bone: int = animal.bones["Head"]
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone)
			* Quaternion(Vector3.UP, turn) * Quaternion(Vector3.RIGHT, head))
	if animal.bones.has("Muzzle") and snout != 0.:
		var bone: int = animal.bones["Muzzle"]
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, snout))
	for side: String in ["Ear.L", "Ear.R"]:
		if animal.bones.has(side) and ears != 0.:
			var bone: int = animal.bones[side]
			var sign := 1. if side == "Ear.L" else -1.
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(Vector3.FORWARD, sign * ears))
	for side: String in ["Wing.L", "Wing.R"]:
		if animal.bones.has(side) and (wings != 0. or _gesturing(animal, &"flap") or since < 3.):
			var bone: int = animal.bones[side]
			var sign := 1. if side == "Wing.L" else -1.
			var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			if wings != 0.:
				rig.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.BACK, sign * 1.1 * wings))
			elif animal.player.current_animation != &"Walk":
				rig.set_bone_pose_rotation(bone, rest)


## A spray of spit from the snout toward the aisle, falling into the dirt.
func _spit(animal: Animal) -> void:
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = .03
		_drop_mesh.height = .06
		_drop_mesh.radial_segments = 8
		_drop_mesh.rings = 4
		_drop_finish = StandardMaterial3D.new()
		_drop_finish.albedo_color = Color("eee6d2")
		_drop_finish.roughness = .15
	var start := _snout(animal)
	var ahead := animal.model.global_basis.z.normalized()
	var side := animal.model.global_basis.x.normalized()
	for i in SPIT_DROPS:
		var drop := MeshInstance3D.new()
		drop.mesh = _drop_mesh
		drop.material_override = _drop_finish
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drop.scale = Vector3.ONE * (.6 + .12 * (i % 4))
		add_child(drop)
		drop.global_position = start
		var spread := (float(i) / (SPIT_DROPS - 1) - .5)
		var speed := ahead * (2.4 + .5 * ((i * 7) % 3)) + side * spread * 1.1 + Vector3.UP * (1.1 + .25 * (i % 3))
		_drops.append([drop, speed, 0.])


func _fly_drops(delta: float) -> void:
	for i in range(_drops.size() - 1, -1, -1):
		var entry: Array = _drops[i]
		var drop: MeshInstance3D = entry[0]
		if not is_instance_valid(drop):
			_drops.remove_at(i)
			continue
		entry[2] += delta
		entry[1] += Vector3.DOWN * 9.8 * delta
		drop.global_position += entry[1] * delta
		if entry[2] > .55 or drop.global_position.y < global_position.y + .02:
			drop.queue_free()
			_drops.remove_at(i)


## A show rosette on both flanks: ribbon ring, gold centre and two tails.
func _rosettes(model: Node3D, spec: Array) -> void:
	var at: Vector3 = spec[0]
	var size: float = spec[1]
	var ribbon: Color = spec[2]
	for side: float in [-1., 1.]:
		var pin := Node3D.new()
		pin.name = "Rosette"
		pin.position = Vector3(at.x * side, at.y, at.z)
		pin.scale = Vector3.ONE * size
		model.add_child(pin)
		for ring: Array in [[.16, .03, ribbon], [.105, .036, Color("f2c040")], [.05, .042, Color("fff2cf")]]:
			var disc := CylinderMesh.new()
			disc.top_radius = ring[0]
			disc.bottom_radius = ring[0]
			disc.height = ring[1]
			disc.radial_segments = 14
			disc.rings = 1
			_rosette_piece(pin, disc, ring[2], Vector3.ZERO).rotation.z = PI * .5
		for tail: float in [-1., 1.]:
			var strip := BoxMesh.new()
			strip.size = Vector3(.012, .22, .065)
			_rosette_piece(pin, strip, ribbon, Vector3(0, -.19, tail * .045)).rotation.x = tail * .28


func _rosette_piece(pin: Node3D, mesh: Mesh, tint: Color, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = .7
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pin.add_child(view)
	return view


## Seconds after the bell at which a cow sets off.
static func cow_start(index: int) -> float:
	return COW_GAP * (PENS.Cow.size() - 1 - index)


func _place_cow(animal: Animal) -> void:
	var t := clampf((_elapsed - _feed_at - cow_start(animal.individuality)) / COW_WALK, 0., 1.)
	var start := animal.points[0]
	var gate := animal.points[1]
	var trough := animal.points[2]
	var first := start.distance_to(gate)
	var distance := first + gate.distance_to(trough)
	var at := start.move_toward(gate, minf(t * distance, first))
	if t * distance >= first:
		at = gate.move_toward(trough, t * distance - first)
	var direction := (gate - start).normalized().lerp((trough - gate).normalized(),
		smoothstep(first - 1.8, first + 1.8, t * distance))
	animal.model.position = Vector3(at.x, .12, at.y)
	animal.model.rotation.y = atan2(direction.x, direction.y)
	var walking := t > 0. and t < 1.
	if walking:
		if animal.player.current_animation != &"Walk":
			animal.player.play(&"Walk",.12,distance/(COW_WALK*WALK_SPEED.Cow))
		animal.next_gesture = _elapsed + .14*animal.individuality
	elif _elapsed >= animal.next_gesture:
		animal.player.play(&"Forage",.12)
		animal.next_gesture = _elapsed + (5.1 if t>=1. else 9.2) + animal.individuality*.69
	elif not animal.player.is_playing() or animal.player.current_animation == &"Walk":
		animal.player.play(&"Idle",.12)
		animal.player.seek(fposmod(animal.phase,4.))
