@tool
extends "res://scripts/texas_fair_details.gd"
## Poses are in the north yard's world XZ plane. Its barns, pen aisles and
## two mission lanes remain independent of the scenery batches.
@export var grain_banks: PackedVector3Array
@export var wind_pumps: PackedVector3Array
@export var show_pens: PackedVector3Array
@export var feed_sheds: PackedVector3Array
@export var tractors: PackedVector3Array
@export var hay_wagons: PackedVector3Array
@export var hay_stacks: PackedVector3Array

const RED := Color("a5462e")
const BLUE := Color("306261")
const PINE := Color("a07148")
const POST := Color("674a36")
const STEEL := Color("737e79")
const IRON := Color("343b3c")
const CREAM := Color("f1ddad")
const STRAW := Color("d9a444")
const PAINT := [RED, BLUE, Color("cf812d"), Color("426379")]
const AXLE := Vector3(0, 0, PI * .5)
const FRONT := Vector3(PI * .5, 0, 0)


func _build() -> void:
	_metal_colors.assign([IRON, STEEL])
	for item in grain_banks:
		_grain(pose(item))
	for item in wind_pumps:
		_pump(pose(item))
	for i in show_pens.size():
		_pen(pose(show_pens[i]), PAINT[i % 4])
	for i in feed_sheds.size():
		_shed(pose(feed_sheds[i]), PAINT[i % 4])
	for i in tractors.size():
		_tractor(pose(tractors[i]), PAINT[i % 4])
	for i in hay_wagons.size():
		_wagon(pose(hay_wagons[i]), PAINT[i % 4])
	for i in hay_stacks.size():
		_stack(pose(hay_stacks[i]), 2 + i % 2)


func _grain(f: Transform3D) -> void:
	for side: float in [-1, 1]:
		var h := 9.0 + side
		var tank := f.translated_local(Vector3(side * 3.0, 0, 0))
		cylinder(tank, Vector3(0, .16, 0), 2.63, .32, POST)
		cylinder(tank, Vector3(0, h * .5, 0), 2.4, h, Color("aaa996"))
		block(tank, Vector3(0, h * .5, 0), Vector3(4.12, h, 4.12))
		for level in 6:
			cylinder(tank, Vector3(0, lerpf(.5, h - .2, level / 5.0), 0), 2.46, .16, STEEL)
		cylinder(tank, Vector3(0, h + .94, 0), 2.68, 1.88, RED, Vector3.ZERO, .36)
		cylinder(tank, Vector3(0, h + 1.98, 0), .4, .22, IRON)
		for rail: float in [-.4, .4]:
			box(tank, Vector3(rail, h * .5, -2.47), Vector3(.09, h, .12), IRON)
		for rung in floori(h / .56):
			box(tank, Vector3(0, .5 + rung * .56, -2.48), Vector3(.8, .085, .11), IRON)
		beam(tank, Vector3(0, 4.83, 2.26), Vector3(-side * .5, 4.83, 2.56), .18, POST)
	box(f, Vector3(0, 4.83, 2.58), Vector3(5.6, 1.16, .16), BLUE)
	label(f, Vector3(0, 4.83, 2.68), "텍사스   •   곡물", Vector2(5.25, .92))


func _pump(f: Transform3D) -> void:
	var mast := f.translated_local(Vector3(-2.4, 0, 0))
	for x: float in [-1, 1]:
		for z: float in [-1, 1]:
			var foot := Vector3(1.45 * x, 0, 1.45 * z)
			beam(mast, foot, Vector3(.32 * x, 8.4, .32 * z), .2, POST)
			beam(mast, foot, Vector3(-.9 * x, 4.05, .9 * z), .1, PINE)
			beam(mast, Vector3(.9 * x, 4.05, .9 * z), Vector3(-.32 * x, 8.4, .32 * z), .1, PINE)
	box(mast, Vector3(0, 4.08, 0), Vector3(2.16, .18, 2.16), POST)
	box(mast, Vector3(0, 8.38, 0), Vector3(1.28, .43, 1.22), STEEL)
	block(mast, Vector3(0, 2.04, 0), Vector3(2.9, 4.08, 2.9))
	cylinder(mast, Vector3(0, 8.5, .67), .22, 2.1, IRON, FRONT)
	for i in 12:
		var angle := i * TAU / 12.0
		var spoke := Vector3(cos(angle), sin(angle), 0)
		var hub := Vector3(0, 8.5, 1.56)
		beam(mast, hub, hub + spoke * 1.54, .09, STEEL)
		box(mast, hub + spoke * 2.06, Vector3(1.36, .65, .1), CREAM if i % 3 else RED, false, Vector3(.23, 0, angle))
	cylinder(mast, Vector3(0, 8.5, 1.68), .39, .38, RED, FRONT)
	var tank := f.translated_local(Vector3(2.18, 0, 0))
	cylinder(tank, Vector3(0, .82, 0), 2.08, 1.64, STEEL)
	cylinder(tank, Vector3(0, 1.65, 0), 2.17, .14, IRON)
	cylinder(tank, Vector3(0, 1.725, 0), 1.98, .035, Color("468a93"))
	block(tank, Vector3(0, .86, 0), Vector3(3.62, 1.72, 3.62))
	cylinder(mast, Vector3(0, 4.2, 0), .14, 8.4, STEEL)
	beam(f, Vector3(-2.4, 2.9, 0), Vector3(1.15, 2.9, 0), .23, STEEL)
	beam(f, Vector3(1.15, 2.9, 0), Vector3(1.15, 2.35, 0), .23, STEEL)


func _bunting(f: Transform3D, x: float, y: float, z: float, color: Color) -> void:
	beam(f, Vector3(-x, y, z), Vector3(x, y, z), .055, IRON)
	for i in 11:
		pennant(f, Vector3(lerpf(-x, x, (i + .08) / 11), y, z),
			Vector3(lerpf(-x, x, (i + .92) / 11), y, z), .73, color if i % 2 else CREAM)


func _trough(f: Transform3D) -> void:
	box(f, Vector3(0, .68, 0), Vector3(4.3, 1.36, 1.6), POST, true)
	box(f, Vector3(0, 1.37, 0), Vector3(3.98, .05, 1.32), Color("4a8492"))
	for x: float in [-1.65, 1.65]:
		box(f, Vector3(x, .7, 0), Vector3(.24, 1.40, 1.72), PINE)


func _pen(f: Transform3D, color: Color) -> void:
	for side: float in [-1, 1]:
		for z: float in [-5, 0, 5]:
			box(f, Vector3(7 * side, 1.31, z), Vector3(.32, 2.62, .32), POST)
		for y: float in [.68, 1.4, 2.12]:
			box(f, Vector3(7 * side, y, 0), Vector3(.19, .24, 10), PINE)
		block(f, Vector3(7 * side, 1.2, 0), Vector3(.32, 2.4, 10))
		box(f, Vector3(2.45 * side, 1.24, -5), Vector3(.28, 2.48, .28), POST)
		box(f, Vector3(7 * side, 3.42, -5), Vector3(.21, 1.78, .21), POST)
	for y: float in [.68, 1.4, 2.12]:
		box(f, Vector3(0, y, -5), Vector3(14, .24, .19), PINE)
	block(f, Vector3(0, 1.2, -5), Vector3(14, 2.4, .28))
	box(f, Vector3(0, 1.79, -4.78), Vector3(5.9, 1.11, .2), color)
	label(f, Vector3(0, 1.79, -4.66), "가축 박람회", Vector2(5.55, .86))
	_bunting(f, 7, 4.14, -5, color)
	_trough(f.translated_local(Vector3(3.3, 0, -2.5)))
	_stack(f.translated_local(Vector3(-3.6, 0, -2.5)), 2)


func _shed(f: Transform3D, color: Color) -> void:
	for side: float in [-1, 1]:
		for z: float in [-2.4, 2.4]:
			box(f, Vector3(5 * side, 2.22, z), Vector3(.3, 4.44, .3), POST, true)
			beam(f, Vector3(5 * side, 3.12, z), Vector3(3.75 * side, 4.4, z), .19, PINE)
		box(f, Vector3(0, 4.36, side * 2.4), Vector3(10.65, .27, .31), POST)
		for i in 9:
			box(f, Vector3((i - 4) * 1.27, 4.83, 1.43 * side), Vector3(1.275, .17, 3.04),
				color if i % 2 else color.lightened(.09), false, Vector3(.27 * side, 0, 0))
	block(f, Vector3(0, 4.7, 0), Vector3(11.43, .61, 5.8))
	_bunting(f, 5, 4.18, 2.43, color)
	_trough(f.translated_local(Vector3(2.45, 0, -.83)))
	_stack(f.translated_local(Vector3(-2.46, 0, -.83)), 2)


func _bale(f: Transform3D, at: Vector3, tint: Color) -> void:
	box(f, at, Vector3(2.1, 1.35, 1.6), tint)
	for x: float in [-.62, .62]:
		box(f, at + Vector3.RIGHT * x, Vector3(.1, 1.365, 1.62), POST)


func _stack(f: Transform3D, count: int) -> void:
	for row in 2:
		var width := count - row
		for i in width:
			var at := Vector3((i - (width - 1) * .5) * 2.16, .675 + row * 1.35, 0)
			_bale(f, at, STRAW.lightened(.18 * ((i + row) % 2)))
		block(f, Vector3(0, .675 + row * 1.35, 0), Vector3(2.16 * width - .06, 1.35, 1.62))


func _wheels(f: Transform3D, radius: float, track: float, color: Color) -> void:
	cylinder(f, Vector3(0, radius, 0), .15, track * 2, IRON, AXLE)
	for side: float in [-1, 1]:
		var center := Vector3(side * track, radius, 0)
		cylinder(f, center, radius, .58, IRON, AXLE)
		cylinder(f, center + Vector3.RIGHT * side * .31, radius * .56, .12, color, AXLE)
		cylinder(f, center + Vector3.RIGHT * side * .4, radius * .23, .10, CREAM, AXLE)


func _tractor(f: Transform3D, color: Color) -> void:
	_wheels(f.translated_local(Vector3(0, 0, -1.38)), 1.29, 1.47, color)
	_wheels(f.translated_local(Vector3(0, 0, 1.86)), .83, 1.28, color)
	box(f, Vector3(0, 1.04, .2), Vector3(1.93, .53, 4.94), IRON)
	box(f, Vector3(0, 1.85, 1.3), Vector3(2.04, 1.36, 2.82), color)
	box(f, Vector3(0, 1.81, 2.73), Vector3(1.8, .89, .08), IRON)
	for i in 7:
		box(f, Vector3((i - 3) * .22, 1.8, 2.79), Vector3(.075, .84, .05), STEEL)
	for side: float in [-1, 1]:
		cylinder(f, Vector3(side * .85, 2.31, 2.76), .19, .17, CREAM, FRONT)
		box(f, Vector3(side * 1.35, 2.68, -1.32), Vector3(.9, .16, 1.74), color)
		box(f, Vector3(side * .92, 2.7, -1.93), Vector3(.15, 2.93, .15), IRON)
	box(f, Vector3(0, 4.18, -1.07), Vector3(2.75, .21, 2.56), CREAM)
	box(f, Vector3(0, 1.75, -1.41), Vector3(1.13, .98, 1.24), POST)
	box(f, Vector3(0, 2.44, -1.92), Vector3(1.21, .81, .23), POST)
	beam(f, Vector3(0, 1.38, .08), Vector3(0, 2.63, -.49), .13, IRON)
	cylinder(f, Vector3(0, 2.63, -.49), .42, .09, IRON, Vector3(-.42, 0, 0))
	cylinder(f, Vector3(.68, 3.19, 1.59), .14, 1.49, IRON)
	block(f, Vector3(0, 1.36, -1.36), Vector3(3.55, 2.72, 2.53))
	block(f, Vector3(0, 1.27, 1.31), Vector3(2.64, 2.54, 2.9))
	block(f, Vector3(0, 4.18, -1.07), Vector3(2.75, .21, 2.56))


func _wagon(f: Transform3D, color: Color) -> void:
	for end: float in [-1, 1]:
		_wheels(f.translated_local(Vector3(0, 0, end * 1.69)), .68, 1.65, color)
		for side: float in [-1, 1]:
			box(f, Vector3(side * .91, 1.02, end * 1.69), Vector3(.26, .68, .35), IRON)
			box(f, Vector3(side * 1.22, 2.13, end * 2.61), Vector3(.15, 1.63, .15), POST)
			box(f, Vector3(side * 1.28, 2.17, 0), Vector3(.16, .27, 5.38), color)
	box(f, Vector3(0, 1.42, 0), Vector3(2.69, .21, 5.55), PINE)
	for row in 2:
		for i in 3 - row:
			_bale(f, Vector3(0, 2.20 + row * 1.35, (i - 1 + row * .5) * 1.65), STRAW.lightened(row * .12))
	block(f, Vector3(0, .78, 0), Vector3(3.62, 1.55, 5.55))
	block(f, Vector3(0, 2.2, 0), Vector3(2.64, 1.35, 5.48))
	block(f, Vector3(0, 3.55, 0), Vector3(2.14, 1.35, 3.27))
