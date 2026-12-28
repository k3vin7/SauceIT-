@tool
extends "res://scripts/texas_fair_details.gd"
## Three bays per games row. The front of each booth faces local +Z.
@export var game_rows: PackedVector3Array
@export var grandstands: PackedVector3Array
@export var side_games: PackedVector3Array
@export var parasols: PackedVector3Array
## Pairs of world XZ points on opposite verges of the promenade.
@export var light_spans: PackedVector2Array

const CANVAS := Color("ffedc3")
const OAK := Color("a35d34")
const DARK := Color("47303b")
const STEEL := Color("304556")
const GOLD := Color("ffc242")
const LAMP := Color("fff2a0")
const STRIPES := [Color("d63738"), Color("178c91"), Color("f09b28"),
		Color("315a9b"), Color("b22f52")]
const CAPTIONS := ["과녁 맞히기", "깡통 쓰러뜨리기", "행운의 오리"]
const FACE := Vector3(PI * .5, 0, 0)


func _build() -> void:
	_metal_colors.assign([STEEL])
	for i in game_rows.size():
		_games(pose(game_rows[i]), i)
	for i in grandstands.size():
		_gallery(pose(grandstands[i]), STRIPES[(i + 2) % STRIPES.size()])
	for i in side_games.size():
		_sideshow(pose(side_games[i]), i)
	for i in parasols.size():
		_picnic(pose(parasols[i]), STRIPES[i % STRIPES.size()])
	for i in range(1, light_spans.size(), 2):
		_festoon(light_spans[i - 1], light_spans[i])


func _games(frame: Transform3D, index: int) -> void:
	# Continuous plywood plinth and common backboard keep all three stalls closed.
	box(frame, Vector3(0, .53, 0), Vector3(19.8, 1.06, 4.6), DARK, true)
	box(frame, Vector3(0, 2.6, -2.18), Vector3(19.8, 3.08, .24), OAK, true)
	box(frame, Vector3(0, 3.91, -2.33), Vector3(19.84, .19, .14), GOLD)
	box(frame, Vector3(0, 1.13, .01), Vector3(20, .14, 4.86), CANVAS)
	for j in 4:
		var x := j * 6.6 - 9.9
		box(frame, Vector3(x, 2.32, 2.15), Vector3(.21, 2.38, .21), GOLD)
		box(frame, Vector3(x, 2.02, -2.39), Vector3(.21, 4.04, .21), DARK)
		beam(frame, Vector3(x, 2.5, 2.15), Vector3(x, 3.5, 1.12), .14, OAK)
	for bay in 3:
		var booth := frame.translated_local(Vector3((bay - 1) * 6.6, 0, 0))
		var dye: Color = STRIPES[(index + bay) % STRIPES.size()]
		box(booth, Vector3(0, .56, 2.33), Vector3(6.58, .94, .11), dye)
		box(booth, Vector3(0, 2.37, -2), Vector3(6.4, 2.25, .14), dye.darkened(.46))
		for k in 6:
			var x := (k - 2.5) * 1.1
			var fabric: Color = dye if k % 2 == 0 else CANVAS
			box(booth, Vector3(x, 3.86, 0), Vector3(1.1, .14, 5.55), fabric,
					false, Vector3(.135, 0, 0))
			box(booth, Vector3(x, 3.31, 2.69), Vector3(1.1, .43, .12), fabric)
			cylinder(booth, Vector3(x, 3.32, 2.77), .083, .08, LAMP, FACE)
		_display(booth, (index + bay + 2) % 3)
	# The marquee is bolted to the central fascia, with a visible reverse.
	box(frame, Vector3(0, 4.05, 2.56), Vector3(6.4, 1.25, .28), GOLD)
	box(frame, Vector3(0, 4.05, 2.72), Vector3(6.15, 1.02, .09), STEEL)
	label(frame, Vector3(0, 4.05, 2.78), CAPTIONS[index % 3], Vector2(5.7, .77))


func _display(frame: Transform3D, kind: int) -> void:
	match kind:
		0:
			for x in [-2, 0, 2]:
				for ring in 4:
					cylinder(frame, Vector3(x, 2.34, -1.9 + .045 * ring),
							.85 - .21 * ring, .055, CANVAS if ring % 2 == 0 else STRIPES[0], FACE)
		1:
			for side in [-1, 1]:
				for tier in 3:
					for offset in 3 - tier:
						var x: float = side * 1.48 + (offset - 1 + tier * .5) * .62
						var at := Vector3(x, 1.51 + tier * .62, -.83)
						cylinder(frame, at, .29, .62, CANVAS)
						cylinder(frame, at, .296, .43, STRIPES[tier])
		2:
			box(frame, Vector3(0, 1.29, -.26), Vector3(5.84, .18, 2.48), STRIPES[1])
			for k in 5:
				var at := Vector3((k - 2) * 1.08, 1.57, -.68 if k % 2 == 0 else .18)
				cylinder(frame, at, .42, .4, GOLD)
				cylinder(frame, at + Vector3(0, .36, .19), .26, .41, GOLD)
				box(frame, at + Vector3(0, .32, .49), Vector3(.33, .09, .25), STRIPES[0])
				for side in [-1, 1]:
					box(frame, at + Vector3(side * .12, .46, .41), Vector3.ONE * .07, DARK)


func _gallery(frame: Transform3D, dye: Color) -> void:
	# Stepped seating under an open, cross-braced canopy.
	for i in 3:
		var height := .48 + i * .49
		var z := 1.9 - i * 1.9
		box(frame, Vector3(0, height * .5, z), Vector3(10.8, height, 1.9), OAK, true)
		for k in 8:
			var seat := Vector3((k - 3.5) * 1.32, height + .075, z + .49)
			box(frame, seat, Vector3(1.23, .15, .77), dye if k % 3 != 0 else CANVAS)
	for x in [-5.27, 5.27]:
		for z in [-2.74, 2.74]:
			box(frame, Vector3(x, 2.12, z), Vector3(.18, 4.24, .18), STEEL)
			beam(frame, Vector3(x, 3.18, z), Vector3(x * .76, 4.18, z), .12, STEEL)
		beam(frame, Vector3(x, 4.18, -3.35), Vector3(x, 4.18, 3.35), .18, STEEL)
		beam(frame, Vector3(x, 4.18, 0), Vector3(x, 5.24, 0), .15, STEEL)
	for side in [-1, 1]:
		var z: float = side * 2.74
		box(frame, Vector3(0, 4.18, z), Vector3(11.45, .19, .2), STEEL)
		for i in 10:
			var x := (i - 4.5) * 1.16
			var fabric: Color = dye if i % 2 == 1 else CANVAS
			box(frame, Vector3(x, 4.73, side * 1.66), Vector3(1.16, .13, 3.49),
					fabric, false, Vector3(.31 * side, 0, 0))
			pennant(frame, Vector3(x - .58, 4.18, side * 3.31),
					Vector3(x + .58, 4.18, side * 3.31), .68, fabric)
	box(frame, Vector3(0, 5.26, 0), Vector3(11.68, .16, .17), GOLD)


func _sideshow(frame: Transform3D, index: int) -> void:
	var dye: Color = STRIPES[index % STRIPES.size()]
	box(frame, Vector3(0, .34, 0), Vector3(4.26, .68, 3.9), dye, true)
	box(frame, Vector3(0, .74, 0), Vector3(4.42, .12, 4.04), CANVAS)
	if index % 2 == 0:
		# High striker with the mallet resting on the platform.
		box(frame, Vector3(0, 4.58, -.95), Vector3(1.68, 7.56, .74), dye, true)
		box(frame, Vector3(0, 4.34, -.5), Vector3(.54, 6.96, .18), DARK)
		for k in 13:
			for side in [-1, 1]:
				box(frame, Vector3(.54 * side, 1.27 + .53 * k, -.56),
						Vector3(.39 if k % 3 == 0 else .23, .12, .1), CANVAS)
		cylinder(frame, Vector3(0, 1.15, .54), .7, .7, STEEL)
		cylinder(frame, Vector3(0, 1.65, .54), .52, .3, STRIPES[0])
		cylinder(frame, Vector3(0, 8.29, -.96), 1.22, .63, GOLD)
		cylinder(frame, Vector3(0, 9.03, -.96), 1.11, .87, GOLD, Vector3.ZERO, .48)
		cylinder(frame, Vector3(0, 9.59, -.96), .23, .29, STEEL)
		cylinder(frame, Vector3(1.37, 1.18, .9), .38, 1.04, DARK, FACE)
		beam(frame, Vector3(1.37, 1.18, .9), Vector3(.82, 3.74, -.62), .17, OAK)
		return
	var hub := Vector3(0, 3.36, 0)
	box(frame, Vector3(0, 3.14, -.46), Vector3(.82, 4.68, .43), STEEL, true)
	cylinder(frame, hub, 2.17, .56, GOLD, FACE)
	cylinder(frame, hub + Vector3(0, 0, .28), 1.97, .12, dye, FACE)
	for i in 12:
		var spoke := Vector3(cos(i * TAU / 12), sin(i * TAU / 12), 0)
		beam(frame, hub + Vector3(0, 0, .35), hub + spoke * 1.93 + Vector3(0, 0, .35), .05, CANVAS)
		cylinder(frame, hub + spoke * 2.05 + Vector3(0, 0, .31), .085, .1, LAMP, FACE)
	cylinder(frame, hub + Vector3(0, 0, .4), .39, .17, GOLD, FACE)
	beam(frame, hub + Vector3(0, 0, .53), hub + Vector3(-.95, 1.1, .53), .16, DARK)
	block(frame, hub, Vector3(3.56, 3.56, .56))


func _picnic(frame: Transform3D, dye: Color) -> void:
	for x in [-1.52, 1.52]:
		beam(frame, Vector3(x, .34, -1.45), Vector3(x, .34, 1.45), .18, DARK)
		for side in [-1, 1]:
			beam(frame, Vector3(x, .9, side * .39), Vector3(x, 0, side * 1.07), .23, OAK)
	for z in [-1.22, 1.22]:
		box(frame, Vector3(0, .5, z), Vector3(4.42, .16, .54), OAK)
	box(frame, Vector3(0, .96, 0), Vector3(4.53, .18, 1.35), OAK)
	block(frame, Vector3(0, .51, 0), Vector3(4.42, 1.02, 2.92))
	cylinder(frame, Vector3(0, 1.89, 0), .087, 3.78, STEEL)
	cylinder(frame, Vector3(0, 3.03, 0), 2.54, .22, CANVAS)
	cylinder(frame, Vector3(0, 3.4, 0), 2.54, .55, dye, Vector3.ZERO, .16)
	cylinder(frame, Vector3(0, 3.77, 0), .17, .21, GOLD)


func _festoon(a: Vector2, b: Vector2) -> void:
	var start := Vector3(a.x, 7.4, a.y)
	var end := Vector3(b.x, 7.4, b.y)
	var world := Transform3D.IDENTITY
	for at: Vector3 in [start, end]:
		var base := at * Vector3(1, 0, 1)
		box(world, base + Vector3.UP * .55, Vector3(1.1, 1.1, 1.1), STEEL, true)
		cylinder(world, base + Vector3.UP * 4.3, .14, 6.4, OAK)
		cylinder(world, at + Vector3.UP * .09, .25, .32, GOLD)
		cylinder(world, at + Vector3.UP * .48, .18, .46, LAMP)
	var steps := ceili(a.distance_to(b) / 1.45)
	var prev := start
	for i in steps:
		var t := (i + 1.0) / steps
		var point := start.lerp(end, t) - Vector3.UP * (5.6 * t * (1.0 - t))
		var chord := point - prev
		beam(world, prev, point, .064, DARK)
		pennant(world, prev + chord * .09, point - chord * .09, .77, STRIPES[i % STRIPES.size()])
		if i > 0:
			cylinder(world, prev + Vector3.DOWN * .125, .123, .26, LAMP)
		prev = point
