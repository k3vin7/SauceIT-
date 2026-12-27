extends Node3D
## Exercise the production builders. No duplicate meshes, imported render
## caches or Blender dependency in the fixture or the game.
const Motion := preload("res://scripts/cast_motion.gd")
const Game := preload("res://scripts/mayo_prototype.gd")
const Office := preload("res://scripts/office_lobby.gd")
const King := preload("res://scripts/tomatina_press_king.gd")
const Encounters := preload("res://scripts/texas_fair_encounters.gd")
const Texas := preload("res://scripts/texas_fair_enemy.gd")
const Corn := preload("res://scripts/texas_poplote.gd")
const Livestock := preload("res://scripts/texas_fair_livestock.gd")
const Humans := preload("res://scripts/human_models.gd")
const Festival := preload("res://scripts/tomatina_human_cast.gd")
const Shelter := preload("res://scripts/tomatina_refuge_survivors.gd")
const Refuge := preload("res://scripts/texas_fair_refuge.gd")
const Fair := preload("res://scripts/texas_fair.gd")
const STREETS := ["Street_Burger","Street_Fry","Street_Toast"]
const GRUNTS := ["Toma_Grunt","Toma_GruntFan","Toma_GruntPlum","Toma_GruntLean","Toma_GruntRibbed"]
const TOMATINA := ["Toma_Ripe","Toma_Brute","Toma_Barrel","Toma_Ball","Toma_King","Toma_Caprese","Toma_Spitter"]
const TEXAS := ["TX_Flap","TX_Flip","TX_Flop","TX_CookieRoll","TX_JamRoll","TX_MapleRoll","TX_Hiccup","TX_PopLote"]
const CREW := ["Crew_Man","Crew_Woman","Office_Doctor"]
const FARM := ["Fair_Pig","Fair_Chicken","Fair_Cow"]
var _enemies: Array[MayoEnemy] = []
var actors := {}
var fair: Fair
var refuge: Refuge
var encounters: Encounters


func _ready() -> void:
	encounters = Encounters.new()
	encounters.world = self
	add_child(encounters)


func enemy(id: String) -> MayoEnemy:
	var body: MayoEnemy
	if id.begins_with("TX_"):
		body = Corn.new() if id == "TX_PopLote" else Texas.new()
	else:
		body = King.new() if id == "Toma_King" else MayoEnemy.new()
	add_child(body)
	body.name = id
	match id:
		"Street_Burger": body.build(.04, .1, Color("4d3f6b"))
		"Street_Fry": body.build_fry_stalker(.04,.1)
		"Street_Toast": body.build_moldy_toast_rusher(.04,.1,load(Game.MOLDY_TOAST_RUSHER_SCENE_PATH))
		"Toma_Ripe": body.build_tomato_grunt(.04,.1,2)
		"Toma_Brute": body.build_tomato_brute(.04,.1)
		"Toma_Barrel": body.build_bowling_tomato(.04,.1)
		"Toma_Ball": body.build_tomato_ball(.04,.1,actors.get("Toma_Barrel"))
		"Toma_King": (body as King).build_press_king(.04,.1)
		"Toma_Caprese": body.build_caprese_crawler(.04,.1)
		"Toma_Spitter": body.build_ketchup_spitter(.04,.1)
		_:
			if id in GRUNTS:
				body.build_tomato_grunt(.04,.1,0,GRUNTS.find(id))
			else:
				_texas(body,id.trim_prefix("TX_"))
	body.position.y = body.stand_height()
	body.roster_index = _enemies.size()
	_enemies.append(body)
	actors[id] = body
	return body


func _texas(body: Texas, key: String) -> void:
	body.encounters = encounters
	var rig: Node3D
	var mesh: Mesh
	if key in Encounters.DONUT_MODELS:
		body.donut_flavour = Encounters.DONUT_MODELS.find(key)
		mesh = load("res://assets/enemies/Stage3_JamRoll/%s.res" % key)
	else:
		var folder := key
		if key in Encounters.BURGER_MODELS:
			folder = "FlutterBurger"
			body.role = Texas.Role.BURGER
		else:
			body.role = Texas.Role.POPLOTE if key == "PopLote" else Texas.Role.CHILI
		rig = load("res://assets/enemies/Stage3_%s/%s.scn" % [folder,key]).instantiate()
		mesh = rig.find_children("*","MeshInstance3D",true,false)[0].mesh
	var box := BoxShape3D.new()
	box.size = mesh.get_aabb().size * Vector3(.87,1.,.87)
	body.build_fair(mesh,box,.04,.1,rig)


func festival() -> void:
	for role: String in Humans.WITNESSES:
		var guest := Humans.make(role.left(-1),int(role.right(1)))
		add_child(guest)
		actors["Crowd_"+role] = guest
	for i in 2:
		var firefighter := Festival.firefighter(i == 1)
		add_child(firefighter)
		actors[CREW[i]] = firefighter
	var shelter := Shelter.new()
	add_child(shelter)
	for room: Array in Shelter.PEOPLE:
		for person: Dictionary in room:
			var actor := Shelter.Survivor.new()
			actor.person = person
			shelter.add_child(actor)
			shelter.people.append(actor)
			shelter._build_guest(actor,0)
			var bench := MeshInstance3D.new()
			bench.mesh = Shelter._bake_bench(.67)
			actor.add_child(bench)
			actors[actor.animation.get_parent().get_meta(Motion.TAG)] = actor


func projection() -> void:
	var room := Office.ROOM_SCENE.instantiate()
	var projector := room.get_node("DoctorHologram") as Node3D
	room.remove_child(projector)
	room.free()
	add_child(projector)
	var office := Office.new()
	office._install_projection(projector)
	office.free()
	actors["Office_Doctor"] = projector


func residents() -> void:
	fair = Fair.new()
	fair.staged_loading = true
	add_child(fair)
	refuge = Refuge.new()
	fair.add_child(refuge)
	refuge.build(fair)
	for i in Refuge.PEOPLE.size():
		actors["Fair_%02d" % (i+1)] = refuge.get_node("ShelterSurvivor%d" % i)
	var herd := Livestock.new()
	add_child(herd)
	for id: String in FARM:
		actors[id] = herd.get_node(id.trim_prefix("Fair_")+"_01")


func everyone() -> void:
	for id: String in STREETS + GRUNTS + TOMATINA + TEXAS:
		enemy(id)
	festival()
	projection()
	residents()


static func performance(subject: Node, id: String) -> Node:
	if subject.get_meta(Motion.TAG, "") == id or subject.get_meta(&"cast_gesture","") == id:
		return subject
	for child in subject.get_children():
		var result := performance(child,id)
		if result:
			return result
	return null


static func play_at(anim: AnimationPlayer, key: StringName, t: float) -> void:
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.playback_default_blend_time = 0.
	if anim.assigned_animation != key:
		anim.play(key,0.)
	anim.seek(clampf(t,0.,anim.get_animation(key).length),true)


## Select a beat using the real attack and dialogue clocks. Input 0..1
## spans the performance. A negative value picks a frame in the idle loop.
static func pose(id: String, body: Node3D, t: float) -> void:
	var actor := performance(body,id) as Node3D
	assert(actor != null, "Unit not bound: "+id)
	var anim: AnimationPlayer
	var players := actor.find_children("*","AnimationPlayer",true,false)
	if not players.is_empty():
		anim = players[0]
	var enemy_body := body as MayoEnemy
	if id == "Toma_Ball":
		enemy_body._rolling_fruit.reset()
		if t >= 0.:
			enemy_body._roll_ball_visual(maxf(.001,t*TAU*2.*enemy_body.radius))
	elif id == "Street_Fry":
		var fries = enemy_body._fry_visual
		fries._attacking = false
		fries._idle = -minf(t,0.)*4.
		if t >= 0.:
			fries.play_slam(1.4, t*1.4)
		fries._process(0.)
	elif enemy_body and enemy_body._tomatina_rig:
		var clip := &"Contact"
		match id:
			"Toma_Ripe": clip = &"Fuse"
			"Toma_Brute": clip = &"Windup"
			"Toma_Barrel": clip = &"Roll"
		var rig := enemy_body._tomatina_rig
		if t < 0.:
			rig.sample(&"Idle",-t)
		elif clip == &"Contact" and t < 13./48.:
			rig.sample(&"Prepare", t*48./13.)
		else:
			rig.sample(clip, (t*48.-13.)/35. if clip == &"Contact" else t)
	elif enemy_body is Texas and (enemy_body as Texas)._donut:
		var wheel := (enemy_body as Texas)._donut
		wheel._spin = 0.
		wheel._left = 0.
		wheel._idle_time = -minf(t,0.)*4.
		wheel.set_pressure(0.)
		if t < 0.:
			wheel.roll(Vector3.ZERO,0.)
		elif t*48. <= 17.:
			wheel.wind_up(.7)
			wheel.roll(Vector3.ZERO,.7*t*48./17.)
		else:
			var u := (t*48.-17.)/31.
			wheel.set_pressure(u)
			wheel.roll(Vector3.FORWARD*Texas.DONUT_RANGE*u,.01)
	elif enemy_body is Corn:
		var cob := enemy_body as Corn
		cob._emergence.position.y = 0.
		play_at(anim,&"Shake",maxf(0.,t)*5.2)
	else:
		var clip := &"Act"
		var stay := &"Idle"
		if id.begins_with("Street_"):
			clip = enemy_body._attack_animation
		elif id == "Toma_King":
			clip = &"Slam"
		elif id.begins_with("TX_"):
			clip = &"ChiliLob" if id == "TX_Hiccup" else &"SnapRush"
		elif id in FARM:
			clip = &"Forage"
		elif id.begins_with("Crowd_") or id.begins_with("Crew_"):
			clip = &"Respond"
			stay = &"Wait"
		elif id.begins_with("Fair_") or id.begins_with("Shelter_"):
			var bank := Motion.library(id) as Motion
			clip = &"SeatedTalk" if bank.seat_height > 0. else &"Talk"
			stay = &"Seated" if bank.seat_height > 0. else &"Idle"
		var name_to_play := stay if t < 0. else clip
		play_at(anim,name_to_play,absf(t)*anim.get_animation(name_to_play).length)
