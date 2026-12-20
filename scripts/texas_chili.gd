extends Node3D

const Footprint := preload("res://scripts/texas_fair_attack_footprint.gd")
const Boil := preload("res://scripts/texas_chili_boil.gd")
const PAYLOAD := preload("res://assets/enemies/Stage3_Hiccup/Chili.scn")
const RANGE := 16.0
# The last visible centre of Dollop, relative to the standing rig's feet.
const RELEASE := Vector3(.009725, 2.342475, -.234265)
const CONTACT := .34965
const RADIUS := 1.25
const DAMAGE := 5.0
const INTERVAL := .75
const LIFETIME := 3.0

var origin: Vector3
var landing: Vector3
var age := 0.0
var flight: float
var _next_hit: float
var _piece: MeshInstance3D
var _disc: MeshInstance3D
var _boil: Boil


static func flight_seconds(start: Vector3, at: Vector3) -> float:
	var span := Vector2(at.x - start.x, at.z - start.z).length()
	# Preserve the original 52-frame flight at 9.2 m and extend the same arc.
	return (52.0 / 30.0) * sqrt(clampf(span, 9.2 * .36, RANGE) / 9.2)


static func arc(start: Vector3, at: Vector3, duration: float, t: float) -> Vector3:
	return start.lerp(at + Vector3.UP * CONTACT, t) + Vector3.UP * (4.905 * duration * duration * t * (1.0 - t))


func launch(start: Vector3, at: Vector3, elapsed: float) -> void:
	origin = start
	landing = at
	age = elapsed
	flight = flight_seconds(start, at)
	_next_hit = flight
	if DisplayServer.get_name() == "headless":
		return
	_piece = PAYLOAD.instantiate()
	add_child(_piece)
	var heading := landing - origin
	_piece.rotation.y = atan2(-heading.x, -heading.z)
	_disc = MeshInstance3D.new()
	_disc.mesh = Footprint.mesh(Footprint.Shape.DISC, Vector3.RIGHT * RADIUS, Color("ea50173e"), Color("ffd16a"))
	_disc.material_override = get_parent().footprint_material()
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)
	_disc.global_position = at + Vector3.UP * .055
	_present()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var world = get_parent().world
	var active: bool = world._stage_input_enabled and not world._stage_clear_emitted
	if _boil:
		_boil.sizzle.stream_paused = not active
	if active:
		advance(delta)


func advance(delta: float) -> void:
	var encounters = get_parent()
	age += delta
	if age >= flight + LIFETIME:
		encounters.chili_shots.erase(self)
		queue_free()
		return
	if age >= _next_hit and encounters.world._is_authority():
		encounters.chili_hit(landing)
		_next_hit += INTERVAL
	if _piece:
		_present()


func _present() -> void:
	var t := minf(age / flight, 1.0)
	if t < 1.0:
		_piece.global_position = arc(origin, landing, flight, t)
		_piece.rotation.x = lerpf(deg_to_rad(49.), -TAU, t)
		return
	# Use the very same mesh for the splash. Keep its underside on the ground.
	var since := age - flight
	var spread := smoothstep(0., .115, since)
	var ripple := .14 * sin(since * 19.) * exp(-since * 6.)
	var width := lerpf(1., 2.94 + ripple, spread)
	var heat := 1. - smoothstep(LIFETIME - .32, LIFETIME, since)
	var height := lerpf(1., .17, spread) * (.1 + .9 * heat)
	_piece.rotation.x = 0.
	_piece.scale = Vector3(width, height, width)
	_piece.global_position = landing + Vector3.UP * (.012 + CONTACT * height)
	_disc.visible = false
	if not _boil:
		_boil = Boil.new()
		add_child(_boil)
		_boil.start(_piece, landing, since)
	_boil.animate(since, spread * heat)
