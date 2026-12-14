extends "res://scripts/press_king_entrance.gd"

const COLLAPSE := preload("res://assets/props/Stage2_ExtractionRubble/Stage2_ExtractionRubble.glb")
const AUTHORED_SPAN := 31.648
const ESCAPE_DURATION := 24.5
const RESCUE_TIME := 5.25
const ESCAPE_SPEED := 22.0
const Finale := preload("res://scripts/tomatina_rescue_finale.gd")
var rescue: Finale
var sky: MeshInstance3D
var wheels: Array[Node3D] = []
var dancers: Array[AnimationPlayer] = []
var rigs: Array[Skeleton3D] = []
var heading: Label
var credits: Label
var pages: Array = []
const COUNTRY_LOOP_START := 80.0
const COUNTRY_LOOP_LENGTH := 300.0
const RIDER_BEATS_PER_SECOND := 2.0
const WALL_RETURN_DEPTH := 4.8
const WALL_RETURN_THICKNESS := 1.35
var plume: MeshInstance3D
var plume_material: ShaderMaterial
var arrived := false
var bay := Rect2()
var barrier: StaticBody3D
var truck_body: ContaminableObject
var truck_mesh: Mesh
var nav_backup := {}
var nav_locked := false
var final_at := Vector3.ZERO
var wall_bodies: Array[RigidBody3D] = []
var chunk_rest_rotations: Array[Vector3] = []
var breached := false
var impact_count := 0
var vehicle_distance := 0.0
var truck_nav_backup := {}
var wall_span := 0.0
var sealed_wall_span := 0.0
var escape_active := false
var escape_finished := false
var escape_elapsed := 0.0
var _farewell
const FarewellRadio := preload("res://scripts/doctor_dialogue.gd")
var escape_root: Node3D
var escape_truck: Node3D
var escape_riders: Array[Node3D] = []
var escape_rider_bases: Array[Vector3] = []
var escape_camera_before := Transform3D.IDENTITY
var escape_fov_before := 75.0
var escape_hud_before := true

func configure(owner_world) -> void:
	world = owner_world
	name = "FireTruckArrival"
	process_priority = 110
	bay = TomatinaMap.rect_world(TomatinaMap.FIRE_BAY)
	wall_at = Vector3(bay.get_center().x,0,bay.end.y)
	final_at = TomatinaMap.fire_truck_box().position
	final_at.y = 0
	_build_facade()
	facade.rotation.y = -PI*.5
	_build_physical_wall()
	_build_titles()
	title.text = "소방차 도착"
	subtitle.text = "생존 팀원과 집결한 뒤 [%s] 구조대에 인계" % preload("res://scripts/game_options.gd").key_label("interact", "E")
	barrier = StaticBody3D.new()
	barrier.name = "EntireExtractionBayLocked"
	barrier.position = Vector3(bay.get_center().x,3.4,bay.get_center().y)
	add_child(barrier)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	# Overlap the generated side walls instead of ending exactly on their seam.
	# That closes the narrow walkable-looking slots at both ends of the facade.
	shape.size = Vector3(sealed_wall_span,6.8,bay.size.y)
	collider.shape = shape
	barrier.add_child(collider)
	# Only bars the lane; what the sauce meets is the masonry drawn in front.
	barrier.set_meta(&"sauce_pass_through", true)
	truck_body = ContaminableObject.new()
	truck_body.name = "ExtractionTruckBody"
	truck_body.size = TomatinaMap.fire_truck_box().size
	truck_body.position = final_at+Vector3.UP*truck_body.size.y*.5
	truck_body.visible_surface = false
	truck_body.collision_corner_cut = .14
	truck_body.collision_layer = 0
	add_child(truck_body)
	world._walls.append(truck_body)
	var kit: Node3D = load(TomatinaVillageArt.KIT_PATH).instantiate()
	var source := kit.find_child("FireEngine",true,false) as MeshInstance3D
	assert(source != null)
	truck_mesh = source.mesh
	kit.free()
	set_process(false)
	set_physics_process(false)

func sync_navigation() -> void:
	if nav_locked or world._nav == null:
		return
	nav_locked = true
	for y in range(TomatinaMap.FIRE_BAY.position.y,TomatinaMap.FIRE_BAY.end.y):
		for x in range(TomatinaMap.FIRE_BAY.position.x,TomatinaMap.FIRE_BAY.end.x):
			var cell := Vector2i(x,y)
			# A map without the fire bay (the practice range) has no such cells.
			if not world._nav.grid.is_in_boundsv(cell):
				continue
			nav_backup[cell] = world._nav.is_walkable(cell)
			world._nav.grid.set_point_solid(cell,true)

func _build_facade() -> void:
	facade = Node3D.new()
	facade.name = "ExtractionWallAndRubble"
	facade.position = wall_at
	add_child(facade)
	# The old facade stopped exactly at the extraction-bay rectangle.  Its end
	# posts did not overlap the neighbouring street walls, so perspective exposed
	# a visible slot beside each post.  Carry the masonry two metres into both
	# flanks and make the collision barrier use this same span.
	wall_span = bay.size.x + 4.0
	sealed_wall_span = wall_span + WALL_RETURN_THICKNESS
	var width := wall_span
	var dark_stone := _material(Color("6f6257"))
	for side in [-1,1]:
		var z := float(side) * (width*.5-.35)
		_box(facade,Vector3(-.08,3.4,z),Vector3(1.05,6.8,1.25),dark_stone)
		# Close the pocket behind each end post.  The main facade sits across the
		# mouth of the bay; without these perpendicular returns a player can look
		# and squeeze around the post into the concealed fire-truck lane.
		var wall_return := _box(facade,
			Vector3(-WALL_RETURN_DEPTH*.5,3.4,float(side)*width*.5),
			Vector3(WALL_RETURN_DEPTH,6.8,WALL_RETURN_THICKNESS),dark_stone)
		wall_return.name = "ExtractionWallReturn%s" % ("Left" if side < 0 else "Right")
	world._register_paint_surfaces(facade)
	var facing := Basis(Vector3.UP, PI * .5)
	# The Blender assembly is authored in plaza space, with +Z toward the
	# camera. Preserve each shard's pivot and the laps between masonry courses.
	var collapse := COLLAPSE.instantiate()
	var finish_material := TomatinaVillageArt.finish_for("toon", {})
	# Keep the apron clear of both hose stands one cell ahead. Compress
	# depth around the common masonry section, preserving all overlaps.
	var section := Vector3(0, 0, -1.45)
	var fit := Vector3(width / AUTHORED_SPAN, 1.0, 0.68)
	for source: MeshInstance3D in collapse.find_children("*", "MeshInstance3D", true, false):
		var chunk := MeshInstance3D.new()
		chunk.name = source.name
		chunk.position = facing * (section + (source.position - section) * fit)
		chunk.basis = facing
		# Thin exposed joists shouldn't cause early contact behind the pile.
		var bounds := source.mesh.get_aabb()
		chunk.set_meta(&"body_size", (bounds.size * fit).min(Vector3(width / 9.0, 2.6, 2.1)))
		facade.add_child(chunk)
		var visual := MeshInstance3D.new()
		visual.name = "Wreckage"
		visual.mesh = source.mesh
		visual.material_override = finish_material
		visual.scale = fit
		chunk.add_child(visual)
		world._add_mesh_paint(chunk)
		chunks.append(chunk)
		chunk_rests.append(chunk.position)
		chunk_rest_rotations.append(chunk.rotation)
	collapse.free()
	dust = CPUParticles3D.new()
	dust.emitting = false
	dust.one_shot = true
	dust.explosiveness = .95
	dust.amount = 40
	dust.lifetime = 1.4
	dust.direction = Vector3.FORWARD
	dust.spread = 65
	dust.initial_velocity_min = 2
	dust.initial_velocity_max = 6
	dust.gravity = Vector3(0,-2,0)
	var puff := SphereMesh.new()
	puff.radius = .35
	puff.height = .7
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = _material(Color("a7947d"))
	dust.mesh = puff
	dust.position = wall_at+Vector3.UP*3
	add_child(dust)
	# A short-lived dust sheet inside the bay masks the service lane after
	# the bricks separate. No collision, no hidden wall after the camera cut.
	plume = MeshInstance3D.new()
	plume.name = "PlasterDust"
	var sheet := QuadMesh.new()
	sheet.size = Vector2(wall_span, 12.0)
	plume.mesh = sheet
	plume_material = ShaderMaterial.new()
	plume_material.shader = preload("res://assets/props/Stage2_ExtractionRubble/plaster_dust.gdshader")
	plume.material_override = plume_material
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.position = wall_at + Vector3(0, 5.85, -1.72)
	plume.hide()
	add_child(plume)

func _truck_visual() -> Node3D:
	var holder := AnimatableBody3D.new()
	holder.name = "ArrivalFireEngine"
	holder.collision_layer = 64
	holder.collision_mask = 32
	holder.sync_to_physics = false
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = truck_body.size
	hull.shape = box
	hull.position.y = truck_body.size.y*.5
	holder.add_child(hull)
	var mesh := MeshInstance3D.new()
	mesh.mesh = truck_mesh
	var material := ShaderMaterial.new()
	material.shader = TomatinaVillageArt.TOON_SHADER
	mesh.material_override = material
	var bounds := truck_mesh.get_aabb()
	var scale := truck_body.size/bounds.size
	var offset := bounds.get_center()
	offset.y = bounds.position.y
	mesh.transform = Transform3D(Basis().scaled(scale),-offset*scale)
	holder.add_child(mesh)
	return holder

func _arrival_siren() -> void:
	if world.muted:
		return
	var clip := AudioStreamWAV.new()
	clip.mix_rate = 22050
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var bytes := PackedByteArray()
	var frames := int(clip.mix_rate * 4.5)
	bytes.resize(frames * 2)
	var phase := 0.0
	for i in frames:
		var t := float(i) / clip.mix_rate
		phase += TAU * (655.0 - 180.0 * cos(t * TAU / 1.4)) / clip.mix_rate
		var envelope := smoothstep(0.0, 1.8, t) * (1.0 - smoothstep(2.6, 4.5, t))
		bytes.encode_s16(i * 2, roundi((sin(phase) + 0.16 * sin(phase * 3.0)) * envelope * 15000))
	clip.data = bytes
	var siren := AudioStreamPlayer3D.new()
	siren.bus = "SFX"
	siren.stream = clip
	siren.unit_size = 14.0
	siren.volume_db = -10.0
	actor.add_child(siren)
	siren.finished.connect(siren.queue_free)
	siren.play()


func start(at: Vector3) -> void:
	if played or active:
		return
	world.finish_tomatina_supply_intro()
	played = true
	active = true
	elapsed = 0
	spawn_at = at
	start_camera = world._camera.global_transform
	prior_fov = world._camera.fov
	input_before = world._input_enabled
	world._input_enabled = false
	if is_instance_valid(world._hud_layer):
		hud_before = world._hud_layer.visible
		world._hud_layer.hide()
	for shooter in world._shooters.values():
		frozen_before[shooter.peer_id] = shooter.player.frozen
		shooter.player.frozen = true
		shooter.player.velocity = Vector3.ZERO
		shooter.firing = false
		shooter.was_firing = false
	actor = _truck_visual()
	actor.rotation.y = 0
	actor.position = Vector3(final_at.x,0,wall_at.z-27.0)
	add_child(actor)
	actor.hide()
	_arrival_siren()
	layer.show()
	set_process(true)
	set_physics_process(true)


## Everyone is already gathered at the engine when this begins.  It is an
## in-engine film rather than a prerecorded clip: the chosen player characters
## ride the same fire engine down a long recycled-looking festival road, so a
## one-to-four-player party sees its actual roster escaping together.
func start_escape(report: Dictionary = {}) -> void:
	if escape_active or escape_finished or not arrived:
		return
	world.finish_tomatina_supply_intro()
	escape_active = true
	escape_elapsed = 0.0
	escape_camera_before = world._camera.global_transform
	escape_fov_before = world._camera.fov
	escape_hud_before = is_instance_valid(world._hud_layer) and world._hud_layer.visible
	world.set_gameplay_input_enabled(false)
	for shooter in world._shooters.values():
		shooter.player.frozen = true
		shooter.player.velocity = Vector3.ZERO
		shooter.firing = false
	if is_instance_valid(world._hud_layer):
		world._hud_layer.hide()
	if is_instance_valid(actor):
		actor.hide()
	_build_escape_road()
	_build_credits(world.mission_report() if report.is_empty() else report)
	_farewell = FarewellRadio.new()
	layer.add_child(_farewell)
	var line := "구조대가 왔네! 이제 우리 트럭으로 돌아오게."
	if world.ines_all_returned():
		line = "이네스가 고맙다더군! 다들 고생했네."
	elif is_instance_valid(world._truck_rescue):
		var rescued: int = world._truck_rescue.rescued_count()
		if rescued > 0:
			line = "주민 %d명이 무사하다네! 잘했어!" % rescued
	_farewell.set_dialogue(line, minf(world.get_viewport().get_visible_rect().size.x - 48.0, 530.0))
	_farewell.position = Vector2(24, 8)
	_farewell.reveal_dialogue()
	if not world.muted:
		_farewell.play_voice(FarewellRadio.VoiceCue.AFFIRM)
	blackout.modulate.a = 0.0
	layer.show()
	set_process(true)
	_process(0.)


func _scenery(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	parent.add_child(piece)


func _build_escape_road() -> void:
	escape_root = Node3D.new()
	escape_root.name = "TomatinaEscapeRoad"
	escape_root.position = Vector3(0.0, 180.0, -40.0)
	add_child(escape_root)
	var asphalt := _material(Color("544452"))
	var shoulder := _material(Color("b9a47d"))
	var stripe := _material(Color("eee4c7"))
	var field := _material(Color("a86a50"))
	var trunk := _material(Color("76513b"))
	var leaves := _material(Color("654052"))
	var village := [_material(Color("c9826c")), _material(Color("d8ad73")),
		_material(Color("83a06d")), _material(Color("7996a3"))]
	var roof := _material(Color("793b32"))
	var flags := [_material(Color("d9473f")), _material(Color("e5bd45")),
		_material(Color("4b8f91")), _material(Color("e9dfad"))]
	var rail := _material(Color("b99a98"))
	for segment in 26:
		var z := -20.0 + float(segment) * 20.0
		_scenery(escape_root, Vector3(0.0, -0.24, z), Vector3(18.0, 0.42, 20.0), asphalt)
		_scenery(escape_root, Vector3(-11.0, -0.30, z), Vector3(4.0, 0.30, 20.2), shoulder)
		_scenery(escape_root, Vector3(11.0, -0.30, z), Vector3(4.0, 0.30, 20.2), shoulder)
		_scenery(escape_root, Vector3(-68.0, -0.46, z), Vector3(110.0, 0.20, 20.0), field)
		_scenery(escape_root, Vector3(68.0, -0.46, z), Vector3(110.0, 0.20, 20.0), field)
		for dash in 2:
			_scenery(escape_root, Vector3(0.0, 0.012, z - 5.0 + dash * 10.0),
				Vector3(0.24, 0.025, 4.8), stripe)
		for side in [-1.0, 1.0]:
			if segment < 5:
				# The last village blocks use the same overhangs as the playable town.
				var house_at := Vector3(side * 15.0, 3.6, z)
				_scenery(escape_root, house_at, Vector3(7.2, 7.2, 12.5),
					village[(segment + (0 if side < 0.0 else 2)) % village.size()])
				_scenery(escape_root, house_at + Vector3.UP * 4.0,
					Vector3(7.7, 1.25, 13.0), roof)
				var frontage := Basis(Vector3.UP, -float(side) * PI * 0.5)
				for bay_offset in [-StreetMap.CELL * 0.5, StreetMap.CELL * 0.5]:
					world._tomatina_art.film_arcade(escape_root, Transform3D(frontage,
						Vector3(side * 11.39, 0.0, z + bay_offset)))
			else:
				# The country repeats every fifteen segments.  The truck can loop this
				# exact 300 m stretch indefinitely without a different tree pattern
				# revealing the wrap behind a result screen.
				_scenery(escape_root,Vector3(side*9.,.82,z),Vector3(.17,.32,20.),rail)
				_scenery(escape_root,Vector3(side*9.,.36,z),Vector3(.23,.92,.25),rail)
				_scenery(escape_root,Vector3(side*7.9,.01,z),Vector3(.15,.025,20.),stripe)
				var country_segment := segment - 5
				var offset := float(posmod(country_segment * 7 + int(side), 5)) * 0.55
				var tree_at := Vector3(side * (14.0 + offset), 1.4,
					z + float((country_segment * 3) % 5) - 2.0)
				_scenery(escape_root, tree_at, Vector3(0.55, 3.0, 0.55), trunk)
				var crown := MeshInstance3D.new()
				var crown_mesh := SphereMesh.new()
				crown_mesh.radius = 2.0 + float(country_segment % 3) * 0.25
				crown_mesh.height = crown_mesh.radius * 1.65
				crown_mesh.radial_segments = 8
				crown_mesh.rings = 5
				crown_mesh.material = leaves
				crown.mesh = crown_mesh
				crown.position = tree_at + Vector3.UP * 2.4
				escape_root.add_child(crown)
		if segment < 4:
			for flag in 9:
				_scenery(escape_root, Vector3(-8.0 + flag * 2.0, 7.2, z + 4.0),
					Vector3(0.72, 0.82 + float(flag % 2) * 0.28, 0.10),
					flags[(segment + flag) % flags.size()])
	sky = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 110.
	dome.height = 220.
	var dusk := ShaderMaterial.new()
	dusk.shader = preload("res://scripts/tomatina_sunset.gdshader")
	dome.material = dusk
	sky.mesh = dome
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	escape_root.add_child(sky)
	rescue = Finale.new()
	escape_root.add_child(rescue)
	rescue.build(_truck_visual(),world.muted)
	# Reuse the collapsed street behind the responders without gameplay bodies.
	var debris := COLLAPSE.instantiate() as Node3D
	rescue.add_child(debris)
	debris.position = Vector3(2.7,-1.8,-15.6)
	debris.scale = Vector3(.89,.79,.85)
	TomatinaVillageArt.shade_kit(debris)
	escape_truck = preload("res://scripts/tomatina_entrance.gd").BONGO.instantiate()
	escape_truck.name = "PartyBongo"
	escape_root.add_child(escape_truck)
	TomatinaVillageArt.shade_kit(escape_truck)
	for wheel in escape_truck.find_children("Wheel*","Node3D",true,false):
		wheels.append(wheel)
	escape_truck.rotation.y = PI
	escape_truck.position.x = 2.8
	_build_escape_riders()


func _build_escape_riders() -> void:
	var riders: Array = world._shooters.values()
	riders.sort_custom(func(a, b): return a.spawn_slot < b.spawn_slot)
	for i in mini(riders.size(), 4):
		var shooter = riders[i]
		var rider := world.PLAYER_CHARACTERS[shooter.character_index].instantiate() as Node3D
		rider.name = "EscapeRider%d" % shooter.peer_id
		var x := 0.0 if riders.size() == 1 else (-.57 if i%2 == 0 else .57)
		rider.position = Vector3(x,2.96,2.21 if i<2 else -.18)
		rider.scale = shooter.player_visual.scale * (.54 if riders.size()>2 else .58)
		escape_truck.add_child(rider)
		escape_riders.append(rider)
		escape_rider_bases.append(rider.position)
		var animation := rider.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animation.play(&"Walk")
		dancers.append(animation)
		rigs.append(rider.find_children("*","Skeleton3D",true,false)[0])


func _update_escape_riders(t: float) -> void:
	for i in escape_riders.size():
		var rider := escape_riders[i]
		var phase := t*TAU*RIDER_BEATS_PER_SECOND + .42*i
		var sway := sin(phase*.5 + PI*(i%2))
		var hop := maxf(0., sin(phase))
		rider.position = escape_rider_bases[i] + Vector3(.09*sway,.13*hop,0)
		# Start facing the chase camera, then turn to watch the sun.
		rider.rotation = Vector3(.044*cos(phase), PI*smoothstep(4.+.22*i,5.+.22*i,t)+.25*sway,-.115*sway)
		var anim := dancers[i]
		anim.seek(fposmod(phase/TAU*.5,1.)*anim.current_animation_length,true)
		var rig := rigs[i]
		for side: String in ["Left","Right"]:
			var sign_x := 1. if side=="Left" else -1.
			var reach := .55+.45*sway*sign_x
			for part in ["Arm","ForeArm"]:
				var bone := rig.find_bone("mixamorig_"+side+part)
				var child := rig.find_bone("mixamorig_"+side+("ForeArm" if part=="Arm" else "Hand"))
				var pose := rig.get_bone_global_pose(bone)
				var direction := pose.origin.direction_to(rig.get_bone_global_pose(child).origin)
				var aim := Vector3(sign_x*.85,reach-.36,.24) if part=="Arm" else Vector3(.37*sway,.85,.46-.3*hop)
				pose.basis = Basis(Quaternion(direction,aim.normalized()))*pose.basis
				rig.set_bone_global_pose(bone,pose)


func _process(delta: float) -> void:
	if not escape_active:
		super._process(delta)
		return
	escape_elapsed += delta
	var t := escape_elapsed-RESCUE_TIME
	escape_truck.visible = t >= 0
	if t < 0:
		rescue.sample(escape_elapsed,world._camera)
	else:
		if is_instance_valid(rescue):
			rescue.hide()
			rescue.queue_free()
			rescue = null
		_drive(t)
	sky.position = world._camera.global_position-escape_root.global_position
	if escape_finished:
		return
	var size: Vector2 = world.get_viewport().get_visible_rect().size
	var bars := 1.0-smoothstep(ESCAPE_DURATION-1.,ESCAPE_DURATION,escape_elapsed)
	top_bar.size = Vector2(size.x,42.*bars)
	bottom_bar.position = Vector2(0,size.y-60.*bars)
	bottom_bar.size = Vector2(size.x,60.*bars)
	blackout.modulate.a = 1.-smoothstep(.02,.38,absf(t))
	title.position = Vector2(0,size.y-142)
	title.size = Vector2(size.x,60)
	subtitle.position = Vector2(0,size.y-47)
	subtitle.size = Vector2(size.x,34)
	_update_escape_title_card()
	var alpha := smoothstep(.1,.56,t)*(1.-smoothstep(2.85,3.45,t))
	title.modulate.a = alpha
	subtitle.modulate.a = maxf(alpha, smoothstep(.1,.5,escape_elapsed)*(1.-smoothstep(-.8,-.36,t)))
	_farewell.modulate.a = 1.-smoothstep(1.55,2.15,escape_elapsed)
	_update_credits(t-3.45,size)
	for shooter in world._shooters.values():
		if is_instance_valid(shooter.camera_viewmodel): shooter.camera_viewmodel.hide()
		if is_instance_valid(shooter.first_person_arms): shooter.first_person_arms.hide()
	if escape_elapsed >= ESCAPE_DURATION:
		_finish_escape()


func _drive(t: float) -> void:
	var distance := 24.+t*ESCAPE_SPEED
	if distance >= COUNTRY_LOOP_START + COUNTRY_LOOP_LENGTH:
		distance = COUNTRY_LOOP_START + fposmod(distance-COUNTRY_LOOP_START,COUNTRY_LOOP_LENGTH)
	escape_truck.position.z = distance
	escape_truck.rotation.z = sin(t*2.1)*.012
	for wheel in wheels:
		wheel.rotation.x = -t*ESCAPE_SPEED/.54
	_update_escape_riders(t)
	var offset := Vector3(4.4,5.65,-7.6).lerp(Vector3(.2,4.95,-10.4),smoothstep(.4,4.,t))
	offset = offset.lerp(Vector3(-4.3,5.8,-13.),smoothstep(6.,15.,t))
	offset = offset.lerp(Vector3(.4,6.1,-16.),smoothstep(15.,19.,t))
	var at := escape_truck.global_position
	world._camera.global_position = at+offset+Vector3.UP*.046*sin(t*2.4)
	world._camera.look_at(at+Vector3(1.72*smoothstep(2.6,4.,t),2.86,1.))
	world._camera.fov = lerpf(40.,47.,smoothstep(1.,16.,t))


func _update_escape_title_card() -> void:
	title.text = "LA TOMATINA"
	if escape_elapsed < 2.35:
		subtitle.text = "주민 구조  ·  이쪽입니다! 소방차 뒤로 오세요!"
	elif escape_elapsed < RESCUE_TIME:
		subtitle.text = "여긴 우리가 맡을게요! 먼저 출발하세요!"
	else:
		subtitle.text = "부뇰 외곽  ·  " + world.resident_rescue_summary()


func _build_credits(report: Dictionary) -> void:
	var cast := ""
	var kills := ""
	var acts := ""
	for row in report.get("players",[]):
		var who := "P%d" % (int(row.seat)+1)
		cast += "\n%s     CHARACTER  %02d" % [who,int(row.character)+1]
		kills += "\n%s     %d 처치   ·   특수 %d" % [who,row.kills,row.specials]
		acts += "\n%s     피해 %d   ·   구조 %d" % [who,roundi(row.damage),row.rescues]
	var seconds := int(report.get("seconds",0))
	pages = ["STARRING   /   출연\n"+cast,"TOMATO COUNT   /   전투\n"+kills,
		"TEAM PLAY   /   활약\n"+acts,"SAUCE IT!\n\nLA TOMATINA    %02d:%02d\n%s\n\n함께해 주셔서 감사합니다!" % [seconds/60,seconds%60,world.resident_rescue_summary()]]
	credits = Label.new()
	credits.name = "HighwayCredits"
	credits.add_theme_color_override("font_color",Color("fff1c2"))
	credits.add_theme_color_override("font_outline_color",Color("321c38"))
	credits.add_theme_constant_override("outline_size",6)
	credits.add_theme_constant_override("line_spacing",8)
	layer.add_child(credits)
	heading = Label.new()
	heading.add_theme_color_override("font_color",Color("ffc65c"))
	heading.add_theme_color_override("font_outline_color",Color("321c38"))
	heading.add_theme_constant_override("outline_size",7)
	credits.add_child(heading)


func _update_credits(t: float, size: Vector2) -> void:
	credits.visible = t >= 0 and t < pages.size()*3.8
	if not credits.visible:
		return
	var local := fposmod(t,3.8)
	var page: String = pages[int(t/3.8)]
	heading.text = page.get_slice("\n",0)
	heading.add_theme_font_size_override("font_size",clampi(roundi(size.x*.023),18,44))
	heading.position.y = -size.y*.087
	credits.text = page.substr(page.find("\n")+2)
	credits.add_theme_font_size_override("font_size",clampi(roundi(size.x*.019),15,32))
	credits.position = Vector2(size.x*.065,size.y*.465-local*size.y*.019)
	credits.modulate.a = smoothstep(0.,.46,local)*(1.-smoothstep(3.37,3.8,local))


func _finish_escape() -> void:
	if not escape_active or escape_finished:
		return
	escape_finished = true
	layer.hide()
	if is_instance_valid(_farewell):
		_farewell.queue_free()
		_farewell = null
	# This only hands the mission summary to the app.  The travelling shot keeps
	# processing behind the translucent results panel until the result flow frees
	# the stage or returns the party to the lobby.
	world.finish_truck_escape()

func present(t: float) -> void:
	var camera: Camera3D = world._camera
	plume.visible = breached and t < RETURN_CUT
	if plume.visible:
		plume_material.set_shader_parameter("age", maxf(0.0, t - impact_time))
	var shot_at := wall_at + Vector3(10.5, 5.3, 20.5)
	var focus := wall_at + Vector3.UP * 2.7
	if breached and is_instance_valid(actor):
		focus = focus.lerp(actor.global_position + Vector3.UP * 2.45,
			smoothstep(impact_time, impact_time + .85, t) * .72)
	var shot := Transform3D(Basis.looking_at((focus-shot_at).normalized()),shot_at)
	var pose := start_camera if t < BLACKOUT_IN_END else shot
	if t < BLACKOUT_IN_END:
		pose.origin += Vector3(sin(t*77),cos(t*91),0)*.035
	if breached:
		var burst := t-impact_time
		if burst<.35:
			pose.origin += Vector3(sin(burst*83),cos(burst*71),0)*.15*(1-burst/.35)
	if t >= RETURN_CUT:
		pose = camera.global_transform
	camera.global_transform = pose
	camera.fov = 64.0 if t >= BLACKOUT_IN_END and t < RETURN_CUT else prior_fov
	var size: Vector2 = world.get_viewport().get_visible_rect().size
	_set_camera_blackout(t, size)
	var bars := 1-smoothstep(5.1,DURATION,t)
	top_bar.size = Vector2(size.x,58*bars)
	bottom_bar.position = Vector2(0,size.y-90*bars)
	bottom_bar.size = Vector2(size.x,90*bars)
	title.position = Vector2(0,size.y-173)
	title.size = Vector2(size.x,60)
	subtitle.position = Vector2(0,size.y-119)
	subtitle.size = Vector2(size.x,34)
	var alpha := smoothstep(3.6,4.0,t)*(1-smoothstep(4.9,5.3,t))
	title.modulate.a = alpha
	subtitle.modulate.a = alpha
	for shooter in world._shooters.values():
		if is_instance_valid(shooter.camera_viewmodel): shooter.camera_viewmodel.hide()
		if is_instance_valid(shooter.first_person_arms): shooter.first_person_arms.hide()

func finish() -> void:
	if not active or not breached: return
	plume.hide()
	set_physics_process(false)
	var truck := actor
	actor = null
	super.finish()
	actor = truck
	actor.position = final_at
	actor.show()
	actor.collision_layer = 0
	actor.collision_mask = 0
	for body in wall_bodies:
		body.freeze = true
		body.collision_layer = 0
	arrived = true
	barrier.collision_layer = 0
	truck_body.collision_layer = 1
	for cell: Vector2i in nav_backup:
		world._nav.grid.set_point_solid(cell,not nav_backup[cell])
	var footprint := TomatinaMap._box_cells([TomatinaMap.fire_truck_box()] as Array[Dictionary])
	for cell in footprint:
		truck_nav_backup[cell] = world._nav.is_walkable(cell)
		world._nav.grid.set_point_solid(cell,true)
	# Keep the arriving vehicle from enclosing a frozen teammate at its stop.
	if world._is_authority():
		for shooter in world._shooters.values():
			var gap: Vector3 = (shooter.player.global_position-final_at).abs()
			if gap.x<truck_body.size.x*.5+.7 and gap.z<truck_body.size.z*.5+.7:
				shooter.player.global_position.x = final_at.x+(-1 if shooter.player.global_position.x<final_at.x else 1)*(truck_body.size.x*.5+1.0)
				shooter.player.reset_physics_interpolation()

func reset_intro() -> void:
	if is_instance_valid(_farewell):
		_farewell.queue_free()
		_farewell = null
	if escape_active:
		world._camera.global_transform = escape_camera_before
		world._camera.fov = escape_fov_before
		if is_instance_valid(world._hud_layer):
			world._hud_layer.visible = escape_hud_before
	if escape_active or escape_finished:
		world.set_gameplay_input_enabled(true)
		for shooter in world._shooters.values():
			shooter.player.frozen = false
	if is_instance_valid(escape_root):
		escape_root.queue_free()
	plume.hide()
	if is_instance_valid(credits):
		credits.queue_free()
	credits = null
	rescue = null
	sky = null
	wheels.clear()
	rigs.clear()
	dancers.clear()
	escape_root = null
	escape_truck = null
	escape_riders.clear()
	escape_rider_bases.clear()
	escape_active = false
	escape_finished = false
	escape_elapsed = 0.0
	layer.hide()
	if active:
		set_physics_process(false)
		super.finish()
	if is_instance_valid(actor): actor.queue_free()
	actor = null
	played = false
	arrived = false
	barrier.collision_layer = 1
	truck_body.collision_layer = 0
	breached = false
	impact_count = 0
	vehicle_distance = 0
	for cell in truck_nav_backup:
		world._nav.grid.set_point_solid(cell,not truck_nav_backup[cell])
	truck_nav_backup.clear()
	for cell: Vector2i in nav_backup: world._nav.grid.set_point_solid(cell,true)
	for i in wall_bodies.size():
		wall_bodies[i].freeze = true
		wall_bodies[i].linear_velocity = Vector3.ZERO
		wall_bodies[i].angular_velocity = Vector3.ZERO
		wall_bodies[i].collision_layer = 32
		wall_bodies[i].position = chunk_rests[i]
		wall_bodies[i].rotation = chunk_rest_rotations[i]
		wall_bodies[i].reset_physics_interpolation()

func restore_arrival() -> void:
	if arrived: return
	if not active: start(final_at)
	_break_wall(Vector3.BACK*10,false)
	present(DURATION)
	finish()


func in_reach(player: MayoPlayer) -> bool:
	if not arrived or active or not is_instance_valid(player): return false
	var offset := (player.global_position-final_at).abs()-truck_body.size*.5
	return Vector2(maxf(offset.x,0),maxf(offset.z,0)).length() <= 2.8


var impact_time := 0.0
func _build_physical_wall() -> void:
	for i in chunks.size():
		var mesh := chunks[i]
		var body := RigidBody3D.new()
		body.name = "RescueWallDebris%d" % i
		body.mass = 5.0
		body.freeze = true
		body.collision_layer = 32
		# The bumper sweep triggers the impulse. Continued contacts with the
		# moving roof could otherwise carry whole floor slabs over the cab.
		body.collision_mask = 1
		body.continuous_cd = true
		body.linear_damp = .8
		body.angular_damp = 1.4
		facade.add_child(body)
		body.transform = mesh.transform
		mesh.reparent(body,false)
		mesh.transform = Transform3D.IDENTITY
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = mesh.get_meta(&"body_size")
		collider.shape = shape
		body.add_child(collider)
		# Keep the truck's box collision while sauce meets the actual mesh.
		body.set_meta(&"sauce_pass_through", true)
		wall_bodies.append(body)

func _physics_process(delta: float) -> void:
	if not active or not is_instance_valid(actor) or elapsed<1.5: return
	actor.show()
	var before: Vector3 = actor.global_position
	var start := Vector3(final_at.x,0,wall_at.z-27.0)
	var wanted := start.lerp(final_at,smoothstep(1.5,4.3,elapsed))
	actor.global_position = wanted
	vehicle_distance += before.distance_to(wanted)
	if breached: return
	# The moving front bumper must physically meet the masonry before release.
	var bumper := BoxShape3D.new()
	bumper.size = Vector3(truck_body.size.x,2.5,.8)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = bumper
	query.collision_mask = 32
	query.transform = Transform3D(Basis.IDENTITY,wanted+Vector3(0,1.5,truck_body.size.z*.5))
	query.exclude = [(actor as CollisionObject3D).get_rid()]
	var contact := get_world_3d().direct_space_state.intersect_shape(query,4)
	var old_front := before+Vector3(0,1.5,truck_body.size.z*.5)
	var new_front := wanted+Vector3(0,1.5,truck_body.size.z*.5)
	var ray := PhysicsRayQueryParameters3D.create(old_front,new_front,32)
	var swept := get_world_3d().direct_space_state.intersect_ray(ray) if old_front.distance_squared_to(new_front)>.00001 else {}
	if not contact.is_empty() or not swept.is_empty():
		_break_wall((wanted-before)/maxf(delta,.0001),true)

func _break_wall(vehicle_velocity: Vector3, effects: bool) -> void:
	if breached: return
	breached = true
	impact_count += 1
	impact_time = elapsed
	barrier.collision_layer = 0
	if is_instance_valid(actor):
		actor.collision_mask = 0
	if effects:
		dust.restart()
		world._play_combat_warning(wall_at,220.0,.8,WALL_CRASH_SOUND)
	for i in wall_bodies.size():
		var body := wall_bodies[i]
		body.freeze = false
		var offset := body.global_position.x - wall_at.x
		var side := signf(offset) if absf(offset) > 0.8 else (-1.0 if i % 2 else 1.0)
		var force := 1.0 - smoothstep(1.0, wall_span * 0.46, absf(offset))
		if not effects:
			# Snapshot restore skips physics. Leave the lane open immediately.
			var bank := 6.8 + absf(offset) * 0.49
			body.global_position = wall_at + Vector3(side * bank, 0.26 + (i % 3) * 0.34,
				-3.8 + float(i % 7) * 1.15)
			body.rotation.x += side * 1.2
			body.reset_physics_interpolation()
			continue
		var speed := clampf(vehicle_velocity.z * 0.5, 7.5, 10.0)
		var central := 1.0 - smoothstep(0.0, 6.0, absf(offset))
		var kick := Vector3(side * (0.65 + force * 2.5 + central * speed),
			force * (1.6 + i % 3), 0.8 + force * speed * (0.24 + 0.045 * (i % 5)))
		body.apply_central_impulse(kick * body.mass)
		body.apply_torque_impulse(Vector3(1 + i % 3, 0.5, -side) * body.mass * (0.42 + force))
