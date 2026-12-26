extends CanvasLayer

signal finished
const Radio := preload("res://scripts/doctor_dialogue.gd")
const Advance := preload("res://scripts/cutscene_text_advance.gd")
const PAGE_BASE := 100
const LINES := [
	"구조대에 연락했네! 소방차가 들어올 수 있게\n교회 광장의 적들을 정리해 주게.",
	"저 발전기를 켜면 소화전에 물이 차오를 걸세.\n다 차려면 30초는 걸리네.",
	"그때까지는 소스로 버티게!\n물이 차면 이 호스로 남은 녀석들을 쓸어 버리게!",
	"그렇게 광장을 지키면서 구조대가 올 때까지만 버티면 끝이라네!",
]
const LENGTH := [5.8, 5.8, 5.8, 4.5]
var world
var camera := Camera3D.new()
var radio := Radio.new()
var advance := Advance.new()
var page := -1
var elapsed := 0.0
var votes := {}
var shots: Array[Transform3D] = []
var hud_visible := true

func begin(owner_world) -> void:
	world = owner_world
	layer = 18
	hud_visible = world._hud_layer.visible
	world._hud_layer.hide()
	add_child(camera)
	camera.cull_mask = world._camera.cull_mask
	camera.far = world._camera.far
	camera.near = 0.08
	camera.make_current()
	world._sync_camera_viewmodel()
	add_child(radio)
	add_child(advance)
	advance.advance_requested.connect(_request)
	var centre := TomatinaMap.at_cell(TomatinaMap.PLAZA_SWEEP_CELL)
	var generator: Vector3 = world._pump_generator.global_position
	var hose: Vector3 = world.hose_reel(0)
	_shot(centre, Vector3(6, 18, 22))
	_shot(generator + Vector3.UP, (centre - generator).normalized() * 5.5 + Vector3.UP * 3.2)
	_shot(hose + Vector3.UP, (centre - hose).normalized() * 4.8 + Vector3.UP * 2.1)
	_shot(centre, Vector3(-10, 13, 17))
	_next()

func _shot(target: Vector3, offset: Vector3) -> void:
	shots.append(Transform3D(Basis.IDENTITY, target + offset).looking_at(target))

func _next() -> void:
	page += 1
	elapsed = 0
	votes.clear()
	if page == LINES.size():
		stop()
		return
	camera.global_transform = shots[page]
	camera.fov = 62.0
	radio.set_dialogue(LINES[page], minf(740.0, get_viewport().get_visible_rect().size.x - 64.0))
	radio.reveal_dialogue()
	if not world.muted:
		radio.play_voice(Radio.VoiceCue.AFFIRM if page == 3 else Radio.VoiceCue.URGENT)
	advance.present(PAGE_BASE + page, "시작" if page == 3 else "다음", world._net.is_online())

func _process(delta: float) -> void:
	if page < 0 or page >= LINES.size():
		return
	elapsed += delta
	var t := smoothstep(0.0, LENGTH[page], elapsed)
	camera.fov = 62.0 - t * 7.0
	camera.global_position = shots[page].origin + shots[page].basis.x * (0.55 * t)
	var view := get_viewport().get_visible_rect()
	radio.position = Vector2(view.get_center().x - radio.size.x * 0.5, view.end.y - radio.size.y - 62.0)
	if radio.is_reveal_complete():
		advance.mark_text_complete()
	advance.place_below(radio)
	if world._is_authority() and (elapsed >= LENGTH[page] or _unanimous()):
		world._net.broadcast_tomatina_text_advance(PAGE_BASE + page)
		_next()

func _unanimous() -> bool:
	if votes.is_empty():
		return false
	if world._net.is_online():
		for peer in world.shooter_ids():
			if not votes.has(peer):
				return false
	return true

func _request(id: int) -> void:
	if world._is_authority():
		vote(world._local.peer_id, id)
	else:
		world._net.request_tomatina_text_advance(id)

func vote(peer: int, id: int) -> void:
	if id == PAGE_BASE + page and world.shooter_for(peer) != null:
		votes[peer] = true

func confirm(id: int) -> void:
	if id == PAGE_BASE + page:
		_next()

func stop() -> void:
	page = -1
	advance.close_page()
	world._camera.make_current()
	world._hud_layer.visible = hud_visible
	hide()
	finished.emit()
	queue_free()
