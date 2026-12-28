extends Node3D
## A cast on the film street. None of these actors affect rescue or kill scores.
const Cast := preload("res://scripts/tomatina_human_cast.gd")
## 사람 모델은 공통 파일에서 만든다. 구조대 소방관만 토마티나 배역 파일(`Cast.firefighter`)에 있다.
const HUMANS := preload("res://scripts/human_models.gd")
const Tomato := preload("res://scripts/tomatina_enemy_rig.gd")
const WaterSpray := preload("res://scripts/water_spray.gd")
const TIP := Vector3(-2.05, 1.63, .16)
const SPRAY := 2.35
var evacuees: Array[Node3D] = []
var _crew: Array[AnimationPlayer] = []
var attackers: Array[Tomato] = []
var jet: MeshInstance3D
var foam: MultiMeshInstance3D
var sound: AudioStreamPlayer
var sprayed := false

func build(engine: Node3D, muted: bool) -> void:
	add_child(engine)
	engine.position = Vector3(-5.6, 0, -7.8)
	engine.collision_layer = 0
	engine.collision_mask = 0
	_guest("Man", "Brace", Vector3(-3.1,0,0), PI/2, true)
	_guest("Woman", "Guide", Vector3(-2.05,0,-2.45), 1.13, true)
	for role in ["Vendor","Woman","Grandfather"]:
		evacuees.append(_guest(role,"Panic",Vector3.ZERO,-1.5,false))
	for i in 3:
		var enemy := Tomato.new()
		enemy.build(Tomato.BRUTE, .88, 0)
		add_child(enemy)
		preload("res://scripts/enemy_ink.gd").apply(enemy,true)
		attackers.append(enemy)
	var last := Vector3(-5.8,1.18,-1.25)
	var coupling := TIP - Vector3(.74,.09,0)
	for point in [Vector3(-5.76,.18,-.34),Vector3(-5.55,.1,.29),Vector3(-5.04,.1,.83),
			Vector3(-4.44,.12,.86),Vector3(-3.93,.39,.73),Vector3(-3.56,1.1,.53),
			Vector3(-3.23,1.43,.41),coupling]:
		_span(_pipe(.084, Color("c9442b")),last,point)
		last = point
	_span(_pipe(.089, Color("263344")),coupling,TIP)
	for offset: float in [.035,.19,.68]:
		var end := TIP-Vector3(offset,offset*.12,0)
		_span(_pipe(.116, Color("edaa37") if offset == .19 else Color("788b98")),end-Vector3(.065,.008,0),end)
	jet = WaterSpray.make_flow("RescueHose", .092, .193, 7.6, 0.)
	add_child(jet)
	foam = MultiMeshInstance3D.new()
	var drop := SphereMesh.new()
	drop.radius = .064
	drop.height = .128
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = WaterSpray.DROPLET_MESH.material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = drop
	batch.instance_count = 128
	foam.multimesh = batch
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	foam.hide()
	add_child(foam)
	if not muted:
		sound = AudioStreamPlayer.new()
		sound.stream = preload("res://assets/audio/tomatina_intro/hose.wav")
		sound.volume_db = -7
		add_child(sound)

func _guest(role: String, clip: String, at: Vector3, yaw: float, crew: bool) -> Node3D:
	var guest := Cast.firefighter(role == "Woman") if crew else HUMANS.make(role)
	add_child(guest)
	guest.position = at
	guest.rotation.y = yaw
	if not crew:
		guest.find_child("FireHelmet",true,false).hide()
		guest.find_child("BeerMug",true,false).hide()
	var animation := guest.find_child("AnimationPlayer",true,false) as AnimationPlayer
	if crew:
		_crew.append(animation)
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.play(clip)
	animation.seek(.13*evacuees.size(),true)
	return guest

func _pipe(radius: float, tint: Color) -> MeshInstance3D:
	var segment := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.radial_segments = 8
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	tube.material = mat
	segment.mesh = tube
	add_child(segment)
	return segment

func _span(pipe: Node3D, a: Vector3, b: Vector3) -> void:
	pipe.transform = Transform3D(Basis(Quaternion(Vector3.UP,a.direction_to(b))).scaled_local(
		Vector3(1,a.distance_to(b),1)),(a+b)*.5)

func sample(t: float, camera: Camera3D) -> void:
	for i in _crew.size():
		# The guide waves through the evacuees. The hose operator braces before
		# the jet opens, then keeps both hands on the existing coupling.
		var start := .26 if i==0 else .06
		var player := _crew[i]
		var action := &"Brace" if i==0 else &"Guide"
		var local := t-start
		if local < 0.:
			action = &"Wait"
			local = t
		elif local < 2.:
			action = &"Respond"
		else:
			local -= 2.
		if player.current_animation != action:
			player.play(action)
		player.seek(fposmod(local,player.current_animation_length),true)
	for i in evacuees.size():
		var run := clampf((t-.28*i)/2.55,0.,1.)
		evacuees[i].position = Vector3(3.2+i*.84,0,-1.9-i*.6).lerp(Vector3(-3.65,0,-3.4-i*.52),run)
		evacuees[i].visible = run < 1.
	var fire := t-SPRAY
	var sweep := clampf((fire-.25)/.53,0.,2.)
	var end := Vector3(5.5,.84,-.72+sweep*1.19)
	jet.visible = fire > 0
	foam.visible = jet.visible
	if jet.visible:
		if not sprayed and sound:
			sound.play()
		sprayed = true
		var reach := clampf(fire * 4., .001, 1.)
		end = TIP.lerp(end, reach)
		var rise := .17 * reach * reach
		WaterSpray.aim(jet, TIP, end, rise)
		for i in foam.multimesh.instance_count:
			var u := fposmod(t*2.8+i*.618,1.)
			var angle := i*2.13+t*6
			var burst := i%3 == 0
			var spread := u*1.38 if burst else .09+u*.15
			var point := end if burst else TIP.lerp(end,u)
			if not burst:
				point.y += rise * 4. * u * (1. - u)
			point += Vector3(u if burst else 0.,sin(angle),cos(angle))*spread
			foam.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,point))
	for i in attackers.size():
		var hit := clampf((fire-.19-i*.53)/1.08,0.,1.)
		var enemy := attackers[i]
		enemy.position = Vector3(5.8-minf(t,2.5)*.83+hit*6.7,3.3*sin(PI*hit),-.72+i*1.19)
		enemy.rotation = Vector3(0,-PI/2,-hit*TAU)
		enemy.sample(&"Lumber",fposmod(t*1.6+.28*i,1.))
		enemy.visible = hit < 1.
	var pan := smoothstep(1.6,2.95,t)
	var eye := Vector3(-.6,2.65,6.5).lerp(Vector3(1.4,3.1,10.3),pan)
	var target := Vector3(-1.,1.,-2.1).lerp(Vector3(1.2,1.24,0),pan)
	camera.global_position = to_global(eye)
	camera.look_at(to_global(target))
	camera.fov = 46
