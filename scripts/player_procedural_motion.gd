extends SkeletonModifier3D
## Post-animation interaction layer. Both arms follow the same moving prop.
const Grasp = preload("res://assets/players/SquadRig/grasp.gd")
const Squad = preload("res://assets/players/SquadRig/squad.gd")
var shooter
var world
var remote_charge := 0.0
var eat_left := 0.0
var reach_left := 0.0
var reach_world := Vector3.ZERO
var reach_kind := 0
var pickup_view: Node3D
var pickup_height := 0.0
var pickup_basis := Basis.IDENTITY
var clock := 0.0
var kick := 0.0
var previous_fire := false
var bones := {}
var previous_slot := -1
var equip_left := 0.0
var feet := {}
var grip := [0.0,0.0]

func configure(owner_shooter, owner_world) -> void:
	shooter = owner_shooter
	world = owner_world
	var sk := get_skeleton()
	for j in sk.get_bone_count():
		bones[String(sk.get_bone_name(j)).trim_prefix("mixamorig_")] = j

func reach_for(at: Vector3, kind := 1) -> void:
	_clear_pickup()
	reach_world = at
	reach_left = .48
	reach_kind = kind
	if LuxuryItems.is_item(kind):
		pickup_basis = Basis.IDENTITY
		pickup_view = LuxuryItemViews.build(kind)
		pickup_height = 0.0
		for part in pickup_view.get_children():
			if part is MeshInstance3D:
				var bounds: AABB = part.transform * part.get_aabb()
				pickup_height = maxf(pickup_height,bounds.end.y)
		world.add_child(pickup_view)
		pickup_view.global_position = at

func _clear_pickup() -> void:
	if is_instance_valid(pickup_view):
		pickup_view.queue_free()
		pickup_view = null

func _exit_tree() -> void:
	_clear_pickup()

func reach_weight() -> float:
	return smoothstep(.0,.19,.48-reach_left)*smoothstep(.0,.24,reach_left)

func pickup_grip() -> float:
	return smoothstep(.15,.22,.48-reach_left)

# Advance once before either camera or world hands are solved.
func advance_pickup(dt: float) -> void:
	if reach_left <= 0:
		return
	reach_left = maxf(0,reach_left-dt)
	if shooter.player.state != MayoPlayer.State.NORMAL:
		reach_left = 0
	if reach_left <= 0:
		_clear_pickup()
		return
	if is_instance_valid(pickup_view):
		var home: Transform3D = world._item_in_hand(shooter,0,.8)
		var pull := smoothstep(0,.24,reach_left)
		var size := lerpf(home.basis.x.length(),LuxuryItemViews.FLOOR_SCALE,pull)*smoothstep(0,.12,reach_left)
		pickup_view.global_transform = Transform3D(pickup_basis.scaled(Vector3.ONE*size),home.origin.lerp(reach_world,pull))

func tomato_pose(home: Transform3D) -> Transform3D:
	return home.interpolate_with(Transform3D(Basis.IDENTITY,reach_world),smoothstep(0,.24,reach_left))

func tomato_hand(rest: Vector3, contact: Vector3, home: Vector3) -> Vector3:
	var out := rest.lerp(contact,smoothstep(0,.19,.48-reach_left))
	return out.lerp(home,1.0-smoothstep(0,.24,reach_left))

func reaching_hand(rest: Vector3, offset: Vector3) -> Vector3:
	var target := reach_world+offset
	if is_instance_valid(pickup_view):
		target = pickup_view.to_global(Vector3.UP*pickup_height)+offset
		return rest.lerp(target,smoothstep(0,.19,.48-reach_left)*smoothstep(0,.11,reach_left))
	return rest.lerp(target,reach_weight())

func _process_modification() -> void:
	if shooter == null or not is_instance_valid(shooter.player) or not is_instance_valid(shooter.aim_pivot):
		return
	var dt := minf(get_process_delta_time(),.05)
	var body = shooter.player
	var sk := get_skeleton()
	var peer: int = shooter.peer_id
	clock += dt
	eat_left = maxf(0,eat_left-dt)
	if body.state == MayoPlayer.State.DEAD:
		feet.clear()
		return
	if shooter.was_firing and not previous_fire:
		kick=1.0
	previous_fire=shooter.was_firing
	kick*=exp(-dt*14)
	var slot:int = world.selected_item_slot(peer)
	if slot!=previous_slot:
		equip_left=.24
		previous_slot=slot
	equip_left=maxf(0,equip_left-dt)
	var hoses:Array[Transform3D]=world.hose_grip_poses(shooter)
	var bottle:bool=slot==0 and world.has_sauce_bottle(peer) and world._hose_slot_of(peer)<0
	var held:Node3D=world.held_object_on_body(peer) if slot>0 else null
	var tomato:bool=is_instance_valid(held) and world.item_slots(peer)[slot]==1
	# 든 것은 몸과 같이 보간해서 그려진다(`_item_drawn_in_hand`). 손은 물리의 자리로 풀어야 같이 그려진다.
	var hold:Vector3=world.body_hold_point(shooter,held.global_position) if is_instance_valid(held) else Vector3.ZERO
	# 오른손에 든 것이 있으면 빈 왼손이 안경을 닦는다(1인칭과 같다): 든 것은 오른손에 그대로 있다.
	var wiping:bool=body.wipe_timer>0
	var wiper:=body_wiper()
	var axes:=sk.global_basis.orthonormalized()
	var up:float=smoothstep(0,1,shooter.bottle_shake_pose)
	var socket:int=bones["SauceTubeSocket"]
	var pose:=sk.get_bone_global_rest(socket)
	var striding:float=sk.get_bone_global_pose(sk.get_bone_parent(bones["Head"])).origin.y-.53
	pose.origin.y+=.4*striding-.17*pow(equip_left/.24,2)+.066*kick
	pose.origin.z+=.158-.072*kick
	pose.origin.y-=.22 if shooter.character_index==3 else .04
	if shooter.character_index==3:
		# Clear the longer tongue when the runner leans into the stride.
		pose.origin.z+=.39
		pose.origin.x-=.19
	pose.origin+=Vector3(0,.195*up+.126*sin(clock*42)*shooter.bottle_shake_show,.085*up)
	var aim:Vector3=shooter.attack_direction
	var target:Vector3=shooter.stream_target
	if target.is_finite() and (target-sk.to_global(pose.origin)).dot(aim)>.1:
		aim=(target-sk.to_global(pose.origin)).normalized()
	var local:=axes.inverse()*aim
	if local.length_squared()>.5:
		pose.basis=Basis(Quaternion(Vector3.BACK,local.normalized()))
	pose.basis=pose.basis.slerp(Basis(Vector3.RIGHT,-deg_to_rad(world.BOTTLE_SHAKE_UPRIGHT_DEGREES)),up)
	sk.set_bone_global_pose(socket,pose)
	var head:int=bones["Head"]
	var pitch:float=-clampf(shooter.aim_pitch,-.7,.7)*.056
	sk.set_bone_pose_rotation(head,sk.get_bone_pose_rotation(head)*Quaternion(Vector3.RIGHT,pitch))
	if shooter.hose_brace>.001:
		var spine:=sk.get_bone_parent(head)
		sk.set_bone_pose_rotation(spine,sk.get_bone_pose_rotation(spine)*Quaternion(Vector3.RIGHT,.17*shooter.hose_brace-shooter.hose_kick_pitch))
	for j in 2:
		var side: String = "Left" if j==0 else "Right"
		var s:=1.0 if j==0 else -1.0
		var hand:int=bones[side+"Hand"]
		var neutral:=sk.get_bone_global_pose(hand)
		var at:=sk.to_global(neutral.origin)
		var frame:=Basis.IDENTITY
		var grabbing:=false
		if hoses.size()==2:
			at=hoses[j].origin
			grabbing=true
		elif bottle:
			at=sk.to_global(pose*Grasp.wrist(j==0))
			frame=pose.basis*Grasp.palm_frame(j==0)
			grabbing=true
		elif j==1 and is_instance_valid(held):
			at=hold+sk.global_basis*Vector3(-.18,.034,-.124)
			if tomato:
				at=hold+sk.global_basis*Vector3(-.235,-.145,-.202)
				frame=Basis(Vector3.UP,.32)*Basis(Vector3.RIGHT,-1.56)*Basis(Vector3.UP,-.65)
			grabbing=true
		var wipe:=wiping and j==wiper
		var blend:float=move_toward(grip[j],Grasp.WIPE_CURL if wipe else 1.0 if grabbing else 0.0,dt*9)
		grip[j]=blend
		var active:=grabbing or wipe
		if wipe:
			at=sk.to_global(_wipe_point(sk))
			frame=Grasp.wipe_palm(j==0)
		if j==1:
			var throwing:float=world._item_throw_time.get(peer,0.0)
			if throwing>0 or eat_left>0 or reach_left>0:
				active=true
			if throwing>0 and not wipe:
				at+=sk.global_basis*Vector3(0,.46,.44)*sin(PI*clampf(throwing/.30,0,1))
			if eat_left>0 and not wipe:
				at=at.lerp(sk.to_global(sk.get_bone_global_pose(bones["Oral"]).origin),sin(PI*eat_left/.48))
			if reach_left>0:
				if reach_kind==1 and is_instance_valid(held):
					var offset := axes*Vector3(-.292,.119,-.31)*held.global_basis.x.length()
					at=tomato_hand(sk.to_global(neutral.origin),hold+offset,at)
				else:
					at=reaching_hand(at,axes*Vector3(-.08,.08,-.115))
				frame=frame.slerp(Basis(Vector3.RIGHT,-1.14),reach_weight())
				blend=lerpf(blend,pickup_grip(),smoothstep(0,.08,reach_left))
		if active:
			var shoulder:=sk.get_bone_global_pose(bones[side+"Arm"]).origin
			var dest:=sk.to_local(at)
			var depth:=sk.get_bone_global_rest(socket).origin.z
			var elbow:=Vector3(shoulder.x+s*.054,lerpf(shoulder.y,dest.y,.5)-.161,depth*.864)
			if dest.z<depth*.48:
				elbow=shoulder.lerp(dest,.5)+Vector3(s*.183,-.084,.13)
			if wipe:
				elbow=_wipe_elbow(shoulder,dest,s)
			# Follow the palm with the elbow, keeping room for the wrist bend
			# even when the item sits close to a broad character's shoulder.
			# Not for a wiping hand: its palm faces the face, and following it
			# pulled the elbow into the head (2026-12-13).
			elif hoses.is_empty() and (bottle or (j==1 and tomato)):
				var forward:=frame*Grasp.PALM_AXIS.normalized()
				var span:=maxf(.4,elbow.distance_to(dest))
				elbow=elbow.lerp(dest-forward*span,.62)
			if j==1 and reach_left>0:
				elbow=elbow.lerp(shoulder.lerp(dest,.5)+Vector3(-.07,-.05,0),reach_weight())
			Grasp.fit(sk,side,shoulder,elbow,dest,frame)
		Grasp.curl(sk,side,blend,bottle and not wipe and not (j==1 and reach_left>0))
		if body.state==MayoPlayer.State.NORMAL:
			_ground_foot(side,dt,body.velocity.length())

## 안경을 닦는 손이 갈 곳(뼈대의 공간): 안경알 한가운데의 바로 앞을 좌우로 쓴다. 안경은 얼굴에 맞춰 잰
## 것이라(`MayoPrototype._measure_face`) 네 캐릭터 모두 제 얼굴 앞이다. 얼굴을 재지 못한 몸은 예전 자리.
func _wipe_point(sk: Skeleton3D) -> Vector3:
	var sweep:=sin(clock*18)
	if shooter.face_width<=0.0 or not bones.has("Head"):
		var eye:=sk.get_bone_global_pose(bones["Eye1"]).origin
		return Vector3(.16*sweep,eye.y+.08,eye.z+.19)
	var top:Transform3D=sk.get_bone_global_pose(bones["Head"])*shooter.face_frame
	var height:float=shooter.face_width*VisorContamination.LENS_SIZE.y/VisorContamination.LENS_SIZE.x
	var forward:=(top.basis*Vector3.FORWARD).normalized()
	# 닦는 손 쪽의 안경알을 가운데에서 바깥 끝까지 쓴다: 먼 쪽까지 가면 팔이 너무 늘어난다.
	var side:=1.0 if body_wiper()==0 else -1.0
	var at:=top.origin+Vector3.DOWN*height*.5+forward*WIPE_CLEARANCE
	at.x=side*shooter.face_width*(.12+.14*sweep)
	return at

## 안경알 앞으로 손이 떠 있는 거리(뼈대의 공간, m).
const WIPE_CLEARANCE := .06
## 닦는 팔은 곧게 뻗었을 때 길이의 이만큼만 어깨에서 손까지 닿게 굽힌다.
const WIPE_BEND := .9

## 어느 손이 안경을 닦는가: 0이 왼손. 오른손에 든 것이 있으면 왼손이다.
func body_wiper() -> int:
	var slot:int=world.selected_item_slot(shooter.peer_id)
	var held:Node3D=world.held_object_on_body(shooter.peer_id) if slot>0 else null
	return 0 if is_instance_valid(held) and world.hose_grip_poses(shooter).is_empty() else 1

## 닦는 팔의 팔꿈치(뼈대의 공간). 이 몸들은 팔이 짧아서 얼굴까지 늘어나야 닿는다. 위팔과 아래팔을 같은
## 비율로 늘이고(한쪽만 늘면 거기가 찢어져 보인다), 어깨에서 손까지 곧게 가면 팔이 몸을 뚫으니 팔꿈치를
## 몸 바깥으로 굽힌다.
func _wipe_elbow(shoulder: Vector3, dest: Vector3, s: float) -> Vector3:
	var sk:=get_skeleton()
	var upper:=sk.get_bone_global_rest(bones["LeftArm"]).origin.distance_to(sk.get_bone_global_rest(bones["LeftForeArm"]).origin)
	var fore:=sk.get_bone_global_rest(bones["LeftForeArm"]).origin.distance_to(sk.get_bone_global_rest(bones["LeftHand"]).origin)
	var reach:=shoulder.distance_to(dest)
	if reach<.001:
		return shoulder
	var along:=(dest-shoulder)/reach
	var k:=maxf(1.0,reach/(WIPE_BEND*(upper+fore)))
	var a:=upper*k
	var b:=fore*k
	var x:=(a*a+reach*reach-b*b)/(2.0*reach)
	var out:=Vector3(s,-.35,.25)
	out=(out-along*out.dot(along)).normalized()
	return shoulder+along*x+out*sqrt(maxf(a*a-x*x,0.0))

func _solve(upper_name: String, middle_name: String, end_name: String, target_world: Vector3, pole_world: Vector3) -> void:
	var skeleton := get_skeleton()
	var upper: int = bones.get(upper_name, -1)
	var middle: int = bones.get(middle_name, -1)
	var end: int = bones.get(end_name, -1)
	if mini(upper, mini(middle, end)) < 0:
		return
	var end_basis := skeleton.get_bone_global_pose(end).basis
	var inverse := skeleton.global_transform.affine_inverse()
	var a := skeleton.get_bone_global_pose(upper).origin
	var b := skeleton.get_bone_global_pose(middle).origin
	var c := skeleton.get_bone_global_pose(end).origin
	var target := inverse * target_world
	var length_a := a.distance_to(b)
	var length_b := b.distance_to(c)
	if minf(length_a, length_b) < 0.0001:
		return
	var direction := (target - a).normalized()
	if direction.length_squared() < 0.5:
		return
	var distance := clampf(a.distance_to(target), absf(length_a - length_b) + 0.0001, (length_a + length_b) * 0.995)
	var pole := skeleton.global_basis.inverse() * pole_world
	if pole.cross(direction).length_squared() < 0.00001:
		pole = Vector3.UP
	pole = (pole - direction * pole.dot(direction)).normalized()
	if pole.length_squared() < 0.5:
		pole = direction.cross(Vector3.RIGHT).normalized()
	var along := (length_a * length_a + distance * distance - length_b * length_b) / (2.0 * distance)
	var elbow := a + direction * along + pole * sqrt(maxf(0.0, length_a * length_a - along * along))
	var pose := skeleton.get_bone_global_pose(upper)
	pose.basis = Basis(Quaternion((b - a).normalized(), (elbow - a).normalized())) * pose.basis
	skeleton.set_bone_global_pose(upper, pose)
	var end_point := a + direction * distance
	pose = skeleton.get_bone_global_pose(middle)
	pose.origin = elbow
	pose.basis = Basis(Quaternion((c - b).normalized(), (end_point - elbow).normalized())) * pose.basis
	skeleton.set_bone_global_pose(middle, pose)
	pose = skeleton.get_bone_global_pose(end)
	pose.origin = end_point
	pose.basis = end_basis
	skeleton.set_bone_global_pose(end, pose)

func _ground_foot(side: String, dt: float, speed: float) -> void:
	var body = shooter.player
	if not body.is_on_floor():
		feet.erase(side)
		return
	var skeleton := get_skeleton()
	var index: int = bones.get(side + "Foot", -1)
	if index < 0:
		return
	var foot := skeleton.global_transform * skeleton.get_bone_global_pose(index)
	var point := foot.origin
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.35, point - Vector3.UP * 0.5, body.collision_mask)
	query.exclude = [body.get_rid()]
	var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		feet.erase(side)
		return
	# Only correct feet close to contact; never flatten the authored swing arc.
	var height := Squad.sole_height(foot.basis.orthonormalized(),shooter.character_index)
	var floor_point: Vector3 = hit.position + Vector3.UP * (height*skeleton.global_basis.get_scale().y)
	if point.y - floor_point.y > .038:
		feet.erase(side)
		return
	var target: Vector3 = feet.get(side, floor_point)
	if speed > .3:
		target=floor_point
	elif target.distance_to(floor_point) > 0.3:
		target = target.lerp(floor_point, 1.0 - exp(-dt * 24.0))
	feet[side] = target
	if target.distance_squared_to(point)<.000025:
		return
	_solve(side + "UpLeg", side + "Leg", side + "Foot", target, body.global_basis * Vector3(0.0, 0.0, -1.0))
