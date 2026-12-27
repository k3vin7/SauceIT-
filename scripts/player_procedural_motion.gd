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
var _stride_yaw := 0.
var grip := [0.0,0.0]
var look_up := 0.0

## 소스통을 벽 앞에서 몸 쪽으로 거둔 정도. 0이면 앞으로 뻗은 평소 자세, 1이면 가슴 앞에 세운 자세다.
## 소스통은 1 m 앞까지 나가서 몸이 벽에 닿으면 벽 너머로 나왔다. 벽과 몸 사이에는 소스통이 들어갈
## 자리가 없어서 몸(보이는 것만)도 그만큼 뒤로 물린다. 모든 화면이 같은 벽을 보고 스스로 계산한다.
var tuck := 0.0
## 여기까지는 당기기만 하고, 그다음부터 세운다.
const TUCK_PULL := .45
const TUCK_SECONDS := .11
const TUCK_RELEASE_SECONDS := .22
const TUCK_UPRIGHT_DEGREES := 84.0
## 다 거뒀을 때 소스통 밑동의 자리와 몸이 물러나는 거리(뼈대의 공간, 캐릭터별).
const TUCK_REST := [Vector3(0,.96,.31),Vector3(0,.96,.31),Vector3(-.04,.96,.31),Vector3(-.30,1.0,.31)]
const TUCK_STEP_BACK := [.48,.44,.56,.66]
## 소스통과 두 손의 크기(뼈대의 공간): 밑동에서 노즐 끝까지, 굵기, 손까지의 앞쪽 길이와 반폭.
const BOTTLE_LENGTH := 1.05
const BOTTLE_GIRTH := .12
const HANDS_AHEAD := .34
const HANDS_HALF_WIDTH := .42
## 마지막으로 잰 앞자리(`_measure_room`): 몸의 축 `_from`에서 `_ahead`로 빈 거리. x는 소스통 폭, y는 두 손
## 폭으로 잰 것이다. `_length`는 그때 잰 소스통의 길이.
var _from := Vector3.ZERO
var _ahead := Vector3.FORWARD
var _length := 0.0
## 몸의 축에서 노즐 끝까지의 수평 거리.
var _far := 0.0
var _room := Vector2.ZERO
## `tuck` 중에서 눈높이까지 막힌 것 때문에 거둔 몫. 소스는 이만큼만 들린다: 낮은 카운터 앞에서는 소스통이
## 서도 조준점으로 나간다.
var raised := 0.0
var _solid := PhysicsShapeQueryParameters3D.new()
var _solid_ray := PhysicsRayQueryParameters3D.new()
var _probe_shape := BoxShape3D.new()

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

func pitch_wrist(elapsed:float, camera_view:bool) -> Vector3:
	var swing:=smoothstep(0,.145,elapsed)
	if camera_view:
		return Vector3(.53,.13,.22).bezier_interpolate(Vector3(.49,.58,-.41),
			Vector3(.30,.15,-1.03),Vector3(.045,-.33,-.70),swing)
	return Vector3(-1.26,1.64,-.68).bezier_interpolate(
		Vector3(-1.26,2.54,.10),Vector3(-1.12,1.93,1.30),
		Vector3(-.31,.93,1.02),swing)

func tomato_hand(rest: Vector3, contact: Vector3, home: Vector3) -> Vector3:
	var out := rest.lerp(contact,smoothstep(0,.19,.48-reach_left))
	return out.lerp(home,1.0-smoothstep(0,.24,reach_left))

func reaching_hand(rest: Vector3, offset: Vector3) -> Vector3:
	var target := reach_world+offset
	if is_instance_valid(pickup_view):
		target = pickup_view.to_global(Vector3.UP*pickup_height)+offset
		return rest.lerp(target,smoothstep(0,.19,.48-reach_left)*smoothstep(0,.11,reach_left))
	return rest.lerp(target,reach_weight())

func _lean_back(sk: Skeleton3D, head: int, elevation: float) -> void:
	var waist := sk.get_bone_parent(head)
	var bend := Quaternion(Vector3.RIGHT, -minf(elevation * .32, deg_to_rad(24.0)))
	sk.set_bone_pose_rotation(waist, sk.get_bone_pose_rotation(waist) * bend)
	# The legs and shorts share the torso parent. Undo only this extra tilt
	# so the animation and foot solver keep their original stance.
	var undo := Transform3D(Basis(bend.inverse()), Vector3.ZERO)
	for key in ["LeftUpLeg", "RightUpLeg", "LeftCuff", "RightCuff"]:
		var index: int = bones[key]
		sk.set_bone_pose(index, undo * sk.get_bone_pose(index))
	var neck := minf(elevation * .46, deg_to_rad(34.0))
	sk.set_bone_pose_rotation(head, sk.get_bone_pose_rotation(head) * Quaternion(Vector3.RIGHT,-neck))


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
		look_up=0.0
		tuck=0.0
		raised=0.0
		_stride_yaw = 0.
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
	var aiming:bool=bottle and body.state==MayoPlayer.State.NORMAL and body.wipe_timer<=0 and reach_left<=0
	var pressure := 0.
	if aiming and shooter.spray:
		var standing: bool = shooter.player_animation.assigned_animation == &"Idle"
		shooter.spray.act(sk,standing)
		pressure = shooter.spray.pressure
	_follow_stride(sk,body.velocity,shooter.player_animation,dt)
	var elevation:float=maxf(0.0,world.effective_aim_pitch(shooter)) if aiming else 0.0
	look_up=lerpf(look_up,elevation,1.0-exp(-dt*19.0)) if aiming else 0.0
	var head:int=bones["Head"]
	if look_up>.001:
		_lean_back(sk,head,look_up)
	else:
		var pitch:float=-clampf(shooter.aim_pitch,-.7,.7)*.056
		sk.set_bone_pose_rotation(head,sk.get_bone_pose_rotation(head)*Quaternion(Vector3.RIGHT,pitch))
	var held:Node3D=world.held_object_on_body(peer) if slot>0 else null
	var tomato:bool=is_instance_valid(held) and world.item_slots(peer)[slot]==1
	# 든 것은 몸과 같이 보간해서 그려진다(`_item_drawn_in_hand`). 손은 물리의 자리로 풀어야 같이 그려진다.
	var hold:Vector3=world.body_hold_point(shooter,held.global_position) if is_instance_valid(held) else Vector3.ZERO
	# 오른손에 든 것이 있으면 빈 왼손이 안경을 닦는다(1인칭과 같다): 든 것은 오른손에 그대로 있다.
	var wiping:bool=body.wipe_timer>0
	var wiper:=body_wiper()
	var draw:=smoothstep(0,.50,world.tomato_charge_fraction(peer)) if tomato else 0.0
	var throwing:float=world._item_throw_time.get(peer,0.0)
	var pitching:=throwing>0 and not wiping and hoses.is_empty() and not bottle and not is_instance_valid(held)
	var elapsed:=.30-throwing
	var swing:=smoothstep(0,.145,elapsed)
	var recover:=smoothstep(.145,.30,elapsed)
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
	# Swing the entire grip up around the shoulders. Keep room in front of
	# the face while the torso leans away, especially on the long-tongued rig.
	var lift := clampf(look_up / deg_to_rad(85.0), 0.0, 1.0)
	var arc := lift * deg_to_rad(70.0)
	var overhead := (1.0-cos(arc)) / (1.0-cos(deg_to_rad(70.0)))
	var clearance := .39 if shooter.character_index>=2 else .25
	pose.origin.y += .95*sin(arc) + .17*overhead
	if shooter.character_index==3:
		pose.origin.y += .21*lift
	pose.origin.z = lerpf(pose.origin.z, clearance, overhead)
	pose.origin+=Vector3(0,.195*up+.126*sin(clock*42)*shooter.bottle_shake_show,.085*up)
	var holding:bool=bottle and body.state==MayoPlayer.State.NORMAL
	pose.basis=_pointing(shooter.view_direction,up)
	var blocked:=_tuck_needed(sk,pose) if holding else 0.0
	tuck=move_toward(tuck,blocked,dt/(TUCK_SECONDS if blocked>tuck else TUCK_RELEASE_SECONDS))
	var lifted:=minf(blocked,_raise_needed(sk,pose)) if blocked>0.0 else 0.0
	raised=minf(tuck,move_toward(raised,lifted,dt/(TUCK_SECONDS if lifted>raised else TUCK_RELEASE_SECONDS)))
	if tuck>0.0:
		pose=_tucked(pose,tuck)
		_step_back(sk,head,body)
	if shooter.stream_target.is_finite():
		# 쏘는 동안에는 노즐이 소스가 갈 곳을 본다. 거둔 정도는 쏘지 않을 때와 같다: 벽 앞에서는 갈 곳이
		# 코앞이라 소스통이 서는데, 그 자세로 재면 자리가 남는다고 보아 쏘는 순간 도로 내려왔다.
		var to_target:Vector3=shooter.stream_target-sk.to_global(pose.origin)
		if to_target.dot(shooter.attack_direction)>.1:
			var aimed:=_pointing(to_target.normalized(),up)
			pose.basis=_turned(sk,pose,aimed) if holding else aimed
	sk.set_bone_global_pose(socket,pose)
	if shooter.hose_brace>.001:
		var spine:=sk.get_bone_parent(head)
		sk.set_bone_pose_rotation(spine,sk.get_bone_pose_rotation(spine)*Quaternion(Vector3.RIGHT,.17*shooter.hose_brace-shooter.hose_kick_pitch))
	var jab = shooter.jab
	var punching: bool = jab.active() and not (bottle or wiping or pitching or is_instance_valid(held)) \
		and hoses.is_empty() and reach_left <= 0.0 and body.state == MayoPlayer.State.NORMAL
	if punching:
		var chest := sk.get_bone_parent(head)
		var twist: float = (-1.0 if jab.arm() == 0 else 1.0) * jab.extension() * .24
		sk.set_bone_pose_rotation(chest, sk.get_bone_pose_rotation(chest) * Quaternion(Vector3.UP, twist))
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
			var wrist := Grasp.wrist(j==0)
			wrist.x *= 1.-.081*pressure
			at=sk.to_global(pose*wrist)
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
			if pitching or eat_left>0 or reach_left>0:
				active=true
			if pitching:
				var wrist:=pitch_wrist(elapsed,false)
				at=sk.to_global(wrist).lerp(at,recover)
				frame=Basis(Vector3.RIGHT,-2.68+1.63*swing).slerp(frame,recover)
				blend=1.0-smoothstep(.065,.105,elapsed)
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
		var point:=draw if tomato else 1.0-smoothstep(0,.13,elapsed) if pitching else 0.0
		if j==0 and point>0 and not wipe:
			active=true
			at=at.lerp(sk.to_global(Vector3(.66,1.27,.98)),point)
			frame=frame.slerp(Basis(Vector3.RIGHT,-1.4),point)
		if punching:
			var shoulder := sk.get_bone_global_pose(bones[side+"Arm"]).origin
			var guard: float = jab.guard()
			var reach: float = jab.extension() if j == jab.arm() else 0.0
			var ready := shoulder + Vector3(-s * .08, .12, .49)
			var pitch := clampf(shooter.aim_pitch, -.95, .95)
			var line := Basis(Vector3.RIGHT, -pitch)
			var contact := shoulder + line * Vector3(-shoulder.x * .82, .22, 1.26)
			var wrist := _short_of_wall(sk, shoulder, neutral.origin.lerp(ready, guard).lerp(contact, reach))
			var elbow := sk.get_bone_global_pose(bones[side+"ForeArm"]).origin
			var bend := Vector3(s * .19, -.34, -.08).lerp(Vector3(s * .04, -.045, 0), reach)
			elbow = elbow.lerp(shoulder.lerp(wrist, .5) + line * bend, guard)
			frame = neutral.basis.orthonormalized().slerp(line * jab.palm(s, reach), guard)
			Grasp.fit(sk, side, shoulder, elbow, wrist, frame)
			blend = lerpf(blend, 1.55, guard)
		elif active:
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
				if bottle and lift>0.0:
					# Raise the upper arm and let the forearm turn up toward
					# the grip. Keep each elbow just outside the cheek.
					var raised:=shoulder.lerp(dest,.51)
					raised.x=shoulder.x+s*.065
					raised.y-=.07
					raised.z+=.12
					elbow=elbow.lerp(raised,smoothstep(0,.78,lift))
				if bottle and tuck>0.0:
					# 팔꿈치도 손보다 앞으로 나가지 않게: 벽에 먼저 닿는다.
					elbow.z=minf(elbow.z,lerpf(elbow.z,dest.z-.10,smoothstep(0,1,tuck)))
			if j==1 and tomato:
				elbow=elbow.lerp(Vector3(-1.12,1.12,-.34),draw)
			elif j==1 and pitching:
				elbow=Vector3(-1.12,1.12,-.34).bezier_interpolate(
					Vector3(-1.22,1.60,.42),Vector3(-1.07,1.26,.84),
					Vector3(-.72,.93,.56),swing).lerp(elbow,recover)
			if j==1 and reach_left>0:
				elbow=elbow.lerp(shoulder.lerp(dest,.5)+Vector3(-.07,-.05,0),reach_weight())
			Grasp.fit(sk,side,shoulder,elbow,dest,frame)
		Grasp.curl(sk,side,blend*(1.+.085*pressure),bottle and not wipe and not (j==1 and reach_left>0))
		if punching:
			jab.tuck_thumb(sk, side)
		if body.state==MayoPlayer.State.NORMAL:
			_ground_foot(side,dt,body.velocity.length())

## `tuck`에서 당긴 몫과 세운 몫. 1인칭 소스통도 이것을 쓴다(`MayoPrototype._apply_nozzle_sway`).
func tuck_pull(amount: float) -> float:
	return smoothstep(0.0,TUCK_PULL,amount)

func tuck_rise(amount: float) -> float:
	return smoothstep(TUCK_PULL*.75,1.0,amount)

## 벽에 소스통이 들린 만큼 올린 고개. 소스는 이쪽으로 나가고(`MayoPrototype._update_aim`) 1인칭 소스통도
## 이만큼 선다(`_apply_nozzle_sway`). 눈높이까지 막힌 벽 앞에서는 남들에게 보이는 소스통을 `_tucked`가
## 세우는 각도와 같다.
func raised_pitch(pitch: float) -> float:
	return lerpf(pitch,deg_to_rad(TUCK_UPRIGHT_DEGREES),tuck_rise(raised))

## 노즐이 `direction`(월드)을 보는 기울기(뼈대의 공간). `up`은 흔드느라 세운 정도.
func _pointing(direction: Vector3, up: float) -> Basis:
	var local:=get_skeleton().global_basis.orthonormalized().inverse()*direction
	var pointed:=Basis(Quaternion(Vector3.BACK,local.normalized())) if local.length_squared()>.5 else Basis.IDENTITY
	return pointed.slerp(Basis(Vector3.RIGHT,-deg_to_rad(world.BOTTLE_SHAKE_UPRIGHT_DEGREES)),up)

## `pose`의 노즐을 `aimed`로 돌린 기울기. 벽에 걸리면 걸리지 않는 데까지만 돈다: 벽 아래쪽을 볼 때는
## 갈 곳이 소스통보다 높아서, 다 돌면 노즐이 벽 너머로 나간다.
func _turned(sk: Skeleton3D, pose: Transform3D, aimed: Basis) -> Basis:
	var turned:=Transform3D(aimed,pose.origin)
	if not _measure_room(sk,turned) or _tuck_fits(sk,turned,_room):
		return aimed
	var below:=0.0
	var above:=1.0
	for _halving in 5:
		var middle:=(below+above)*.5
		turned.basis=pose.basis.slerp(aimed,middle)
		if _tuck_fits(sk,turned,_room):
			below=middle
		else:
			above=middle
	return pose.basis.slerp(aimed,below)

## 평소 자세 `held`를 `amount`만큼 거둔 자세(뼈대의 공간).
func _tucked(held: Transform3D, amount: float) -> Transform3D:
	var rest:Vector3=TUCK_REST[shooter.character_index]
	var pull:=tuck_pull(amount)
	var rise:=tuck_rise(amount)
	var at:=held.origin.lerp(rest,pull)
	at.y=lerpf(held.origin.y,rest.y,rise)
	return Transform3D(held.basis.orthonormalized().slerp(
		Basis(Vector3.RIGHT,-deg_to_rad(TUCK_UPRIGHT_DEGREES)),rise),at)

## 벽, 닫힌 문, 트럭 같은 고정된 것에 안 닿는 가장 작은 `tuck`. 적과 팀원 앞에서는 거두지 않는다:
## 그들은 쏠 대상이다. 소스가 지나가는 막이(`sauce_pass_through`)도 벽이다: 피난처 문과 거리 소품은
## 몸을 막는 상자와 소스를 받는 면이 따로 있고, 그 표시는 상자 쪽에 붙어 있다.
func _tuck_needed(sk: Skeleton3D, held: Transform3D) -> float:
	if not _measure_room(sk,held):
		return 0.0
	var needed:=_tuck_for(sk,held,_room)
	# 내릴 때는 조금 더 비어야 한다. 딱 그 거리에 서 있어도 오르내리지 않게.
	if needed<tuck:
		needed=minf(tuck,_tuck_for(sk,held,_room-Vector2.ONE*.06))
	return needed

## 눈높이에서 막은 것만으로 재면 얼마나 거둬야 하는가. 바로 앞에서 `_measure_room`이 참이어야 한다.
func _raise_needed(sk: Skeleton3D, held: Transform3D) -> float:
	var wide:=_room
	var eye:float=shooter.aim_pivot.global_position.y
	var needed:=0.0
	if _measure_slab(sk,eye-.05,eye+.05):
		needed=_tuck_for(sk,held,_room)
		if needed<raised:
			needed=minf(raised,_tuck_for(sk,held,_room-Vector2.ONE*.06))
	_room=wide
	return needed

## 몸의 축에서 겨눈 쪽으로 소스통 높이가 얼마나 비었는지 잰다. 거짓이면 닿을 것이 없다. 밑동부터 재면
## 팔이 긴 캐릭터는 밑동이 이미 얇은 벽 너머라서 벽을 놓친다.
func _measure_room(sk: Skeleton3D, held: Transform3D) -> bool:
	var body=shooter.player
	var size:float=sk.global_basis.get_scale().y
	var base:=sk.to_global(held.origin)
	_length=BOTTLE_LENGTH*size+world.SauceParts.tip_reach(shooter.sauce_part)
	var tip:=base+(sk.global_basis*held.basis.z).normalized()*_length
	_from=Vector3(body.global_position.x,0,body.global_position.z)
	var line:=Vector3(tip.x,0,tip.z)-_from
	var far:=line.length()
	if far<.1:
		return false
	_ahead=line/far
	_far=far
	var girth:=BOTTLE_GIRTH*size
	# 바닥을 겨눌 때 가까워지는 것은 벽이 아니라 바닥이다.
	var feet:float=body.global_position.y-MayoPlayer.CAPSULE_HEIGHT*.5
	var low:=maxf(minf(base.y,tip.y),feet+.45)-girth
	var high:=maxf(maxf(base.y,tip.y)+girth,low+girth)
	return _measure_slab(sk,low,high)

## 높이 `low`에서 `high`까지에서 `_ahead`로 빈 거리를 `_room`에 잰다. 거짓이면 닿을 것이 없다.
func _measure_slab(sk: Skeleton3D, low: float, high: float) -> bool:
	var body=shooter.player
	var size:float=sk.global_basis.get_scale().y
	var girth:=BOTTLE_GIRTH*size
	var far:=_far
	_from.y=(low+high)*.5
	var frame:=Basis(Vector3.UP.cross(-_ahead),Vector3.UP,-_ahead)
	var space:PhysicsDirectSpaceState3D=body.get_world_3d().direct_space_state
	_solid.shape=_probe_shape
	_solid.collision_mask=1
	_solid.exclude=[body.get_rid()]
	_solid.motion=Vector3.ZERO
	_probe_shape.size=Vector3(HANDS_HALF_WIDTH*2.0*size,high-low,far)
	_solid.transform=Transform3D(frame,_from+_ahead*far*.5)
	var passing:Array[RID]=[body.get_rid()]
	var solid:=false
	for hit in space.intersect_shape(_solid,32):
		if hit.collider is StaticBody3D:
			solid=true
		else:
			passing.push_back(hit.rid)
	if not solid:
		return false
	_solid.exclude=passing
	_solid.motion=_ahead*far
	for k in 2:
		_probe_shape.size=Vector3((girth if k==0 else HANDS_HALF_WIDTH*size)*2.0,high-low,.04)
		_solid.transform=Transform3D(frame,_from)
		_room[k]=space.cast_motion(_solid)[0]*far
	return true

func _tuck_for(sk: Skeleton3D, held: Transform3D, room: Vector2) -> float:
	var below:=0.0
	for step in range(1,9):
		var amount:=step/8.0
		if not _tuck_fits(sk,_tucked(held,amount),room):
			below=amount
			continue
		for _halving in 3:
			var middle:=(below+amount)*.5
			if _tuck_fits(sk,_tucked(held,middle),room):
				amount=middle
			else:
				below=middle
		return amount
	return 1.0

func _tuck_fits(sk: Skeleton3D, pose: Transform3D, room: Vector2) -> bool:
	var size:float=sk.global_basis.get_scale().y
	var base:=(sk.to_global(pose.origin)-_from).dot(_ahead)
	var along:=(sk.global_basis*pose.basis.z).normalized().dot(_ahead)
	var girth:=BOTTLE_GIRTH*size*sqrt(maxf(0.0,1.0-along*along))
	var forward:=maxf(along,0.0)
	return base+forward*_length+girth<=room.x and base+forward*HANDS_AHEAD*size+girth<=room.y

## `from`에서 `direction`으로 가장 가까운 고정된 것까지의 거리. `reach` 안에 없으면 INF.
## `girth`는 그 길로 가는 것의 반 두께다. 비스듬한 면에는 한가운데보다 옆이 먼저 닿으므로 그만큼 뺀다.
func solid_distance(from: Vector3, direction: Vector3, reach: float, girth := 0.0) -> float:
	_solid_ray.from=from
	_solid_ray.to=from+direction*reach
	_solid_ray.collision_mask=1
	var passing:Array[RID]=[shooter.player.get_rid()]
	var space:PhysicsDirectSpaceState3D=shooter.player.get_world_3d().direct_space_state
	while true:
		_solid_ray.exclude=passing
		var hit:=space.intersect_ray(_solid_ray)
		if hit.is_empty():
			break
		if hit.collider is StaticBody3D:
			var facing:=clampf(-direction.dot(hit.normal),.2,1.0)
			return from.distance_to(hit.position)-girth*sqrt(1.0-facing*facing)/facing
		passing.push_back(hit.rid)
	return INF

## 소스통이 들어갈 자리만큼 몸을 뒤로 물린다. 뒤도 막혀 있으면 빈 만큼만.
func _step_back(sk: Skeleton3D, head: int, body) -> void:
	var size:float=sk.global_basis.get_scale().y
	var wanted:float=TUCK_STEP_BACK[shooter.character_index]*tuck_pull(tuck)
	var behind:=solid_distance(body.global_position,sk.global_basis.z.normalized()*-1.0,(wanted+.64)*size)
	if is_finite(behind):
		wanted=clampf(behind/size-.64,0.0,wanted)
	var waist:=sk.get_bone_parent(head)
	sk.set_bone_pose_position(waist,sk.get_bone_pose_position(waist)+Vector3.FORWARD*wanted)

## 손목에서 주먹 끝까지와 주먹의 반 두께(뼈대의 공간).
const FIST_AHEAD := .31
const FIST_HALF_THICKNESS := .18

## 벽이 가까우면 주먹이 벽 앞에서 멈추도록 손목을 당긴다. 몸의 축이 있는 면에서 잰다: 어깨 앞은 이미
## 벽일 수 있다.
func _short_of_wall(sk: Skeleton3D, shoulder: Vector3, wrist: Vector3) -> Vector3:
	var size:float=sk.global_basis.get_scale().y
	var from:=Vector3(shoulder.x,shoulder.y,0)
	var line:=wrist-from
	var far:=line.length()
	if far<.01:
		return wrist
	var room:=solid_distance(sk.to_global(from),(sk.global_basis*line).normalized(),
		(far+FIST_AHEAD+FIST_HALF_THICKNESS*2.0)*size,FIST_HALF_THICKNESS*size)
	return wrist if is_inf(room) else from+line*(clampf(room/size-FIST_AHEAD,minf(.25,far),far)/far)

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
	# Leave elbow clearance while the chest turns under the wiping hand.
	var bend := .855 if shooter.character_index==0 else WIPE_BEND
	var k:=maxf(1.0,reach/(bend*(upper+fore)))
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

## The clip runs backwards when backing up. Turn the planted step into the
## local direction of travel while the torso, grip and aim remain independent.
func _follow_stride(sk: Skeleton3D, velocity: Vector3, player: AnimationPlayer, dt: float) -> void:
	var yaw := 0.
	if player.assigned_animation in [&"Walk", &"Run"]:
		var travel := sk.global_basis.orthonormalized().inverse() * velocity
		if player.speed_scale < 0.:
			travel = -travel
		yaw = atan2(travel.x, maxf(.001,travel.z)) * smoothstep(.1,.65,Vector2(travel.x,travel.z).length())
	_stride_yaw = lerpf(_stride_yaw,yaw,1.-exp(-dt*23.))
	if absf(_stride_yaw) < .001:
		return
	turn_steps(sk,bones,_stride_yaw)


static func turn_steps(sk: Skeleton3D, ids: Dictionary, yaw: float) -> void:
	var step := Basis(Vector3.UP,yaw)
	var stance := Basis(Vector3.UP,yaw*.53)
	for side in ["Left","Right"]:
		var hip: int = ids[side+"UpLeg"]
		var cuff: int = ids[side+"Cuff"]
		var foot: int = ids[side+"Foot"]
		# Keep a staggered stance on a sidestep. Turning the entire hip by
		# 90 degrees would put the two legs one behind the other.
		var anchor := sk.get_bone_global_rest(hip).origin
		var offset := stance*anchor - step*anchor
		var shoe := sk.get_bone_global_pose(foot).basis
		var pose := sk.get_bone_global_pose(hip)
		pose.origin = step*pose.origin + offset
		pose.basis = step*pose.basis
		sk.set_bone_global_pose(hip,pose)
		# Follow the same 24% thigh weighting used when authoring the shorts.
		var root := sk.get_bone_parent(hip)
		var waist := sk.get_bone_global_pose(root)*sk.get_bone_global_rest(root).affine_inverse()
		var thigh := pose*sk.get_bone_global_rest(hip).affine_inverse()
		sk.set_bone_global_pose(cuff,waist.interpolate_with(thigh,.24)*sk.get_bone_global_rest(cuff))
		var ankle := sk.get_bone_global_pose(foot)
		ankle.basis = stance*shoe
		sk.set_bone_global_pose(foot,ankle)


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
