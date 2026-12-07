extends Node3D
## View-only copy of the avatar's arm skin, driven by the camera grip poses.
const VIEWMODEL_LAYER := 17

var shooter
var world
var _source: Skeleton3D
var _rig: Skeleton3D
var _arms: Array[PackedInt32Array] = []
var _hand_children: Array[PackedInt32Array] = []
var _hand_centres: Array[Dictionary] = []
var _socket: int
var _muzzle: int


func configure(owner_shooter, owner_world) -> void:
	shooter = owner_shooter
	world = owner_world


func _rebuild() -> void:
	if is_instance_valid(_rig):
		remove_child(_rig)
		_rig.queue_free()
	_source = null
	_rig = null
	_arms.clear()
	_hand_children.clear()
	_hand_centres.clear()
	var visual: Node3D = shooter.player_visual
	if not is_instance_valid(visual):
		return
	var skeletons := visual.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	_source = skeletons[0] as Skeleton3D

	var arm_bones := {}
	for side in ["Left", "Right"]:
		var chain := PackedInt32Array()
		for joint in ["Arm", "ForeArm", "Hand"]:
			var index := _source.find_bone("mixamorig_" + side + joint)
			if index < 0:
				return
			chain.append(index)
			arm_bones[index] = true
		_arms.append(chain)
		var fingers := PackedInt32Array()
		var pending := _source.get_bone_children(chain[2])
		while not pending.is_empty():
			var bone := pending[-1]
			pending.resize(pending.size() - 1)
			arm_bones[bone] = true
			fingers.append(bone)
			pending.append_array(_source.get_bone_children(bone))
		_hand_children.append(fingers)
		_hand_centres.append({})
	_socket = _source.find_bone("SauceTubeSocket")
	_muzzle = _source.find_bone("SauceTubeMuzzle")
	var rig := Skeleton3D.new()
	rig.name = "ArmSkin"
	for index in _source.get_bone_count():
		rig.add_bone(_source.get_bone_name(index))
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if part.skin == null or part.mesh == null or String(part.name).contains("Sauce"):
			continue
		var mesh := _arm_mesh(part, arm_bones)
		if mesh.get_surface_count() == 0:
			continue
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.skin = part.skin
		view.skeleton = NodePath("..")
		view.layers = 1 << (VIEWMODEL_LAYER - 1)
		view.custom_aabb = AABB(Vector3(-1.5, -1.5, -2.0), Vector3(3, 3, 4))
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(view)
	if rig.get_child_count() == 0:
		rig.free()
		return
	_rig = rig
	add_child(_rig)


func _arm_mesh(part: MeshInstance3D, arm_bones: Dictionary) -> ArrayMesh:
	var output := ArrayMesh.new()
	var binds := PackedInt32Array()
	for bind in part.skin.get_bind_count():
		var bone := part.skin.get_bind_bone(bind)
		if bone < 0:
			bone = _source.find_bone(part.skin.get_bind_name(bind))
		binds.append(bone)
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if vertices.is_empty() or bones.is_empty():
			continue
		@warning_ignore("integer_division")
		var stride := bones.size() / vertices.size()
		var shares := PackedFloat32Array()
		shares.resize(vertices.size())
		for vertex in vertices.size():
			for slot in stride:
				var offset := vertex * stride + slot
				if weights[offset] > 0.0 and arm_bones.has(binds[bones[offset]]):
					shares[vertex] += weights[offset]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		var remap := {}
		var selected := PackedInt32Array()
		for start in range(0, indices.size(), 3):
			var a := indices[start]
			var b := indices[start + 1]
			var c := indices[start + 2]
			if minf(shares[a], minf(shares[b], shares[c])) < 0.22 \
					or shares[a] + shares[b] + shares[c] < 1.95:
				continue
			for vertex: int in [a, b, c]:
				if not remap.has(vertex):
					remap[vertex] = selected.size()
					selected.append(vertex)
				keep.append(remap[vertex])
		if keep.is_empty():
			continue
		# Some of the source fingertips are still weighted to the forearm.
		# Carry points beyond the wrist with the hand when the close-up elbow bends.
		for chain in _arms:
			var fore_bind := binds.find(chain[1])
			var hand_bind := binds.find(chain[2])
			if mini(fore_bind, hand_bind) < 0:
				continue
			var fore_rest := _source.get_bone_global_rest(chain[1])
			var wrist := _source.get_bone_global_rest(chain[2]).origin
			var axis := wrist - fore_rest.origin
			var mesh_to_rest := fore_rest * part.skin.get_bind_pose(fore_bind)
			for vertex in selected:
				if (mesh_to_rest * vertices[vertex] - wrist).dot(axis) <= axis.length_squared() * .08:
					continue
				for slot in stride:
					var offset := vertex * stride + slot
					if bones[offset] == fore_bind:
						bones[offset] = hand_bind
		for vertex in selected:
			var main_bind := -1
			var main_weight := 0.0
			for slot in stride:
				var offset := vertex * stride + slot
				if weights[offset] > main_weight and arm_bones.has(binds[bones[offset]]):
					main_weight = weights[offset]
					main_bind = bones[offset]
			var main_bone := binds[main_bind]
			for side in _arms.size():
				if main_bone == _arms[side][2] or _hand_children[side].has(main_bone):
					var local_point := part.skin.get_bind_pose(main_bind) * vertices[vertex]
					var total: Vector4 = _hand_centres[side].get(main_bone, Vector4.ZERO)
					_hand_centres[side][main_bone] = total + Vector4(local_point.x, local_point.y, local_point.z, 1)
			for slot in stride:
				var offset := vertex * stride + slot
				if not arm_bones.has(binds[bones[offset]]):
					bones[offset] = main_bind
		arrays[Mesh.ARRAY_BONES] = bones
		for field in Mesh.ARRAY_INDEX:
			if arrays[field] == null:
				continue
			var original = arrays[field]
			@warning_ignore("integer_division")
			var width: int = original.size() / vertices.size()
			var compact = original.slice(0, 0)
			for vertex in selected:
				for component in width:
					compact.append(original[vertex * width + component])
			arrays[field] = compact
		arrays[Mesh.ARRAY_INDEX] = keep
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride == 8 else 0
		output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		output.surface_set_material(output.get_surface_count() - 1, part.get_active_material(surface))
	return output


func refresh_pose(hose_nozzle: Node3D) -> void:
	if shooter == null or not is_instance_valid(shooter.player):
		return
	var holding_hose := is_instance_valid(hose_nozzle)
	visible = shooter.is_local and world._first_person and shooter.player.state == MayoPlayer.State.NORMAL \
		and not world.is_cinematic_active() and (holding_hose or shooter.weapon.visible \
			or world.selected_item_slot(shooter.peer_id) > 0)
	if not visible:
		return
	if not is_instance_valid(_source) or not shooter.player_visual.is_ancestor_of(_source):
		_rebuild()
	if _rig == null:
		return

	var sway: Transform3D = shooter.weapon_sway.transform
	transform = Transform3D.IDENTITY if holding_hose else world.first_person_visual_transform(shooter)
	var hose_pose := Transform3D.IDENTITY
	if holding_hose:
		hose_pose = hose_nozzle.transform * (hose_nozzle.get_child(0) as Node3D).transform
	# The source rig looks along +Z; the camera and tube look along -Z.
	var facing := Basis(Vector3.UP, PI)
	var socket_frame := facing
	var socket_origin := Vector3.ZERO
	var scale_factor := _source.global_basis.get_scale().x * .35
	if _socket >= 0 and _muzzle >= 0:
		socket_origin = _source.get_bone_global_pose(_socket).origin
		var along := _source.get_bone_global_pose(_muzzle).origin - socket_origin
		socket_frame = Basis.looking_at(along, Vector3.UP if absf(along.normalized().y) < .96 else Vector3.BACK)
		# The close-up tube is smaller than the avatar's world-space tube.
		scale_factor = float(world.bottle_length) / along.length()
	var axes := (hose_pose.basis if holding_hose else sway.basis).orthonormalized() * socket_frame.transposed()
	var scaled := axes.scaled_local(Vector3.ONE * scale_factor)
	var frame := Transform3D(scaled, sway.origin - scaled * socket_origin)
	for side in 2:
		var chain := _arms[side]
		var across := -1.0 if side == 0 else 1.0
		var shoulder := Vector3(across * .31, -.43, .34)
		var elbow := Vector3(across * .22, -.23, .15)
		var centre := frame * _hand_centre(side)
		var hand := sway * Vector3(across * .07, -.024, -.14 if side == 0 else -.075)
		if holding_hose:
			var marker: Node3D = world._hose_nozzle_marker(hose_nozzle, "LeftGrip" if side == 0 else "RightGrip")
			hand = (hose_pose * marker.transform).origin
		elif side == 1:
			hand = _action_hand(hand, shoulder)
		elbow += (hand - sway * Vector3(across * .07, -.024, -.11)) * .35
		var offset := hand - centre
		for joint in chain.size():
			var bone := chain[joint]
			var pose := frame * _source.get_bone_global_pose(bone)
			if joint == 2:
				pose.origin += offset
			else:
				var source_next := frame * _source.get_bone_global_pose(chain[joint + 1]).origin
				var start := shoulder if joint == 0 else elbow
				var end := elbow if joint == 0 else frame * _source.get_bone_global_pose(chain[2]).origin + offset
				pose = _fit_segment(pose, source_next, start, end)
			_rig.set_bone_global_pose(bone, pose)
		for finger in _hand_children[side]:
			var pose := frame * _source.get_bone_global_pose(finger)
			pose.origin += offset
			_rig.set_bone_global_pose(finger, pose)


func _hand_centre(side: int) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0.0
	for bone: int in _hand_centres[side]:
		var data: Vector4 = _hand_centres[side][bone]
		var pose := _source.get_bone_global_pose(bone)
		sum += pose.basis * Vector3(data.x, data.y, data.z) + pose.origin * data.w
		count += data.w
	return sum / count if count > 0 else _source.get_bone_global_pose(_arms[side][2]).origin


func _fit_segment(pose: Transform3D, next: Vector3, start: Vector3, end: Vector3) -> Transform3D:
	var direction := (end - start).normalized()
	var original := next - pose.origin
	var turn := Basis(Quaternion(original.normalized(), direction))
	var fit := turn * pose.basis
	var length_ratio := start.distance_to(end) / maxf(original.length(), .001)
	for axis in 3:
		fit[axis] += direction * fit[axis].dot(direction) * (length_ratio - 1.0)
	return Transform3D(fit, start)


func _action_hand(hand: Vector3, shoulder: Vector3) -> Vector3:
	var motion = shooter.procedural_motion
	if is_instance_valid(motion):
		var held = world.held_object(shooter.peer_id)
		if world.selected_item_slot(shooter.peer_id) > 0 and is_instance_valid(held):
			hand = to_local(held.global_position) + Vector3(0, -.08, .10)
		if motion.reach_left > 0.0:
			var reach := shoulder + (to_local(motion.reach_world) - shoulder).limit_length(.65)
			hand = hand.lerp(reach, sin((1.0 - motion.reach_left / .48) * PI))
		if motion.eat_left > 0.0:
			hand = hand.lerp(Vector3(-.15, .08, .05), sin(motion.eat_left / .48 * PI))
		var throw_left: float = world._item_throw_time.get(shooter.peer_id, 0.0)
		hand.z -= sin(clampf(throw_left / .30, 0.0, 1.0) * PI) * .22
	if shooter.player.wipe_timer > 0.0:
		return Vector3(-.20 + sin(Time.get_ticks_msec() * .018) * .12, .12, -.12)
	return hand
