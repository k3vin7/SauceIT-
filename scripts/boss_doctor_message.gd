extends "res://scripts/doctor_dialogue.gd"
## Each peer presents its own briefing after the entrance, including late joins.
const DISPLAY_SECONDS := 10.0
const GAP := 8.0
const MIN_WIDTH := 560.0
const MESSAGE := "저 갑옷부터 벗겨야 해요! 호스로 보스의 갑옷을 씻어내세요.\n갑옷이 벗겨지면 드러난 약점에 소스를 쏘세요!"
var world
var seen_boss_id := 0
var remaining := 0.0

func _ready() -> void:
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
	var new_briefing: bool = seen_boss_id != boss.get_instance_id()
	if new_briefing:
		seen_boss_id = boss.get_instance_id()
		remaining = DISPLAY_SECONDS
	remaining = maxf(0, remaining-delta)
	visible = remaining > 0
	if not visible:
		return
	# The radio sits on the left, just under the mission card, as wide as it.
	var frame: Rect2 = world._view_layout
	if not frame.has_area():
		frame = get_viewport_rect()
	var card: Control = world.get("_objective_card")
	if is_instance_valid(card) and card.visible:
		position = card.position + Vector2(0.0, card.size.y + GAP)
	else:
		position = frame.position + Vector2(20.0, 18.0)
	set_dialogue(MESSAGE, minf(MIN_WIDTH, frame.size.x - 40.0))
	if new_briefing:
		play_voice(VoiceCue.URGENT)
