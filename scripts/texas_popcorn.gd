extends Node3D

# One independent field per ambush. Every peer replays the same local throw
# table. Only the server consumes mines, including on a subsequent landing.
const DROPS := preload("res://assets/enemies/Stage3_PopLote/scatter.gd").DROPS
const Dust := preload("res://scripts/texas_poplote_dust.gd")
const PopLote := preload("res://scripts/texas_poplote.gd")
const RISE := PopLote.RISE
# Keep the original arc and landing points while shortening the flight.
const FLIGHT_SCALE := .70
const ARC := 5.8 / (FLIGHT_SCALE * FLIGHT_SCALE)
const LIFETIME := 30.
const FADE := 27.
const TOE_REACH := .36
const SHAKE := [
	preload("res://assets/audio/combat/popcorn_shake.wav"),
	preload("res://assets/audio/combat/popcorn_return.wav"),
	preload("res://assets/audio/combat/popcorn_scatter.wav"),
	preload("res://assets/audio/combat/popcorn_flurry.wav"),
]
const KERNEL := preload("res://assets/audio/combat/popcorn_kernel.wav")
const RUSTLE := preload("res://assets/audio/combat/popcorn_rustle.wav")
# Eight swings of four kernels, then four larger kernels released one at a time.
const SWING_TAKES := [0, 1, 2, 3, 1, 0, 3, 2]
const POP_PITCH := [218., 230., 214., 237., 207., 236., 220., 224., 232., 197., 248., 205.]
const FIRST_SINGLE := 32
const BLAST := preload("res://assets/audio/combat/tomato_blast.wav")
const NONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

var source_id: int
var sector: int
var age: float
var limit := DROPS.size()
var consumed := 0
var _batch: MultiMesh
var _release_points: PackedVector3Array
var _moving := true
var _dust: Dust
var _context
var _floor_lift: float


func start(id: int, at: Vector3, yaw: float, seconds: float, district: int) -> void:
	_context = get_parent()
	source_id = id
	sector = district
	age = seconds
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	# Painted paving lies a little above the collision plane in these districts.
	_floor_lift = .077 if sector in [1, 2, 3] else .018
	if DisplayServer.get_name() != "headless":
		_make_batch()


func _make_batch() -> void:
	var bank := preload("res://scripts/cast_motion.gd").library("TX_PopLote")
	_release_points = bank.get(&"release_points")
	var model: MeshInstance3D = load("res://assets/enemies/Stage3_PopLote/Popcorn.scn").instantiate()
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.mesh = model.mesh
	_batch.instance_count = DROPS.size()
	var display := MultiMeshInstance3D.new()
	display.multimesh = _batch
	display.material_override = model.get_active_material(0)
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.free()
	add_child(display)
	if age + RISE < Dust.LIFETIME:
		_dust = Dust.new()
		_dust.position.y = _floor_lift
		add_child(_dust)
		_dust.animate(age + RISE)
	_draw(age)


func _physics_process(delta: float) -> void:
	var world = _context.world
	if world._stage_input_enabled and not world._stage_clear_emitted:
		advance(delta)


static func release_at(i: int) -> float:
	return float(DROPS[i][0]) / PopLote.SHAKE_SPEED


static func flight_time(i: int) -> float:
	return float(DROPS[i][3]) * FLIGHT_SCALE


func live(i: int) -> bool:
	var t := age - release_at(i)
	return i < limit and t >= flight_time(i) and t < LIFETIME and not (consumed & (1 << i))


func landing(i: int) -> Vector3:
	return to_global(DROPS[i][2])


func advance(delta: float) -> void:
	var previous := age
	age += delta
	if _dust:
		if age + RISE >= Dust.LIFETIME:
			_dust.queue_free()
			_dust = null
		else:
			_dust.animate(age + RISE)
	var all_mines := (1 << limit) - 1
	if limit <= 0 or age >= release_at(limit - 1) + LIFETIME or (consumed & all_mines) == all_mines:
		_context.popcorn.erase(source_id)
		queue_free()
		return
	var returning := not visible
	visible = _context._active_sector(sector)
	if not visible:
		return
	if age < release_at(0):
		return
	if _context.world._is_authority():
		for shooter in _context.world._shooters.values():
			try_step(shooter.player)
	# Settled mines don't need a transform upload until the warning phase.
	if _batch and (returning or _moving or age >= FADE):
		_draw(previous, returning)


func try_step(player: MayoPlayer) -> void:
	if not _context.world._is_authority() or not player.is_on_floor() or player.state == MayoPlayer.State.DEAD:
		return
	var feet := to_local(player.global_position - Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5)
	if absf(feet.y) > .34 or feet.length_squared() > 3.6 ** 2 or _context.fair.contains_refuge_player(player.global_position):
		return
	var nearest := -1
	var best := INF
	for i in limit:
		if not live(i):
			continue
		var gap: Vector3 = feet - DROPS[i][2]
		var d := gap.x * gap.x + gap.z * gap.z
		if d < best and d <= (TOE_REACH + float(DROPS[i][4])) ** 2:
			nearest = i
			best = d
	if nearest < 0:
		return
	var origin := landing(nearest)
	if _context.world.hit_popcorn_mine(player, origin):
		_context._emit(_context.POP_BURST, origin, Vector3(source_id, nearest, 0), 0.)


func detonate(i: int) -> void:
	if consumed & (1 << i):
		return
	consumed |= 1 << i
	if _batch:
		_batch.set_instance_transform(i, NONE)
		var at := landing(i) + Vector3.UP * .2
		_context._poof(at)
		_context.world._play_combat_warning(at, 290., .25, BLAST)


func stop_releasing() -> void:
	# An interrupted shake leaves already airborne pieces and armed mines intact.
	var count := 0
	while count < limit and release_at(count) <= age:
		count += 1
	limit = count


func restore(new_limit: int, mask: int) -> void:
	limit = new_limit
	consumed = mask
	if _batch:
		_draw(age)


static func fade_scale(t: float) -> float:
	if t < FADE:
		return 1.
	var left := clampf((LIFETIME - t) / (LIFETIME - FADE), 0., 1.)
	if left <= 0.:
		return 0.
	return (.26 + .74 * left) * (1. if fmod(t - FADE, .34) < .23 else .18)


func _draw(previous: float, refresh := true) -> void:
	# Drops are time-ordered. Only submit the released prefix of the batch,
	# and leave settled transforms untouched until that kernel starts fading.
	var released_count := 0
	_moving = false
	for i in limit:
		var row: Array = DROPS[i]
		var released := release_at(i)
		var t := age - released
		if t < 0.:
			_moving = true
			break
		released_count += 1
		var prior := previous - released
		if t >= LIFETIME or consumed & (1 << i):
			if refresh or (t >= LIFETIME and prior < LIFETIME):
				_batch.set_instance_transform(i, NONE)
			continue
		var flight := flight_time(i)
		# On an interrupted shake the last release may land before its peers.
		if t < flight + .33:
			_moving = true
		if not refresh and prior >= flight + .33 and t < FADE:
			continue
		var radius: float = row[4]
		var u := minf(t / flight, 1.)
		var p := _release_points[i].lerp(row[2], u)
		p.y += (radius + _floor_lift) * u + ARC * t * maxf(0., flight - t)
		var bounce := clampf((t - flight) / .21, 0., 1.)
		var roll := clampf((t - flight - .21) / .12, 0., 1.)
		p.y += .52 * bounce * (1. - bounce) + .16 * roll * (1. - roll)
		var turn := minf(t, flight + .33)
		var rot := Basis.from_euler(Vector3(turn * 6., i + turn * 5., turn * (-8. if i % 2 else 8.)))
		var size := radius * 5. * fade_scale(t) * (.35 + .65 * smoothstep(0., .055, t))
		_batch.set_instance_transform(i, Transform3D(rot.scaled(Vector3.ONE * size), p))
		# One burst per handful. Flakes rustle on contact without popping again.
		if i % 4 == 0 or i >= FIRST_SINGLE:
			if previous < released:
				_play_pop(i, to_global(_release_points[i]), false)
			if previous < released + flight and age >= released + flight:
				_play_pop(i, landing(i), true)
	if _batch.visible_instance_count != released_count:
		_batch.visible_instance_count = released_count


func _play_pop(i: int, at: Vector3, landed: bool) -> void:
	var single := i >= FIRST_SINGLE
	var group := SWING_TAKES.size() + (i - FIRST_SINGLE) if single else floori(i / 4.)
	var last := i == DROPS.size() - 1
	if landed:
		var pitch := minf(263. - group * 7., 256.)
		_context.world._play_combat_warning(at, pitch, RUSTLE.get_length(), RUSTLE, -11. if last else -14.)
	else:
		var sound: AudioStream = KERNEL if single else SHAKE[SWING_TAKES[group]]
		_context.world._play_combat_warning(at, POP_PITCH[group], sound.get_length(), sound, 0. if last else -2.)
