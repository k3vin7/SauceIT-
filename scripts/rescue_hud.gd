class_name RescueHud
extends Control

const L10n := preload("res://scripts/i18n/language.gd")

## What a downed player and the player about to pick them up are told.
##
## Before this, going down on the Tomatina stage put nothing on the screen at
## all: the body lay there, the camera stayed where it was, and whether a
## teammate was coming, how long there was to wait, or that [E] beside the body
## did anything was known only to whoever had read the code. The rescue is a
## pair of facts -- a clock on the downed side and a one-second hold on the
## standing side -- and both are drawn here, off `world.rescue_hud_state()`.
##
## **Downed:** a banner, the seconds left before the checkpoint takes them, a
## bar of that time running out, and the crawl hint once the body can move. If
## a teammate is already on them the clock gives way to the rescue's own bar.
## If nobody is left standing the banner says so: there is no rescue to wait
## for, only the respawn.
##
## **Standing:** a tag over every downed teammate with their clock on it, so
## the one with least time left is the one you run to; a prompt when you are in
## reach; the hold's own bar while you are on them.
##
## Drawn off the view frame, not the window, so it sits inside the letterbox.

const ActionPrompt := preload("res://scripts/hud_action_prompt.gd")
const BANNER_SIZE := 40
const LINE_SIZE := 20
const TAG_SIZE := 16
const BAR := Vector2(360.0, 14.0)
const TAG_LIFT := 1.3
const TAG_DRAW_RANGE := 40.0

const BACKING := Color(0.04, 0.05, 0.06, 0.78)
const EDGE := Color(0.86, 0.90, 0.94, 0.5)
const DOWN := Color("ff6a5a")
const WAIT := Color("fff0a8")
const RESCUE := Color("6fd38a")
const SHADOW := Color(0.0, 0.0, 0.0, 0.75)

var world: Node3D
var frame := Rect2()


func _ready() -> void:
	name = "RescueHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_frame(new_frame: Rect2) -> void:
	frame = new_frame
	queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if world == null or frame.size.x <= 0.0:
		return
	var state: Dictionary = world.rescue_hud_state()
	if state.is_empty():
		return
	if state.get("downed", false):
		_draw_downed(state)
	else:
		_draw_standing(state)


func _draw_downed(state: Dictionary) -> void:
	var centre := frame.get_center()
	_text(Vector2(centre.x, centre.y - 70.0), L10n.t("쓰러졌다"), BANNER_SIZE, DOWN)
	var line := ""
	var fraction := 0.0
	var colour := WAIT
	if state.get("rescue_progress", -1.0) >= 0.0:
		line = L10n.t("구조 중…")
		fraction = float(state["rescue_progress"])
		colour = RESCUE
	elif state.get("standing_teammate", false):
		line = L10n.t("구조 대기 %d초") % ceili(float(state.get("left", 0.0)))
		fraction = float(state.get("left", 0.0)) / maxf(float(state.get("window", 1.0)), 0.001)
	else:
		line = L10n.t("팀 전원 쓰러짐 · 체크포인트로 복귀")
		fraction = 0.0
		colour = DOWN
	_text(Vector2(centre.x, centre.y - 28.0), line, LINE_SIZE, colour)
	var bar := Rect2(Vector2(centre.x - BAR.x * 0.5, centre.y - 10.0), BAR)
	_bar(bar, fraction, colour)
	if state.get("crawling", false):
		_text(Vector2(centre.x, centre.y + 32.0), L10n.t("WASD · 팀원 쪽으로 기어가기"), LINE_SIZE, WAIT)
	var distance: float = state.get("nearest_teammate", INF)
	if is_finite(distance):
		_text(Vector2(centre.x, centre.y + 61.0), L10n.t("가장 가까운 팀원 · %.0fm") % distance, TAG_SIZE, WAIT)
	if state.get("can_return", false):
		# "E - Physical" is what InputEvent.as_text() gives a physical binding;
		# the legend's own label is the bare key.
		var key := preload("res://scripts/game_options.gd").key_label("interact", "E")
		_text(Vector2(centre.x, centre.y + 91.0), L10n.t("[%s] 체크포인트로 복귀") % key, LINE_SIZE, RESCUE)


func _draw_standing(state: Dictionary) -> void:
	var camera := world.get("_camera") as Camera3D
	var downed: Array = state.get("downed_teammates", [])
	if camera != null and is_instance_valid(camera):
		for entry in downed:
			var at: Vector3 = entry["position"] + Vector3.UP * TAG_LIFT
			if entry["left"] <= 0:
				continue
			var view := camera.to_local(at)
			var screen: Vector2
			if view.z >= -camera.near:
				screen = Vector2(frame.position.x + 90.0 if view.x < 0.0 else frame.end.x - 90.0, frame.get_center().y)
			else:
				screen = camera.unproject_position(at)
			screen = screen.clamp(frame.position + Vector2(90.0, 110.0), frame.end - Vector2(90.0, 140.0))
			var seconds := ceili(float(entry["left"]) - world.TOMATINA_RESCUE_TIME)
			if seconds <= 0:
				continue
			var tag := L10n.t("P%d · %.0fm · %d초") % [entry.seat, camera.global_position.distance_to(at), seconds]
			const Art := preload("res://scripts/hud_art.gd")
			var text_width := ceilf(ThemeDB.fallback_font.get_string_size(tag,HORIZONTAL_ALIGNMENT_LEFT,-1,TAG_SIZE).x)
			var strip := Rect2(screen - Vector2((text_width + 44)*0.5,38), Vector2(text_width + 44,29))
			Art.signboard(self, strip, Art.INK)
			var tint := Art.LIME if entry.get("in_reach",false) else Art.RED
			draw_circle(strip.position + Vector2(16,14),10,tint)
			draw_line(strip.position + Vector2(10,14),strip.position + Vector2(22,14),Art.PAPER,3)
			draw_line(strip.position + Vector2(16,8),strip.position + Vector2(16,20),Art.PAPER,3)
			Art.lettering(self,tag,strip.position + Vector2(29,20),TAG_SIZE,Art.PAPER,-1,HORIZONTAL_ALIGNMENT_LEFT,0)
	var centre := frame.get_center()
	var rescue := float(state.get("rescue_progress", -1.0))
	var loot := float(state.get("loot_progress", -1.0))
	if rescue >= 0.0 or loot >= 0.0:
		var label := L10n.t("구조 중 · 가만히") if rescue >= 0.0 else L10n.t("시체 수색 중…")
		var tint := RESCUE if rescue >= 0.0 else WAIT
		if world.map_kind == world.MapKind.TOMATINA and not world.practice_range:
			var meter := ActionPrompt.draw(self, frame, ActionPrompt.LIFT, label, "", 144.0)
			_bar(Rect2(meter.position + Vector2(12, 13), Vector2(132, 8)), rescue if rescue >= 0.0 else loot, tint)
			return
		_text(Vector2(centre.x, centre.y + 70.0), label, LINE_SIZE, tint)
		var bar := Rect2(Vector2(centre.x - BAR.x * 0.5, centre.y + 84.0), BAR)
		_bar(bar, rescue if rescue >= 0.0 else loot, tint)
	elif state.get("in_reach", false):
		var key := preload("res://scripts/game_options.gd").key_label("interact", "E")
		if world.map_kind == world.MapKind.TOMATINA and not world.practice_range:
			ActionPrompt.draw(self, frame, ActionPrompt.LIFT, L10n.t("구조 · 1초간 사격·이동 금지"), key)
		else:
			_text(Vector2(centre.x, centre.y + 70.0), L10n.t("[%s] 구조 (1초, 사격·이동 금지)") % key, LINE_SIZE, RESCUE)


func _text(at: Vector2, text: String, size: int, colour: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	var origin := Vector2(at.x - width * 0.5, at.y)
	draw_string(font, origin + Vector2(2.0, 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, SHADOW)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, colour)


func _bar(rect: Rect2, fraction: float, colour: Color) -> void:
	draw_rect(rect, BACKING)
	var fill := Rect2(rect.position, Vector2(rect.size.x * clampf(fraction, 0.0, 1.0), rect.size.y))
	if fill.size.x > 0.0:
		draw_rect(fill, colour)
	draw_rect(rect, EDGE, false, 1.0)
