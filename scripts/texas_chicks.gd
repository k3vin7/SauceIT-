extends Node3D
## Zone 2's lost chicks (2026-12-29). The chicken rep's three chicks scattered
## when the monsters came. Each waits at its hiding spot, peeping, until a
## player calls it with E; then it trots after that player until they bring it
## to the rep at the yard fence, where it hops over to its mother.
##
## Only the host decides where a chick is (`texas_objectives.gd`, in the fair's
## progress word). Every peer draws the chicks from that state and from the
## players' replicated positions; the trail behind a player is local.
const ASSET := "res://assets/characters/Stage3_FairLivestock/Stage3_Chicken.glb"
const Motion := preload("res://scripts/cast_motion.gd")
const PEEP := preload("res://assets/audio/livestock/chick_peep.wav")
const HAPPY := preload("res://assets/audio/livestock/chick_happy.wav")
const COUNT := 3
## Hiding spots (fair-local) in three groups along the way through the
## stockyard: the food street and the yard in front of the hall, the hall and
## the pig's aisle, and the cows' side of the plaza. One chick hides in each group, at
## a spot the host picks when the rep is first talked to. A spot is stored as
## its index in this order (three bits).
const SPOTS := [
	[Vector2(-13, 54.5), Vector2(-32.4, 53.8), Vector2(-40, 78.5)],
	[Vector2(-44, 66), Vector2(-51, 46.5), Vector2(-64.5, 47)],
	[Vector2(-60, 25.6), Vector2(-53, 30)],
]
## The chicken rep waits at the south-east fence of the chicken yard, at the
## end of the hens' lane from the hall (2026-12-29), facing the plaza. A chick
## brought within DELIVER_REACH of the fence in front of it hops over.
const REP := Vector3(-10, .022, 21.3)
## Where the rep's head is, for talking to it (the rig's Head bone sits .71 m
## up and .24 m ahead; the head itself is above and ahead of that).
const REP_HEAD := REP + Vector3(0, .9, .35)
const FENCE_POINT := Vector3(-10, 0, 23.6)
const DELIVER_REACH := 4.5
const NESTS := [Vector3(-11.2, .015, 20.5), Vector3(-10, .015, 19.8), Vector3(-8.8, .015, 20.5)]
## A chick is 38 % of the hen and yellow all over but for its bill and eyes.
const SCALE := .38
const DOWN := Color("f2cf4a")
const DOWN_LIGHT := Color("f8de72")
const DOWN_SHADE := Color("dfb23a")
## Behind its player on a short leash; a second and a third chick queue up.
const LEASH := 1.05
const LEASH_STEP := .7
const TROT := 7.5
const CATCH_UP := 14.0
## The hen's walk clip covers .84 m a second; the chick's legs are shorter.
const STRIDE_SPEED := .84 * SCALE
const HOP_SECONDS := .8
const HOP_HEIGHT := 1.5

enum Mode { HIDDEN, WAITING, FOLLOWING, HOME }

class Chick:
	var model: Node3D
	var player: AnimationPlayer
	var voice: AudioStreamPlayer3D
	var mode := Mode.HIDDEN
	var follower := 0
	var spot := Vector3.ZERO
	var heading := 0.
	var peep_at := 0.
	var hop_from := Vector3.INF
	var hop_to := Vector3.ZERO
	var hop_at := -INF

## Set by the objectives: where the players are and whether sound is muted.
var world: Node
var _chicks: Array[Chick] = []
var _elapsed := 0.


static func spot_count() -> int:
	var count := 0
	for group: Array in SPOTS:
		count += group.size()
	return count


static func spot(index: int) -> Vector3:
	for group: Array in SPOTS:
		if index < group.size():
			var at: Vector2 = group[index]
			return Vector3(at.x, 0, at.y)
		index -= group.size()
	return Vector3.INF


## One spot from each group, as indices into SPOTS read in order.
static func pick(rng: RandomNumberGenerator) -> PackedInt32Array:
	var picked := PackedInt32Array()
	var first := 0
	for group: Array in SPOTS:
		picked.append(first + rng.randi_range(0, group.size() - 1))
		first += group.size()
	return picked


func build() -> void:
	name = "LostChicks"
	var scene := load(ASSET) as PackedScene
	var bank := Motion.library("Fair_Chicken") as Motion
	for index in COUNT:
		var chick := Chick.new()
		chick.model = scene.instantiate() as Node3D
		chick.model.name = "Chick_%d" % index
		chick.model.scale = Vector3.ONE * SCALE
		chick.model.visible = false
		add_child(chick.model)
		for mesh: MeshInstance3D in chick.model.find_children("*", "MeshInstance3D", true, false):
			_dye(mesh)
		chick.player = chick.model.find_children("*", "AnimationPlayer", true, false)[0]
		bank.install(chick.model, chick.player, {
			&"Idle": bank.get_animation(Motion.REST),
			&"Forage": bank.get_animation(Motion.ACTION),
		})
		chick.player.get_animation(&"Walk").loop_mode = Animation.LOOP_LINEAR
		chick.player.playback_default_blend_time = .1
		chick.voice = AudioStreamPlayer3D.new()
		chick.voice.bus = &"SFX"
		chick.voice.max_distance = 34.
		chick.voice.unit_size = 4.
		chick.voice.position = Vector3(0, .6, 0)
		chick.model.add_child(chick.voice)
		chick.peep_at = 1. + .9 * index
		_chicks.append(chick)


## The hen's own surfaces, in the glb's order: buff, beak, feather,
## feather_dark, eye, shine, comb. The body goes yellow; the comb, which a
## chick has not grown yet, takes the body colour too.
func _dye(mesh: MeshInstance3D) -> void:
	var tints := {0: DOWN, 2: DOWN_LIGHT, 3: DOWN_SHADE, 6: DOWN}
	for surface in mesh.mesh.get_surface_count():
		if not tints.has(surface):
			continue
		var down := StandardMaterial3D.new()
		down.albedo_color = tints[surface]
		down.roughness = .9
		mesh.set_surface_override_material(surface, down)


func chick_position(index: int) -> Vector3:
	return _chicks[index].model.position if index >= 0 and index < _chicks.size() else Vector3.INF


func mode(index: int) -> Mode:
	return _chicks[index].mode


## Show the chicks for one shared state. `states` holds each chick's
## replicated state (0 at its spot, 1-4 following, 5 home) and `followers` the
## peer each follows. Hidden until the rep has been talked to.
func display(scattered: bool, spots: PackedInt32Array, states: PackedInt32Array,
		followers: PackedInt32Array, home_state: int, instant: bool) -> void:
	for index in _chicks.size():
		var chick := _chicks[index]
		var state := states[index]
		var next := Mode.HIDDEN
		if scattered:
			next = Mode.HOME if state == home_state else Mode.FOLLOWING if state > 0 else Mode.WAITING
		chick.spot = spot(spots[index])
		chick.follower = followers[index] if next == Mode.FOLLOWING else 0
		var previous := chick.mode
		chick.mode = next
		chick.model.visible = next != Mode.HIDDEN
		match next:
			Mode.WAITING:
				if previous != Mode.WAITING or instant:
					chick.model.position = chick.spot
					chick.heading = fposmod(index * 2.1 + spots[index], TAU)
					chick.hop_from = Vector3.INF
			Mode.HOME:
				var nest: Vector3 = NESTS[index]
				if instant or previous == Mode.HIDDEN:
					chick.model.position = nest
					chick.hop_from = Vector3.INF
				elif previous != Mode.HOME:
					chick.hop_from = chick.model.position
					chick.hop_to = nest
					chick.hop_at = _elapsed
				chick.heading = PI
			Mode.FOLLOWING:
				if previous != Mode.FOLLOWING and not instant:
					_play(chick, HAPPY)
				if previous == Mode.HIDDEN:
					chick.model.position = chick.spot
		chick.model.rotation.y = chick.heading


func _process(delta: float) -> void:
	_elapsed += delta
	if not is_visible_in_tree():
		return
	var queue: Dictionary[int, int] = {}
	for chick in _chicks:
		if not chick.model.visible:
			continue
		var moving := 0.
		match chick.mode:
			Mode.FOLLOWING:
				var rank: int = queue.get(chick.follower, 0)
				queue[chick.follower] = rank + 1
				moving = _follow(chick, rank, delta)
			Mode.HOME:
				moving = _hop(chick)
		_animate(chick, moving)
		_peep(chick)


## Trot after the player on a leash: stay a little way off on the chick's own
## side of them, close the gap faster the further behind it falls, and turn up
## beside them if it fell right out of sight (a respawn).
func _follow(chick: Chick, rank: int, delta: float) -> float:
	var player := _player(chick.follower)
	if player == null:
		return 0.
	var feet := to_local(player.global_position) - Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5
	var at := chick.model.position
	var away := Vector3(at.x - feet.x, 0, at.z - feet.z)
	if away.length() > CATCH_UP:
		away = away.normalized() * (LEASH + 1.)
		chick.model.position = feet + away
		return 0.
	if away.length_squared() < .0001:
		away = Vector3.BACK
	var target := feet + away.normalized() * (LEASH + LEASH_STEP * rank)
	var gap := Vector3(target.x - at.x, 0, target.z - at.z)
	var speed := minf(gap.length() * 3.5, TROT) if gap.length() > .12 else 0.
	var step := gap.normalized() * minf(speed * delta, gap.length()) if speed > 0. else Vector3.ZERO
	at += step
	at.y = lerpf(at.y, feet.y + .015, minf(1., delta * 10.))
	chick.model.position = at
	var facing := gap if speed > 0. else Vector3(feet.x - at.x, 0, feet.z - at.z)
	if facing.length_squared() > .0001:
		chick.heading = lerp_angle(chick.heading, atan2(facing.x, facing.z), minf(1., delta * 10.))
	chick.model.rotation.y = chick.heading
	return speed


## Over the fence in one arc, wings or no wings, and down beside its mother.
func _hop(chick: Chick) -> float:
	if not chick.hop_from.is_finite():
		return 0.
	var u := clampf((_elapsed - chick.hop_at) / HOP_SECONDS, 0., 1.)
	var at := chick.hop_from.lerp(chick.hop_to, smoothstep(0., 1., u))
	at.y += HOP_HEIGHT * 4. * u * (1. - u)
	chick.model.position = at
	var toward := chick.hop_to - chick.hop_from
	chick.model.rotation.y = atan2(toward.x, toward.z) if u < 1. else chick.heading
	if u >= 1.:
		chick.hop_from = Vector3.INF
		chick.model.position = chick.hop_to
	return 2.5 if u < 1. else 0.


func _animate(chick: Chick, speed: float) -> void:
	if speed > .05:
		# Short legs scurry: the clip speeds up with the trot.
		chick.player.speed_scale = clampf(speed / STRIDE_SPEED, 1., 7.)
		if chick.player.current_animation != &"Walk":
			chick.player.play(&"Walk", .08)
		return
	chick.player.speed_scale = 1.
	if chick.player.current_animation == &"Walk" or not chick.player.is_playing():
		# Pecking at the dirt now and then, otherwise standing.
		chick.player.play(&"Forage" if fmod(_elapsed + chick.heading, 5.) < 2.2 else &"Idle", .12)


## A lost chick keeps calling so the party can find it by ear; one that has
## been found twitters now and then, and calls again beside a downed player.
func _peep(chick: Chick) -> void:
	if _elapsed < chick.peep_at:
		return
	var lost := chick.mode == Mode.WAITING
	if chick.mode == Mode.FOLLOWING:
		var player := _player(chick.follower)
		lost = player != null and player.is_incapacitated()
	_play(chick, PEEP if lost else HAPPY)
	var wait := 2.2 if lost else 6.5 if chick.mode == Mode.FOLLOWING else 11.
	chick.peep_at = _elapsed + wait * (1. + .25 * sin(_elapsed * 1.7 + chick.heading))


func _play(chick: Chick, sound: AudioStream) -> void:
	if world == null or ("muted" in world and world.muted) or DisplayServer.get_name() == "headless":
		return
	chick.voice.stream = sound
	chick.voice.play()


func _player(peer: int) -> MayoPlayer:
	if world == null or peer == 0 or not "_shooters" in world:
		return null
	var shooter = world._shooters.get(peer)
	return shooter.player if shooter != null and is_instance_valid(shooter.player) else null
