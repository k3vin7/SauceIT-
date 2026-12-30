extends SceneTree
## Functional cast coverage. No renderer or external data required.
const Cast := preload("res://tests/cast_motion_fixture.gd")
const Motion := Cast.Motion
const Humans := Cast.Humans
const Drops := preload("res://assets/enemies/Stage3_PopLote/scatter.gd").DROPS
const Chili := preload("res://scripts/texas_chili.gd")
const Stride := preload("res://scripts/player_procedural_motion.gd")
var stage := Cast.new()
var failures := 0
var count := 0
var clips := 0
var shared := 0
var plaza := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func poses(rig: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for j in rig.get_bone_count():
		var p := rig.get_bone_pose(j)
		check(p.is_finite(), "%s / %s non-finite" % [rig.get_path(),rig.get_bone_name(j)])
		out.append(p)
	return out


func changed(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	for j in a.size():
		if not a[j].is_equal_approx(b[j]):
			return true
	return false


func check_role(id: String, subject: Node3D) -> void:
	var actor := Cast.performance(subject,id)
	check(is_instance_valid(actor), id+" missing")
	if not actor:
		return
	var bank := Motion.library(id) as Motion
	clips += bank.get_animation_list().size()
	var rig := actor.get_node(bank.rig_path) as Skeleton3D
	var act := bank.get_animation(&"Act")
	for i in act.get_track_count():
		var key := act.track_get_path(i).get_subname(0)
		check(rig.find_bone(key) >= 0,id+" missing joint "+key)
	Cast.pose(id,subject,-.08)
	var a := poses(rig)
	Cast.pose(id,subject,-.48)
	if id not in ["Toma_Ball","TX_PopLote"]:
		check(changed(a,poses(rig)),id+" idle frozen")
	Cast.pose(id,subject,.11)
	a = poses(rig)
	Cast.pose(id,subject,.46)
	check(changed(a,poses(rig)),id+" frozen")
	Cast.pose(id,subject,.81)
	check(changed(a,poses(rig)),id+" lost follow-through")
	count += 1


func check_players() -> void:
	for i in 4:
		var actor = Cast.Game.PLAYER_CHARACTERS[i].instantiate()
		stage.add_child(actor)
		var id := "P%d" % (i+1)
		check(Cast.performance(actor,id) != null,id+" missing")
		var anim: AnimationPlayer = actor.animator
		for clip: StringName in [&"Idle",&"Walk",&"Run",&"Jump",&"Death"]:
			check(anim.has_animation(clip),id+" missing "+clip)
		var bank: Motion = actor.performance
		clips += bank.get_animation_list().size()
		Cast.play_at(anim,&"Idle",.2)
		var a := poses(actor.rig)
		actor.spray.advance(.08,true,true)
		actor.spray.advance(.18,true,true)
		actor.spray.act(actor.rig,true)
		check(changed(a,poses(actor.rig)) and actor.spray.pressure > .2,id+" not squeezing")
		var held: float = actor.spray.pressure
		var head: int = actor.rig.find_bone("mixamorig_Head")
		var before: Transform3D = actor.rig.get_bone_global_pose(head)
		for tick in 8:
			actor.spray.advance(1./60.,true,true)
		actor.spray.act(actor.rig,true)
		check(not before.is_equal_approx(actor.rig.get_bone_global_pose(head)),id+" held expression frozen")
		check(is_equal_approx(actor.spray.pressure,held),id+" held pressure drifting")
		for tick in 12:
			var start := Transform3D(Basis.from_euler(Vector3(.19,-.31,.02)),Vector3(2.,4.,.68))
			var end: Transform3D = actor.spray.rebound(start,1.05,1.)
			check((start * (Vector3.FORWARD * 1.05)).distance_to(
				end * (Vector3.FORWARD * 1.05)) < .00001,id+" displaced nozzle")
			actor.spray.advance(.12,true,false)
		check(actor.spray.pressure < .001 and actor.spray.frame == actor.spray.END,id+" squeeze did not release")
		check_steps(actor,i)
		actor.free()
		count += 1


func check_steps(actor, variant: int) -> void:
	var sk := actor.rig as Skeleton3D
	var ids := {}
	for j in sk.get_bone_count():
		ids[String(sk.get_bone_name(j)).trim_prefix("mixamorig_")] = j
	var size := MayoPlayer.CAPSULE_HEIGHT / float(Cast.Game.PLAYER_CHARACTER_SOURCE_HEIGHTS[variant]) \
			* float(Cast.Game.PLAYER_CHARACTER_SIZE_MULTIPLIERS[variant])
	var worst := 0.
	for key in [&"Walk",&"Run"]:
		var cycle: float = actor.animator.get_animation(key).length
		var speed: float = Stride.Squad.STEP_SPEED * (2. if key == &"Run" else 1.)
		for angle in [0.,PI*.25,-PI*.5,PI*.5]:
			var heading := Basis(Vector3.UP,angle).z
			var start := Vector3.INF
			var held := 0
			var best := 0
			for k in 97:
				var time := cycle*k/96.
				Cast.play_at(actor.animator,key,time)
				var view := sk.get_bone_global_pose(ids.Head)
				Stride.turn_steps(sk,ids,angle)
				check(sk.get_bone_global_pose(ids.Head).is_equal_approx(view),"stride rotated aim")
				var foot := sk.get_bone_global_pose(ids.LeftFoot)
				var depth := (foot.origin.y-Stride.Squad.sole_height(foot.basis,variant))*size
				if depth > .015:
					held = 0
					continue
				var sole := foot.origin * size + heading * (speed*time)
				sole.y = 0.
				if held == 0:
					start = sole
				held += 1
				best = maxi(best,held)
				worst = maxf(worst,sole.distance_to(start))
			check(best >= 6,"missing planted step "+key)
	print("P%d planted drift %.4f m" % [variant+1,worst])
	check(worst < .085,"sliding foot P%d at %.3f m" % [variant+1,worst])


func check_ensemble() -> void:
	var actors := ["Ines","Crew_Man","Crew_Woman"]
	for role: String in Humans.ROLES:
		for i in range(1,4):
			actors.append(role+str(i))
	for role: String in actors:
		var actor: Node3D
		if role.begins_with("Crew_"):
			actor = Cast.Festival.firefighter(role == "Crew_Woman")
		elif role == "Ines":
			actor = Humans.make(role)
		else:
			actor = Humans.make(role.left(-1),int(role.right(1)))
		stage.add_child(actor)
		var bank := Motion.library("Guest_"+role) as Motion
		var player := actor.find_child("AnimationPlayer",true,false) as AnimationPlayer
		var rig := actor.get_node(bank.rig_path) as Skeleton3D
		for key in bank.get_animation_list():
			var clip := player.get_animation(key)
			check(clip != null and clip.length > 0.,role+" / "+key)
			Cast.play_at(player,key,0.)
			var a := poses(rig)
			Cast.play_at(player,key,clip.length * .44)
			check(changed(a,poses(rig)),role+" frozen / "+key)
			if String(key).begins_with("Plaza"):
				plaza += 1
			else:
				shared += 1
		actor.free()


func check_handoffs() -> void:
	var cob := stage.actors.TX_PopLote as Cast.Corn
	var model := cob._animator.get_parent() as Node3D
	var bank := Motion.library("TX_PopLote") as Motion
	var rig := model.get_node(bank.rig_path) as Skeleton3D
	check(bank.release_points.size() == Drops.size(),"missing scatter points")
	for i in Drops.size():
		var key := "Kernel.%02d" % i
		if i >= 32 and i <= 34:
			key = ["Seed.Outer.R","Seed.Outer.L","Seed.Heart"][i-32]
		var bone := rig.find_bone(key)
		var at: float = Drops[i][0]
		Cast.play_at(cob._animator,&"Shake",at-.018)
		check(rig.get_bone_pose_scale(bone).y > .45,key+" released early")
		Cast.play_at(cob._animator,&"Shake",at)
		var point := model.transform * rig.get_bone_global_pose(bone).origin
		check(point.distance_to(bank.release_points[i]) < .001,key+" handoff offset")
		check(rig.get_bone_pose_scale(bone).y < .001,key+" doubled")
		Cast.play_at(cob._animator,&"Idle",1.)
		check(rig.get_bone_pose_scale(bone).y < .001,key+" regrew")
	var dog := stage.actors.TX_Hiccup as Cast.Texas
	model = dog._chili.get_parent()
	rig = model.find_child("Skeleton3D",true,false)
	var dollop := rig.find_bone("Dollop")
	Cast.play_at(dog._chili,&"ChiliLob",Cast.Texas.CHILI_RELEASE-.017)
	var delta := model.transform * rig.get_bone_global_pose(dollop).origin - Chili.RELEASE
	check(delta.length() < .005,"chili at "+str(delta))
	check(rig.get_bone_pose_scale(dollop).x > 1.,"chili gone before launch")
	Cast.play_at(dog._chili,&"ChiliLob",Cast.Texas.CHILI_RELEASE)
	check(rig.get_bone_pose_scale(dollop).x < .001,"double chili at launch")
	Cast.play_at(dog._chili,&"ChiliLob",Cast.Texas.CHILI_CYCLE-.01)
	check(rig.get_bone_pose_scale(dollop).x > .97,"chili did not refill")


func check_spit() -> void:
	var owner := stage.actors.Toma_Spitter as MayoEnemy
	var anim := owner._produce_player
	var rig := anim.get_parent().find_child("Skeleton3D",true,false) as Skeleton3D
	var shot := MeshInstance3D.new()
	stage.add_child(shot)
	var path := Cast.Game.SpitMotion.new()
	var origin := owner.global_position+Vector3.UP*(owner.height*.3)
	var nozzle := rig.find_bone("Nozzle")
	var tip := rig.get_bone_global_rest(nozzle).affine_inverse()*Vector3(0.,2.479,.9)
	Cast.play_at(anim,&"Act",16./24.)
	path.start(rig,shot,origin)
	for step in 9:
		var age := step / 60.
		var at := origin + Vector3.FORWARD * (16.*age)
		Cast.play_at(anim,&"Act",(16.+32.*age/owner.SPIT_FOLLOW_THROUGH)/24.)
		shot.global_position = at
		path.place(at)
		if step <= 3:
			var mouth := rig.to_global(rig.get_bone_global_pose(nozzle)*tip)
			check(shot.global_position.distance_to(mouth)<.001,"spit came through bottle")
		if at.distance_to(origin) >= path.HANDOFF:
			check(shot.global_position == at and shot.scale == Vector3.ONE,"spit missed trajectory")
	shot.free()
	path.free()


func check_catch() -> void:
	var corn := stage.actors.TX_PopLote as Cast.Corn
	var bun := stage.actors.TX_Flop as Cast.Texas
	var who = Cast.Game.PLAYER_CHARACTERS[2].instantiate()
	stage.add_child(who)
	who.position = Vector3(-10,0,-10)
	bun.position.x = -9.
	corn.position.x = -7.
	var contact := corn.position + Vector3.UP*.53
	var health := bun.health
	var where := bun.position
	Cast.play_at(bun._burger,&"Idle",.1)
	stage.encounters.offer_splash(corn,contact,Color("fff0a8"),who)
	var drop := bun._attack_pose.get_node_or_null("SauceCatch") as Cast.Encounters.SauceCatch
	check(drop != null,"missing fair catch")
	if drop:
		for j in range(3,20):
			bun._burger.seek(j/24.,true)
			drop._process(0.)
			if j == 3:
				check(drop.global_position.distance_to(contact) < .001,"missed corn")
			if j == 18:
				var end := drop._rig.to_global(drop._rig.get_bone_global_pose(drop._loaf)*drop._mouth)
				check(drop.global_position.distance_to(end) < .001,"missed burger")
		check(bun.position == where and bun.health == health and bun._drive_remaining == 0.,"splash changed gameplay")
		bun.show_attack_pose(.42)
		drop._process(0.)
		check(drop.is_queued_for_deletion() and bun._burger.current_animation == &"SnapRush","splash delayed attack")
	who.free()


func check_replica() -> void:
	var victim := MayoPlayer.new()
	stage.add_child(victim)
	for id: String in Cast.STREETS + Cast.GRUNTS + ["Toma_Brute","Toma_Caprese","Toma_Spitter"]:
		var sender := stage.actors[id] as MayoEnemy
		var clone := stage.enemy(id)
		clone.authority = false
		sender.update_visual_distance(100.*100.,30.)
		clone.update_visual_distance(3.*3.,30.)
		if id in Cast.GRUNTS or id == "Street_Toast":
			var gap := .5*clampf(sender.move_speed*.19,.55,1.72)
			victim.position = sender.position + Vector3.RIGHT*(sender.radius+sender._target_radius(victim)+sender.contact_reach+gap)
			sender.velocity = Vector3.RIGHT*sender.move_speed
			sender._prepare_contact(victim,true)
			clone.apply_network_state(sender.position,.42,sender.health,sender.network_pose())
			check(absf(clone._contact_prep-.5) < .02,id+" anticipation lost at distance")
		sender._play_attack_animation()
		if id == "Street_Fry":
			sender._attack_lock_left = .77
		elif sender._tomatina_rig:
			sender._tomatina_contact_left = .37
		elif id == "Toma_Spitter":
			sender._spit_windup = .5*sender.SPIT_WINDUP
		elif sender._produce_player:
			Cast.play_at(sender._produce_player,&"Act",.41)
		elif sender._animation_player:
			Cast.play_at(sender._animation_player,sender._attack_animation,.48)
		var code := sender._performance_code()
		check(code >= MayoEnemy.STRIKE_CODE,id+" strike not encoded")
		clone.apply_network_state(sender.position,.42,sender.health,sender.network_pose())
		check(clone.is_alive() and is_equal_approx(clone.fall_angle,sender.fall_angle),id+" flinch changed")
		if id == "Street_Fry":
			check(clone._fry_visual._attacking,id+" slam missing")
		else:
			check(absi(clone._performance_code()-code) <= 1,id+" strike lost")
		if id == "Toma_Spitter":
			sender._spit_windup = 0.
			sender._spit_cooldown = sender.SPIT_INTERVAL
			clone.apply_network_state(sender.position,.42,sender.health,sender.network_pose())
			check(absf(clone._produce_player.current_animation_position-16./24.)<.02,"spit release lost")
			sender._spit_cooldown = 0.
			clone.apply_network_state(sender.position,.42,sender.health,sender.network_pose())
			check(clone._produce_player.current_animation == &"Idle","stale spit pose")


func check_doctor() -> void:
	const Office := Cast.Office
	var lines := Office.DOCTOR_LINES + Office.APPRAISAL_MID_LINES
	lines.append_array([Office.APPRAISAL_START_LINE, Office.APPRAISAL_KNOWN_LINE, Office.ACHIEVEMENT_LINE])
	for kind in LuxuryItems.INES:
		lines.append(Office.appraisal_line({"kind": kind}))
	for value in [0, 500, 2500]:
		lines.append(Office.appraisal_line({"genuine": value > 0, "value": value}))
	var actor := Cast.performance(stage.actors.Office_Doctor, "Office_Doctor")
	var anim := actor.get_node("AnimationPlayer") as AnimationPlayer
	var sk := actor.get_node("Skeleton3D") as Skeleton3D
	var seen := {}
	for line in lines:
		var key: StringName = line[2]
		check(not seen.has(key) and anim.has_animation(key), "missing or reused dialogue " + key)
		seen[key] = true
		var clip := anim.get_animation(key)
		check(clip.loop_mode == Animation.LOOP_NONE and clip.length < Office.DOCTOR_LINE_TIME
			and anim.animation_get_next(key) == &"Idle", "dialogue recovery " + key)
		Cast.play_at(anim, key, .04)
		var start := poses(sk)
		Cast.play_at(anim, key, .6)
		check(changed(start, poses(sk)), "frozen dialogue " + key)
		for i in range(1, ceili(clip.length * 48)):
			anim.seek(i / 48., true)
			for side in ["L", "R"]:
				var wrist := sk.get_bone_pose_position(sk.find_bone("Hand." + side))
				var elbow := sk.get_bone_pose_position(sk.find_bone("Fore." + side))
				check(absf(wrist.length() - .284) < .002 and absf(elbow.length() - .3264) < .002,
					"detached arm " + key)
	check(seen.size() == 32, "office dialogue coverage")
	for mesh: MeshInstance3D in sk.get_children():
		var mat := mesh.material_override as ShaderMaterial
		check(mat != null and mat.shader == Office.PROJECTION_CRT and mat.next_pass != null,
			"missing projector signal")


func run() -> void:
	root.add_child(stage)
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	stage.everyone()
	for id: String in stage.actors:
		check_role(id,stage.actors[id])
	check_players()
	check_ensemble()
	check_handoffs()
	check_spit()
	check_catch()
	check_doctor()
	check_replica()
	check(count == 69 and shared == 304 and clips+shared == 480 and plaza == 5,"cast coverage")
	stage.queue_free()
	await process_frame
	print("CAST_MOTION actors=%d shared=%d clips=%d plaza=%d failures=%d" % [count,shared,clips+shared,plaza,failures])
	quit(int(failures != 0))
