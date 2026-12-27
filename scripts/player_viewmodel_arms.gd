extends Node3D
## Reuse the complete, closed, weighted arm mesh. No triangle selection or cutting.
const VIEWMODEL_LAYER := 17
const Grasp = preload("res://assets/players/SquadRig/grasp.gd")
var shooter
var world
var _source: Skeleton3D
var _rig: Skeleton3D
## 1인칭 팔에 낀 장갑의 메시(3인칭 몸의 `CosmeticShell` 장갑과 같은 것). 몸의 장갑이 바뀌면 다시 짓는다.
var _gloves: Mesh

func configure(owner_shooter, owner_world) -> void:
	shooter = owner_shooter
	world = owner_world

func _rebuild() -> void:
	if is_instance_valid(_rig):
		remove_child(_rig)
		_rig.queue_free()
	_source = shooter.player_visual.find_children("*","Skeleton3D",true,false)[0]
	_rig = Skeleton3D.new()
	_rig.name = "CameraSkeleton"
	add_child(_rig)
	for k in _source.get_bone_count():
		_rig.add_bone(_source.get_bone_name(k))
		_rig.set_bone_parent(k,_source.get_bone_parent(k))
		_rig.set_bone_rest(k,_source.get_bone_rest(k))
	_rig.reset_bone_poses()
	var part:=_source.get_node("ArmSkin") as MeshInstance3D
	var view:=MeshInstance3D.new()
	view.mesh=part.mesh
	view.skin=part.skin
	for k in part.mesh.get_surface_count():
		view.set_surface_override_material(k,part.get_surface_override_material(k))
	view.skeleton=NodePath("..")
	view.layers=1 << (VIEWMODEL_LAYER - 1)
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb=AABB(Vector3(-3,-3,-3),Vector3(6,6,6))
	_rig.add_child(view)
	# 장갑: 몸의 장갑 껍질을 같은 Skin으로 이 뼈대에 단다(재질은 껍질 메시에 들어 있다).
	var worn:=CosmeticShell.worn_gloves(_source)
	_gloves=worn.mesh if worn!=null else null
	if worn!=null:
		var gloves:=MeshInstance3D.new()
		gloves.name="Gloves"
		gloves.mesh=worn.mesh
		gloves.skin=worn.skin
		gloves.skeleton=NodePath("..")
		gloves.layers=view.layers
		gloves.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gloves.custom_aabb=view.custom_aabb
		_rig.add_child(gloves)

func refresh_pose(hose_nozzle:Node3D) -> void:
	var hose:=is_instance_valid(hose_nozzle)
	var bottle:bool=shooter.weapon.visible and not hose
	visible=shooter.is_local and world._first_person and shooter.player.state==MayoPlayer.State.NORMAL and not world.is_cinematic_active() and not world.tomatina_supply_intro_active()
	if not visible:
		return
	if not is_instance_valid(_source) or not shooter.player_visual.is_ancestor_of(_source):
		_rebuild()
	else:
		var worn:=CosmeticShell.worn_gloves(_source)
		if (worn.mesh if worn!=null else null)!=_gloves:
			_rebuild()
	var item:Node3D=world.held_object(shooter.peer_id) if world.selected_item_slot(shooter.peer_id)>0 else null
	var tomato:bool=is_instance_valid(item) and world.item_slots(shooter.peer_id)[world.selected_item_slot(shooter.peer_id)]==1
	# 오른손에 든 것(토마토, 명품)이 있으면 빈 왼손이 안경을 닦는다: 든 것은 오른손에 그대로 있다.
	var wiping:bool=shooter.player.wipe_timer>0.0
	var wiper:int=0 if is_instance_valid(item) and not hose and not bottle else 1
	var draw := smoothstep(0.0,.50,world.tomato_charge_fraction(shooter.peer_id)) if tomato else 0.0
	var left:float=world._item_throw_time.get(shooter.peer_id,0.0)
	var pitching:=left>0.0 and not wiping and not (hose or bottle or is_instance_valid(item))
	var elapsed:=.30-left
	transform=world.first_person_visual_transform(shooter) if bottle else Transform3D.IDENTITY
	var sway:Transform3D=shooter.weapon_sway.transform if bottle else Transform3D.IDENTITY
	var size:float=world.bottle_length/1.05 if bottle else .50
	var frame:=sway.basis.orthonormalized()*Basis(Vector3.UP,PI)
	if bottle:
		frame *= Basis(Vector3.BACK,deg_to_rad(7.0))
	_rig.scale=Vector3.ONE*size
	for j in 2:
		var side: String="Left" if j==0 else "Right"
		var across:float=-1 if j==0 else 1
		var shoulder:=to_local(get_parent_node_3d().to_global(Vector3(across*.32,-.45,.09)))
		var hand:=to_local(get_parent_node_3d().to_global(Vector3(across*.248,-.218,-.402)))
		var close:=.08
		if hose:
			var marker:Node3D=world._hose_nozzle_marker(hose_nozzle,"LeftGrip" if j==0 else "RightGrip")
			hand=to_local(marker.global_position)
			close=1
		elif bottle:
			var pressure: float = shooter.spray.pressure if shooter.spray else 0.
			var wrist := Grasp.wrist(j==0)
			wrist.x *= 1.-.081*pressure
			hand=sway.origin+frame*wrist*size
			close=1.+.085*pressure
		elif j==1 and is_instance_valid(item):
			hand=to_local(item.global_position)+Vector3(.192,-.076,.155)
			if tomato:
				hand=to_local(item.global_position)+Vector3(.158,-.144,.143)
			elif item.has_meta(&"drink"):
				# Follow the jar around the right edge. The cultured drink has
				# a narrower waist than the three round milk bottles.
				var grip_x := .154 if int(item.get_meta(&"drink")) == 3 else .205
				hand = to_local(item.to_global(Vector3(grip_x,-.062,.155)))
			close=.82
		var motion=shooter.procedural_motion
		var reaching:bool=j==1 and is_instance_valid(motion) and motion.reach_left>0
		if j==1:
			hand=_action_hand(hand)
		var wipe:bool=wiping and j==wiper
		if wipe:
			if bottle:
				# 병을 든 오른손: 병의 공간에서 잡은 예전 자리 그대로(눈앞 약 38 cm).
				hand=Vector3(-.20 + sin(Time.get_ticks_msec() * .018) * .12, .12, -.12)
			else:
				# 그 밖에는 이 노드가 카메라 자체다: 병의 공간에서와 같은 곳을 카메라의 공간으로 준다.
				# 예전에는 병의 공간의 값을 그대로 써서 손이 화면 위 바깥, 카메라 코앞(가까운 면 안쪽)에
				# 가 팔이 화면 끝에서 잘려 보였다.
				hand=to_local(get_parent_node_3d().to_global(Vector3(-.01 + sin(Time.get_ticks_msec() * .018) * .10, .02, -.38)))
				close=Grasp.WIPE_CURL
		if reaching:
			if motion.reach_kind==1 and is_instance_valid(item):
				var rest:=Vector3(.248,-.218,-.402)
				var contact:=to_local(item.global_position)+Vector3(.327,-.12,.265)*item.global_basis.x.length()
				hand=motion.tomato_hand(rest,contact,hand)
			else:
				hand=to_local(motion.reaching_hand(to_global(hand),global_basis*Vector3(.07,.015,.105)))
			close=lerpf(close,motion.pickup_grip(),smoothstep(0,.08,motion.reach_left))
		var elbow:=shoulder.lerp(hand,.55)+Vector3(.08*across,-.032,0)
		if bottle:
			elbow += Vector3(.054*across,.035,.075)
		var palm:=frame
		if bottle:
			palm=frame*Grasp.palm_frame(j==0)
		elif not hose:
			palm=Basis(Vector3.RIGHT,1.08)*frame
			if j==1 and is_instance_valid(item) and item.has_meta(&"drink"):
				palm = (global_basis.inverse() * item.global_basis).orthonormalized() \
					* Basis(Vector3.UP,.46) * Basis(Vector3.RIGHT,1.5) * frame
			if tomato:
				palm=Basis(Vector3.UP,across*.32)*Basis(Vector3.RIGHT,1.68)*frame
				if j==1:
					palm*=Basis(Vector3.UP,-.65)
		if wipe and not bottle:
			# 펼친 손바닥이 눈(카메라)을 향하고 손가락은 위로.
			palm=frame*Grasp.wipe_palm(j==0)
		if reaching:
			elbow=elbow.lerp(shoulder.lerp(hand,.5)+Vector3(.04,-.045,0),motion.reach_weight())
			palm=palm.slerp(Basis(Vector3.RIGHT,1.32)*Basis(Vector3.UP,PI),motion.reach_weight())
		elif j==0 and not wipe and (tomato or pitching):
			# Point the free arm at the target, then tuck it as the right arm passes.
			var point:=draw if tomato else 1.0-smoothstep(0,.13,elapsed)
			hand=Vector3(-.30,-.36,-.38).lerp(Vector3(-.25,-.13,-.82),point)
			elbow=shoulder.lerp(hand,.53)+Vector3(-.09,-.08,.04)
			palm=Basis(Vector3.RIGHT,1.42)*frame
		elif j==1 and tomato:
			elbow=elbow.lerp(Vector3(.58,-.18,-.06),draw)
		elif j==1 and pitching:
			# Lead with the elbow. The wrist clears the top of the view before
			# snapping forward and down across the body with the fingers open.
			var swing:=smoothstep(0,.145,elapsed)
			var recover:=smoothstep(.145,.30,elapsed)
			var wrist:Vector3=motion.pitch_wrist(elapsed,true)
			hand=wrist.lerp(hand,recover)
			elbow=Vector3(.58,-.18,-.06).bezier_interpolate(Vector3(.51,.01,-.42),
				Vector3(.38,-.20,-.59),Vector3(.24,-.42,-.38),swing).lerp(elbow,recover)
			palm=(Basis(Vector3.RIGHT,2.55-1.65*swing)*frame).slerp(palm,recover)
			close=lerpf(.8,.04,smoothstep(.065,.105,elapsed))
		var jab = shooter.jab
		var punching: bool = jab.active() and not (wiping or reaching or pitching or bottle or hose or is_instance_valid(item))
		if punching:
			var guard: float = jab.guard()
			var reach: float = jab.extension() if j == jab.arm() else 0.0
			var ready := Vector3(across * .23, -.14, -minf(.36, _punch_depth(motion, .22)))
			hand = hand.lerp(ready, guard).lerp(Vector3(across * .058, -.052, -_punch_depth(motion, .12)), reach)
			shoulder += Vector3(0, .12, -.15) * reach
			elbow = shoulder.lerp(hand, .49) + Vector3(.08 * across, -.09, .04) * (1.0 - reach)
			palm = palm.slerp(frame * jab.palm(-across, reach), guard)
			close = lerpf(close, 1.55, guard)
		Grasp.fit(_rig,side,shoulder/size,elbow/size,hand/size,palm)
		Grasp.curl(_rig,side,close,bottle and not reaching)
		if punching:
			jab.tuck_thumb(_rig, side)

## 눈에서 주먹을 뻗는 깊이. 벽이 가까우면 벽 앞에서 멈춘다. `girth`: 시선에서 주먹 바깥쪽까지.
func _punch_depth(motion, girth: float) -> float:
	const FULL := .92
	const FIST_AHEAD := .21
	var eye: Transform3D = get_parent_node_3d().global_transform
	var room: float = motion.solid_distance(eye.origin, -eye.basis.z.normalized(),
		FULL + FIST_AHEAD + girth * 2.0, girth) if is_instance_valid(motion) else INF
	return FULL if is_inf(room) else clampf(room - FIST_AHEAD, .20, FULL)

## 오른손의 먹기. 안경 닦기는 `refresh_pose`가 닦는 손(`wiper`)에 따로 준다.
func _action_hand(hand: Vector3) -> Vector3:
	var motion = shooter.procedural_motion
	if is_instance_valid(motion):
		if motion.eat_left > 0.0:
			hand = hand.lerp(Vector3(-.15, .08, .05), sin(motion.eat_left / .48 * PI))
	return hand
