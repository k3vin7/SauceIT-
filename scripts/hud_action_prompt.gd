extends RefCounted
## 한 줄 동작 안내. 대상 선택과 가시성은 호출자가 정하고, 이 부품은 HUD 안에만 그린다.

const Art := preload("res://scripts/hud_art.gd")
const NOTICE_LIFT := 135.0
const LIFT := NOTICE_LIFT + 8.0
const HEIGHT := 34.0
const FONT_SIZE := 16
const KEY_SIZE := 14


static func bounds(frame: Rect2, bottom: float, width: float) -> Rect2:
	width = minf(width, frame.size.x - 24.0)
	return Rect2(roundf(frame.get_center().x - width * 0.5), frame.end.y - bottom - HEIGHT, width, HEIGHT)


## 키가 없으면 메시지만 표시한다. 오른쪽에 별도 게이지가 필요하면 그 자리를 돌려준다.
static func draw(c: CanvasItem, frame: Rect2, bottom: float, message: String, key := "", extra := 0.0) -> Rect2:
	var font := ThemeDB.fallback_font
	var key_width := 0.0
	if not key.is_empty():
		key_width = maxf(24.0, ceilf(font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_SIZE).x) + 12.0)
	var lead := key_width + 8.0 if key_width > 0.0 else 0.0
	var text_width := ceilf(font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var panel := bounds(frame, bottom, 22.0 + lead + text_width + extra)
	Art.signboard(c, panel, Art.PLATE, 4.0)
	if key_width > 0.0:
		var cap := Rect2(panel.position + Vector2(9, 6), Vector2(key_width, 22))
		Art.signboard(c, cap, Art.PAPER, 2.0, 0.0)
		Art.lettering(c, key, cap.position + Vector2(0, 16), KEY_SIZE, Art.INK, key_width, HORIZONTAL_ALIGNMENT_CENTER, 0)
	var available := panel.size.x - 22.0 - lead - extra
	Art.lettering(c, message, panel.position + Vector2(11 + lead, 23), FONT_SIZE, Art.PAPER,
		available, HORIZONTAL_ALIGNMENT_LEFT, 0)
	return Rect2(panel.end.x - 11.0 - extra, panel.position.y, extra, HEIGHT)
