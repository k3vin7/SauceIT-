extends AnimationLibrary
## Local-space performances converted from the approved Cast_Motion files.
## The imported models still own their original hit geometry and their materials.

const PATH := "res://assets/motion/%s.res"
const TAG := &"cast_motion"
const LAYER := &"cast_layer"
const ACTION := &"Act"
const REST := &"Idle"

@export_storage var actor: String
@export_storage var joints := {}
@export_storage var adapters := {}
@export_storage var layers := {}
@export_storage var skins := {}
@export_storage var binding: Skin
@export_storage var pressure := PackedFloat32Array()
@export_storage var release_points := PackedVector3Array()
@export_storage var seat_height := 0.0
@export_storage var rig_path: NodePath
var _mapped := {}


static func library(id: String) -> AnimationLibrary:
	return load(PATH % id) as AnimationLibrary


static func is_decoration(node: Node) -> bool:
	return node.has_meta(LAYER) and node.get_meta(LAYER) != "body"


## Animated joints have position / rotation / scale in that order. Helpers
## for sheared axes have only rotation and scale and stay on the base clip.
static func channels(rig: Skeleton3D, clip: Animation) -> Dictionary:
	var result := {}
	for i in clip.get_track_count():
		if clip.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var key := clip.track_get_path(i).get_subname(0)
		var bone := rig.find_bone(key)
		if bone >= 0:
			result[bone] = i
	return result


static func pose(clip: Animation, i: int, at: float) -> Transform3D:
	var rot := clip.rotation_track_interpolate(i+1,at)
	var size := clip.scale_track_interpolate(i+2,at)
	return Transform3D(Basis(rot).scaled_local(size), clip.position_track_interpolate(i,at))


static func layer(rig: Skeleton3D, clip: Animation, table: Dictionary, at: float, weight := 1.) -> void:
	for j: int in table:
		var target := pose(clip, table[j], at)
		if weight < 1.:
			target = rig.get_bone_pose(j).interpolate_with(target,weight)
		rig.set_bone_pose(j,target)


func timed(tag: StringName, map: PackedVector2Array, cyclic := false, key := ACTION) -> Animation:
	var cache_key := str(tag, "/", key, "/", map, "/", cyclic)
	if not _mapped.has(cache_key):
		_mapped[cache_key] = retime(get_animation(key), map, cyclic)
	return _mapped[cache_key]


## Native walk, death or cinematic clips have no keys for the new joints.
## Restore those explicitly, including interrupted accents and scale helpers.
func native(clip: Animation, prefix := "") -> Animation:
	if joints.is_empty() and adapters.is_empty():
		return clip
	if _mapped.has(clip):
		return _mapped[clip]
	var result := clip.duplicate() as Animation
	var rest := joints.duplicate()
	for key in adapters.values():
		rest[key] = ["", Transform3D.IDENTITY]
	for key in rest:
		var path := NodePath(prefix + String(rig_path) + ":" + key)
		var xform: Transform3D = rest[key][1]
		var size := Vector3.ONE*.000025 if _is_effect(key) else xform.basis.get_scale()
		for kind in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D]:
			if result.find_track(path,kind) != -1:
				continue
			var track := result.add_track(kind)
			result.track_set_path(track,path)
			match kind:
				Animation.TYPE_POSITION_3D: result.position_track_insert_key(track,0.,xform.origin)
				Animation.TYPE_ROTATION_3D: result.rotation_track_insert_key(track,0.,xform.basis.get_rotation_quaternion())
				Animation.TYPE_SCALE_3D: result.scale_track_insert_key(track,0.,size)
	_mapped[clip] = result
	return result


func install(model: Node3D, player: AnimationPlayer, clips: Dictionary, reset := true) -> Skeleton3D:
	var sk := attach(model)
	var overrides := clips.duplicate()
	if reset and player.has_animation_library(&""):
		for key in player.get_animation_library(&"").get_animation_list():
			if not overrides.has(key):
				overrides[key] = native(player.get_animation(key))
	replace(player,overrides)
	return sk


## The same exported clip can have different contact/release times in combat
## and the studio. The vector maps contain (source frame offset, game seconds).
static func retime(source: Animation, map: PackedVector2Array, cyclic := false) -> Animation:
	var result := source.duplicate() as Animation
	result.loop_mode = Animation.LOOP_LINEAR if cyclic else Animation.LOOP_NONE
	result.length = map[-1].y
	for track in source.get_track_count():
		# Move keys beyond the original range first so no key can overwrite a neighbour.
		var size := source.track_get_key_count(track)
		var shift := result.length + source.length + 1.
		for index in range(size - 1, -1, -1):
			result.track_set_key_time(track, index, shift + source.track_get_key_time(track, index))
		var to := 1
		for index in size:
			var frame := source.track_get_key_time(track, index) * 24.
			while to < map.size() - 1 and frame > map[to].x:
				to += 1
			var part := clampf(inverse_lerp(map[to-1].x, map[to].x, frame), 0., 1.)
			result.track_set_key_time(track, index, lerpf(map[to-1].y, map[to].y, part))
	return result


## Preserve the names used by the movement controller and cutscene clock.
## Never edit imported libraries in place. Instances may have different roles.
static func replace(player: AnimationPlayer, clips: Dictionary) -> void:
	var mixed := AnimationLibrary.new()
	if player.has_animation_library(&""):
		var old := player.get_animation_library(&"")
		for key in old.get_animation_list():
			if not clips.has(key):
				mixed.add_animation(key, old.get_animation(key))
		player.remove_animation_library(&"")
	for key in clips:
		mixed.add_animation(key, clips[key])
	player.add_animation_library(&"", mixed)


func attach(model: Node3D, prefix := "") -> Skeleton3D:
	var rig := model.get_node_or_null(rig_path) as Skeleton3D
	if not rig:
		assert(rig_path == ^"Skeleton3D", "Wrong model root for " + actor)
		rig = Skeleton3D.new()
		rig.name = "Skeleton3D"
		model.add_child(rig)
	if rig.has_meta(actor):
		return rig
	rig.set_meta(actor, true)
	# Keep the bank (and shared retimes) alive only while that role is present.
	model.set_meta("library_" + actor, self)
	for key in joints:
		var rest: Array = joints[key]
		var id := rig.add_bone(key)
		if not str(rest[0]).is_empty():
			var parent := rig.find_bone(rest[0])
			assert(parent >= 0)
			rig.set_bone_parent(id, parent)
		rig.set_bone_rest(id, rest[1])
		rig.reset_bone_pose(id)
		if _is_effect(key):
			rig.set_bone_pose_scale(id, Vector3.ONE * .000025)
	# Insert a second set of axes at the parent pivot. Identity at rest keeps
	# imported clips, bind transforms and original bone indices unchanged.
	for key in adapters:
		var target := rig.find_bone(key)
		var joint := rig.add_bone(adapters[key])
		rig.set_bone_parent(joint, rig.get_bone_parent(target))
		rig.set_bone_parent(target, joint)
		rig.set_bone_rest(joint, Transform3D.IDENTITY)
		rig.reset_bone_pose(joint)
	for key in skins:
		var piece := model.find_child(key, true, false) as MeshInstance3D
		assert(piece != null)
		var data: Array = skins[key]
		var mesh: ArrayMesh = data[0]
		for i in mesh.get_surface_count():
			if not mesh.surface_get_material(i):
				mesh.surface_set_material(i, piece.mesh.surface_get_material(i))
		piece.mesh = mesh
		piece.skin = data[1]
	for key in layers:
		var piece := MeshInstance3D.new()
		piece.name = prefix + actor + "_" + key
		piece.mesh = layers[key]
		piece.skin = binding
		piece.skeleton = ^".."
		piece.extra_cull_margin = 2.
		piece.set_meta(LAYER, key)
		if key != "body":
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.set_meta(&"cosmetic", true)
		rig.add_child(piece)
	if actor == "Street_Toast":
		for side in ["L","R"]:
			model.find_child("*_Eye_" + side, true, false).hide()
	model.set_meta(TAG, actor)
	return rig


static func _is_effect(key: String) -> bool:
	return key.begins_with("FX.") or key.begins_with("Stage.")


func standalone(model: Node3D) -> AnimationPlayer:
	attach(model)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model.add_child(player)
	player.add_animation_library(&"", self)
	return player


func squeeze(frame: float) -> float:
	var a := clampf(frame, 0., pressure.size()-1)
	var j := int(a)
	return lerpf(pressure[j], pressure[mini(j+1,pressure.size()-1)], a-j)
