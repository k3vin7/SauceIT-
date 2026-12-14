extends SceneTree

# 내 체력·소스 묶음(2026-12-14): 모든 스테이지에서 왼쪽 아래 구석에 같은 묶음을 그리는가(성능 측정 아님).
#   * 1·2·3 스테이지, 튜토리얼, 사무실 연습장이 모두 같은 자리의 같은 묶음을 쓴다
#   * 체력바는 전 토마티나 체력바(176×17)의 두 배이고, 소스 잔량바가 그 바로 아래에 같은 크기로 붙는다
#   * 묶음은 화면 안에 있고 아래 가운데 아이템 칸, 소스통 상태 글자, 오른쪽 아래 코인, 조작표(F4)에
#     닿지 않는다. 좁은 화면(4:3)에서도 마찬가지다
#   * 잔량바 색은 소스마다 다르고 체력바 색과도 다르다
#   * 소스 셋, 노즐 일곱, 체력 낮음, 흔들기 게이지, 빈 소스통을 바꿔 가며 그린다. 그리다 멈추면 Godot이
#     SCRIPT ERROR를 찍는다(이 검사를 돌린 쪽이 출력에서 확인한다)

const Art := preload("res://scripts/tomatina_hud_art.gd")
const Parts := preload("res://scripts/tomatina_sauce_parts.gd")
const SCENES: Array[String] = [
	"res://stage_1_festival.tscn",
	"res://tutorial_world.tscn",
	"res://stage_2_tomatina.tscn",
	"res://stage_3_texas_fair.tscn",
	"res://office_range.tscn",
]
const FRAMES: Array[Rect2] = [Rect2(0, 0, 1920, 1080), Rect2(240, 0, 1440, 1080)]

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _run() -> void:
	_check(Art.SAUCES.size() == 3, "expected three sauce colours")
	for a in Art.SAUCES.size():
		_check(Art.SAUCES[a] != Art.LIME and Art.SAUCES[a] != Art.RED or a == 2,
			"sauce %d looks like the health bar" % a)
		for b in range(a + 1, Art.SAUCES.size()):
			_check(Art.SAUCES[a] != Art.SAUCES[b], "sauces %d and %d share a colour" % [a, b])
	for path in SCENES:
		await _check_scene(path)
	if failures.is_empty():
		print("PLAYER_STATUS_HUD_OK")
	else:
		for failure in failures:
			printerr(failure)
	quit(0 if failures.is_empty() else 1)


func _check_scene(path: String) -> void:
	var label := path.get_file().get_basename()
	var world = load(path).instantiate()
	world.muted = true
	root.add_child(world)
	for _index in 3:
		await physics_frame
	# 사무실 연습장은 사무실이 조작을 넘겨줄 때만 HUD를 보이고 움직인다.
	if world.embedded:
		world.set_embedded_active(true)
		await physics_frame
	var hud: HealthHud = world._health_hud
	if hud == null or world._local == null:
		_check(false, "%s: no HUD or no local player" % label)
		world.queue_free()
		await process_frame
		return
	for frame in FRAMES:
		hud.set_frame(frame)
		_check_layout(hud, "%s %dx%d" % [label, frame.size.x, frame.size.y], frame)
	hud.set_frame(FRAMES[0])
	var draws := [0]
	hud.draw.connect(func() -> void: draws[0] += 1)
	var shooter = world._local
	var changes := 0
	for kind in world.STATION_SAUCES.size():
		shooter.sauce_kind = world.STATION_SAUCES[kind]
		for part in Parts.CATALOG.size():
			shooter.sauce_part = part
			shooter.sauce = [1.0, 0.1, 0.0][part % 3]
			shooter.bottle_charge = 0.6 if part % 2 == 0 else 0.0
			shooter.player.health = shooter.player.max_health * (0.2 if part % 2 == 1 else 1.0)
			hud.queue_redraw()
			await process_frame
			changes += 1
	_check(draws[0] >= changes, "%s: drew %d times for %d changes" % [label, draws[0], changes])
	print("%s: drew the status panel %d times" % [label, draws[0]])
	world.queue_free()
	await process_frame
	await process_frame


func _check_layout(hud: HealthHud, where: String, frame: Rect2) -> void:
	var layout := hud.status_layout()
	var health: Rect2 = layout.health
	var sauce: Rect2 = layout.sauce
	var plate: Rect2 = layout.plate
	var face: Vector2 = layout.face
	var radius: float = layout.radius
	var bottle: Vector2 = layout.bottle
	_check(health.size == HealthHud.STATUS_BAR and sauce.size == HealthHud.STATUS_BAR,
		"%s: bars are %s and %s" % [where, health.size, sauce.size])
	_check(health.size.x >= 176.0 * 2.0 and health.size.y >= 17.0 * 2.0,
		"%s: the health bar is not twice the old one: %s" % [where, health.size])
	_check(is_equal_approx(sauce.position.x, health.position.x)
		and is_equal_approx(sauce.position.y, health.end.y + HealthHud.STATUS_GAP),
		"%s: the sauce bar is not right under the health bar" % where)
	_check(frame.encloses(plate), "%s: the panel %s leaves the frame" % [where, plate])
	_check(face.x - radius >= frame.position.x and face.y + radius <= frame.end.y,
		"%s: the face sticker leaves the frame" % where)
	_check(plate.position.x - frame.position.x < 80.0 and frame.end.y - plate.end.y < 30.0,
		"%s: the panel is not in the bottom left corner: %s" % [where, plate])
	_check(bottle.x > sauce.end.x and bottle.x + 20.0 <= plate.end.x,
		"%s: the bottle is not at the end of the sauce bar" % where)
	for width in [52.0, 62.0]:
		var total: float = width * 5.0 + 8.0 * 4.0
		var row := Rect2(frame.get_center().x - total * 0.5, frame.end.y - 94.0, total, 54.0)
		_check(not row.intersects(plate), "%s: the panel reaches the item slots" % where)
	var notice := Rect2(frame.get_center().x - HealthHud.HUD_WIDTH * 0.5, frame.end.y - HealthHud.NOTICE_LIFT,
		HealthHud.HUD_WIDTH, 25.0)
	_check(not notice.intersects(plate), "%s: the panel reaches the bottle notice" % where)
	var coin: Vector2 = hud._coin_counter_at()
	_check(not Rect2(coin + Vector2(-140.0, -13.0), Vector2(189.0, 26.0)).intersects(plate),
		"%s: the panel reaches the coins" % where)
	_check(frame.encloses(Rect2(coin + Vector2(-140.0, -13.0), Vector2(189.0, 26.0))),
		"%s: the coins leave the frame" % where)
	# 조작표의 아랫변이 흔들기 글자(뒤판 위 6픽셀이 바닥선, 14픽셀 글씨)와 얼굴 스티커보다 위에 있다.
	var legend_bottom := frame.end.y - HealthHud.STATUS_CLEARANCE
	_check(legend_bottom <= plate.position.y - 6.0 - 14.0 and legend_bottom <= face.y - radius,
		"%s: the key legend would cover the panel" % where)
