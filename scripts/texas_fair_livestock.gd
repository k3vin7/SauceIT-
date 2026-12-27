extends Node3D

const ASSET_ROOT := "res://assets/characters/Stage3_FairLivestock/"
const Motion := preload("res://scripts/cast_motion.gd")
# The cattle make a one-way trip on three separate tracks through the gate.
# The smaller animals keep walking their own paddock loops.
const FEED_SECONDS := 3.0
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

var _animals: Array[Animal] = []
var _elapsed := 0.0
var _feed_at := INF


func feed_cows(instant: bool) -> void:
	_feed_at = _elapsed - (FEED_SECONDS if instant else 0.)
	for animal in _animals:
		if animal.cow:
			_place_cow(animal)


func _ready() -> void:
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


func _place_cow(animal: Animal) -> void:
	var t := clampf((_elapsed - _feed_at) / FEED_SECONDS, 0., 1.)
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
			animal.player.play(&"Walk",.12,distance/(FEED_SECONDS*WALK_SPEED.Cow))
		animal.next_gesture = _elapsed + .14*animal.individuality
	elif _elapsed >= animal.next_gesture:
		animal.player.play(&"Forage",.12)
		animal.next_gesture = _elapsed + (5.1 if t>=1. else 9.2) + animal.individuality*.69
	elif not animal.player.is_playing() or animal.player.current_animation == &"Walk":
		animal.player.play(&"Idle",.12)
		animal.player.seek(fposmod(animal.phase,4.))
