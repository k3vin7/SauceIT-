extends RefCounted
## La Tomatina's painted signs and die-cut stickers, in HUD coordinates.
const INK := Color("291b24")
const PAPER := Color("fff3cf")
const RED := Color("ed3921")
const SUN := Color("ffcb39")
const LIME := Color("a4df47")
const BLUE := Color("70dcfa")
const PLATE := Color("281c24ed")


static func signboard(c: CanvasItem, r: Rect2, fill: Color, tilt := 4.0, stroke := 2.0) -> void:
	var p := r.position
	var q := r.end
	var shape := PackedVector2Array([p + Vector2(tilt, 0), Vector2(q.x, p.y),
		q - Vector2(tilt, 0), Vector2(p.x, q.y), p + Vector2(tilt, 0)])
	c.draw_colored_polygon(shape.slice(0, 4), fill)
	if stroke > 0:
		c.draw_polyline(shape, INK, stroke, true)


static func lettering(c: CanvasItem, text: String, at: Vector2, px: int, color: Color,
		width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, stroke := 7) -> void:
	var font := ThemeDB.fallback_font
	if stroke > 0:
		c.draw_string_outline(font, at, text, align, width, px, stroke, INK)
	c.draw_string(font, at, text, align, width, px, color)


static func meter(c: CanvasItem, rect: Rect2, value: float, tint: Color, ticks: Array) -> void:
	signboard(c, rect.grow(3), INK, 5, 2)
	signboard(c, rect, Color("5c4040"), 5, 0)
	var filled := rect
	filled.size.x = 5 + (rect.size.x - 5) * clampf(value, 0, 1)
	if filled.size.x > 5.1:
		signboard(c, filled, tint, 5, 0)
		c.draw_line(filled.position + Vector2(5, 2), filled.position + Vector2(filled.size.x, 2), Color(1,1,1,0.38), 2)
	for f: float in ticks:
		var start := rect.position + Vector2(5 + f * (rect.size.x - 5), 0)
		c.draw_line(start, start + Vector2(-5, rect.size.y), INK, 2, true)


# Baked by tools/bake_hud_faces.gd in PLAYER_CHARACTERS order.
const FACES := preload("res://assets/players/SquadRig/hud_faces.res")
const FACE_BACKS := [Color("ffb442"), Color("67d5dc"), Color("b8de68"), Color("8fc6ff")]


static func portrait(c: CanvasItem, at: Vector2, character: int, hurt: bool) -> void:
	var index := clampi(character, 0, FACE_BACKS.size() - 1)
	c.draw_circle(at + Vector2(0,2), 37, INK, true, -1, true)
	c.draw_circle(at, 35, RED if hurt else PAPER, true, -1, true)
	c.draw_circle(at, 32, INK, true, -1, true)
	c.draw_circle(at, 30, Color("ff7254") if hurt else FACE_BACKS[index], true, -1, true)
	# Let ponytails and tongues peek over the sticker edge.
	var src := Rect2(index * 128, 0, 128, 128)
	c.draw_texture_rect_region(FACES, Rect2(at - Vector2(39, 40), Vector2(78, 78)), src)


static func bottle(c: CanvasItem, at: Vector2, scale_factor: float) -> void:
	c.draw_set_transform(at, 0.18, Vector2.ONE * scale_factor)
	var shape := PackedVector2Array([Vector2(-7,-13),Vector2(-12,-7),Vector2(-12,18),
		Vector2(-9,21),Vector2(9,21),Vector2(12,18),Vector2(12,-7),Vector2(7,-13),Vector2(-7,-13)])
	c.draw_polyline(shape, PAPER, 7, true)
	c.draw_colored_polygon(shape.slice(0,8), RED)
	c.draw_polyline(shape, INK, 2.5, true)
	c.draw_line(Vector2(-8,-5),Vector2(-8,14),Color("ff9671"),2,true)
	c.draw_line(Vector2(0,-14),Vector2(0,-27),INK,7,true)
	c.draw_line(Vector2(0,-14),Vector2(0,-26),PAPER,3,true)
	c.draw_rect(Rect2(-9,-18,18,6), SUN)
	c.draw_rect(Rect2(-9,-18,18,6), INK, false, 2)
	c.draw_rect(Rect2(-10,-2,20,14),PAPER)
	c.draw_circle(Vector2(0,5),4.8,RED,true,-1,true)
	c.draw_line(Vector2(-3,0),Vector2(3,1),Color("438c33"),2,true)
	c.draw_set_transform(Vector2.ZERO)


static func mission(card: PanelContainer) -> void:
	var r := Rect2(Vector2(0,17), card.size - Vector2(0,17))
	signboard(card, Rect2(r.position + Vector2(1,4), r.size), INK, 7)
	signboard(card, r, PAPER, 7, 3)
	signboard(card, Rect2(-3,-2,174,29), RED, 8, 3)
	lettering(card, "LA TOMATINA", Vector2(13,20), 18, Color("9b2617"), -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	lettering(card, "LA TOMATINA", Vector2(13,18), 18, PAPER, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	lettering(card, "LA TOMATINA", Vector2(14,18), 18, PAPER, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	for i in 3:
		signboard(card, Rect2(145 + 7*i,4,6,15), SUN, 4, 0)
