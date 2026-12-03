extends Node3D

const ASSET_ROOT := "res://assets/characters/Stage3_FairLivestock/"
# The eastern pen shares a visitor aisle at x = -263. Keep the flock on
# the west side of the trough, clear of both gates and the mission path.
const PENS := {
	"Cow": [
		[Vector2(-377, -516), Vector2(-377, -499), Vector2(-374, -498), Vector2(-374, -517)],
		[Vector2(-349, -498), Vector2(-347, -514), Vector2(-354, -518), Vector2(-354, -499)],
	],
	"Pig": [
		[Vector2(-330, -516), Vector2(-332, -498), Vector2(-330, -498), Vector2(-328, -517)],
		[Vector2(-305, -518), Vector2(-303, -500), Vector2(-310, -503), Vector2(-311, -513)],
		[Vector2(-320, -499), Vector2(-315, -499), Vector2(-316, -506), Vector2(-320, -509)],
	],
	"Chicken": [
		[Vector2(-287, -517), Vector2(-287, -497), Vector2(-285, -498), Vector2(-285, -518)],
		[Vector2(-279, -517), Vector2(-274, -517), Vector2(-274, -509), Vector2(-277, -508)],
		[Vector2(-277, -498), Vector2(-273, -497), Vector2(-273, -503), Vector2(-276, -502)],
		[Vector2(-282, -508), Vector2(-281, -513), Vector2(-281, -517), Vector2(-283, -515)],
	],
}
const WALK_SPEED := {"Cow": 1.13, "Pig": 1.08, "Chicken": 0.84}
const FORAGE_TIME := {"Cow": 2.7, "Pig": 2.1, "Chicken": 1.45}
const TURN_TIME := 0.42
const ANIMATE_DISTANCE_SQUARED := 135.0 ** 2

class Animal:
	var model: Node3D
	var player: AnimationPlayer
	var points: PackedVector2Array
	var speed: float
	var pause: float
	var phase: float
	var elevation: float
	var duration := 0.0
	var leg_durations := PackedFloat32Array()

var _animals: Array[Animal] = []
var _elapsed := 0.0


func _ready() -> void:
	for species: String in PENS:
		var scene := load(ASSET_ROOT + "Stage3_" + species + ".glb") as PackedScene
		assert(scene != null, "Missing Texas Fair livestock scene: " + species)
		for index in PENS[species].size():
			var animal := Animal.new()
			var waypoints: Array = PENS[species][index]
			animal.points = PackedVector2Array(waypoints)
			if animal.points[0].is_equal_approx(animal.points[-1]):
				animal.points.remove_at(animal.points.size() - 1)
			animal.model = scene.instantiate() as Node3D
			animal.model.name = "%s_%02d" % [species, index + 1]
			add_child(animal.model)
			animal.player = animal.model.find_children("*", "AnimationPlayer", true, false)[0]
			animal.speed = float(WALK_SPEED[species]) * (1.0 - .07 * (index % 3))
			animal.pause = float(FORAGE_TIME[species]) * (1.0 + .09 * index)
			animal.elevation = .022 if species == "Chicken" else .045
			for clip in [&"Walk", &"Forage"]:
				assert(animal.player.has_animation(clip), "Livestock clip missing: " + String(clip))
				animal.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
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
	var clip := &"Walk" if walking else &"Forage"
	if animal.player.current_animation != clip:
		animal.player.play(clip, .16)
