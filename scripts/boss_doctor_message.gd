extends "res://scripts/doctor_dialogue.gd"
## Each peer presents its own briefing after the entrance, including late joins.
const DISPLAY_SECONDS := 10.0
const GAP := 8.0
const MIN_WIDTH := 560.0
const MESSAGE := "세상에, 저건 뭐야?! 나도 저런 놈이 있는 줄은 몰랐네!\n일단 호스로 저 나무판들을 걷어 내게! 그래야 속살에 케찹을 뿌릴 수 있을 것 같네!"
var world
var seen_boss_id := 0
var remaining := 0.0

func _ready() -> void:
	festival = true
	super._ready()
	name = "BossDoctorMessage"
	hide()

func _process(delta: float) -> void:
	if not is_instance_valid(world): return
	var boss = world._press_king
	if not is_instance_valid(boss):
		seen_boss_id = 0
		remaining = 0
		hide()
		return
	if not boss.is_alive():
		remaining = 0
		hide()
		return
	if world.is_cinematic_active() or not world._input_enabled:
		hide()
		return
	if is_instance_valid(world.play_support) and world.play_support.rescue_radio_active():
		hide()
		return
	var new_briefing: bool = seen_boss_id != boss.get_instance_id()
	if new_briefing:
		seen_boss_id = boss.get_instance_id()
		remaining = DISPLAY_SECONDS
	remaining = maxf(0, remaining-delta)
	visible = remaining > 0
	if not visible:
		return
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = get_viewport_rect()
	set_dialogue(MESSAGE, minf(MIN_WIDTH, frame.size.x * 0.42))
	position = Vector2(frame.end.x - size.x - 24.0, frame.get_center().y - size.y * 0.5)
	if new_briefing:
		reveal_dialogue()
		play_voice(VoiceCue.STARTLED)
