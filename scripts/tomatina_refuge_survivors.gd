extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")

const HUMAN_CAST := preload("res://scripts/tomatina_human_cast.gd")
const HUMANS := preload("res://scripts/human_models.gd")
const REFUGE := preload("res://scripts/tomatina_refuge.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const DOCTOR := preload("res://scripts/doctor_dialogue.gd")
const STAIN := preload("res://scripts/tomatina_survivor_stains.gdshader")
const TALK_REACH := 2.8
## The stain box round somebody sitting: 1.1 m across, 0.6 m front to back (no
## deeper than the torso, so sauce coming in from the side lands near where it
## is seen to) and
## from the seat to the top of the head, centred on the torso.
const SAUCE_BOX := Vector3(1.8, 1.5, 2.6)
const SAUCE_BOX_CENTRE := Vector3(0.0, 1.17, 0.0)
## The shirt, trousers and skin wear the spatter shader, which is drawn after
## the sauce overlay: without this the sauce showed only on the hair, the eyes
## and the mouth, which do not.
const STAIN_LIFT := 0.006
const NEARBY_REFRESH := 0.20
const ANIMATION_DISTANCE_SQUARED := 24.0 ** 2
const BENCH_SIZE := Vector3(1.83, 0.57, 0.76)
const BENCH_CENTRE := Vector3(0, 0.285, -0.16)
const WRAPS := {
	"wrist": ["Fore.R", 0.15, 0.095, 0.11],
	"arm": ["Upper.L", 0.17, 0.121, 0.16],
	"knee": ["Shin.R", 0.035, 0.201, 0.23],
	"head": ["Head", 0.35, 0.25, 0.064],
	"shoulder": ["Upper.R", 0.075, 0.143, 0.15],
	"ankle": ["Shin.L", 0.28, 0.165, 0.15],
}
const CUES := DOCTOR.VoiceCue
const SAUCE_REACTIONS := {
	"루시아": [CUES.SCOLD, "제 얼굴에 쏜 건 봤어요. 과실 비율은 그쪽이 100이에요. 이번엔 계단 핑계도 못 대요."],
	"파블로": [CUES.GRUMBLE, "어쩔 수 없네요. 다시 씻으러 가야겠어요. 이제 스파게티 냄새는 두 배겠네요."],
	"알바": [CUES.SCOLD, "벽에 시범으로 뿌리라고요. 제 어깨에다가 주의 표시를 칠하라는 뜻이 아니잖아요."],
	"이네스": [CUES.SCOLD, "막 씻었는데 또 묻었잖아요! 관리자 나오라고 해요. 이번에는 그 소스통도 같이 데려오고요."],
	"라울": [CUES.GRUMBLE, "어얼 수 업네오. 다시 씨으러 가야게써오. 이으 더 빠지며 그때는 항이할 거예오."],
	"카르멘": [CUES.CURIOUS, "제 손에 토마토 하나만 있었으면 하네요. 방금 누구 앞으로 던질지도 정했고요."],
	"하비에르": [CUES.CHUCKLE, "토마토 축제니까 묻는 건 당연하죠. 의자가 공짜인 것도 이제 설명이 되네요."],
	"누리아": [CUES.AFFIRM, "토마토 축제니까 묻는 건 당연하죠. 이제 호스 시범은 본인이 받으시는 거예요."],
	"디에고": [CUES.GRUMBLE, "부축해 주러 온 줄 알았더니 소스 서비스였군요. 이번 별점은 하나예요."],
	"마테오": [CUES.AFFIRM, "급수대에서 일해 봐서 아는데, 사람한테 뿌렸으면 물도 좀 가져다주면 좋거든요."],
	"엘레나": [CUES.SCOLD, "무릎 때문에 못 일어나는 거 아시죠? 이젠 이 의자째로 따라가서 따질 거예요."],
	"세르히오": [CUES.GRUMBLE, "제 손에 토마토 하나만 있었으면 좋겠네요. 팔이 안 되면 반대 손으로 던지면 되죠."],
}
## Seat X and Z in cells, then yaw. Negative offsets are measured from the far wall.
const SEATS := [
	[Vector3(0.83, 3.18, PI * 0.5), Vector3(-0.78, 2.05, -PI * 0.5), Vector3(2.94, 1.05, 0)],
	[Vector3(0.83, 3.18, PI * 0.5), Vector3(-0.78, 3.26, -PI * 0.5),
		Vector3(2.50, -1.12, PI), Vector3(2.94, 1.05, 0)],
	[Vector3(0.83, 3.18, PI * 0.5), Vector3(-0.78, 3.26, -PI * 0.5),
		Vector3(3.50, -1.12, PI), Vector3(-0.78, 2.05, -PI * 0.5), Vector3(4.68, 1.05, 0)],
]
const PEOPLE := [
	[
		{"name": "루시아", "shirt": "756070", "skin": "cf946a", "injury": "wrist",
			"pitch": 1.42, "voice": [CUES.CURIOUS, CUES.URGENT], "gift": true,
			"thanks": "말 걸어 줘서 고마워요. 이건 대화비예요. 테이프값은 제가 낼게요.", "thanks_voice": CUES.AFFIRM,
			"lines": ["손목 삐었어요. 토마토가 갑자기 나오던데요?\n과실 비율이요? 계단이 100이죠.",
				"문 그만 열었다 닫았다 해주세요. 또 그러면 테이프로 막아버릴거에요. 제가 제일 많이 닫거든요."]},
		{"name": "파블로", "shirt": "637558", "skin": "ad7858", "injury": "ankle",
			"pitch": 0.90, "voice": [CUES.STARTLED, CUES.AFFIRM], "clean": true,
			"lines": ["발목을 접질렀어요. 도망가다가 옆에 이쁜여자가 있더라고요.",
				"샤워기는 저쪽이에요. 저는 먼저 왔지만 옷에 아직도 스파게티 냄새가 나네요."]},
		{"name": "알바", "shirt": "957844", "skin": "d7a280", "injury": "shoulder",
			"pitch": 1.35, "voice": [CUES.SCOLD, CUES.AFFIRM, CUES.CURIOUS],
			"lines": ["어깨를 문에 찧었어요. 문에 조심하라고 써 붙이세요. 저는 이미 조심했으니까.",
				"시장 피난처는 안쪽 출구예요.",
				"그거 아세요?\n저도 쓰러져 있는 사람들 지갑에서 재미 좀 봤어요."]},
	],
	[
		{"name": "이네스", "shirt": "8b6543", "skin": "a8755a", "injury": "arm", "stern_face": true,
			"pitch": 1.29, "voice": [CUES.GRUMBLE, CUES.SCOLD, CUES.AFFIRM, CUES.GRUMBLE], "clean": true,
			"lines": ["토마토가 옷 위에 묻었잖아요.",
				"관리자 좀 불러 봐요. 토마토한테도 이름표 있으면 떼 오시고요.",
				"보급품은 저 상자에서 챙겨요. 뚜껑은 닫고요. 제가 부상자지, 상자 뚜껑 담당은 아니거든요.",
				"샤워실에 따뜻한 물 좀 나오게 해봐요."]},
		{"name": "라울", "shirt": "627153", "skin": "694332", "injury": "knee",
			"pitch": 0.85, "voice": [CUES.GRUMBLE, CUES.CURIOUS], "gift": true,
			"thanks": "고마워오. 이거 바다오. 마라면 또 이 빠지게써오.", "thanks_voice": CUES.GRUMBLE,
			"lines": ["스례에 얼울을 바가서 이알이 아 아었어오.",
				"추에 본우으 안옥이에오."]},
		{"name": "카르멘", "shirt": "5c637a", "skin": "a76f53", "injury": "head",
			"pitch": 1.47, "voice": [CUES.GRUMBLE, CUES.SCOLD, CUES.AFFIRM],
			"lines": ["토마토가 얼굴에 토마토를 던졌어요",
				"제 얼굴에 토마토를 던진 토마토에게 토마토를 던지니까 토마토가 토마토소스로 변했어요",
				"보급품은 상자에 있어요."]},
		{"name": "하비에르", "shirt": "7c624d", "skin": "c4926a", "injury": "wrist",
			"pitch": 1.09, "voice": [CUES.CURIOUS, CUES.CHUCKLE],
			"lines": ["쓰러진 사람을 도와주다 손목을 다쳤어요. 근데 탈출하면 성추행으로 신고한대요",
				"여기 의자 괜찮아요. 앉는 데 돈을 안 받더라고요. 그게 오늘 제일 수상해요."]},
	],
	[
		{"name": "누리아", "shirt": "8a5860", "skin": "d9a379", "injury": "head",
			"pitch": 1.55, "voice": [CUES.AFFIRM, CUES.URGENT], "gift": true,
			"thanks": "고마워요. 호스 수당이에요. 토마토 터진 건 제가 영수증 안 끊을게요.", "thanks_voice": CUES.CHUCKLE,
			"lines": ["광장에서 토마토가 갑자기 저희를 공격하더라고요.",
				"호스기로 물을 뿌리면 토마토가 터지더라고요 펑펑?"]},
		{"name": "디에고", "shirt": "515c78", "skin": "93644b", "injury": "shoulder",
			"pitch": 0.94, "voice": [CUES.URGENT, CUES.GRUMBLE],
			"lines": ["광장에서 어깨를 다쳐서 여기까지 부축받았어요.\n토마토가 준 별점은 모르겠고, 제 눈앞에 별 다섯 개가 보였어요.",
				"마지막 사람이 문 닫아 줘요. 여기 들어온 토마토한테 지금 제가 할 수 있는 건 잔소리뿐이라서요."]},
		{"name": "마테오", "shirt": "466e73", "skin": "a8734c", "injury": "ankle",
			"pitch": 1.04, "voice": [CUES.CURIOUS, CUES.AFFIRM],
			"lines": ["급수대 담당이었어요. 토마토 밟고 미끄러졌더니 제 발목이 저보다 먼저 퇴근하더군요.",
				"광장에선 발밑을 봐요. 토마토 범벅에서 멈추려다가 도착지만 세 번 바꿨어요."]},
		{"name": "엘레나", "shirt": "737d58", "skin": "d6a88a", "injury": "knee",
			"pitch": 1.22, "voice": [CUES.SCOLD, CUES.AFFIRM],
			"lines": ["무릎이 이 모양인데 누가 여기까지 뛰어오래요? 아, 제가 그랬죠. 그때는 무릎이 멀쩡했잖아요.",
				"광장에 갈 거면 문 닫고 가요. 열고 나가면 저한테 문 닫으라는 소리 들으러 또 와야 돼요."]},
		{"name": "세르히오", "shirt": "775c66", "skin": "896247", "injury": "arm",
			"pitch": 0.79, "voice": [CUES.GRUMBLE, CUES.AFFIRM],
			"lines": ["토마토를 막다가 팔을 다쳤어요. 팔로 막으면 되는 줄 알았죠. 그 집은 토마토가 무슨 벽돌만 하더라고요.",
				"광장에선 혼자 먼저 가지 마요. 토마토도 떼로 다니는데 우리가 지면 좀 민망하잖아요."]},
	],
]

## What sauce lands on: the same stain box a body lying in the street has
## (`TomatinaVictimCorpse`), stood on end so that its top face is the person's
## front. The splat goes where it hit and is the sauce's own shape and finish,
## travels the splat batch like every other wall, and washes off like one.
class SauceTarget extends TomatinaVictimCorpse:
	var survivor_id: int
	var wrap: MeshInstance3D

	# Seat poses expose knees, hair and bandages beyond the generic capsules.
	# Fit one convex hull per existing hit bone in bind space. Keep the
	# capsule if a costume has no usable skin data for that bone.
	func use_character_collision(skeleton: Skeleton3D) -> void:
		super.use_character_collision(skeleton)
		if _view == null or _view.skin == null:
			return
		var skin := _view.skin
		var groups := {}
		for bone in _hit_bones:
			groups[bone] = PackedVector3Array()
		for surface in _view.mesh.get_surface_count():
			var arrays := _view.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null:
				continue
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := 8 if indices.size() == points.size() * 8 else 4
			for i in points.size():
				# Blend seams belong to both sides of a flexed joint.
				for j in range(i * stride, (i + 1) * stride):
					if weights[j] < 0.22:
						continue
					var bind := indices[j]
					var bone := skin.get_bind_bone(bind)
					if bone < 0:
						bone = skeleton.find_bone(skin.get_bind_name(bind))
					if groups.has(bone):
						groups[bone].append(skin.get_bind_pose(bind) * points[i])
		if is_instance_valid(wrap):
			var attachment := wrap.get_parent() as BoneAttachment3D
			var injured := skeleton.find_bone(attachment.bone_name)
			if groups.has(injured):
				groups[injured].append_array(wrap.transform * wrap.mesh.get_faces())
		for i in _hit_bones.size():
			var vertices: PackedVector3Array = groups[_hit_bones[i]]
			if vertices.size() < 8:
				continue
			var hull := ConvexPolygonShape3D.new()
			# Allow a centimetre for compressed skin vertices and cloth.
			var center := Vector3.ZERO
			for vertex in vertices:
				center += vertex
			center /= vertices.size()
			for j in vertices.size():
				vertices[j] += (vertices[j] - center).normalized() * 0.01
			hull.points = vertices
			_bone_colliders[i].shape = hull
			_hit_offsets[i] = Transform3D.IDENTITY
		update_character_collision()

	func _update_overlay() -> void:
		super._update_overlay()
		if is_instance_valid(wrap) and is_instance_valid(_view):
			wrap.material_overlay = _view.material_overlay


class Survivor extends Node3D:
	var person: Dictionary
	var room_index: int
	var skeleton: Skeleton3D
	var body_bone: int
	var breath_axis: Vector3
	var breath_rest: Quaternion
	var head_bone: int
	var mouth_bone: int
	var head_rest: Quaternion
	var mouth_rest: Vector3
	var eyes: Array[int] = []
	var eye_open := .74
	var phase := 0.0
	var replying := 0.0
	var sauce_target: SauceTarget

	func talk_point() -> Vector3:
		if is_instance_valid(skeleton) and head_bone >= 0:
			return skeleton.to_global(skeleton.get_bone_global_pose(head_bone).origin) + Vector3.UP * .22
		return global_position + Vector3.UP * 1.63

	func in_reach(at: Vector3) -> bool:
		return talk_point().distance_squared_to(at) <= TALK_REACH * TALK_REACH

	func stop_reply() -> void:
		if replying > 0.0:
			replying = 0.0
			skeleton.set_bone_pose_scale(mouth_bone, mouth_rest)


var world: Node3D
var people: Array[Survivor] = []
var _room_people: Dictionary[int, PackedInt32Array] = {}
var _no_survivors := PackedInt32Array()
var _bench_meshes: Array[ArrayMesh] = [null, null]
var _nearby: Array[Survivor] = []
var _nearby_clock := 0.0
var claimed_rooms := 0
var _first_hits: Dictionary[Vector2i, bool] = {}
var _pending_reactions: Dictionary[int, bool] = {}
var _panel: PanelContainer
var _speaker: Label
var _line: Label
var _thanks: Label
var _voice: AudioStreamPlayer
var _pending_thanks := false
var _active := -1
var _page := 0
var _seconds := 0.0
## The refuge a line was called across (`say`'s `room_wide`): it stays up while
## the player is anywhere in it. -1 for an ordinary line, said to the one beside them.
var _room_wide := -1
var _heard_events := {}
var _relief_packs: Array[Node3D] = []
var _relief_count := -1


func build_room(room: Rect2i, index: int) -> void:
	if index >= PEOPLE.size():
		return
	var indices := PackedInt32Array()
	for side in PEOPLE[index].size():
		var survivor := Survivor.new()
		survivor.name = "Survivor%d" % people.size()
		survivor.person = PEOPLE[index][side]
		survivor.room_index = index
		survivor.phase = float(people.size()) * 1.37
		var placement: Vector3 = SEATS[index][side]
		var seat := Vector2(placement.x, placement.y)
		if seat.x < 0:
			seat.x += room.size.x
		if seat.y < 0:
			seat.y += room.size.y
		survivor.position = TomatinaMap.at_cell(Vector2(room.position) + seat)
		survivor.rotation.y = placement.z
		add_child(survivor)
		indices.append(people.size())
		_build_sauce_target(survivor, people.size())
		people.append(survivor)
		_build_recovery_seat(survivor, side)
		_build_guest(survivor, side)
		# The stain is drawn over the person's own mesh, which exists only now.
		var view := survivor.find_child("GuestBody", true, false) as MeshInstance3D
		if view != null and survivor.sauce_target != null:
			survivor.sauce_target.attach_view(view)
			survivor.sauce_target.use_character_collision(survivor.skeleton)
			survivor.sauce_target.show_both_sides(true)
			survivor.sauce_target.lift_stain(STAIN_LIFT)
	_room_people[index] = indices


func people_in_room(index: int) -> PackedInt32Array:
	return _room_people.get(index, _no_survivors)


func _build_sauce_target(survivor: Survivor, id: int) -> void:
	# Found by the stream's casts, walked through by everyone -- the corpse
	# layer. Players still move around the existing bench collider.
	var target := SauceTarget.new()
	target.name = "SauceTarget"
	target.survivor_id = id
	# Across, front to back, and head to seat: the box's top face is the front.
	target.size = SAUCE_BOX
	target.paint_only = true
	target.lazy_paint = true
	target.visible_surface = false
	target.cell_size = world.grid_cell_size
	target.brush_radius = world.contamination_brush_radius
	target.collision_layer = world.CORPSE_LAYER
	target.collision_mask = 0
	survivor.add_child(target)
	target.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), SAUCE_BOX_CENTRE)
	# Every peer builds the rooms in the same order: the wall index is what a
	# splat on this person is sent as.
	world._walls.push_back(target)
	survivor.sauce_target = target


func _build_recovery_seat(survivor: Survivor, side: int) -> void:
	var variant := 0 if side == 0 else 1
	if _bench_meshes[variant] == null:
		_bench_meshes[variant] = _bake_bench(0.67 if variant == 0 else -0.67)
	var visual := MeshInstance3D.new()
	visual.name = "RecoverySeat"
	visual.mesh = _bench_meshes[variant]
	survivor.add_child(visual)
	var body := REFUGE.paint_box(BENCH_SIZE)
	body.name = "RecoverySeatSauce"
	body.position = BENCH_CENTRE
	body.cell_size = world.grid_cell_size
	body.brush_radius = world.contamination_brush_radius
	survivor.add_child(body)
	# Same build order on every peer, so the index is the splat's address.
	world._walls.push_back(body)
	# The back rest and the kit on the seat rise above the box.
	world._add_mesh_paint(visual)
	# Folded blankets on the first aid kit, one per rescued passenger.
	if side == 0 and survivor.room_index > 0:
		var rack := Node3D.new()
		rack.name = "Blankets"
		visual.add_child(rack)
		_relief_packs.append(rack)


func _refresh_relief_packs() -> void:
	if not is_instance_valid(world._truck_rescue):
		return
	var count: int = world._truck_rescue.rescued_count()
	if count == _relief_count:
		return
	_relief_count = count
	var palette := [Color("5aafab"), Color("edaf53"), Color("e87055"), Color("7798c9")]
	for seat in _relief_packs:
		for child in seat.get_children():
			child.queue_free()
		for i in count:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			var centre := Vector3(0.67, 0.92 + i * 0.06, -0.04)
			REFUGE.append_colored_box(surface, centre, Vector3(0.37, 0.06, 0.32), palette[i % palette.size()])
			REFUGE.append_colored_box(surface, centre, Vector3(0.054, 0.062, 0.325), Color("fff2da"))
			var blanket := MeshInstance3D.new()
			blanket.mesh = REFUGE.commit_colored_mesh(surface, true)
			seat.add_child(blanket)


static func _bake_bench(kit_x: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("645044")
	REFUGE.append_colored_box(surface, BENCH_CENTRE, BENCH_SIZE, wood)
	REFUGE.append_colored_box(surface, Vector3(0, 0.60, -0.16), Vector3(1.77, 0.066, 0.71), Color("797d66"))
	for x in [-0.73, 0.73]:
		REFUGE.append_colored_box(surface, Vector3(x, 0.73, -0.54), Vector3(0.09, 0.64, 0.11), wood)
	REFUGE.append_colored_box(surface, Vector3(0, 0.97, -0.56), Vector3(1.83, 0.28, 0.10), wood)
	REFUGE.append_colored_box(surface, Vector3(kit_x, 0.76, -0.04), Vector3(0.42, 0.26, 0.41), Color("b2ac8b"))
	var mark := Color("884e4a")
	REFUGE.append_colored_box(surface, Vector3(kit_x, 0.76, 0.169), Vector3(0.155, 0.047, 0.014), mark)
	REFUGE.append_colored_box(surface, Vector3(kit_x, 0.76, 0.178), Vector3(0.045, 0.15, 0.013), mark)
	return REFUGE.commit_colored_mesh(surface, true)


func _build_guest(survivor: Survivor, side: int) -> void:
	var identity: Array = HUMAN_CAST.REFUGE_CAST[survivor.person.name]
	var stern: bool = survivor.person.get("stern_face", false)
	var guest := HUMANS.make(identity[0], identity[1])
	guest.name = "Guest_" + String(survivor.person.name)
	guest.position = Vector3(0, -.484, -.13)
	for prop_name in ["BeerMug", "FireHelmet"]:
		var prop := guest.find_child(prop_name, true, false) as Node3D
		if prop != null:
			prop.hide()
	var mesh := guest.find_child("GuestBody", true, false) as MeshInstance3D
	var skin := Color(survivor.person.skin)
	var clean: bool = survivor.person.get("clean", false)
	for surface in mesh.mesh.get_surface_count():
		var original := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		var tint: Color
		var stain_zone := -1
		match original.resource_name:
			"Shirt", "Lapel", "Fur", "FurShade", "FurHighlight", "FurGuard":
				tint = original.albedo_color
				stain_zone = 0
			"Trousers":
				tint = original.albedo_color
				stain_zone = 1
			"Skin":
				tint = original.albedo_color
				skin = tint
				stain_zone = 2
			"Cheeks":
				tint = skin.lerp(Color("b47667"), 0.3)
				stain_zone = 2
			"Lip": tint = skin.lerp(Color("77443c"), 0.45)
			_: continue
		if stain_zone >= 0:
			var stains := ShaderMaterial.new()
			stains.shader = STAIN
			stains.set_shader_parameter("base_color", tint)
			stains.set_shader_parameter("zone", stain_zone)
			stains.set_shader_parameter("pattern", float(people.size()) * 2.17)
			stains.set_shader_parameter("existing_stain", not clean)
			mesh.set_surface_override_material(surface, stains)
			continue
		var material := original.duplicate() as StandardMaterial3D
		material.albedo_color = tint
		mesh.set_surface_override_material(surface, material)
	survivor.add_child(guest)
	var animation := guest.find_child("AnimationPlayer", true, false) as AnimationPlayer
	animation.stop()
	var skeleton := guest.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	survivor.skeleton = skeleton
	survivor.body_bone = skeleton.find_bone("Body")
	var body_axes := skeleton.get_bone_global_rest(survivor.body_bone).basis.get_rotation_quaternion()
	survivor.breath_axis = body_axes.inverse() * Vector3.RIGHT
	survivor.breath_rest = skeleton.get_bone_rest(survivor.body_bone).basis.get_rotation_quaternion() \
		* Quaternion(survivor.breath_axis, deg_to_rad(10.0))
	survivor.head_bone = skeleton.find_bone("Head")
	survivor.mouth_bone = skeleton.find_bone("Mouth")
	var dressing: Array = WRAPS[survivor.person.injury]
	var bone_name: String = dressing[0]
	var injured := "L" if bone_name.ends_with(".L") else "R"
	for leg in ["L", "R"]:
		var leg_relax := 3.0 * posmod(side + survivor.room_index, 3)
		# The cushion top is at .633. Extend a bandaged leg and level each sole.
		var resting_leg: bool = leg == injured and bone_name.begins_with("Shin.")
		var bend := 83.0 if resting_leg else 84.9
		var reach := 16.0 if resting_leg else leg_relax
		HUMANS.bend(skeleton, skeleton.find_bone("Thigh." + leg), -bend)
		HUMANS.bend(skeleton, skeleton.find_bone("Shin." + leg), bend - reach)
		HUMANS.bend(skeleton, skeleton.find_bone("Foot." + leg), reach)
		HUMANS.bend(skeleton, skeleton.find_bone("Upper." + leg), -23.0 if leg == injured else -10.0 - leg_relax)
		HUMANS.bend(skeleton, skeleton.find_bone("Fore." + leg), -51.0 if leg == injured else -26.0 - leg_relax)
		var eye := skeleton.find_bone("Eye." + leg)
		var eye_scale := skeleton.get_bone_pose_scale(eye)
		survivor.eyes.append(eye)
		survivor.eye_open = .57 if stern else .74
		eye_scale.y = survivor.eye_open
		skeleton.set_bone_pose_scale(eye, eye_scale)
		if stern:
			var brow := skeleton.find_bone("Brow." + leg)
			var brow_frame := skeleton.get_bone_global_rest(brow)
			var axes := brow_frame.basis.get_rotation_quaternion()
			var slope := Quaternion(Vector3.BACK, signf(brow_frame.origin.x) * deg_to_rad(16.0))
			var rest := skeleton.get_bone_pose_rotation(brow)
			skeleton.set_bone_pose_rotation(brow, rest * axes.inverse() * slope * axes)
			var parent_axes := skeleton.get_bone_global_rest(survivor.head_bone).basis.inverse()
			skeleton.set_bone_pose_position(brow, skeleton.get_bone_pose_position(brow)
				+ parent_axes * Vector3(0.0, -.036, .015))
	HUMANS.bend(skeleton, survivor.body_bone, 9.0 if side == 0 else 13.0)
	HUMANS.bend(skeleton, survivor.head_bone, 6.0 if side == 0 else 11.0)
	survivor.head_rest = skeleton.get_bone_pose_rotation(survivor.head_bone)
	survivor.mouth_rest = skeleton.get_bone_pose_scale(survivor.mouth_bone)
	survivor.mouth_rest.y = .19 if stern else .38
	skeleton.set_bone_pose_scale(survivor.mouth_bone, survivor.mouth_rest)
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone_name
	skeleton.add_child(attachment)
	var gauze := CylinderMesh.new()
	gauze.top_radius = dressing[2] * 0.97
	gauze.bottom_radius = dressing[2]
	gauze.height = dressing[3]
	gauze.radial_segments = 20 if survivor.person.injury == "head" else 12
	gauze.material = REFUGE.finish(Color("ddd5b6"))
	var wrap := MeshInstance3D.new()
	wrap.name = "GauzeWrap"
	wrap.mesh = gauze
	wrap.position.y = dressing[1]
	if survivor.person.injury == "head":
		wrap.scale.z = 0.91
		wrap.position.z = -0.025
	attachment.add_child(wrap)
	if survivor.sauce_target != null:
		survivor.sauce_target.wrap = wrap


func build_dialogue(layer: CanvasLayer) -> void:
	_panel = PanelContainer.new()
	_panel.name = "SurvivorDialogue"
	_panel.theme = UI.theme()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", UI.box(Color("27322df5"), Color("ae9a72"), 8, 16))
	layer.add_child(_panel)
	_panel.anchor_left = 0.22
	_panel.anchor_right = 0.78
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_top = -230.0
	_panel.offset_bottom = -138.0
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(content)
	_speaker = UI.eyebrow("", UI.GOLD)
	content.add_child(_speaker)
	_line = Label.new()
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override("font_size", 19)
	content.add_child(_line)
	_thanks = UI.eyebrow("", UI.MINT)
	_thanks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_thanks)
	_thanks.hide()
	_voice = AudioStreamPlayer.new()
	_voice.name = "SurvivorVoice"
	_voice.bus = &"SFX"
	_voice.volume_db = -9.0
	_panel.add_child(_voice)
	_voice.finished.connect(_play_pending_thanks)
	_panel.visibility_changed.connect(func():
		if not _panel.is_visible_in_tree():
			_pending_thanks = false
			_voice.stop())
	_panel.hide()


## `peer` is who would talk: Inés takes back only what they carry themselves.
func prompt(index: int, peer: int) -> String:
	var person := people[index].person
	var lost = world.get("_lost_items")
	if lost != null and is_instance_valid(lost) and lost.wants_return(index, peer):
		return L10n.t("%s · 물건 돌려주기 (%d개)") % [L10n.t(person.name), TomatinaLostItems.count(lost.carried_by(peer))]
	var more: bool = _active == index and _page + 1 < person.lines.size()
	return "%s · %s" % [L10n.t(person.name), L10n.t("이어서 듣기") if more else L10n.t("말 걸기")]


# Give a single contextual reply before the regular pages. Quest and gift
# dialogue keep their own triggers and acknowledgement state.
func _event_line(survivor: Survivor) -> String:
	if survivor.person.name == TomatinaLostItems.OWNER or survivor.person.get("gift", false):
		return ""
	var rescued := 0
	if is_instance_valid(world._truck_rescue):
		rescued = world._truck_rescue.rescued_count()
	var key := Vector2i(survivor.room_index, rescued)
	if _heard_events.has(key):
		return ""
	var line := ""
	match survivor.room_index:
		0:
			if is_instance_valid(world._rubble_gate) and world._rubble_gate.prop != null and world._rubble_gate.prop.broken:
				line = "쿵, 쿵, 쿵! 지붕까지 들썩였어요. 저쪽 시장 골목으로 가려면 여기서 씻고 가요."
		1:
			if rescued > 0:
				line = "승합차에서 나온 분들이 여기로 왔어요. 구급함 위에 그분들 담요도 챙겨 뒀어요."
			else:
				line = "짐칸 두드리는 소리 들리면 비상등을 봐요. 사람이 갇힌 차는 계속 깜빡일 거예요."
		2:
			line = "아까까지만 해도 광장에서 춤을 췄는데… 지금은 종소리만 들려요. 여기서 보급하고 가요."
			if rescued > 0:
				line = L10n.t("시장 쪽에서 연락이 왔어요. 자네들이 구한 %d명이 무사하대요!") % rescued
	if not line.is_empty():
		_heard_events[key] = true
	return line


func talk(index: int) -> bool:
	if _panel == null or index < 0 or index >= people.size():
		return false
	var survivor := people[index]
	if not _nearby.has(survivor):
		_nearby.append(survivor)
	var reacts := _pending_reactions.erase(index)
	_page = -1 if reacts else ((_page + 1) % survivor.person.lines.size() if _active == index else 0)
	if _active >= 0:
		people[_active].stop_reply()
	_active = index
	_room_wide = -1
	_speaker.text = survivor.person.name
	var cue: int
	if reacts:
		var reaction: Array = SAUCE_REACTIONS[survivor.person.name]
		_line.text = L10n.t(reaction[1])
		cue = reaction[0]
	else:
		var event := _event_line(survivor) if _page == 0 else ""
		_line.text = L10n.t(survivor.person.lines[_page]) if event.is_empty() else L10n.t(event)
		cue = survivor.person.voice[_page]
		if not event.is_empty():
			_page = -1
	_pending_thanks = false
	_thanks.hide()
	_seconds = clampf(3.4 + _line.text.length() * 0.082, 4.0, 8.0)
	survivor.replying = minf(_seconds - 1.0, 1.2 + _line.text.length() * 0.055)
	survivor.phase = 0.0
	_panel.show()
	_play_voice(survivor, cue, 1.0 if _page <= 0 else 0.98)
	return reacts or _page == 0


## A line that is not one of their own pages: the lost items asked for and
## handed back (`TomatinaLostItems`). The next ordinary talk starts again from
## the first page. `room_wide` calls it across their refuge, to somebody who has
## only just come in: it stays up while the player is anywhere in that refuge,
## and a long call stays up longer.
func say(index: int, text: String, cue: int, room_wide := false) -> void:
	if _panel == null or index < 0 or index >= people.size():
		return
	var survivor := people[index]
	if _active >= 0:
		people[_active].stop_reply()
	_active = index
	_room_wide = survivor.room_index if room_wide else -1
	_page = -1
	_speaker.text = survivor.person.name
	text = L10n.t(text)
	_line.text = text
	_pending_thanks = false
	_thanks.hide()
	_seconds = clampf(3.4 + text.length() * 0.082, 4.0, 11.0 if room_wide else 8.0)
	survivor.replying = minf(_seconds - 1.0, 1.2 + text.length() * 0.055)
	survivor.phase = 0.0
	_panel.show()
	_play_voice(survivor, cue, 1.0)


## The green line under what they said, for whoever is talking to them now.
func show_thanks(index: int, text: String) -> void:
	if index != _active or _panel == null or not _panel.visible:
		return
	_thanks.text = text
	_thanks.show()
	_seconds = maxf(_seconds, 5.5)


## Whether this is the first time `peer` has put sauce on this person, which is
## what they answer back to. The mark itself is the stain box's.
func register_hit(index: int, peer: int) -> bool:
	var hit := Vector2i(peer, index)
	if _first_hits.has(hit):
		return false
	_first_hits[hit] = true
	return true


func queue_reaction(index: int) -> void:
	if index >= 0 and index < people.size():
		_pending_reactions[index] = true


func reset_reactions() -> void:
	_heard_events.clear()
	_first_hits.clear()
	_pending_reactions.clear()


func _play_voice(survivor: Survivor, cue: int, emphasis: float) -> void:
	_voice.stop()
	if world.muted:
		return
	_voice.stream = DOCTOR.VOICE_STREAMS[cue]
	_voice.pitch_scale = float(survivor.person.pitch) * emphasis
	_voice.play()


func offers_gift(index: int) -> bool:
	if index < 0 or index >= people.size():
		return false
	var survivor := people[index]
	return survivor.person.get("gift", false) and (claimed_rooms & (1 << survivor.room_index)) == 0


func claim_gift(index: int) -> int:
	if not offers_gift(index):
		return 0
	claimed_rooms |= 1 << people[index].room_index
	# $100~300, 10달러 단위.
	return randi_range(10, 30) * 10


func show_gift(index: int, count: int) -> void:
	claimed_rooms |= 1 << people[index].room_index
	if index != _active:
		return
	_thanks.text = "%s  +%s" % [L10n.t(people[index].person.thanks), LuxuryItems.money_text(count)]
	_thanks.show()
	_seconds = maxf(_seconds, 5.5)
	_pending_thanks = true
	if not _voice.playing:
		_play_pending_thanks()


func _play_pending_thanks() -> void:
	if not _pending_thanks or _active < 0:
		return
	_pending_thanks = false
	var survivor := people[_active]
	survivor.replying = 1.4
	_play_voice(survivor, survivor.person.thanks_voice, 1.02)


func dismiss() -> void:
	if _active < 0:
		return
	people[_active].stop_reply()
	_active = -1
	_room_wide = -1
	_panel.hide()


func _process(delta: float) -> void:
	if not is_instance_valid(world) or world._local == null:
		dismiss()
		return
	var player: MayoPlayer = world._local.player
	if _active >= 0:
		_seconds -= delta
		var out_of_earshot: bool
		if _room_wide >= 0:
			out_of_earshot = TomatinaMap.safe_room_at(StreetMap.cell_at(player.global_position)) != _room_wide
		else:
			out_of_earshot = people[_active].global_position.distance_squared_to(player.global_position) > 4.5 ** 2
		if _seconds <= 0.0 or not world.gameplay_input_enabled() or world._refuge_shop_room >= 0 \
				or world.is_cinematic_active() or player.state != MayoPlayer.State.NORMAL or out_of_earshot:
			dismiss()
	_nearby_clock -= delta
	if _nearby_clock <= 0.0:
		_nearby_clock = NEARBY_REFRESH
		_refresh_relief_packs()
		_nearby.clear()
		var position := player.global_position
		for survivor in people:
			if survivor.global_position.distance_squared_to(position) <= ANIMATION_DISTANCE_SQUARED:
				_nearby.append(survivor)
	for survivor in _nearby:
		survivor.phase += delta
		var breathing := sin(survivor.phase * (2.05 + 0.32 * survivor.room_index))
		survivor.skeleton.set_bone_pose_rotation(survivor.body_bone, survivor.breath_rest \
			* Quaternion(survivor.breath_axis, breathing * deg_to_rad(1.35)))
		var blink_time := fmod(survivor.phase, 3.86 + .21 * survivor.room_index)
		var opening := smoothstep(.012, .105, absf(blink_time - .12))
		for eye in survivor.eyes:
			var eye_scale := Vector3(1, lerpf(.055, survivor.eye_open, opening), 1)
			survivor.skeleton.set_bone_pose_scale(eye, eye_scale)
		if survivor.replying > 0.0:
			if survivor.replying <= delta:
				survivor.stop_reply()
			else:
				survivor.replying -= delta
				var jaw := survivor.mouth_rest
				var syllable := pow(maxf(0.0, sin(survivor.phase * 16.0)), .72)
				jaw.y += .32 * syllable
				survivor.skeleton.set_bone_pose_scale(survivor.mouth_bone, jaw)
		survivor.skeleton.set_bone_pose_rotation(survivor.head_bone,
			survivor.head_rest * Quaternion(survivor.breath_axis,
				-.085 + .044 * sin(survivor.phase * 6.5) if survivor.replying > 0.0
				else breathing * .023 + (.06 * sin(survivor.phase * 1.7) if survivor.room_index == 2 else 0.0)))
		survivor.sauce_target.update_character_collision()
