extends Node3D

const Motion := preload("res://scripts/cast_motion.gd")
const FACES := ["","Fan","Plum","Lean","Ribbed"]
const FOLLOW_THROUGH := .58

const GRUNT := preload("res://assets/enemies/Stage2_TomatoEnemies/TomatoGrunt.glb")
const GRUNTS: Array[PackedScene] = [
	GRUNT,
	preload("res://assets/enemies/Stage2_TomatoEnemies/TomatoGruntFan.glb"),
	preload("res://assets/enemies/Stage2_TomatoEnemies/TomatoGruntPlum.glb"),
	preload("res://assets/enemies/Stage2_TomatoEnemies/TomatoGruntLean.glb"),
	preload("res://assets/enemies/Stage2_TomatoEnemies/TomatoGruntRibbed.glb"),
]
const OVERRIPE := preload("res://assets/enemies/Stage2_TomatoEnemies/OverripeGrunt.glb")
const BRUTE := preload("res://assets/enemies/Stage2_TomatoEnemies/TomatoBrute.glb")
const BOWLER := preload("res://assets/enemies/Stage2_TomatoEnemies/BowlingTomato.glb")
const BALL := preload("res://assets/enemies/Stage2_TomatoEnemies/RollingTomato.glb")

const GRUNT_HEIGHT := 1.26
const OVERRIPE_HEIGHT := 1.43
const BRUTE_HEIGHT := 1.76
const BARREL_HEIGHT := 1.872
const BARREL_RADIUS := 0.955

static var _body_capsules := {}

var source_model: PackedScene
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _skin: MeshInstance3D
var _payload: MeshInstance3D
var _clip := &""
var _phase := -1.0
var _blisters := PackedInt32Array()
var _pulse := 0.0
var _idle_time := 0.
var _last_step := -1
var _enabled := true
var _payload_joint := -1
var _release: Transform3D
var _resting := false
var _accent: MeshInstance3D


func build(model: PackedScene, body_radius: float, soles: float) -> void:
	name = "TomatinaRig"
	source_model = model
	var scene := model.instantiate() as Node3D
	scene.scale = Vector3.ONE * body_radius
	scene.position.y = -soles
	add_child(scene)
	_player = scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = scene.find_child("Skeleton3D", true, false) as Skeleton3D
	_skin = scene.find_child("Skin", true, false) as MeshInstance3D
	_payload = scene.find_child("PayloadFruit", true, false) as MeshInstance3D
	_install(scene,model)
	_skin.set_meta(&"tomatina_bind_radius", body_radius)
	_skin.custom_aabb = _skin.get_aabb().grow(0.33)
	if model == OVERRIPE:
		for i in 5:
			_blisters.append(_skeleton.find_bone("Blister%d" % i))
		_pulse = fmod(float(get_instance_id()), TAU)
	set_process(false)
	if _payload != null:
		# This mesh becomes a different, independently painted actor on release.
		_payload.set_meta(&"cosmetic", true)
		_payload.custom_aabb = _payload.get_aabb().merge(
			AABB(Vector3(-1.10, 0.0, -3.6), Vector3(2.2, 2.65, 2.3)))
	if _player != null:
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_idle_time = fposmod(float(get_instance_id()%997)*.037,4.)
		rest(0.)


func _install(scene: Node3D, model: PackedScene) -> void:
	var role := "Toma_Grunt"
	if model == BRUTE:
		role = "Toma_Brute"
	elif model == OVERRIPE:
		role = "Toma_Ripe"
	elif model == BOWLER:
		role = "Toma_Barrel"
	else:
		role += FACES[GRUNTS.find(model)]
	var bank := Motion.library(role) as Motion
	var act := bank.get_animation(Motion.ACTION)
	var clips := {&"Idle":bank.get_animation(Motion.REST)}
	if model == BOWLER:
		# Preserve the exact hand-off point used by the physics projectile.
		_payload_joint = _skeleton.find_bone("Payload")
		_player.play(&"Roll")
		_player.seek(_player.get_animation(&"Roll").length,true)
		_release = _skeleton.get_bone_global_pose(_payload_joint)
		_player.stop()
		clips[&"Roll"] = act
		clips[&"Regrow"] = act
	elif model == OVERRIPE:
		clips[&"Fuse"] = act
	else:
		clips[&"Prepare"] = act
		clips[&"Contact"] = act
		if model == BRUTE:
			clips[&"Windup"] = act
	bank.install(scene,_player,clips)
	_accent = _skeleton.get_node_or_null(role+"_accent")


# Grunt exits use the original mesh and pigment at bind pose. The tumble,
# squash and bounce in finish_motion need no second animated skeleton.
func build_exit(source: Node3D, radius: float, soles: float) -> void:
	var skin: MeshInstance3D = source._skin
	_skin = MeshInstance3D.new()
	_skin.mesh = skin.mesh
	_skin.skeleton = NodePath()
	_skin.scale = Vector3.ONE * radius
	_skin.position.y = -soles
	for surface in skin.mesh.get_surface_count():
		_skin.set_surface_override_material(surface, skin.get_active_material(surface))
	add_child(_skin)
	set_process(false)


func has_clip(clip: StringName) -> bool:
	return _player != null and _player.has_animation(clip)


func set_pulsing(enabled: bool) -> void:
	_enabled = enabled
	set_process(enabled and (_resting or not _blisters.is_empty()))


func rest(delta: float) -> void:
	_last_step = Engine.get_process_frames()
	_idle_time = fposmod(_idle_time+delta,4.)
	var tick := floorf(_idle_time*24.)
	sample(&"Idle",tick/96.)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# Remote replicas and sleeping crowd members may not receive a movement
	# step every frame. Keep the idle clock alive without advancing it twice.
	if _resting and _last_step != Engine.get_process_frames():
		rest(delta)
	if _blisters.is_empty() or _resting or _clip == &"Fuse":
		return
	# Separate from distance-driven crawl so the pockets keep pulsing at rest.
	_pulse = fmod(_pulse + delta*6.8, TAU)
	for i in _blisters.size():
		var wave := 0.5 + 0.5 * sin(_pulse + i * 1.37)
		var size := 0.88 + 0.46 * wave * wave
		_skeleton.set_bone_pose_scale(_blisters[i], Vector3.ONE * size)


func sample(clip: StringName, phase: float) -> void:
	if (_clip == clip and _phase == phase) or not has_clip(clip):
		return
	if _clip != clip:
		_skeleton.reset_bone_poses()
		_player.play(clip)
		_clip = clip
		_resting = clip == &"Idle"
		set_pulsing(_enabled)
		if _accent:
			_accent.visible = clip in [&"Contact",&"Windup",&"Fuse",&"Roll",&"Regrow"]
	_phase = phase
	var at := _player.get_animation(clip).length*phase
	match clip:
		&"Prepare": at = 13.*phase/24.
		&"Contact":
			if source_model != OVERRIPE:
				at = lerpf(13.,48.,phase)/24.
		&"Windup": at = 25.*phase/24.
		&"Fuse": at = 27.*phase/24.
		&"Roll": at = 23.*phase/24.
		&"Regrow":
			at = (lerpf(23.,34.,phase/.24) if phase<.24 else lerpf(34.,48.,(phase-.24)/.76))/24.
	_player.seek(at,true)
	if _payload != null:
		if clip == &"Roll" and phase>.78:
			var from := _skeleton.get_bone_global_pose(_payload_joint)
			_skeleton.set_bone_global_pose(_payload_joint,from.interpolate_with(_release,smoothstep(.78,1.,phase)))
		_payload.visible = clip != &"Regrow" or at > 35./24.


func reset_pose() -> void:
	set_pulsing(false)
	if _player != null:
		_player.stop()
		_clip = &""
		_skeleton.reset_bone_poses()
		if _accent:
			_accent.hide()
	if _payload != null:
		_payload.hide()


func set_shadow(enabled: bool) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not enabled:
		mode = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _skin.cast_shadow != mode:
		_skin.cast_shadow = mode


static func body_capsule(radius: float, height: float) -> CapsuleShape3D:
	var key := Vector2(radius, height)
	if not _body_capsules.has(key):
		var shape := CapsuleShape3D.new()
		shape.radius = height * 0.5
		shape.height = radius * 1.96
		_body_capsules[key] = shape
	return _body_capsules[key]


# Independent visual after the gameplay body has been retired. No colliders or root
# motion on the enemy. Phase and facing are chosen identically on both peers.
enum Exit { SIDE_ROLL, HEEL_POP, HEAVY_DROP }

func finish_motion(style: int, side: float, radius: float, soles: float, t: float) -> void:
	var load_up := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.16, 0.38, t))
	var impact := smoothstep(0.58, 0.7, t) * (1.0 - smoothstep(0.7, 0.84, t))
	var turn := smoothstep(0.11, 0.73, t)
	var arc := clampf((t - 0.14) / 0.56, 0.0, 1.0)
	var hop := 4.0 * arc * (1.0 - arc)
	var rebound := sin(PI * clampf((t - 0.7) / 0.3, 0.0, 1.0))
	var heavy := style == Exit.HEAVY_DROP
	var roll := style == Exit.SIDE_ROLL
	var lean := (0.44 if heavy else (1.32 if roll else 0.26)) * side
	var pitch := (0.84 if roll else 1.48) * turn - 0.19 * load_up - 0.15 * rebound
	var facing := Basis(Vector3.UP, side * turn * 0.36) * Basis(Vector3.BACK, lean * turn) * Basis(Vector3.RIGHT, pitch)
	var squash := 1.0 - 0.15 * load_up - 0.28 * impact + 0.08 * hop
	var fade := 1.0 - 0.96 * smoothstep(0.79, 1.0, t)
	# An arm reaches the floor before the torso on the lateral tumble.
	var rest := 1.17 if heavy else (1.08 if roll else 1.01)
	var support := lerpf(soles, radius * rest, smoothstep(0.08, 0.44, t))
	var base := support * squash * fade
	var lift := radius * ((0.17 if heavy else (0.44 if roll else 0.92)) * hop + 0.16 * rebound)
	var travel := radius * (0.42 if heavy else 0.9) * smoothstep(0.12, 0.95, t)
	transform = Transform3D(facing.scaled(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)) * fade),
		Vector3(side * travel * (0.75 if roll else 0.23), base + lift - soles, travel))
	sample(&"Contact", clampf(t * 1.65, 0.0, 1.0))
