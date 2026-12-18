extends RefCounted
## 지점의 좌표를 중심으로 그리는 지도 기호. 경로·대상 선택은 지도를 가진 쪽에서 결정한다.

const Art := preload("res://scripts/hud_art.gd")
const RADIUS := 9.0
enum Kind { SHELTER, POWER, BARRICADE, RESCUE, EXIT }


static func draw(c: CanvasItem, at: Vector2, kind: Kind, tint: Color) -> void:
	c.draw_circle(at, RADIUS, Art.INK, true, -1, true)
	c.draw_circle(at, RADIUS - 1.5, tint, true, -1, true)
	match kind:
		Kind.SHELTER:
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 0), at + Vector2(0, -5),
				at + Vector2(6, 0)]), Art.INK)
			c.draw_rect(Rect2(at - Vector2(4, 1), Vector2(8, 5)), Art.INK)
			c.draw_rect(Rect2(at + Vector2(-1, 1), Vector2(2, 3)), tint)
		Kind.POWER:
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(2, -6), at + Vector2(-4, 1),
				at + Vector2(0, 1), at + Vector2(-2, 6), at + Vector2(4, -1), at + Vector2(0, -1)]), Art.INK)
		Kind.BARRICADE:
			c.draw_rect(Rect2(at - Vector2(5, 3), Vector2(10, 4)), Art.INK)
			for x in [-4, 2]:
				c.draw_rect(Rect2(at + Vector2(x, 1), Vector2(2, 3)), Art.INK)
				c.draw_line(at + Vector2(x, 0), at + Vector2(x + 1, -2), tint, 1.2, true)
		Kind.RESCUE:
			c.draw_rect(Rect2(at - Vector2(5, 1.5), Vector2(10, 3)), Art.INK)
			c.draw_rect(Rect2(at - Vector2(1.5, 5), Vector2(3, 10)), Art.INK)
		Kind.EXIT:
			c.draw_line(at - Vector2(5, 0), at + Vector2(4, 0), Art.INK, 2.5)
			c.draw_polyline(PackedVector2Array([at + Vector2(0, -4), at + Vector2(4, 0),
				at + Vector2(0, 4)]), Art.INK, 2.5, true)
