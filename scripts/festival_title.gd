extends Control

## Artwork and animation share the original cel's coordinate system. The menu
## is a separate, focusable layer and never follows the moving parts of the gag.
const ART := preload("res://assets/cartoon/title/sauce_snafu.png")
const FRAME := Vector2(1672, 941)
const PERIOD := 5.6
const TIP := Vector2(1246, 485)
const HIT := Vector2(1430, 196)
const TONGUE := Vector2(1391, 731)
const INK := Color("200d23")
const CREAM := Color("fff6d6")
const RED := Color("ff3325")
const DARK_RED := Color("b91428")
const GOLD := Color("ffdd18")
const AQUA := Color("68f8ff")

var time := 0.0:
	set(value):
		time = fposmod(value, PERIOD)
		queue_redraw()
var motion := 1.0:
	set(value):
		motion = value
		if motion <= 0.0:
			_look = Vector2.ZERO
			time = 0.97
var _look := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(queue_redraw)


func _has_point(point: Vector2) -> bool:
	if motion <= 0.0:
		return false
	var p := point * FRAME / size.max(Vector2.ONE)
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array([
		Vector2(837, 725), Vector2(1002, 574), Vector2(1104, 537), TIP,
		Vector2(1182, 638), Vector2(1145, 704), Vector2(924, 862)]))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if time > 1.5 or time < 0.43:
			time = 0.42
		accept_event()


func _process(delta: float) -> void:
	if motion <= 0.0:
		return
	var p := get_local_mouse_position() / size.max(Vector2.ONE)
	_look = _look.lerp((p * 2.0 - Vector2.ONE).limit_length(), 1.0 - exp(-8.0 * delta))
	time += minf(delta, 0.08) * motion


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / FRAME)
	draw_texture(ART, Vector2.ZERO)
	_reactions()
	_visor_reaction()
	_ketchup()
	_shine()
	_doctor()


func _circle(p: Vector2, radius: float, color: Color) -> void:
	if radius > 0.05:
		draw_circle(p, radius, color, true, -1, true)


func _star(p: Vector2, r: float, tint: Color, points := 4, rotation := 0.0) -> void:
	if r < 0.2:
		return
	var poly := PackedVector2Array()
	for i in points * 2:
		var length := r if i % 2 == 0 else r * (0.45 if points == 5 else 0.23)
		poly.append(p + length * Vector2.from_angle(i * PI / points - PI / 2 + rotation))
	draw_colored_polygon(poly, tint)


func _flash(at: float, duration: float) -> float:
	var u := clampf((time - at) / duration, 0.0, 1.0)
	return 4.0 * u * (1.0 - u)


func _doctor() -> void:
	# Three held jaw poses land on the beats of the reprimand.
	var talk := time - 3.02
	if talk < 0.0 or talk > 2.24:
		return
	var opening := smoothstep(0, 0.12, talk) * (1.0 - smoothstep(2.06, 2.24, talk))
	var accent := _flash(3.15, 0.18) + _flash(3.54, 0.24) + _flash(4.02, 0.32)
	if accent > 0:
		var teeth := PackedVector2Array()
		var lip := PackedVector2Array()
		for i in 21:
			var u := i * 0.05
			var top := Vector2(1290, 269).bezier_interpolate(Vector2(1353, 294), Vector2(1383, 205), Vector2(1437, 269), u)
			var edge := top + Vector2(3, 34 + 60 * accent) * sin(u * PI)
			teeth.append(top)
			lip.append(edge)
		lip.reverse()
		teeth.append_array(lip)
		draw_colored_polygon(teeth, Color("cefcff"))
		for i in [5, 9, 13, 17]:
			var root: Vector2 = lip[20 - i]
			var top: Vector2 = teeth[i]
			draw_line(root, root.lerp(top, 0.36), Color("407c99"), 3, true)
		draw_polyline(lip, INK, 5, true)
	# Speech tail points to the doctor's mouth. Leave the visor, hot dog
	# and driver's face clear even at the peak of the pop.
	var zoom := opening * (1.0 + 0.09 * _flash(3.1, 0.21) + accent * 0.035)
	if zoom < 0.02:
		return
	draw_set_transform_matrix(Transform2D(0, size / FRAME, 0, Vector2.ZERO)
		* Transform2D(-0.112, Vector2.ONE * zoom, 0.0, Vector2(1087, 193)))
	var bubble := PackedVector2Array()
	for i in 48:
		var a := i * TAU / 48
		if i == 7:
			bubble.append(Vector2(159, 131))
		else:
			bubble.append(Vector2(cos(a) * 125, sin(a) * 84) * (1.0 + 0.045 * sin(i * 2.8)))
	bubble.append(bubble[0])
	draw_colored_polygon(bubble, CREAM)
	draw_polyline(bubble, INK, 8, true)
	var face := get_theme_default_font()
	for i in 2:
		var line := tr("난 핫도그가" if i == 0 else "아닐세!!")
		var points := 34 if i == 0 else 43
		var width := face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		if width > 202.:
			points = floori(points * 202. / width)
			width = face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		var at := Vector2(-width * 0.5, -7 if i == 0 else 40)
		var tint := INK if i == 0 else Color("ba1a27")
		draw_string_outline(face, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 3, tint)
		draw_string(face, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, points, tint)


func _shine() -> void:
	# Short glints on the wordmark, gold chain, bottle and glass.
	for i in 6:
		var p: Vector2 = [Vector2(63, 114), Vector2(503, 52), Vector2(402, 327),
			Vector2(906, 337), Vector2(736, 324), Vector2(1162, 524)][i]
		var u := fposmod(time - i * 0.19 + 1.28, PERIOD)
		if u < 0.57:
			_star(p, 26 * sin(u * PI / 0.57), CREAM, 4, u * 1.7)
	var sweep := smoothstep(3.18, 3.82, time)
	var p := Vector2(1198, 233).lerp(Vector2(1476, 180), sweep)
	_star(p, 28 * sin(PI * sweep), Color.WHITE)
	# Moving mustard beads follow the line from the truck driver's bottle.
	for i in 3:
		var a := fposmod(2.5 * time + i / 3.0, 1.0)
		var pos := Vector2(918, 153).bezier_interpolate(Vector2(919, 190), Vector2(876, 201), Vector2(864, 235), a)
		_circle(pos, 6 * sin(a * PI), GOLD)
		_circle(pos - Vector2(2, 1), 2.1 * sin(a * PI), CREAM)
	var spill := fposmod(time + 0.47, 1.4)
	if spill < 0.51:
		_drop(Vector2(913 - spill * 31, 208 + 370 * spill * spill), 5.5 * sin(spill * 6), GOLD, Color("e27610"))


func _drop(p: Vector2, r: float, color := RED, shade := DARK_RED) -> void:
	if r < 0.45:
		return
	_circle(p, r + minf(3.6, r * 0.26), INK)
	_circle(p, r, shade)
	_circle(p - r * Vector2(0.07, 0.13), r * 0.85, color)
	_circle(p - r * Vector2(0.32, 0.45), r * 0.24, CREAM)


func _reactions() -> void:
	# The third teammate never changes expression, even on impact. His
	# eyelids only close after everyone else has had time to react.
	var blink := _flash(1.69, 0.32) + _flash(4.82, 0.23)
	if blink > 0.01:
		_lid(Vector2(578, 570), Vector2(644, 526), Vector2(693, 510), Vector2(744, 519),
			Vector2(613, 655), Vector2(739, 604), blink)
		_lid(Vector2(749, 517), Vector2(795, 496), Vector2(844, 490), Vector2(875, 499),
			Vector2(779, 524), Vector2(876, 639), blink)
	# The driver stops grinning with his eyes for a beat, then goes right
	# back to pouring mustard into his mouth.
	var glance := smoothstep(0.87, 1.04, time) * (1.0 - smoothstep(1.61, 1.85, time))
	if glance > 0.0:
		for i in 2:
			var start := Vector2(805 + i * 34, 186 - i * 17)
			_circle(start, 5.5, Color("fff4e2"))
			var eye := start + Vector2(1, 16) * glance
			_circle(eye, 4.2 + 2 * glance, INK)
			_circle(eye + Vector2(-1, -2), 1.7, CREAM)
	# His hungry partner follows the spray, then goes cross-eyed following
	# the falling drop. Animate the pupils separately inside the inked eyes.
	var up := smoothstep(0.42, 0.81, time)
	var follow := smoothstep(1.64, 2.31, time)
	var release := smoothstep(3.13, 3.84, time)
	var joy := _flash(2.27, 0.9)
	var sockets := [Vector2(1275, 545), Vector2(1563, 589)]
	for i in 2:
		var start: Vector2 = sockets[i]
		var target: Vector2 = [Vector2(1306, 539), Vector2(1574, 595)][i]
		var crossed: Vector2 = [Vector2(1312, 576), Vector2(1564, 637)][i]
		var pupil := start.lerp(target, up).lerp(crossed, follow).lerp(start, release)
		pupil += _look * 6.0 + Vector2(3 * sin(time * 32), 2 * cos(time * 27)) * _flash(0.77, 0.43)
		# Fill the original catchlight with a tapered glint.
		_circle(start, 15, Color("fff4df"))
		_circle(start - Vector2(7, -6), 9, Color("fff4df"))
		_circle(start + Vector2(4, -6), 8, Color("ffffff"))
		_circle(pupil, 13 + 14 * joy, INK)
		if joy > 0.04:
			_star(pupil, 23 * joy, GOLD, 5, time * 4)
		else:
			_circle(pupil + Vector2(4, -5), 4.5, Color.WHITE)
	for i in 2:
		var delay := 0.2 + i * 0.37
		var u := fposmod(time + delay, 1.4) / 1.4
		var spit := Vector2(1336 - i * 96 - 5 * sin(u * PI), 854 + i * 39 + u * u * 107)
		_drop(spit, 7 * sin(u * PI), AQUA, Color("2377be"))


func _lid(a: Vector2, b: Vector2, c: Vector2, d: Vector2, low_b: Vector2, low_c: Vector2, shut: float) -> void:
	var patch := PackedVector2Array()
	var seam := PackedVector2Array()
	for i in 25:
		var f := float(i) / 24
		var top := a.bezier_interpolate(b, c, d, f)
		var closed := a.bezier_interpolate(low_b, low_c, d, f)
		var edge := top.lerp(closed, shut)
		# Keep the eyelid behind the red nose.
		if absf(edge.x - 781) < 58:
			edge.y = minf(edge.y, 579 - 50 * sqrt(1.0 - pow((edge.x - 781) / 58, 2)))
		patch.append(top - Vector2(0, 3))
		seam.append(edge)
	var lower := seam.duplicate()
	lower.reverse()
	patch.append_array(lower)
	draw_colored_polygon(patch, Color("f79a57"))
	draw_polyline(seam, INK, 5, true)


func _visor_reaction() -> void:
	var shock := _flash(0.73, 1.16)
	if shock > 0:
		# Luminous wince on the visor, then static bars dissipate.
		for j in 2:
			var p := Vector2(1239 + j * 81, 226 - j * 15)
			var side := 1 if j == 0 else -1
			var axis := Vector2(side * 13, -side * 2) * minf(1, 3 * shock)
			draw_polyline(PackedVector2Array([p - axis - Vector2(3, 13), p + axis, p - axis + Vector2(3, 13)]),
				Color("006086"), 7 * shock, true)
		for i in 8:
			var x := 1090 + (i * 91) % 111
			var y := 82 + (i * 57) % 201
			var length := 37 + 21 * sin(time * 27 + i)
			draw_rect(Rect2(x, y, length * shock, 3 + i % 4), AQUA)
		# Hand-inked exclamation and punctuation marks, not a dialogue panel.
		var pop := minf(1, shock * 2.7)
		for j in 2:
			var point := Vector2(1103 + j * 38, 197 - 11 * j)
			var axis := Vector2(-0.36 + 0.31 * j, -1.0)
			var end := point + axis * (68 - j * 12) * pop
			for k in 2:
				var color := INK if k == 0 else GOLD
				var width := (24 - k * 11) * pop
				draw_line(point - axis * 2, end, color, width, true)
				_circle(end, width * 0.5, color)
				_circle(point - axis * 21 * pop, width * 0.48, color)
	for i in 3:
		var u := fposmod(time + i * 0.35, 1.4) / 1.4
		var p := Vector2(1525, 137) + Vector2(113, -61 + i * 32) * u
		_drop(p, 7.4 * sin(PI * u), AQUA, Color("1a86bb"))


func _ketchup() -> void:
	var charge := _flash(0.0, 0.54)
	if charge > 0:
		_drop(TIP + Vector2(4, -5), 10 * charge)
	if time < 0.4 or time > 3.25:
		return
	# The arc climbs past the perfectly plain hot dog. Trace it in travelling
	# sections so that the tail leaves the nozzle before the last bead lands.
	var head := clampf((time - 0.4) / 0.35, 0, 1)
	var tail := clampf((time - 1.01) / 0.35, 0, 1)
	if head > tail:
		var line := PackedVector2Array()
		for i in 28:
			var u := lerpf(tail, head, i / 27.0)
			var point := TIP.bezier_interpolate(Vector2(1390, 335), Vector2(1468, 346), HIT, u)
			line.append(point + Vector2(4, 2) * sin(u * PI) * sin(u * 12 - time * 25))
		draw_polyline(line, INK, 22, true)
		draw_polyline(line, DARK_RED, 15, true)
		draw_polyline(line, RED, 11, true)
		for i in range(3, 24, 10):
			draw_polyline(line.slice(i, i + 5), CREAM, 3.1, true)
		if tail > 0:
			_drop(line[0], 9)
		if head < 1:
			_drop(line[-1], 13)
	var wet := smoothstep(0.73, 0.81, time) * (1.0 - smoothstep(2.11, 2.76, time))
	if wet > 0.015:
		_splat(HIT, wet, 67)
		for i in 3:
			var p := HIT + Vector2(-43 + 31 * i, 19) * wet
			var slide := smoothstep(0.84 + 0.18 * i, 1.92, time)
			var end := p + Vector2(4, 17 + slide * (64 - 17 * i)) * wet
			draw_line(p, end, DARK_RED, 15 * wet, true)
			draw_line(p, end, RED, 9 * wet, true)
			_circle(end, 8.5 * wet, DARK_RED)
			_circle(end - Vector2(1, 1), 6.2 * wet, RED)
			_circle(end - Vector2(3, 2), 2 * wet, CREAM)
		_scatter(HIT, (time - 0.74) / 0.64, 155)
	if time > 1.74 and time < 2.29:
		var u := (time - 1.74) / 0.55
		var pos := Vector2(1391, 289).lerp(TONGUE, u * u)
		_drop(pos - Vector2(1, 23 * u), 9)
		_drop(pos, 14 + 4 * u)
	var lick := smoothstep(2.25, 2.32, time) * (1.0 - smoothstep(2.56, 2.98, time))
	if lick > 0.015:
		_splat(TONGUE, lick, 32)
	_scatter(TONGUE, (time - 2.26) / 0.56, 95)


func _splat(p: Vector2, amount: float, radius: float) -> void:
	for layer in 3:
		var tint: Color = [INK, DARK_RED, RED][layer]
		var center := p - Vector2(0, 4 if layer == 2 else 0) * amount
		var size_r := radius * amount
		var extra := (3.5 - layer * 2.6) * amount
		_circle(center, size_r * 0.74 + extra, tint)
		for i in 7:
			var axis := Vector2.from_angle(i * 0.8976 + 0.17 * sin(5 * i))
			var to := center + axis * size_r * (0.86 + 0.26 * sin(i * 7.9))
			var r := size_r * (0.155 + 0.047 * sin(4.8 * i)) + extra
			draw_line(center, to, tint, 1.88 * r, true)
			_circle(to, r, tint)
	draw_arc(p, radius * 0.48 * amount, 3.75, 4.5, 12, CREAM, 6 * amount, true)
	_circle(p + Vector2(0.12, -0.49) * radius * amount, 4 * amount, CREAM)


func _scatter(origin: Vector2, age: float, radius: float) -> void:
	if age <= 0 or age >= 1:
		return
	for i in 12:
		var v := Vector2.from_angle(i * 2.4) * radius * (0.75 + 0.38 * sin(7.6 * i))
		var p := origin + v * (0.18 + 1.24 * age) + Vector2(0, 129 * age * age - age * 43)
		_drop(p, (7 + 4 * cos(i * 4.7)) * sin(PI * age))
