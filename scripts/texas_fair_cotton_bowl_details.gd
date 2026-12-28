@tool
extends "res://scripts/texas_fair_details.gd"

## Ground positions and headings on the spectator walk and outside the bowl.
@export var fan_shops := PackedVector3Array()
@export var cookouts := PackedVector3Array()
@export var goals := PackedVector3Array()
@export var bleachers := PackedVector3Array()
@export var arches := PackedVector3Array()
@export var shelters := PackedVector3Array()
@export var rails := PackedVector3Array()

const HOME := Color("a1373b")
const AWAY := Color("327680")
const GOLD := Color("edac37")
const CREAM := Color("ffeac3")
const STEEL := Color("414851")
const SILVER := Color("a8b0ad")
const PLANK := Color("b57847")
const LEATHER := Color("964827")


func _build() -> void:
	_metal_colors.assign([STEEL, SILVER, STEEL.darkened(.45)])
	for i in fan_shops.size():
		_shop(pose(fan_shops[i]), HOME if i % 2 == 0 else AWAY, i)
	for i in cookouts.size():
		_smoker(pose(cookouts[i]), AWAY if i % 2 == 0 else HOME)
	for i in goals.size():
		_goal(pose(goals[i]), HOME if i % 2 == 0 else AWAY)
	for i in bleachers.size():
		_seats(pose(bleachers[i]), AWAY if i % 2 == 0 else HOME, i)
	for i in arches.size():
		# Keep the name on the facade visible below the last strand.
		_bunting(pose(arches[i]), 1.65 if i == arches.size() - 1 else 0.0)
	for i in shelters.size():
		_parasol(pose(shelters[i]), HOME if i % 2 == 0 else AWAY)
	for i in rails.size():
		_queue_rail(pose(rails[i]), AWAY if i % 2 == 0 else HOME)


func _shop(f: Transform3D, color: Color, variant: int) -> void:
	var trim := color.darkened(.34)
	box(f, Vector3(0, 1.72, -.76), Vector3(5.42, 3.44, 1.38), trim, true)
	box(f, Vector3(0, .58, .5), Vector3(5.46, 1.16, 1.16), color, true)
	box(f, Vector3(0, 1.22, .5), Vector3(5.66, .12, 1.32), PLANK)
	box(f, Vector3(0, .33, 1.09), Vector3(5.46, .15, .04), GOLD)
	for side: float in [-1.0, 1.0]:
		box(f, Vector3(2.61 * side, 2.36, .90), Vector3(.16, 2.38, .16), CREAM)
	# Canvas panels share a ridge, with the short valance over the counter.
	for i in 9:
		var cloth := color if i % 2 == 0 else CREAM
		var x := (i - 4) * .65
		for side: float in [-1.0, 1.0]:
			box(f, Vector3(x, 3.59, .79 * side), Vector3(.652, .14, 1.69),
				cloth, false, Vector3(.33 * side, 0, 0))
		box(f, Vector3(x, 3.19, 1.55), Vector3(.65, .32, .11), cloth)
	block(f, Vector3(0, 3.45, 0), Vector3(5.85, .28, 3.16))
	# Jerseys pinned to the dark back wall. Stripes on the sleeves and waist
	# use the same two team colours as the seats and pitch-side pennants.
	for j in 4:
		var x := (j - 1.5) * 1.22
		var cloth := CREAM if (j + variant) % 3 == 1 else color
		var stripe := color if cloth == CREAM else GOLD
		box(f, Vector3(x, 2.19, .01), Vector3(.69, 1.04, .16), cloth)
		box(f, Vector3(x, 2.65, .10), Vector3(.29, .13, .04), trim)
		box(f, Vector3(x, 1.81, .10), Vector3(.70, .08, .04), stripe)
		for side: float in [-1.0, 1.0]:
			box(f, Vector3(x + .41 * side, 2.48, .01), Vector3(.28, .39, .16),
				cloth, false, Vector3(0, 0, side * .36))
			box(f, Vector3(x + .10 * side, 2.21, .10), Vector3(.08, .36, .04), stripe)
		for k in 2 + (j + variant) % 3:
			box(f, Vector3(x, 1.33 + k * .10, .64), Vector3(.69, .1, .52),
				[CREAM, color, GOLD][(j + k) % 3])
	box(f, Vector3(0, .79, 1.13), Vector3(3.2, .48, .09), trim)
	label(f, Vector3(0, .79, 1.19), "팀 기념품점", Vector2(2.96, .38), CREAM)


func _smoker(f: Transform3D, color: Color) -> void:
	food_counter(f, Vector3(-1.03, 1.14, 1.27), 1.87)
	# A barrel smoker on a towable steel frame, with a serving shelf and ice chest.
	var sideways := Vector3(0, 0, -PI * .5)
	box(f, Vector3(-.96, .71, -.12), Vector3(4.36, .24, 1.74), STEEL)
	block(f, Vector3(-1.04, 1.06, -.12), Vector3(3.92, 2.12, 1.88))
	for x: float in [-2.32, .23]:
		for side: float in [-1.0, 1.0]:
			cylinder(f, Vector3(x, .42, -.12 + side * .87), .42, .24,
				STEEL.darkened(.45), Vector3(PI * .5, 0, 0))
			cylinder(f, Vector3(x, .42, -.12 + side * 1.0), .22, .05,
				SILVER, Vector3(PI * .5, 0, 0))
	cylinder(f, Vector3(-1.05, 1.52, -.23), .72, 3.88, STEEL, sideways)
	for x: float in [-2.73, -1.05, .63]:
		cylinder(f, Vector3(x, 1.52, -.23), .742, .10, SILVER, sideways)
	for x: float in [-1.91, -.19]:
		box(f, Vector3(x, 1.60, .54), Vector3(.74, .09, .19), PLANK)
	cylinder(f, Vector3(-2.7, 2.68, -.39), .18, 1.8, STEEL)
	cylinder(f, Vector3(-2.7, 3.6, -.39), .31, .19, STEEL, Vector3.ZERO, .10)
	for x: float in [-2.65, .56]:
		beam(f, Vector3(x, .75, .55), Vector3(x, 1.04, 1.12), .085, STEEL)
	box(f, Vector3(-1.03, 1.08, .94), Vector3(4.15, .11, .65), PLANK)
	for j in 4:
		var x := .59 - j * .25
		cylinder(f, Vector3(x, 1.33, .99), .098, .39, HOME if j % 2 == 0 else GOLD)
		cylinder(f, Vector3(x, 1.60, .99), .063, .15, CREAM, Vector3.ZERO, .017)
	box(f, Vector3(2.31, .55, .1), Vector3(1.95, 1.10, 1.39), color, true)
	box(f, Vector3(2.31, 1.17, .1), Vector3(2.03, .16, 1.47), CREAM)
	box(f, Vector3(2.31, .99, .83), Vector3(.68, .13, .1), SILVER)
	for j in 3:
		cylinder(f, Vector3(2 + .31 * j, 1.43, .18), .103, .36, color, Vector3.ZERO, .135)
		cylinder(f, Vector3(2 + .31 * j, 1.62, .18), .145, .03, CREAM)
	for x: float in [-2.57, .53]:
		box(f, Vector3(x, 2.08, -.93), Vector3(.1, 2.64, .10), STEEL)
	box(f, Vector3(-1.02, 3.04, -.84), Vector3(3.43, .76, .13), color)
	label(f, Vector3(-1.02, 3.04, -.76), "장작 바비큐", Vector2(3.1, .53), CREAM)


func _goal(f: Transform3D, color: Color) -> void:
	# A souvenir football supported by a goalpost and broad painted plinth.
	box(f, Vector3(0, .38, 0), Vector3(3.8, .76, 1.67), color, true)
	box(f, Vector3(0, .8, 0), Vector3(3.96, .12, 1.78), CREAM)
	box(f, Vector3(0, 1.39, 0), Vector3(.32, 1.12, .32), GOLD, true)
	box(f, Vector3(0, 1.94, 0), Vector3(4.34, .24, .24), GOLD)
	for side: float in [-1.0, 1.0]:
		var x := 2.05 * side
		box(f, Vector3(x, 3.92, 0), Vector3(.24, 4.02, .24), GOLD)
		box(f, Vector3(x, 5.68, 0), Vector3(.27, .56, .27), color)
		pennant(f, Vector3(x, 5.88, 0), Vector3(x - side * 1.42, 5.88, 0), .93, color)
		beam(f, Vector3(x, 5.9, 0), Vector3(x - side * 1.47, 5.9, 0), .06, SILVER)
		var rot := Vector3(0, 0, -side * PI * .5)
		cylinder(f, Vector3(.43 * side, 2.89, 0), .86, .86, LEATHER, rot, .68)
		cylinder(f, Vector3(.96 * side, 2.89, 0), .68, .2, CREAM, rot, .55)
		cylinder(f, Vector3(1.35 * side, 2.89, 0), .55, .58, LEATHER, rot, .04)
	block(f, Vector3(0, 2.89, 0), Vector3(2.58, 1.52, 1.4))
	beam(f, Vector3(-.5, 3.16, .70), Vector3(.5, 3.16, .70), .07, CREAM)
	for j in 5:
		var x := (j - 2) * .19
		box(f, Vector3(x, 3.16, .82 - absf(x) * .21), Vector3(.07, .29, .10), CREAM)


func _seats(f: Transform3D, color: Color, variant: int) -> void:
	# A run of portable bleachers. Draped scarves fold over the top rail.
	block(f, Vector3(0, .65, -.14), Vector3(4.9, 1.30, 1.12))
	for x: float in [-1.94, 0, 1.94]:
		box(f, Vector3(x, .09, 0), Vector3(.22, .18, 1.75), STEEL)
		box(f, Vector3(x, .42, 0), Vector3(.18, .74, .22), STEEL)
		box(f, Vector3(x, 1.07, -.53), Vector3(.14, 1.58, .16), STEEL)
		beam(f, Vector3(x, .16, -.58), Vector3(x, .74, .43), .14, STEEL)
	for i in 5:
		var x := float(i - 2)
		var tint := color if (i + variant) % 4 else CREAM
		box(f, Vector3(x, .80, 0), Vector3(.96, .15, 1.03), tint)
		box(f, Vector3(x, 1.26, -.47), Vector3(.96, .95, .14), tint)
	box(f, Vector3(0, 1.81, -.47), Vector3(5.08, .15, .24), SILVER)
	var scarf := float(variant % 3 - 1)
	box(f, Vector3(scarf, 1.91, -.47), Vector3(.54, .07, .37), GOLD)
	box(f, Vector3(scarf, 1.47, -.30), Vector3(.54, .90, .08), GOLD)
	for y: float in [1.14, 1.25]:
		box(f, Vector3(scarf, y, -.25), Vector3(.54, .06, .04), color)


func _parasol(f: Transform3D, color: Color) -> void:
	# A folding drinks table with an ice chest under the striped shade.
	for x: float in [-1.35, .25]:
		for side: float in [-1, 1]:
			beam(f, Vector3(x, .04, side * .47), Vector3(x, 1.08, -side * .47), .11, STEEL)
		box(f, Vector3(x, .05, 0), Vector3(.17, .10, 1.16), STEEL)
	box(f, Vector3(-.55, 1.13, 0), Vector3(2.24, .14, 1.17), PLANK)
	box(f, Vector3(-.55, .91, .55), Vector3(2.22, .32, .06), color)
	box(f, Vector3(1.22, .46, 0), Vector3(1.19, .92, 1.02), color)
	box(f, Vector3(1.22, .98, 0), Vector3(1.26, .13, 1.10), CREAM)
	box(f, Vector3(1.22, .8, .53), Vector3(.47, .12, .09), SILVER)
	block(f, Vector3(.06, .56, 0), Vector3(3.47, 1.12, 1.1))
	for i in 3:
		var at := Vector3(-1.37 + .33 * i, 1.2, .20)
		cylinder(f, at + Vector3.UP * .22, .116, .44, GOLD if i == 1 else color,
			Vector3.ZERO, .15)
		cylinder(f, at + Vector3.UP * .45, .16, .04, CREAM)
		cylinder(f, at + Vector3.UP * .56, .023, .19, HOME)
	cylinder(f, Vector3(0, .09, 0), .37, .18, STEEL)
	cylinder(f, Vector3(0, 1.84, 0), .073, 3.62, STEEL)
	cylinder(f, Vector3(0, 2.93, 0), 1.93, .19, color)
	cylinder(f, Vector3(0, 3.1, 0), 1.93, .16, CREAM, Vector3.ZERO, 1.46)
	cylinder(f, Vector3(0, 3.41, 0), 1.46, .47, color, Vector3.ZERO, .13)
	cylinder(f, Vector3(0, 3.69, 0), .14, .16, GOLD, Vector3.ZERO, .08)
	block(f, Vector3(0, 2.04, 0), Vector3(.15, 1.84, .15))
	block(f, Vector3(0, 3.12, 0), Vector3(3.03, .44, 3.03))


func _queue_rail(f: Transform3D, color: Color) -> void:
	for x: float in [-2.4, 0, 2.4]:
		box(f, Vector3(x, .12, 0), Vector3(.62, .24, .89), STEEL)
		cylinder(f, Vector3(x, .82, 0), .095, 1.25, color)
		cylinder(f, Vector3(x, 1.49, 0), .13, .15, GOLD)
	box(f, Vector3(0, .43, 0), Vector3(4.8, .15, .14), color)
	box(f, Vector3(0, 1.32, 0), Vector3(4.8, .11, .14), SILVER)
	for i in 6:
		var x := (i - 3) * .80
		pennant(f, Vector3(x + .08, 1.31, 0), Vector3(x + .72, 1.31, 0), .68,
			color if i % 2 == 0 else GOLD)
	block(f, Vector3(0, .71, 0), Vector3(4.99, 1.42, .31))


func _bunting(f: Transform3D, lift: float) -> void:
	# Follow the sagging cable with short, double-sided cloth pennants.
	for x: float in [-10, 10]:
		box(f, Vector3(x, .38, 0), Vector3(1.58, .76, 1.58), HOME, true)
		box(f, Vector3(x, 4.48 + lift * .5, 0), Vector3(.25, 7.56 + lift, .25), STEEL, true)
		cylinder(f, Vector3(x, 8.36 + lift, 0), .32, .29, GOLD, Vector3.ZERO, .12)
	var start := Vector3(-10, 7.97 + lift, 0)
	for i in 16:
		var t := float(i + 1) / 16.0
		var end := Vector3(20.0 * t - 10.0, 7.97 + lift - 4.4 * t * (1.0 - t), 0)
		beam(f, start, end, .049, STEEL)
		pennant(f, start.lerp(end, .055), start.lerp(end, .945),
			1.08 if i % 2 == 0 else .88, [HOME, GOLD, AWAY, CREAM][i % 4])
		start = end
