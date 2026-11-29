extends Node3D

const GUEST := preload("res://assets/characters/Stage2_FestivalGuest/Stage2_FestivalGuest.glb")
const REFUGE := preload("res://scripts/tomatina_refuge.gd")
const UI := preload("res://scripts/sauce_ui.gd")
const DOCTOR := preload("res://scripts/doctor_dialogue.gd")
const STAIN := preload("res://scripts/tomatina_survivor_stains.gdshader")
const TALK_REACH := 2.8
const WRAPS := {
	"wrist": ["Fore.R", 0.21, 0.128, 0.14],
	"arm": ["Upper.L", 0.24, 0.156, 0.21],
	"knee": ["Shin.R", 0.035, 0.201, 0.23],
	"head": ["Head", 0.65, 0.47, 0.085],
	"shoulder": ["Upper.R", 0.075, 0.205, 0.18],
	"ankle": ["Shin.L", 0.28, 0.165, 0.15],
}
const CUES := DOCTOR.VoiceCue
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
		{"name": "이네스", "shirt": "8b6543", "skin": "a8755a", "injury": "arm",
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
			"lines": ["쓰러진 사람을 도와주다 손목을 다쳤어요. 근데 탈툴하면 성추행으로 신고한대요",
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

class Survivor extends Node3D:
	var person: Dictionary
	var room_index: int
	var skeleton: Skeleton3D
	var body_bone: int
	var head_bone: int
	var mouth_bone: int
	var head_rest: Quaternion
	var mouth_rest: Vector3
	var phase := 0.0
	var replying := 0.0

	func talk_point() -> Vector3:
		return global_position + Vector3.UP * 1.63

	func in_reach(at: Vector3) -> bool:
		return talk_point().distance_squared_to(at) <= TALK_REACH * TALK_REACH


var world: Node3D
var people: Array[Survivor] = []
var claimed_rooms := 0
var _panel: PanelContainer
var _speaker: Label
var _line: Label
var _thanks: Label
var _voice: AudioStreamPlayer
var _pending_thanks := false
var _active := -1
var _page := 0
var _seconds := 0.0


func build_room(room: Rect2i, index: int) -> void:
	if index >= PEOPLE.size():
		return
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
		people.append(survivor)
		_build_recovery_seat(survivor, side)
		_build_guest(survivor, side)


func _build_recovery_seat(survivor: Survivor, side: int) -> void:
	var wood := REFUGE.finish(Color("645044"))
	var canvas := REFUGE.finish(Color("797d66"))
	REFUGE.box(survivor, "Bench", Vector3(0, 0.285, -0.16), Vector3(1.83, 0.57, 0.76), wood, true)
	REFUGE.box(survivor, "SeatPad", Vector3(0, 0.60, -0.16), Vector3(1.77, 0.066, 0.71), canvas)
	for x in [-0.73, 0.73]:
		REFUGE.box(survivor, "BackrestPost", Vector3(x, 0.73, -0.54), Vector3(0.09, 0.64, 0.11), wood)
	REFUGE.box(survivor, "Backrest", Vector3(0, 0.97, -0.56), Vector3(1.83, 0.28, 0.10), wood)
	var kit_x := 0.67 if side == 0 else -0.67
	REFUGE.box(survivor, "AidKit", Vector3(kit_x, 0.76, -0.04), Vector3(0.42, 0.26, 0.41),
		REFUGE.finish(Color("b2ac8b")))
	var mark := REFUGE.finish(Color("884e4a"))
	REFUGE.box(survivor, "AidKitMark", Vector3(kit_x, 0.76, 0.169), Vector3(0.155, 0.047, 0.014), mark)
	REFUGE.box(survivor, "AidKitMark", Vector3(kit_x, 0.76, 0.178), Vector3(0.045, 0.15, 0.013), mark)


func _build_guest(survivor: Survivor, side: int) -> void:
	var guest := GUEST.instantiate() as Node3D
	guest.position = Vector3(0, -0.22, -0.13)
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
			"Shirt":
				tint = Color(survivor.person.shirt)
				stain_zone = 0
			"Trousers":
				tint = original.albedo_color
				stain_zone = 1
			"Skin":
				tint = skin
				stain_zone = 2
			"Cheeks":
				tint = skin.lerp(Color("b47667"), 0.3)
				stain_zone = 2
			"Lip": tint = skin.lerp(Color("77443c"), 0.45)
			_: continue
		if not clean and stain_zone >= 0:
			var stains := ShaderMaterial.new()
			stains.shader = STAIN
			stains.set_shader_parameter("base_color", tint)
			stains.set_shader_parameter("zone", stain_zone)
			stains.set_shader_parameter("pattern", float(people.size()) * 2.17)
			mesh.set_surface_override_material(surface, stains)
			continue
		var material := original.duplicate() as StandardMaterial3D
		material.albedo_color = tint
		mesh.set_surface_override_material(surface, material)
	survivor.add_child(guest)
	var animation := guest.find_child("AnimationPlayer", true, false) as AnimationPlayer
	animation.play(&"TomatoHit")
	animation.seek(8.0 / 24.0, true)
	animation.pause()
	var skeleton := guest.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	survivor.skeleton = skeleton
	survivor.body_bone = skeleton.find_bone("Body")
	survivor.head_bone = skeleton.find_bone("Head")
	survivor.mouth_bone = skeleton.find_bone("Mouth")
	var dressing: Array = WRAPS[survivor.person.injury]
	var bone_name: String = dressing[0]
	var injured := "L" if bone_name.ends_with(".L") else "R"
	for leg in ["L", "R"]:
		_pose(skeleton, skeleton.find_bone("Thigh." + leg), -82.0 if leg == injured else -74.0)
		_pose(skeleton, skeleton.find_bone("Shin." + leg), 83.0 if leg == injured else 78.0)
		_pose(skeleton, skeleton.find_bone("Upper." + leg), -20.0 if leg == injured else -12.0)
		_pose(skeleton, skeleton.find_bone("Fore." + leg), -51.0 if leg == injured else -28.0)
		var eye := skeleton.find_bone("Eye." + leg)
		var eye_scale := skeleton.get_bone_pose_scale(eye)
		eye_scale.y = 0.64
		skeleton.set_bone_pose_scale(eye, eye_scale)
	_pose(skeleton, survivor.body_bone, 9.0 if side == 0 else 13.0)
	_pose(skeleton, survivor.head_bone, 6.0 if side == 0 else 11.0)
	survivor.head_rest = skeleton.get_bone_pose_rotation(survivor.head_bone)
	survivor.mouth_rest = skeleton.get_bone_pose_scale(survivor.mouth_bone)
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
		wrap.scale.z = 0.88
	attachment.add_child(wrap)


static func _pose(skeleton: Skeleton3D, bone: int, degrees: float) -> void:
	var rest_axes := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var local_rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var bend := Quaternion(Vector3.RIGHT, deg_to_rad(degrees))
	skeleton.set_bone_pose_rotation(bone, local_rest * rest_axes.inverse() * bend * rest_axes)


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


func prompt(index: int) -> String:
	var person := people[index].person
	var more: bool = _active == index and _page + 1 < person.lines.size()
	return "%s · %s" % [person.name, "이어서 듣기" if more else "말 걸기"]


func talk(index: int) -> bool:
	if _panel == null or index < 0 or index >= people.size():
		return false
	var survivor := people[index]
	_page = (_page + 1) % survivor.person.lines.size() if _active == index else 0
	if _active >= 0:
		people[_active].replying = 0.0
	_active = index
	_speaker.text = survivor.person.name
	_line.text = survivor.person.lines[_page]
	_pending_thanks = false
	_thanks.hide()
	_seconds = clampf(3.4 + _line.text.length() * 0.082, 4.0, 8.0)
	survivor.replying = minf(_seconds - 1.0, 1.2 + _line.text.length() * 0.055)
	_panel.show()
	_play_voice(survivor, survivor.person.voice[_page], 1.0 if _page == 0 else 0.98)
	return _page == 0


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
	return randi_range(10, 30)


func show_gift(index: int, count: int) -> void:
	claimed_rooms |= 1 << people[index].room_index
	if index != _active:
		return
	_thanks.text = "%s  +%d원" % [people[index].person.thanks, count]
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
	people[_active].replying = 0.0
	_active = -1
	_panel.hide()


func _process(delta: float) -> void:
	if not is_instance_valid(world) or world._local == null:
		dismiss()
		return
	var player: MayoPlayer = world._local.player
	if _active >= 0:
		_seconds -= delta
		if _seconds <= 0.0 or not world.gameplay_input_enabled() or world._refuge_shop_room >= 0 \
				or world.is_cinematic_active() or player.state != MayoPlayer.State.NORMAL \
				or people[_active].global_position.distance_squared_to(player.global_position) > 4.5 ** 2:
			dismiss()
	for survivor in people:
		if survivor.global_position.distance_squared_to(player.global_position) > 24.0 ** 2:
			continue
		survivor.phase += delta
		survivor.replying = maxf(0.0, survivor.replying - delta)
		var breathing := sin(survivor.phase * 2.3)
		_pose(survivor.skeleton, survivor.body_bone, 10.0 + breathing * 1.35)
		var answering := survivor.replying > 0.0
		survivor.skeleton.set_bone_pose_rotation(survivor.head_bone,
			survivor.head_rest * Quaternion(Vector3.RIGHT, -0.085 if answering else breathing * 0.023))
		var jaw := survivor.mouth_rest
		if answering:
			jaw.y += 0.18 * (1.0 + sin(survivor.phase * 18.0))
		survivor.skeleton.set_bone_pose_scale(survivor.mouth_bone, jaw)
