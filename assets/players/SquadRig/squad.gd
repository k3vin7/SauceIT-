extends Node3D
## Godot owns all motion. The GLB only supplies the neutral weighted mesh.
## Reference: nobrakesgames.itch.io/human (3D grab/carry premise).
## Timing, counter-swing, landing compression and delayed drag are original.
@export var variant := 0
var rig: Skeleton3D
var animator: AnimationPlayer
var time := 0.0
var blink_at := 0.0
var lag := Vector3.ZERO
var velocity := Vector3.ZERO
var last_y := 0.0
var gait := 0.0
var by_name := {}
static var libraries := {}
static var materials := {}

func _enter_tree() -> void:
	if is_instance_valid(rig):
		return
	rig = find_children("*", "Skeleton3D", true, false)[0]
	for j in rig.get_bone_count():
		by_name[String(rig.get_bone_name(j))] = j
	for part: MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
		for k in part.mesh.get_surface_count():
			var base := part.mesh.surface_get_material(k) as StandardMaterial3D
			if base == null:
				continue
			if not materials.has(base):
				var paint := ShaderMaterial.new()
				paint.shader = preload("squad.gdshader")
				paint.set_shader_parameter("pigment", base.albedo_color)
				paint.set_shader_parameter("finish", base.roughness)
				paint.set_shader_parameter("skin",base.resource_name.begins_with("Skin"))
				paint.set_shader_parameter("metal",base.metallic > .4)
				paint.set_shader_parameter("fabric", base.resource_name in ["Canvas","Hem","Red","356194","78432B","637032"])
				materials[base] = paint
			part.set_surface_override_material(k,materials[base])
	animator = AnimationPlayer.new()
	animator.name = "Performance"
	animator.playback_default_blend_time = .11
	add_child(animator)
	if not libraries.has(variant):
		var lib := AnimationLibrary.new()
		for label in ["Idle","Walk","Run","Death","Jump"]:
			lib.add_animation(label,_clip(label))
		libraries[variant] = lib
	animator.add_animation_library("",libraries[variant])
	animator.play("Idle")
	time = variant * .41
	blink_at = time + 1.1 + .52 * variant
	process_priority = 3

func _clip(label: String) -> Animation:
	var clip := Animation.new()
	var run := label == "Run"
	var idle := label == "Idle"
	var dead := label == "Death"
	var jump := label == "Jump"
	clip.length = float({"Idle":2.7,"Walk":.62,"Run":.403,"Death":.64,"Jump":.39}[label])
	if not dead and not jump:
		clip.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	var core := String(rig.get_bone_name(rig.get_bone_parent(rig.find_bone("mixamorig_Head"))))
	for sample in 25:
		var t := sample / 24.0
		var phase := TAU * t
		var weight := 0.0 if idle or jump or dead else (1.0 if run else .64)
		var lift := .5 - .5 * cos(phase * 2.0)
		var fall := smoothstep(.08,.79,t) if dead else 0.0
		var air := smoothstep(0,.61,t) if jump else 0.0
		var bounce := .006*(1.0-cos(phase)) if idle else weight*(lift*(.13 if run else .046)-.024)
		var roll := .043*weight*cos(phase)
		var tilt := .098*weight + .16*air - fall*1.49
		if dead:
			bounce = fall * float([.05,-.04,.11,.28][variant]) + .09*sin(PI*t*5)*fall*(1-t)
		var values := {core:Vector3(tilt,.116*sin(phase)*weight,roll),
			"mixamorig_Head":Vector3(.019*sin(phase),-.037*sin(phase)*weight,-roll*.6)}
		values["height"] = Vector3(.034*weight*cos(phase),.53+bounce,0)
		for sign_side in [-1,1]:
			var sign_f := float(sign_side)
			var prefix := "mixamorig_Left" if sign_side==1 else "mixamorig_Right"
			var swing := sign_f*cos(phase)*weight
			var fold := maxf(0,-sign_f*sin(phase))*weight
			var knee := .10*weight + 1.26*fold + air*(.93+.32*sign_f)
			var hip := -swing*.71 - knee*.5 - tilt*(1-fall)
			# Trousers follow a fraction of thigh rotation. A full turn would
			# sweep the broad denim cuffs into the belly during a run.
			values[prefix+"Cuff"] = Vector3(clampf(hip*.24,-.22,.18),0,sign_f*fall*.11)
			values[prefix+"UpLeg"] = Vector3(hip,0,sign_f*fall*.23)
			values[prefix+"Leg"] = Vector3(knee,0,0)
			var rocker := .24*fold - .21*swing*pow(absf(cos(phase)),3)
			values[prefix+"Foot"] = Vector3(-hip-knee-tilt*(1-fall)+rocker,0,0)
			var track_name := prefix+"Foot"
			var ankle := rig.get_bone_rest(by_name[track_name]).origin
			if not dead and not jump:
				# Keep the broad sole planted through stance. Roll from the
				# heel to the ball, then lift the toes clear on recovery.
				var trunk := Basis.from_euler(values[core])
				var upper := trunk*Basis.from_euler(values[prefix+"UpLeg"])
				var calf := upper*Basis.from_euler(values[prefix+"Leg"])
				var at:Vector3 = values["height"]+trunk*rig.get_bone_rest(by_name[prefix+"UpLeg"]).origin
				at += upper*rig.get_bone_rest(by_name[prefix+"Leg"]).origin+calf*ankle
				var sole := calf*Basis.from_euler(values[prefix+"Foot"])
				var floor_y := sole_height(sole,variant)
				var clearance := (.155 if run else .145)*fold
				if run:
					clearance += .048*pow(absf(cos(phase)),6)
				ankle += calf.inverse()*Vector3.UP*(floor_y+clearance-at.y)
			# Jump and death reset the stance offset when crossfading.
			if sample==0:
				var n := clip.add_track(Animation.TYPE_POSITION_3D)
				tracks[track_name+"Pos"]=n
				clip.track_set_path(n,NodePath(str(get_path_to(rig))+":"+track_name))
			clip.position_track_insert_key(tracks[track_name+"Pos"],t*clip.length,ankle)
			values[prefix+"Arm"] = Vector3(.86*swing+.04*sin(phase)*float(idle),0,sign_f*(.045+air*.54+fall*.75))
			values[prefix+"ForeArm"] = Vector3(-.08-.43*weight-.33*air,0,0)
		for key: String in values:
			var pos := key=="height"
			if not tracks.has(key):
				var n := clip.add_track(Animation.TYPE_POSITION_3D if pos else Animation.TYPE_ROTATION_3D)
				tracks[key]=n
				clip.track_set_path(n,NodePath(str(get_path_to(rig))+":"+(core if pos else key)))
			if pos:
				clip.position_track_insert_key(tracks[key],t*clip.length,values[key])
			else:
				clip.rotation_track_insert_key(tracks[key],t*clip.length,Quaternion.from_euler(values[key]))
	return clip

# Local contact points from the heel, flat sole and curved front edge.
static func sole_height(axes: Basis, index: int) -> float:
	var length := float([.46,.442,.48,.512][index])
	var low := .128*axes.y.y
	var forward := axes.z.y
	var support := maxf(.15*forward-.004,-.846*length*forward-.004)
	support=maxf(support,-.923*length*forward-.016)
	return low+maxf(0,support)+.15*absf(axes.x.y)

func _pose(key:String, angles:Vector3) -> void:
	if by_name.has(key):
		rig.set_bone_pose_rotation(by_name[key],Quaternion.from_euler(angles))

func _process(delta:float) -> void:
	var dt := minf(delta,.05)
	time += dt
	var state := animator.assigned_animation
	for side in ["Left","Right"]:
		preload("grasp.gd").smooth_arm(rig,"mixamorig_"+side)
	var dead := state=="Death"
	var blink := smoothstep(-.09,0,time-blink_at)*(1.0-smoothstep(.015,.14,time-blink_at))
	if time>blink_at+.16:
		blink_at=time+2.4+.91*sin(3.79*time+variant)
	if dead:
		blink = smoothstep(.16,.48,animator.current_animation_position)
	for side in ["1","-1"]:
		var angle := float([.37,1.26,.14,1.33][variant])
		_pose("Lid"+side,Vector3((angle+PI*.5)*blink,0,0))
		_pose("Look"+side,Vector3(.026*sin(time*2.5),.066*sin(time*1.7),0))
		rig.set_bone_pose_scale(by_name["Look"+side],Vector3.ONE*(1-.28*blink))
	var energy := 1.0 if state=="Run" else (.55 if state=="Walk" else .0)
	gait=lerpf(gait,energy,1-exp(-dt*14))
	var phase := TAU*animator.current_animation_position/maxf(.01,animator.current_animation_length)
	var up := global_position.y if is_inside_tree() else 0.0
	var vertical := clampf((up-last_y)/maxf(.001,dt),-6,6) if last_y!=0 else 0.0
	last_y=up
	var target := Vector3(sin(phase*2-.42)*gait+.055*vertical,cos(phase)*gait,0)
	velocity += (target-lag)*dt*315.0
	velocity *= exp(-dt*14.0)
	lag += velocity*dt
	for k in 4:
		var key := str(k)
		var wave := .033*sin(time*3.1-.74*k)+.12*gait*sin(phase*2.0-.83*k)+.11*lag.x
		_pose("Pony"+key,Vector3(.16*lag.y,.07*lag.y,wave))
		_pose("Drip"+key,Vector3(-absf(wave)*.76,0,.12*lag.y+.035*sin(time*3.7-k)))
	if variant >= 2:
		_hanging_tongue(dt,phase,vertical,dead)
	if variant==0:
		rig.set_bone_pose_scale(by_name["Drip2"],Vector3(1,1+.19*sin(time*4.3)+.25*lag.x,1))

# The first two bones stay seated over the lower lip. The last two swing
# relative to gravity, not to the pitch of the head or each other's full angle.
var tongue_angle := Vector2.ZERO
var tongue_speed := Vector2.ZERO
var tongue_tip := Vector2.ZERO

func _hanging_tongue(dt:float,phase:float,vertical:float,dead:bool) -> void:
	var head := rig.get_bone_global_pose(by_name["mixamorig_Head"])
	var down := (rig.global_basis*head.basis).orthonormalized().inverse()*Vector3.DOWN
	var gravity := Vector2(-asin(clampf(down.z,-.5,.5)),asin(clampf(down.x,-.5,.5)))
	var rest := Vector2(.018*sin(time*2.3),.031*sin(time*2.01))
	var pull := Vector2(-.15+.22*sin(phase*2.0-.55),.36*sin(phase-.4))*gait
	var target := rest+gravity+pull+Vector2(.022*vertical,0)
	if dead:
		target=gravity*.42
	var step := dt/3.0
	for substep in 3:
		tongue_speed += (target-tongue_angle)*step*355.0
		tongue_speed *= exp(-step*16.0)
		tongue_angle += tongue_speed*step
		tongue_tip = tongue_tip.lerp(tongue_angle,1.0-exp(-step*13.0))
	tongue_angle.x=clampf(tongue_angle.x,-.5,.104)
	tongue_angle.y=clampf(tongue_angle.y,-.51,.51)
	_pose("Tongue0",Vector3.ZERO)
	_pose("Tongue1",Vector3(0,.10*tongue_angle.y,0))
	_pose("Tongue2",Vector3(tongue_angle.x,0,tongue_angle.y))
	var curl := tongue_tip*1.31-tongue_angle
	_pose("Tongue3",Vector3(curl.x,0,curl.y))
