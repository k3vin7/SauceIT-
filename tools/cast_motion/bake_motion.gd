extends SceneTree
## Convert evaluated Blender deform matrices to the local axes of the shipped
## rigs. Run after export_motion.py. A missing bone or remap fails the bake.
const Motion := preload("res://scripts/cast_motion.gd")
const DROPS := preload("res://assets/enemies/Stage3_PopLote/scatter.gd").DROPS
const Chili := preload("res://scripts/texas_chili.gd")
const INBOX := "res://../outputs/Cast_Integration/raw/"
const OUT := "res://assets/motion"
const COMPONENTS := 17
var _raw: PackedFloat32Array
var _meta: Dictionary
var _bank: Motion
var _names: Array[String] = []
var _parents := PackedInt32Array()
var _global: Array[Transform3D] = []
var _ids := {}
var _scene: Node3D
var _sk: Skeleton3D
var _errors := 0
var _max_error := 0.0
var _counts := {}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var args := OS.get_cmdline_user_args()
	if args.has("all") or args.has("tube"):
		bake_tube()
		if args.size() == 1 and args.has("tube"):
			quit(_errors)
			return
	var complete := 0
	for filename in DirAccess.get_files_at(ProjectSettings.globalize_path(INBOX).simplify_path()):
		if not filename.ends_with(".json"):
			continue
		var id := filename.get_basename()
		if not args.has(id) and not args.has("all"):
			continue
		bake(id)
		complete += 1
		if _errors > 0:
			break
	if complete == 0 or args.has("all") and complete != 96:
		_errors += 1
	print("CAST_BAKE files=", complete, " errors=", _errors, " max_local_recompose=", _max_error, " clips=", _counts.size())
	quit(1 if _errors else 0)


func bake_tube() -> void:
	# Same falloff as the four camera studies. The cap and nozzle stay rigid.
	var tube := preload("res://assets/props/Production_SauceTube_S1/Production_SauceTube_S1.glb").instantiate()
	for part: MeshInstance3D in tube.find_children("*","MeshInstance3D",true,false):
		var mesh := ArrayMesh.new()
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		mesh.add_blend_shape("FingerPressure")
		for i in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(i)
			var pose := []
			pose.resize(Mesh.ARRAY_MAX)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
			for v in pos.size():
				var y := pos[v].y + part.position.y
				var pressure := smoothstep(.026,.199,y) * (1.-smoothstep(.44,.79,y))
				var squash := Vector3(1.-.131*pressure,1.,1.+.057*pressure)
				pos[v] *= squash
				normals[v] = (normals[v]/squash).normalized()
			pose[Mesh.ARRAY_VERTEX] = pos
			pose[Mesh.ARRAY_NORMAL] = normals
			pose[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [pose])
			mesh.surface_set_name(i,part.mesh.surface_get_name(i))
		var path := OUT + "/" + str(part.name) + ".res"
		if ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS) != OK:
			_errors += 1
		print("PRESSURE ",path," ",mesh.get_surface_count())
	tube.free()


func bake(id: String) -> void:
	print("BAKING ", id)
	_meta = JSON.parse_string(FileAccess.get_file_as_string(INBOX + id + ".json"))
	_raw = FileAccess.get_file_as_bytes(INBOX + id + ".bin").to_float32_array()
	_bank = Motion.new()
	_bank.resource_name = id
	_bank.actor = id
	_bank.seat_height = _meta.get("seat",0.)
	_bank.pressure = PackedFloat32Array(_meta.get("pressure",[]))
	if _meta.model.is_empty():
		_scene = Node3D.new()
		_sk = Skeleton3D.new()
		_sk.name = "Skeleton3D"
		_scene.add_child(_sk)
	else:
		_scene = load("res://assets/" + _meta.model).instantiate()
		_sk = _scene.find_child("Skeleton3D", true, false)
	_bank.rig_path = _scene.get_path_to(_sk)
	setup_rig()
	if id in ["Fair_13","Fair_14","Fair_15","Fair_16"]:
		var child := id == "Fair_15"
		fit_bench(.71 / (.71 if child else 1.) - _bank.seat_height, child)
	detect_shear()
	for key in _meta.layers:
		var mesh := build_layer(key)
		_bank.layers[key] = mesh
	for key in _meta.skins:
		rebind(key)
	for tag in _meta.clips:
		var anim := make_clip(tag)
		if id == "TX_Hiccup" and tag == "Act":
			anim = match_lob(anim)
		if id == "TX_PopLote":
			anim = match_scatter(anim, tag == "Act")
		_bank.add_animation(tag, anim)
		_counts[id + "/" + tag] = anim.get_track_count()
	_scene.free()
	if _errors > 0:
		return
	var path := Motion.PATH % id
	var err := ResourceSaver.save(_bank, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error(error_string(err))
		_errors += 1
		return
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Motion
	if not loaded or loaded.get_animation_list().size() != _meta.clips.size() or loaded.layers.size() != _bank.layers.size():
		push_error("Read-back error for " + id)
		_errors += 1
	print("OK ", id, " ", _bank.get_animation_list().size(), " clips, ", _bank.joints.size(), " new joints")


func absolute_pose(anim: Animation, bone: int, seconds: float) -> Transform3D:
	var result := Transform3D.IDENTITY
	while bone >= 0:
		result = Motion.pose(anim, bone * 3, seconds) * result
		bone = _parents[bone]
	return _scene.transform * result


# Hand visual ownership to the projectile on its first simulation tick. Only
# shrink the render attachment, never the root, collision mesh, or flight path.
func stow(anim: Animation, bone: int, at: float, until := INF, lead := .015) -> void:
	var track := 3 * bone + 2
	var tiny := Vector3.ONE * .000025
	if at > 0.:
		anim.scale_track_insert_key(track, at-lead, anim.scale_track_interpolate(track, at-lead))
	for n in anim.track_get_key_count(track):
		var t := anim.track_get_key_time(track, n)
		if t >= at and t <= until:
			anim.track_set_key_value(track, n, tiny)
	anim.scale_track_insert_key(track, at, tiny)


func match_lob(source: Animation) -> Animation:
	var release := 50. / 30.
	var anim := Motion.retime(source, PackedVector2Array([Vector2.ZERO, Vector2(12.,.94),
		Vector2(22.,release), Vector2(30.,2.12), Vector2(37.,4.25), Vector2(48.,208./30.)]))
	var dollop: int = _ids.Dollop
	var track := 3 * dollop
	# The release is measured from the feet. The artist rig is facing +Z.
	var handoff := absolute_pose(anim, _parents[dollop], release).affine_inverse() * Chili.RELEASE
	var launch := anim.position_track_interpolate(track, release-.22)
	for n in anim.track_get_key_count(track):
		var t := anim.track_get_key_time(track, n)
		if t > release-.22 and t < release+.01:
			anim.track_set_key_value(track, n, launch.lerp(handoff, smoothstep(release-.22,release-.018,t)))
		elif t >= release+.01 and t < 4.25:
			# The Blender arc is now the live projectile. Keep the invisible
			# pivot inside the bun until the sauce wells up again.
			anim.track_set_key_value(track, n, anim.position_track_interpolate(track, 4.25))
	anim.position_track_insert_key(track, release-.018, handoff)
	anim.position_track_insert_key(track, release, handoff)
	stow(anim, dollop, release, 4.25)
	return anim


func match_scatter(anim: Animation, shaking: bool) -> Animation:
	if shaking:
		anim = Motion.retime(anim, PackedVector2Array([Vector2.ZERO,Vector2(12.,.60),
			Vector2(17.,.98),Vector2(25.,2.33),Vector2(33.,3.64),Vector2(48.,5.2)]))
		_bank.release_points.resize(DROPS.size())
	# Keep all 36 release times and landings in scatter.gd. Sample the new
	# pivots once, including the three larger belly kernels and the very top.
	for i in DROPS.size():
		var name := "Kernel.%02d" % i
		if i >= 32 and i <= 34:
			name = ["Seed.Outer.R","Seed.Outer.L","Seed.Heart"][i-32]
		var bone: int = _ids[name]
		var at: float = DROPS[i][0] if shaking else 0.
		if shaking:
			_bank.release_points[i] = absolute_pose(anim, bone, at).origin
		stow(anim, bone, at)
	stow(anim, _ids.Crema, 82./30. if shaking else 0., INF, .19)
	return anim


func joint(key: String) -> String:
	if key == "Body" and _meta.style == "player":
		return "Body_2"
	return key


func setup_rig() -> void:
	_names.clear()
	_ids.clear()
	_global.clear()
	_parents.clear()
	for row in _meta.joints:
		var key := joint(row[0])
		_ids[key] = _names.size()
		_names.append(key)
		var center := Vector3(row[2],row[3],row[4])
		var bone := _sk.find_bone(key)
		if bone < 0:
			var parent := joint(row[1])
			var local := Transform3D(Basis.IDENTITY, center)
			var index := _sk.add_bone(key)
			if not parent.is_empty():
				assert(_ids.has(parent), str(_bank.actor,key,parent))
				var p := _sk.find_bone(parent)
				_sk.set_bone_parent(index, p)
				local = _sk.get_bone_global_rest(p).affine_inverse() * local
			_sk.set_bone_rest(index, local)
			_bank.joints[key] = [parent,local]
		elif _sk.get_bone_global_rest(bone).origin.distance_to(center) > .001:
			push_error("Mismatched rest position %s / %s" % [_bank.actor, key])
			_errors += 1
	_bank.binding = Skin.new()
	for key in _names:
		var bone := _sk.find_bone(key)
		var parent := _sk.get_bone_parent(bone)
		_parents.append(-1 if parent < 0 else _ids[String(_sk.get_bone_name(parent))])
		var rest := _sk.get_bone_global_rest(bone)
		_global.append(rest)
		_bank.binding.add_named_bind(key, rest.affine_inverse())


func vector(k: int) -> Vector3:
	return Vector3(_raw[k], _raw[k+1], _raw[k+2])


func transform(k: int) -> Transform3D:
	return Transform3D(Basis(vector(k), vector(k+3), vector(k+6)), vector(k+9))


func build_layer(key: String) -> ArrayMesh:
	var src: Array = _meta.layers[key]
	var start := int(src[0])
	var count := int(src[1]) / COMPONENTS
	var pos := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for index in count:
		var p := start + index * COMPONENTS
		pos.append(vector(p))
		normals.append(vector(p+3))
		colors.append(Color(_raw[p+6],_raw[p+7],_raw[p+8]).linear_to_srgb())
		for j in 4:
			bones.append(int(_raw[p+9+j]))
			weights.append(_raw[p+13+j])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .42 if key == "accent" else .69
	if _bank.actor == "Office_Doctor":
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.surface_set_material(0,mat)
	mesh.resource_name = _bank.actor + "_" + key
	return mesh


func nearest_index(pos: Vector3, table: Dictionary) -> int:
	var center := Vector3i((pos * 3000.).round())
	var best := -1
	var distance := .00038 ** 2
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				var bucket: Array = table.get(center+Vector3i(x,y,z),[])
				for i in bucket:
					var d := pos.distance_squared_to(vector(i))
					if d < distance:
						best = i
						distance = d
	return best


func rebind(key: String) -> void:
	var src: Array = _meta.skins[key]
	var table := {}
	for i in range(int(src[0]), int(src[0]+src[1]), 11):
		var cell := Vector3i((vector(i)*3000.).round())
		if not table.has(cell):
			table[cell] = []
		table[cell].append(i)
	var part := _scene.find_child(key, true, false) as MeshInstance3D
	assert(part and part.skin, _bank.actor + " / " + key)
	var original := part.mesh
	var skin := part.skin.duplicate() as Skin
	var remap := PackedInt32Array()
	for j in _names.size():
		var id := _sk.find_bone(_names[j])
		var index := -1
		for b in skin.get_bind_count():
			if String(skin.get_bind_name(b)) == _names[j] or skin.get_bind_name(b).is_empty() and skin.get_bind_bone(b) == id:
				index = b
				break
		if index < 0:
			index = skin.get_bind_count()
			skin.add_named_bind(_names[j], _global[j].affine_inverse())
		remap.append(index)
	var replacement := ArrayMesh.new()
	var matched := 0
	var used := {}
	for s in original.get_surface_count():
		var arrays := original.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := bones.size() / pos.size()
		assert(stride == 4 or stride == 8)
		for i in pos.size():
			var match_at := nearest_index(pos[i],table)
			if match_at < 0:
				continue
			matched += 1
			for j in stride:
				var dest := i * stride + j
				var b := int(_raw[match_at+3+j]) if j<4 else 0
				bones[dest] = remap[b]
				weights[dest] = _raw[match_at+7+j] if j<4 else 0.
				if weights[dest] > .0001:
					used[_names[b]] = true
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		var flags: int = original.surface_get_format(s) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		replacement.add_surface_from_arrays(original.surface_get_primitive_type(s), arrays, [], {}, flags)
		replacement.surface_set_name(s, original.surface_get_name(s))
	replacement.resource_name = key
	_bank.skins[key] = [replacement,skin]
	print("SKIN ",_bank.actor, " ",key, " ",matched," matches from ",int(src[1])/11," vertices ",used.keys())
	if not matched:
		_errors += 1
		push_error("No weighted vertices in " + key)


func add_track(clip: Animation, path: NodePath, kind: Animation.TrackType, values: Array, rate: int, constant: bool) -> void:
	var track := clip.add_track(kind)
	clip.track_set_path(track,path)
	for i in (1 if constant else values.size()):
		clip.track_insert_key(track, float(i) / rate, values[i])


func store_transform(k: int, pose: Transform3D) -> void:
	for axis in 4:
		var v := pose.basis[axis] if axis < 3 else pose.origin
		for row in 3:
			_raw[k+axis*3+row] = v[row]


func fit_bench(lift: float, child: bool) -> void:
	# The game's bench is higher than the dressing-room stool. Rotate both
	# thighs down, leaving shin orientation, feet and the hand props intact.
	var up := Transform3D(Basis.IDENTITY,Vector3.UP*lift)
	for spec: Array in _meta.clips.values():
		for i in int(spec[1]):
			var base := int(spec[0])+i*12*_names.size()
			for j in _names.size():
				var key := _names[j]
				if key == "Root" or key.begins_with("Thigh.") or key.begins_with("Foot.") or key.begins_with("Shin."):
					continue
				store_transform(base+12*j,up*transform(base+12*j))
			for side in ["L","R"]:
				var hip: int = _ids["Thigh."+side]
				var shin: int = _ids["Shin."+side]
				var foot: int = _ids["Foot."+side]
				var a := transform(base+hip*12)*_global[hip].origin
				var b := transform(base+shin*12)*_global[shin].origin
				if child:
					# A small passenger cannot plant her feet on a full-height
					# bench. Keep the thighs on top and swing from each knee.
					var phase := TAU * i / (float(spec[1])-1.)
					var arc := (.16 if side == "L" else -.125) * sin(phase*3.) * (.76 + .24*cos(phase))
					var swing := Basis(Vector3.RIGHT,arc)
					var hang := Transform3D(swing, up*b - swing*b)
					store_transform(base+12*hip,up*transform(base+12*hip))
					store_transform(base+12*shin,hang*transform(base+12*shin))
					store_transform(base+12*foot,hang*transform(base+12*foot))
					continue
				var v := b-a
				var bend := atan2(v.y,v.z)-asin(clampf((v.y-lift)/Vector2(v.y,v.z).length(),-.995,.995))
				var rot := Basis(Vector3.RIGHT,bend)
				var thigh := Transform3D(rot,up*a-rot*a)
				var low := Transform3D(Basis.IDENTITY,thigh*b-b)
				store_transform(base+12*hip,thigh*transform(base+12*hip))
				store_transform(base+12*shin,low*transform(base+12*shin))
				store_transform(base+12*foot,low*transform(base+12*foot))


func local_pose(base: int, j: int) -> Transform3D:
	var p := _parents[j]
	var pose := transform(base+12*j) * _global[j]
	if p < 0:
		return pose
	return (transform(base+12*p) * _global[p]).affine_inverse() * pose


func detect_shear() -> void:
	for spec: Array in _meta.clips.values():
		for j in _names.size():
			if _bank.adapters.has(_names[j]):
				continue
			for i in int(spec[1]):
				var a := local_pose(int(spec[0])+i*12*_names.size(),j).basis
				var g := a.transposed() * a
				if maxf(absf(g.x.y),maxf(absf(g.x.z),absf(g.y.z))) > .00018:
					_bank.adapters[_names[j]] = "ScaleAxis." + _names[j]
					break


# Blender's IK and inherited squash can produce shear. Godot stores TRS
# only. Diagonalise A * A^T in the previous frame's axes (small Jacobi
# rotations) and factor the basis into two exact rotation/scale tracks.
func principal_axes(a: Basis, previous: Basis) -> Basis:
	var eigen := previous
	var gram := a * a.transposed()
	for sweep in 5:
		var changed := false
		for i in 3:
			var j := (i+1) % 3
			var off := eigen[i].dot(gram * eigen[j])
			if absf(off) < .00000045:
				continue
			changed = true
			var diff := eigen[i].dot(gram * eigen[i]) - eigen[j].dot(gram * eigen[j])
			var phi := .5 * atan2(2.*off,diff)
			if absf(phi) > PI*.25:
				phi -= signf(phi)*PI*.5
			var x := eigen[i]
			var y := eigen[j]
			eigen[i] = x*cos(phi) + y*sin(phi)
			eigen[j] = y*cos(phi) - x*sin(phi)
		if not changed:
			break
	return eigen.orthonormalized()


func make_clip(tag: String) -> Animation:
	var spec: Array = _meta.clips[tag]
	var start := int(spec[0])
	var count := int(spec[1])
	var rate := int(spec[2])
	var clip := Animation.new()
	clip.resource_name = _bank.actor + "_" + tag
	clip.step = 1. / rate
	clip.length = (count-1.) / rate
	if spec[3] and tag != "Act":
		clip.loop_mode = Animation.LOOP_LINEAR
	var path := String(_bank.rig_path)
	if _meta.style == "player":
		path = "Model/" + path
	for j in _names.size():
		var positions := []
		var scales := []
		var rotations := []
		var axes := Basis.IDENTITY
		var helpers := []
		var stretch := []
		var adapted := _bank.adapters.has(_names[j])
		var fixed_pos := true
		var fixed_rot := true
		var fixed_scale := true
		for i in count:
			var base := start + 12*i*_names.size()
			var local := local_pose(base,j)
			if adapted:
				axes = principal_axes(local.basis,axes)
				var lengths := (local.basis.transposed()*axes).get_scale()
				var axis_rot := axes.get_rotation_quaternion()
				if i and axis_rot.dot(helpers[-1]) < 0.:
					axis_rot = -axis_rot
				helpers.append(axis_rot)
				stretch.append(lengths)
				local = Transform3D(axes.scaled_local(lengths).inverse(),Vector3.ZERO) * local
			var size := local.basis.get_scale()
			var rot := local.basis.get_rotation_quaternion().normalized()
			if i:
				if rot.dot(rotations[-1]) < 0.:
					rot = -rot
				fixed_pos = fixed_pos and local.origin.distance_squared_to(positions[0]) < 1e-12
				fixed_rot = fixed_rot and (rot - Quaternion(rotations[0])).length_squared() < 1e-12
				fixed_scale = fixed_scale and size.distance_squared_to(scales[0]) < 1e-12
			assert(size.is_finite() and rot.is_finite() and local.origin.is_finite())
			var check := Basis(rot).scaled_local(size)
			for axis in 3:
				_max_error = maxf(_max_error,local.basis[axis].distance_to(check[axis]))
			positions.append(local.origin)
			rotations.append(rot)
			scales.append(size)
		var target := NodePath(path + ":" + _names[j])
		add_track(clip,target,Animation.TYPE_POSITION_3D,positions,rate,fixed_pos)
		add_track(clip,target,Animation.TYPE_ROTATION_3D,rotations,rate,fixed_rot)
		add_track(clip,target,Animation.TYPE_SCALE_3D,scales,rate,fixed_scale)
		if adapted:
			var helper := NodePath(path + ":" + _bank.adapters[_names[j]])
			add_track(clip,helper,Animation.TYPE_ROTATION_3D,helpers,rate,false)
			add_track(clip,helper,Animation.TYPE_SCALE_3D,stretch,rate,false)
	return clip
