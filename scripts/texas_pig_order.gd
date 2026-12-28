extends Node3D
## Zone 2's talking livestock (2026-12-28). The gourmet pig orders two plates,
## one course at a time, and wants a sauce that suits each dish. The chicken
## protests a chicken dish, and asks for her three lost chicks (2026-12-29).
## The cow chair keeps the sit-in at the generator until the pig is fed and
## the chicks are home.
##
## Only the host picks the menu and judges a sauce (`texas_objectives.gd`).
## This node draws the trough and its plates from the replicated bits and
## plays each peer's own captions. Nothing here touches gameplay state.
const L10n := preload("res://scripts/i18n/language.gd")
const Dialogue := preload("res://scripts/survivor_dialogue.gd")
const FittedLabel := preload("res://scripts/i18n/fitted_label_3d.gd")

const MAYO := 1 << ContaminationGrid.KIND_MAYO
const MUSTARD := 1 << ContaminationGrid.KIND_MUSTARD
const KETCHUP := 1 << ContaminationGrid.KIND_KETCHUP
## Name, sauces the pig accepts, the sauce it names when one is wrong, and
## whether it is a chicken dish. Dishes with a fuzzy pairing accept two.
## The names share the stall signs' menu captions.
const DISHES := [
	["핫도그", MUSTARD | KETCHUP, ContaminationGrid.KIND_MUSTARD, false],
	["콘도그", KETCHUP | MUSTARD, ContaminationGrid.KIND_KETCHUP, false],
	["프레첼", MUSTARD, ContaminationGrid.KIND_MUSTARD, false],
	["감자튀김", KETCHUP | MAYO, ContaminationGrid.KIND_KETCHUP, false],
	["코울슬로", MAYO, ContaminationGrid.KIND_MAYO, false],
	["치킨 너겟", MUSTARD | KETCHUP, ContaminationGrid.KIND_MUSTARD, true],
	["치킨 버거", MAYO, ContaminationGrid.KIND_MAYO, true],
]
const PLATES := 2
## How often one of the two plates is a chicken dish.
const CHICKEN_CHANCE := .5
const SAUCE_HINTS := ["하얀 소스", "노란 소스", "빨간 소스"]
const SAUCE_TINTS := [Color("fff1c9"), Color("f5ae17"), Color("c9261a")]

## Fair-local layout. The trough stands inside the east rail of the pig
## paddock, beside the 4 m aisle between the rail and the barn. Sauce passes
## the rail between its posts (every 2.82 m, 0.22 m thick, at z 63.80, 66.62
## and 69.44), so each plate sits in its own gap, clear of the post between.
const PLATE_X := -68.65
const PLATE_Z := [66.0, 67.45]
## Low enough that the snout, which comes down to 0.285 m in a bite, ends
## in the food and not in the china.
const PLATE_TOP := .21
const PLATE_RADIUS := .32
const TABLE_HALF := .35
const TROUGH := Vector3(PLATE_X, 0., 66.725)
## The pig model's front legs end .85 m ahead of its root and its muzzle comes
## down 1.07 m ahead at the bottom of a bite. Eating, it stands with its legs
## at the table edge, so the muzzle lands in the food; at rest it waits a
## step back, between the two plates.
const LEGS_AHEAD := .85
const SEAT_STEP := .16
const SEAT := Vector3(PLATE_X - TABLE_HALF - LEGS_AHEAD - SEAT_STEP, .045, 66.725)
const SEAT_HEADING := PI * .5
## Talking to the pig: stand near it and look at it. Reach is measured from
## its head as it waits at the table; the aisle beside the rail is about 5 m
## wide, so most of it is in reach.
## The rig's Head bone sits .67 m ahead of the root and .87 m up.
const HEAD := SEAT + Vector3(.67, .87, 0.)
const TALK_REACH := 4.5
## The rail and its posts are see-through, but solid to a sight ray, and a
## post stands right in front of the waiting pig. The line of sight from the
## aisle ends where it meets the aisle face of the rail (fair-local x); walls
## between the player and the pig still block it.
const SIGHT_X := -67.7
## How straight at the pig the view must be (cosine, about 37 degrees).
const TALK_LOOK := .8
## Food is modelled to read from the aisle, then set down at this size.
const FOOD_SCALE := .8

## Speakers. Their captions play on every peer when the shared bits change.
const PIG := "돼지 대표"
const CHICKEN := "닭 대표 (멀리서)"
## The hen right in front of the player, at the yard fence.
const HEN := "닭 대표"
const COW := "소 위원장 (멀리서)"
const STRIKE := "음메에! 우리 가축 노조는 지금 파업 중이다.\n서쪽 우리 돼지 대표와 광장 옆 닭 대표의 요구부터 들어줘라."
const GREETING := "꿀꿀. 드디어 말 좀 통하는 인간이 왔군.\n먹이통 사료는 이제 질렸어. 제대로 된 걸 먹고 싶다고."
const ORDER := "첫 번째 접시는… %s!\n어울리는 소스를 뿌려 줘."
## Once the first plate is eaten.
const NEXT_ORDER := "자, 두 번째 접시는… %s!\n이번에도 소스 잘 골라 봐."
const CHICKEN_ORDERED := "꼬꼬댁!! 방금 치킨이라고 했어?!\n우리 바로 옆 우리에 있거든?!"
const SHRUG := "흠흠. 미식에는 원래 희생이 따르는 법이지."
## The first plate and the second plate the pig eats.
const SERVED := [
	"쩝쩝… 그래, %s엔 이 맛이지.",
	"오물오물… 음, %s도 합격이다.",
]
const CHICKEN_SERVED := "꼬, 꼬꼬댁…! 진짜로 먹었어?!\n이 돼지 같은 배신자!"
const WRONG := [
	"퉤퉤! %s에 이게 뭐야.\n%s를 뿌려야지.",
	"음식 모독이다!\n%s엔 %s라고.",
	"꿀꿀… 내 혀는 못 속여.\n%s엔 %s야.",
	"아니, 아니. 그거 말고.\n%s엔 %s가 어울린다니까.",
]
const PIG_DONE := "꺼억. 훌륭한 코스였어.\n소 위원장한테 협상 타결이라고 전해 줘."
const COW_DONE := "음메. 돼지도 닭도 만족했다니 됐다.\n이제 소 우리 문을 열고 여물 종을 울려라."
const COW_WAITS_HEN := "음메. 돼지 동지가 배부르다니 됐다.\n남은 건 광장 옆 닭 대표다."
const COW_WAITS_PIG := "음메. 닭 동지는 됐다.\n남은 건 서쪽 돼지 대표다."
const HEN_ASKS := "꼬꼬댁! 괴물들이 몰려왔을 때 우리 병아리 셋이 흩어졌어!"
const HEN_HOW := "삐약 소리 나는 데를 찾아봐.\n부르면 쪼르르 따라올 거야. 여기까지만 데려와 줘."
const HEN_ONE_HOME := "아이고 내 새끼! 이제 %s마리 남았어."
const HEN_ALL_HOME := "셋 다 돌아왔어! 정말 고마워.\n소 위원장한테 우리 닭들도 찬성이라고 전해 줘."

## Each speaker's voice for a line (tools/sfx/livestock.py). The pig talks
## right in front of the player; the chicken and the cow call from their pens.
const VOICES := {
	&"grunt_a": preload("res://assets/audio/livestock/pig_grunt_a.wav"),
	&"grunt_b": preload("res://assets/audio/livestock/pig_grunt_b.wav"),
	&"spit": preload("res://assets/audio/livestock/pig_spit.wav"),
	&"burp": preload("res://assets/audio/livestock/pig_burp.wav"),
	&"squawk": preload("res://assets/audio/livestock/chicken_squawk.wav"),
	&"cry": preload("res://assets/audio/livestock/chicken_cry.wav"),
	&"moo": preload("res://assets/audio/livestock/cow_moo.wav"),
	&"moo_short": preload("res://assets/audio/livestock/cow_moo_short.wav"),
}
const CHEW_SOUND := preload("res://assets/audio/livestock/pig_chew.wav")
const DISH_SOUND := preload("res://assets/audio/livestock/dish_set.wav")
const NEAR_DB := -5.
const FAR_DB := -9.
const SPOT_DB := 3.
## One served plate, start to finish (seconds): the pig steps over to it,
## takes two bites, swallows as its head comes up, chews and steps back. The
## bites follow the dips of its Forage clip, which starts after the step.
const EAT_STEP := .65
const BITES := [1.1, 1.55]
const SWALLOW := 1.7
const EAT_SECONDS := 3.3
## The second course is set down once the pig is back from the first.
const NEXT_COURSE_MSEC := 3400
const DISH_GAP := .22

const BOARD := Color("8a5a35")
const BOARD_DARK := Color("5e3b22")
const CHINA := Color("f4efe2")

var _caption: Dialogue
var _voice: AudioStreamPlayer
var _queue: Array[Array] = []
var _line: Array = []
var _line_left := 0.
var _plates: Array[Node3D] = []
var _food: Array[Node3D] = []
var _drizzle: Array[Node3D] = []
var _labels: Array[Label3D] = []
var _menu := Vector2i(-1, -1)
var _served := PackedInt32Array([-1, -1])
var _finish: Dictionary[Color, StandardMaterial3D] = {}


## Two different dishes whose named sauces differ, at most one of them chicken.
## Both are picked with the order; the second is only served after the first.
static func pick(rng: RandomNumberGenerator) -> Vector2i:
	var chicken := rng.randf() < CHICKEN_CHANCE
	var pairs: Array[Vector2i] = []
	for a in DISHES.size():
		for b in DISHES.size():
			if a == b or DISHES[a][2] == DISHES[b][2]:
				continue
			var count := int(DISHES[a][3]) + int(DISHES[b][3])
			if count == (1 if chicken else 0):
				pairs.append(Vector2i(a, b))
	return pairs[rng.randi_range(0, pairs.size() - 1)]


static func accepts(dish: int, sauce: int) -> bool:
	return dish >= 0 and dish < DISHES.size() and sauce >= 0 and sauce < 3 \
		and (int(DISHES[dish][1]) & (1 << sauce)) != 0


## The dish in a sentence. The plate signs share the stalls' capitalised menu
## captions (HOT DOGS); a caption or hint reads them in lower case.
static func dish_name(dish: int) -> String:
	return L10n.t(DISHES[dish][0]).to_lower() if dish >= 0 and dish < DISHES.size() else ""


static func is_chicken(dish: int) -> bool:
	return dish >= 0 and dish < DISHES.size() and DISHES[dish][3]


static func plate_point(plate: int) -> Vector3:
	return Vector3(PLATE_X, PLATE_TOP, PLATE_Z[plate])


## Where the pig's root stands while it eats from a plate.
static func eat_point(plate: int) -> Vector3:
	return Vector3(PLATE_X - TABLE_HALF - LEGS_AHEAD, SEAT.y, PLATE_Z[plate])


func build() -> void:
	name = "PigOrder"
	var trough := Node3D.new()
	trough.name = "PigTrough"
	trough.position = TROUGH
	add_child(trough)
	# A low plank table on four legs, long side along the rail.
	_box(trough, Vector3(0, PLATE_TOP - .05, 0), Vector3(TABLE_HALF * 2., .1, 2.6), BOARD)
	_box(trough, Vector3(0, PLATE_TOP - .13, 0), Vector3(TABLE_HALF * 2. - .12, .06, 2.48), BOARD_DARK)
	for x: float in [TABLE_HALF - .07, .07 - TABLE_HALF]:
		for z: float in [-1.18, 1.18]:
			_box(trough, Vector3(x, (PLATE_TOP - .1) * .5, z), Vector3(.08, PLATE_TOP - .1, .08), BOARD_DARK)
	for plate in PLATES:
		var root := Node3D.new()
		root.name = "Plate%d" % plate
		root.position = plate_point(plate) - TROUGH
		trough.add_child(root)
		_tube(root, Vector3(0, .025, 0), PLATE_RADIUS, .05, CHINA)
		_tube(root, Vector3(0, .052, 0), PLATE_RADIUS * .72, .006, Color("d9d2c0"))
		_plates.append(root)
		_food.append(null)
		_drizzle.append(null)
		var label := FittedLabel.new()
		label.area = Vector2(1.3, .3)
		label.font_size = 64
		label.outline_size = 9
		label.pixel_size = .0055
		label.modulate = Color("fff2cf")
		label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		label.double_sided = true
		label.no_depth_test = false
		label.position = Vector3(0, .95, 0)
		label.visible = false
		root.add_child(label)
		_labels.append(label)


func build_dialogue(layer: CanvasLayer) -> void:
	_caption = Dialogue.new()
	_caption.mount(layer)
	_caption.name = "LivestockDialogue"
	_voice = AudioStreamPlayer.new()
	_voice.name = "LivestockVoice"
	_voice.bus = &"SFX"
	add_child(_voice)


func is_visible_dialogue() -> bool:
	return is_instance_valid(_caption) and _caption.visible


func dialogue_top() -> float:
	return _caption.position.y if is_visible_dialogue() else INF


## Show the current menu and plate state. `served` holds the sauce kind each
## plate took, or -1. `instant` skips the reveal and the eating.
func display(menu: Vector2i, served: PackedInt32Array, instant: bool) -> void:
	for plate in PLATES:
		var dish := menu[plate]
		if dish != _menu[plate]:
			if is_instance_valid(_food[plate]):
				_food[plate].free()
			_food[plate] = null
			if dish >= 0:
				_food[plate] = _dish(_plates[plate], dish)
				_food[plate].scale = Vector3.ONE * FOOD_SCALE
				if not instant:
					# Set down one after the other, as if from a tray.
					_food[plate].scale = Vector3.ONE * .001
					var serve := create_tween()
					serve.tween_interval(DISH_GAP * plate)
					serve.tween_property(_food[plate], "scale", Vector3.ONE * FOOD_SCALE, .3) \
						.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var label := _labels[plate]
		label.text = DISHES[dish][0] if dish >= 0 else ""
		label.visible = dish >= 0 and served[plate] < 0
		if served[plate] != _served[plate] or dish != _menu[plate]:
			if is_instance_valid(_drizzle[plate]):
				_drizzle[plate].free()
			_drizzle[plate] = null
			if served[plate] >= 0 and is_instance_valid(_food[plate]):
				_drizzle[plate] = _sauce(_food[plate], served[plate], dish)
				if instant:
					_food[plate].visible = false
				else:
					_eat(_food[plate])
	_menu = menu
	_served = served.duplicate()


## Two bites and the rest gone with the swallow, on the pig's own beats.
func _eat(food: Node3D) -> void:
	var bite := create_tween()
	var at := 0.
	for step: Array in [[BITES[0], .62], [BITES[1], .3]]:
		bite.tween_interval(step[0] - at)
		bite.tween_property(food, "scale", Vector3.ONE * FOOD_SCALE * step[1], .07) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		at = step[0] + .07
	bite.tween_interval(SWALLOW - at)
	bite.tween_property(food, "scale", Vector3.ONE * .001, .1)
	bite.tween_callback(food.hide)


## A bar of captions queued in order. New events wait for the current line.
## Each line starts with its speaker's voice and, on an animal in view, the
## matching gesture (`texas_fair_livestock.gd`).
func say(speaker: String, text: String, args: Array = [], cue := &"", gesture := &"") -> void:
	_queue.append([speaker, text, args, cue, gesture])
	if _line.is_empty():
		_next_line()


## A reaction to what a player just did cuts in. Lines still waiting would
## otherwise arrive after the pig has already eaten or spat.
func cut_in() -> void:
	_queue.clear()
	_line = []
	_line_left = 0.


func silence() -> void:
	_queue.clear()
	_line = []
	_line_left = 0.
	if is_instance_valid(_caption):
		_caption.hide()
	if is_instance_valid(_voice):
		_voice.stop()


func _next_line() -> void:
	if _queue.is_empty():
		_line = []
		if is_instance_valid(_caption):
			_caption.hide()
		return
	_line = _queue.pop_front()
	_show_line()
	var cue: StringName = _line[3]
	if VOICES.has(cue) and is_instance_valid(_voice):
		_voice.stream = VOICES[cue]
		_voice.volume_db = NEAR_DB if _line[0] in [PIG, HEN] else FAR_DB
		_voice.play()
	var herd := _herd()
	if _line[4] != &"" and herd != null:
		herd.gesture(_line[4])


func _show_line() -> void:
	if not is_instance_valid(_caption) or _line.is_empty():
		return
	var words: Array = []
	for arg: String in _line[2]:
		words.append(L10n.t(arg).to_lower())
	var text := L10n.t(_line[1])
	if not words.is_empty():
		text = text % words
	_caption.speaker.text = L10n.t(_line[0])
	_caption.line.text = text
	_caption.show()
	_line_left = clampf(2.6 + text.length() * .07, 3.4, 7.)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and not _line.is_empty():
		_show_line()


func _process(delta: float) -> void:
	if _line.is_empty():
		return
	_line_left -= delta
	if _line_left <= 0.:
		_next_line()


## The captions for one shared change. A late joiner can receive several
## steps at once; only the newest of them is spoken.
func announce(menu: Vector2i, before: PackedInt32Array, after: PackedInt32Array, ordered_now: bool,
		complaint: int, complaint_plate: int, world: Node, hen_done := false) -> void:
	var fresh: Array[int] = []
	for plate in PLATES:
		if after[plate] >= 0 and before[plate] < 0:
			fresh.append(plate)
	if not fresh.is_empty():
		if fresh.size() == 1:
			cut_in()
			_served_lines(menu[fresh[0]], fresh[0], int(after[0] >= 0) + int(after[1] >= 0) - 1, world)
		if after[0] >= 0 and after[1] >= 0:
			say(PIG, PIG_DONE, [], &"burp", &"burp")
			say(COW, COW_DONE if hen_done else COW_WAITS_HEN, [], &"moo_short", &"moo_short")
		return
	if ordered_now:
		_sound_later(world, .12, plate_point(0), DISH_SOUND)
		say(PIG, GREETING, [], &"grunt_b", &"talk_b")
		say(PIG, ORDER, [DISHES[menu.x][0]], &"grunt_a", &"talk_a")
		_chicken_ordered(menu.x)
		return
	if complaint >= 0:
		var dish: int = menu[complaint_plate]
		cut_in()
		say(PIG, WRONG[complaint % WRONG.size()],
			[DISHES[dish][0], SAUCE_HINTS[DISHES[dish][2]]], &"spit", &"refuse")


## The second plate is set down and named, after the first is eaten.
func next_course(dish: int, world: Node) -> void:
	_sound_later(world, .12, plate_point(1), DISH_SOUND)
	say(PIG, NEXT_ORDER, [DISHES[dish][0]], &"grunt_a", &"talk_a")
	_chicken_ordered(dish)


func _chicken_ordered(dish: int) -> void:
	if is_chicken(dish):
		say(CHICKEN, CHICKEN_ORDERED, [], &"squawk", &"flap")
		say(PIG, SHRUG, [], &"grunt_a", &"talk_a")


## The pig steps over to the plate and eats it at once; the chewing is heard
## at the plate. The caption may still wait behind an earlier line.
func _served_lines(dish: int, plate: int, course: int, world: Node) -> void:
	var herd := _herd()
	if herd != null:
		herd.pig_eat(plate)
	_sound_later(world, BITES[0] - .02, plate_point(plate), CHEW_SOUND)
	say(PIG, SERVED[course], [DISHES[dish][0]])
	if is_chicken(dish):
		say(CHICKEN, CHICKEN_SERVED, [], &"cry", &"flap")


func _sound_later(world: Node, delay: float, at: Vector3, sound: AudioStream) -> void:
	if world == null or not world.has_method("_play_combat_warning"):
		return
	# Bound to this node: nothing is left waiting once the district unloads.
	var spot := to_global(at)
	var ref: WeakRef = weakref(world)
	var later := create_tween()
	later.tween_interval(delay)
	later.tween_callback(func():
		var target = ref.get_ref()
		if target != null:
			target._play_combat_warning(spot, 220., 0., sound, SPOT_DB))


func strike() -> void:
	say(COW, STRIKE, [], &"moo", &"moo")


## The hen asks for her chicks, right at the fence.
func chicken_request() -> void:
	cut_in()
	say(HEN, HEN_ASKS, [], &"squawk", &"flap")
	say(HEN, HEN_HOW, [], &"cry")


## A chick hopped back over the fence; `left` are still out there.
func chick_home(left: int, pig_done: bool) -> void:
	cut_in()
	if left > 0:
		say(HEN, HEN_ONE_HOME, [str(left)], &"squawk", &"flap")
		return
	say(HEN, HEN_ALL_HOME, [], &"squawk", &"flap")
	say(COW, COW_DONE if pig_done else COW_WAITS_PIG, [], &"moo_short", &"moo_short")


## The fair's livestock, while the stockyard is loaded.
func _herd() -> Node3D:
	var task = get_parent()
	if task == null or not "fair" in task or task.fair == null or not "_livestock" in task.fair:
		return null
	var herd = task.fair._livestock
	return herd if is_instance_valid(herd) and herd.has_method("gesture") else null


func _material(color: Color) -> StandardMaterial3D:
	if not _finish.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = .75
		_finish[color] = mat
	return _finish[color]


func _piece(parent: Node3D, at: Vector3, mesh: Mesh, tint: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.position = at
	view.mesh = mesh
	view.material_override = _material(tint)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _piece(parent, at, mesh, tint)


func _tube(parent: Node3D, at: Vector3, radius: float, height: float, tint: Color, top := -1.) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0. else top
	mesh.height = height
	return _piece(parent, at, mesh, tint)


func _round(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 6
	var view := _piece(parent, at, mesh, tint)
	view.scale = size
	return view


## A capsule lying along local Z.
func _roll(parent: Node3D, at: Vector3, radius: float, length: float, tint: Color) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	mesh.rings = 3
	var view := _piece(parent, at, mesh, tint)
	view.rotation.x = PI * .5
	return view


## Big enough to read from the aisle beside a 2.9 m pig.
func _dish(plate: Node3D, dish: int) -> Node3D:
	var food := Node3D.new()
	food.name = "Dish%d" % dish
	food.position.y = .05
	plate.add_child(food)
	const BUN := Color("d79b52")
	const CRUST := Color("c98832")
	match dish:
		0: # Hot dog: bun halves either side of the sausage.
			for side: float in [-1., 1.]:
				_roll(food, Vector3(side * .085, .1, 0), .1, .64, BUN)
			_roll(food, Vector3(0, .16, 0), .07, .76, Color("b0472c"))
		1: # Corn dog on its stick.
			_roll(food, Vector3(0, .12, -.04), .11, .56, CRUST)
			_tube(food, Vector3(0, .12, .38), .018, .3, Color("e8d2a2")).rotation.x = PI * .5
		2: # Soft pretzel: a ring with a crossed middle and coarse salt.
			var ring := TorusMesh.new()
			ring.inner_radius = .14
			ring.outer_radius = .24
			_piece(food, Vector3(0, .06, 0), ring, Color("8c4a1c"))
			for side: float in [-1., 1.]:
				_roll(food, Vector3(side * .05, .07, 0), .05, .4, Color("8c4a1c")).rotation.y = side * .5
			for i in 7:
				var angle := i * TAU / 7.
				_round(food, Vector3(cos(angle) * .19, .12, sin(angle) * .19), Vector3.ONE * .035, Color("f7f3ea"))
		3: # Fries in a red paper tray.
			_box(food, Vector3(0, .1, 0), Vector3(.38, .2, .28), Color("c8372d"))
			_box(food, Vector3(0, .205, 0), Vector3(.39, .012, .29), Color("f2ece0"))
			for i in 11:
				var stick := _box(food, Vector3(-.15 + i * .03, .3, (i % 3 - 1) * .07),
					Vector3(.045, .3, .045), Color("f2c14e"))
				stick.rotation.z = (i % 4 - 1.5) * .12
				stick.rotation.x = (i % 3 - 1) * .1
		4: # Coleslaw heaped in a bowl.
			_tube(food, Vector3(0, .08, 0), .2, .16, Color("dfe9ee"), .3)
			_round(food, Vector3(0, .18, 0), Vector3(.5, .2, .5), Color("cfe3a4"))
			for i in 9:
				var angle := i * 2.39
				var shred := _box(food, Vector3(cos(angle) * .13, .25, sin(angle) * .13),
					Vector3(.12, .018, .025), Color("e98a3b") if i % 3 == 0 else Color("9c5a92") if i % 3 == 1 else Color("f4f1df"))
				shred.rotation.y = angle
		5: # Chicken nuggets.
			for i in 5:
				var angle := i * TAU / 5.
				_round(food, Vector3(cos(angle) * .17, .06, sin(angle) * .17), Vector3(.17, .09, .13), CRUST) \
					.rotation.y = angle
			_round(food, Vector3(0, .1, 0), Vector3(.17, .09, .13), CRUST)
		6: # Chicken burger with a ragged crispy fillet.
			_tube(food, Vector3(0, .04, 0), .21, .07, BUN)
			_tube(food, Vector3(0, .11, 0), .25, .08, CRUST)
			for i in 8:
				var angle := i * TAU / 8.
				_round(food, Vector3(cos(angle) * .25, .11, sin(angle) * .25), Vector3(.1, .07, .1), CRUST)
			_tube(food, Vector3(0, .16, 0), .23, .02, Color("8cc152"))
			_round(food, Vector3(0, .2, 0), Vector3(.44, .22, .44), BUN)
			for i in 6:
				var angle := i * 2.2
				_round(food, Vector3(cos(angle) * .1, .3, sin(angle) * .1), Vector3(.03, .015, .02), Color("f6eccf"))
	return food


## A zigzag of the sauce that won the pig over, across the top of the dish.
func _sauce(food: Node3D, kind: int, dish: int) -> Node3D:
	var drizzle := Node3D.new()
	drizzle.name = "Drizzle"
	food.add_child(drizzle)
	# Fries and the burger stand taller than the other plates.
	var top := .34 if dish in [3, 6] else .24
	for i in 5:
		var line := _roll(drizzle, Vector3((i - 2) * .07, top, 0), .022, .46, SAUCE_TINTS[kind])
		line.rotation.y = .55 if i % 2 == 0 else -.55
	return drizzle
