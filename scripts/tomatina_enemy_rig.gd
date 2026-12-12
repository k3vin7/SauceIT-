extends Node3D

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

var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _skin: MeshInstance3D
var _payload: MeshInstance3D
var _clip := &""
var _phase := -1.0
var _blisters := PackedInt32Array()
var _pulse := 0.0


func build(model: PackedScene, body_radius: float, soles: float) -> void:
	name = "TomatinaRig"
	var scene := model.instantiate() as Node3D
	scene.scale = Vector3.ONE * body_radius
	scene.position.y = -soles
	add_child(scene)
	_player = scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = scene.find_child("Skeleton3D", true, false) as Skeleton3D
	_skin = scene.find_child("Skin", true, false) as MeshInstance3D
	_payload = scene.find_child("PayloadFruit", true, false) as MeshInstance3D
	_skin.set_meta(&"tomatina_bind_radius", body_radius)
	_skin.custom_aabb = _skin.get_aabb().grow(0.33)
	if model == OVERRIPE:
		for i in 5:
			_blisters.append(_skeleton.find_bone("Blister%d" % i))
		_pulse = fmod(float(get_instance_id()), TAU)
	set_process(not _blisters.is_empty())
	if _payload != null:
		# This mesh becomes a different, independently painted actor on release.
		_payload.set_meta(&"cosmetic", true)
		_payload.custom_aabb = _payload.get_aabb().merge(
			AABB(Vector3(-1.10, 0.0, -3.6), Vector3(2.2, 2.65, 2.3)))
	if _player != null:
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		sample(&"Idle", 0.0)


func has_clip(clip: StringName) -> bool:
	return _player != null and _player.has_animation(clip)


func set_pulsing(enabled: bool) -> void:
	set_process(enabled and not _blisters.is_empty())


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# Separate from distance-driven crawl so the pockets keep pulsing at rest.
	_pulse = fmod(_pulse + delta * (17.0 if _clip == &"Fuse" else 6.8), TAU)
	for i in _blisters.size():
		var wave := 0.5 + 0.5 * sin(_pulse + i * 1.37)
		var size := 0.88 + 0.46 * wave * wave
		if _clip == &"Fuse":
			size += _phase * 0.38
		_skeleton.set_bone_pose_scale(_blisters[i], Vector3.ONE * size)


func sample(clip: StringName, phase: float) -> void:
	if (_clip == clip and _phase == phase) or not has_clip(clip):
		return
	if _clip != clip:
		_skeleton.reset_bone_poses()
		_player.play(clip)
		_clip = clip
	_phase = phase
	_player.seek(_player.get_animation(clip).length * phase, true)
	if _payload != null:
		# The new fruit stays buried inside the lid early in Regrow.
		_payload.visible = clip != &"Regrow" or phase > 0.46


func reset_pose() -> void:
	set_pulsing(false)
	if _player != null:
		_player.stop()
		_clip = &""
		_skeleton.reset_bone_poses()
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
