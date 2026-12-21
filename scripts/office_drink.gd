extends RefCounted
const L10n := preload("res://scripts/i18n/language.gd")
## One slot stores the product and the remaining sips. The office pose already
## sends the selected slot's code to mirrors and other players.
const FIRST := 700
const SIPS := 3
const PRICE := 1
const NAMES := ["바나나우유", "흰우유", "딸기우유", "야쿠르트"]
const MODELS := ["Office_BananaMilk", "Office_PlainMilk", "Office_StrawberryMilk", "Office_Yakult"]
const COLORS := [Color("ffd84f"), Color("f9feff"), Color("ff7aa8"), Color("ffb97c")]
const CAPS := [Color("168143"), Color("2180d5"), Color("d62852"), Color("ee3825")]
const SIP_TIME := 0.52
const RAISE_TIME := 0.28
enum Action { BUY, SIP, THROW }


static func code(flavor: int, remaining := SIPS) -> int:
	return FIRST + flavor * SIPS + remaining - 1


static func is_drink(value: int) -> bool:
	return value >= FIRST and value < FIRST + NAMES.size() * SIPS


static func flavor(value: int) -> int:
	@warning_ignore("integer_division")
	return (value - FIRST) / SIPS


static func sips(value: int) -> int:
	return 1 + (value - FIRST) % SIPS


static func controls(value: int) -> String:
	return L10n.t("%s · 남은 모금 %d/3 · 우클릭 마시기 · 좌클릭 던지기") % [
		L10n.t(NAMES[flavor(value)]), sips(value)]


static func model(index: int, remaining := SIPS) -> Node3D:
	# Lazy loading keeps the cabinet and milk props out of the festival scenes.
	var path := "res://assets/props/%s/%s.glb" % [MODELS[index], MODELS[index]]
	var pivot := Node3D.new()
	var bottle := (load(path) as PackedScene).instantiate() as Node3D
	pivot.add_child(bottle)
	var shell := bottle.get_child(0) as MeshInstance3D
	bottle.position.y = -shell.get_aabb().get_center().y
	var finish := ShaderMaterial.new()
	finish.shader = load("res://assets/props/Office_Vending/bottle.gdshader")
	finish.set_shader_parameter("rim", .3985 if index == 3 else .4185)
	shell.material_override = finish
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.name = MODELS[index]
	pivot.set_meta(&"drink", index)
	set_remaining(pivot, remaining)
	return pivot


static func set_remaining(pivot: Node3D, remaining: int) -> void:
	if pivot.get_meta(&"sips", -1) == remaining:
		return
	pivot.set_meta(&"sips", remaining)
	var shell := pivot.get_child(0).get_child(0) as MeshInstance3D
	(shell.material_override as ShaderMaterial).set_shader_parameter("sips", remaining)


static func draw_icon(canvas: Control, at: Vector2, value: int) -> void:
	var i := flavor(value)
	var ink := Color("192833")
	var outline := PackedVector2Array([Vector2(-7,-13),Vector2(-12,0),Vector2(-9,12),
		Vector2(9,12),Vector2(12,0),Vector2(7,-13)])
	if i == 3:
		outline = PackedVector2Array([Vector2(-5,-13),Vector2(-8,-9),Vector2(-5,-4),
			Vector2(-8,0),Vector2(-8,12),Vector2(8,12),Vector2(8,0),Vector2(5,-4),
			Vector2(8,-9),Vector2(5,-13)])
	for j in outline.size():
		outline[j] += at
	canvas.draw_colored_polygon(outline, COLORS[i])
	outline.append(outline[0])
	canvas.draw_polyline(outline, ink, 1.6, true)
	canvas.draw_rect(Rect2(at + Vector2(-7,-16),Vector2(14,4)), CAPS[i])
	canvas.draw_rect(Rect2(at + Vector2(-8,0),Vector2(16,5)), CAPS[i])
	canvas.draw_circle(at + Vector2(0,2),3.2,Color.WHITE,true,-1,true)
	for j in SIPS:
		var tick := Rect2(at + Vector2(14,6-j*9), Vector2(6,6))
		canvas.draw_rect(tick.grow(1), ink)
		canvas.draw_rect(tick, COLORS[i] if j < sips(value) else Color("506069"))
