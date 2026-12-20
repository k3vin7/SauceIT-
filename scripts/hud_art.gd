extends RefCounted
## The game's painted signs and die-cut stickers, in HUD coordinates: every stage
## and the office draw their HUD with these. 처음에는 토마티나용으로 그려서
## `tomatina_hud_art.gd`였다(2026-12-14 공통 부품으로 옮김).
const INK := Color("291b24")
const PAPER := Color("fff3cf")
const RED := Color("ed3921")
const SUN := Color("ffcb39")
const LIME := Color("a4df47")
const BLUE := Color("70dcfa")
const PLATE := Color("281c24ed")
## 소스별 색: 마요네즈, 머스타드, 케첩. 잔량바와 소스통 그림이 같은 색을 쓴다.
const SAUCES: Array[Color] = [Color("fff0a8"), Color("e9b824"), RED]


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


## `zoom`: 스티커 전체의 배율(1이면 지름 74).
static func portrait(c: CanvasItem, at: Vector2, character: int, hurt: bool, zoom := 1.0) -> void:
	var index := clampi(character, 0, FACE_BACKS.size() - 1)
	c.draw_set_transform(at, 0.0, Vector2.ONE * zoom)
	c.draw_circle(Vector2(0,2), 37, INK, true, -1, true)
	c.draw_circle(Vector2.ZERO, 35, RED if hurt else PAPER, true, -1, true)
	c.draw_circle(Vector2.ZERO, 32, INK, true, -1, true)
	c.draw_circle(Vector2.ZERO, 30, Color("ff7254") if hurt else FACE_BACKS[index], true, -1, true)
	# Let ponytails and tongues peek over the sticker edge.
	var src := Rect2(index * 128, 0, 128, 128)
	c.draw_texture_rect_region(FACES, Rect2(-Vector2(39, 40), Vector2(78, 78)), src)
	c.draw_set_transform(Vector2.ZERO)


## 소스통 그림. `kind`는 소스(0 마요네즈, 1 머스타드, 2 케첩)이고 소스마다 통 모양이 다르다.
## 셋 다 높이가 비슷해서(꼭지 끝 y=-29 안팎, 바닥 y=21) 같은 배율로 같은 칸에 들어간다.
static func bottle(c: CanvasItem, at: Vector2, scale_factor: float, kind := 2) -> void:
	c.draw_set_transform(at, 0.18, Vector2.ONE * scale_factor)
	match kind:
		0:
			_mayo_bottle(c)
		1:
			_mustard_bottle(c)
		_:
			_ketchup_bottle(c)
	c.draw_set_transform(Vector2.ZERO)


## 스티커처럼: 흰 테두리, 채우기, 검은 윤곽 순서로 그린다. 첫 점과 끝 점이 같은 닫힌 선을 받는다.
static func _sticker(c: CanvasItem, shape: PackedVector2Array, fill: Color, outline := 2.5) -> void:
	c.draw_colored_polygon(shape.slice(0, shape.size() - 1), fill)
	c.draw_polyline(shape, INK, outline, true)


## 케첩: 어깨가 있는 통, 노란 뚜껑 띠와 가는 꼭지, 토마토 라벨.
static func _ketchup_bottle(c: CanvasItem) -> void:
	var shape := PackedVector2Array([Vector2(-7,-13),Vector2(-12,-7),Vector2(-12,18),
		Vector2(-9,21),Vector2(9,21),Vector2(12,18),Vector2(12,-7),Vector2(7,-13),Vector2(-7,-13)])
	c.draw_polyline(shape, PAPER, 7, true)
	_sticker(c, shape, SAUCES[2])
	c.draw_line(Vector2(-8,-5),Vector2(-8,14),Color("ff9671"),2,true)
	c.draw_line(Vector2(0,-14),Vector2(0,-27),INK,7,true)
	c.draw_line(Vector2(0,-14),Vector2(0,-26),PAPER,3,true)
	c.draw_rect(Rect2(-9,-18,18,6), SUN)
	c.draw_rect(Rect2(-9,-18,18,6), INK, false, 2)
	c.draw_rect(Rect2(-10,-2,20,14),PAPER)
	c.draw_circle(Vector2(0,5),4.8,RED,true,-1,true)
	c.draw_line(Vector2(-3,0),Vector2(3,1),Color("438c33"),2,true)


## 마요네즈: 짧고 통통한 말랑한 짜는 통, 빨간 뾰족 꼭지, 파란 라벨에 달걀.
static func _mayo_bottle(c: CanvasItem) -> void:
	var shape := PackedVector2Array([Vector2(-5,-14),Vector2(-5,-11),Vector2(-9,-10),Vector2(-12,-7),
		Vector2(-13,-3),Vector2(-13,15),Vector2(-12,19),Vector2(-9,21),Vector2(9,21),Vector2(12,19),
		Vector2(13,15),Vector2(13,-3),Vector2(12,-7),Vector2(9,-10),Vector2(5,-11),Vector2(5,-14),
		Vector2(-5,-14)])
	var tip := PackedVector2Array([Vector2(-4,-18),Vector2(0,-29),Vector2(4,-18),Vector2(-4,-18)])
	c.draw_polyline(shape, PAPER, 7, true)
	c.draw_polyline(tip, PAPER, 7, true)
	_sticker(c, shape, SAUCES[0])
	c.draw_line(Vector2(-9,-3),Vector2(-9,14),Color(1,1,1,0.8),2,true)
	_sticker(c, tip, RED, 2.0)
	c.draw_rect(Rect2(-7,-19,14,6), RED)
	c.draw_rect(Rect2(-7,-19,14,6), INK, false, 2)
	c.draw_rect(Rect2(-11,0,22,14), BLUE)
	c.draw_circle(Vector2(0,7),5.5,PAPER,true,-1,true)
	c.draw_circle(Vector2(0.5,7.5),2.6,SUN,true,-1,true)


## 머스타드: 가늘고 긴 통에 길쭉한 원뿔 꼭지, 겨자씨가 박힌 흰 라벨.
static func _mustard_bottle(c: CanvasItem) -> void:
	var shape := PackedVector2Array([Vector2(-6,-12),Vector2(-9,-8),Vector2(-9,18),Vector2(-7,21),
		Vector2(7,21),Vector2(9,18),Vector2(9,-8),Vector2(6,-12),Vector2(-6,-12)])
	var cone := PackedVector2Array([Vector2(-6,-14),Vector2(-1.2,-29),Vector2(1.2,-29),Vector2(6,-14),
		Vector2(-6,-14)])
	var mustard := SAUCES[1]
	c.draw_polyline(shape, PAPER, 7, true)
	c.draw_polyline(cone, PAPER, 7, true)
	_sticker(c, shape, mustard)
	c.draw_line(Vector2(-5,-5),Vector2(-5,15),Color(1,1,1,0.6),2,true)
	_sticker(c, cone, mustard.darkened(0.12), 2.0)
	c.draw_rect(Rect2(-8,-16,16,5), mustard.darkened(0.35))
	c.draw_rect(Rect2(-8,-16,16,5), INK, false, 2)
	c.draw_rect(Rect2(-9,1,18,11), PAPER)
	for x: float in [-4.0, 0.0, 4.0]:
		c.draw_circle(Vector2(x,6.5), 1.7, Color("8a5a1c"), true, -1, true)


static func mission(card: PanelContainer) -> void:
	var r := Rect2(Vector2(0,17), card.size - Vector2(0,17))
	signboard(card, Rect2(r.position + Vector2(1,4), r.size), INK, 7)
	signboard(card, r, PAPER, 7, 3)
	signboard(card, Rect2(-3,-2,174,29), RED, 8, 3)
	var title := card.tr("라 토마티나")
	var px := mini(18, floori(18.0 * 126.0 / maxf(1, ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x)))
	lettering(card, title, Vector2(13,20), px, Color("9b2617"), -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	lettering(card, title, Vector2(13,18), px, PAPER, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	lettering(card, title, Vector2(14,18), px, PAPER, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	for i in 3:
		signboard(card, Rect2(145 + 7*i,4,6,15), SUN, 4, 0)
