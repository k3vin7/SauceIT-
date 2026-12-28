@tool
extends "res://scripts/texas_fair_details.gd"
## The produce market spills out of the plaza into the pool gardens.
## Only the water works district uses the equipment yard pieces.
@export var swags: PackedVector3Array
@export var grocers: PackedVector3Array
@export var umbrellas: PackedVector3Array
@export var beds: PackedVector3Array
@export var depots: PackedVector3Array
@export var trailers: PackedVector3Array
@export var pipes: PackedVector3Array
@export var pallets: PackedVector3Array

const RED := Color("b5422f")
const GREEN := Color("27776d")
const YELLOW := Color("e99b39")
const INDIGO := Color("37536a")
const LINEN := Color("f4ddb0")
const OAK := Color("b47847")
const BARK := Color("71482d")
const METAL := Color("434d4c")
const STEEL := Color("99aba6")
const SALE := [RED, GREEN, YELLOW, INDIGO]
const FRUIT := [Color("ffb465"), Color("ffcf56"), Color("9bb637")]
const HUSK := Color("78933e")
const AXLE := Vector3(0, 0, PI * .5)
const FRONT := Vector3(PI * .5, 0, 0)


func _build() -> void:
	_metal_colors.assign([METAL, STEEL])
	for item in swags:
		_crossing(pose(item))
	for i in grocers.size():
		_market(pose(grocers[i]), i)
	for i in umbrellas.size():
		_picnic(pose(umbrellas[i]), SALE[(i + sector) % 4])
	for i in beds.size():
		_flowers(pose(beds[i]), Color("e8512a") if i % 2 == 0 else Color("efac2c"), i % 3 == 1)
	for i in depots.size():
		_depot(pose(depots[i]), i)
	for i in trailers.size():
		_trailer(pose(trailers[i]), SALE[(i + 1) % 4])
	for i in pipes.size():
		_rack(pose(pipes[i]), i % 2 == 0)
	for i in pallets.size():
		_cargo(pose(pallets[i]), i % 3)


func _crossing(f: Transform3D) -> void:
	for x: float in [-12, 12]:
		var leg := f.translated_local(Vector3(x, 0, 0))
		box(leg, Vector3(0, .53, 0), Vector3(1.35, 1.06, 1.35), OAK, true)
		box(leg, Vector3(0, 1, 0), Vector3(1.47, .17, 1.47), BARK)
		box(leg, Vector3(0, 3.56, 0), Vector3(.26, 5.1, .26), METAL, true)
		cylinder(leg, Vector3(0, 6.33, 0), .27, .54, YELLOW)
		cylinder(leg, Vector3(0, 6.67, 0), .36, .22, INDIGO, Vector3.ZERO, .03)
		box(leg, Vector3(0, 2.91, 0), Vector3(1.28, 2.92, .32), RED if x > 0 else INDIGO)
		for y: float in [1.5, 4.38]:
			box(leg, Vector3(0, y, 0), Vector3(1.51, .12, .39), LINEN)
		for face: float in [-.17, .17]:
			box(leg, Vector3(0, 2.94, face), Vector3(.64, .64, .035), LINEN, false, AXLE * .5)
	var a := Vector3(-12, 6, 0)
	for i in 24:
		var x := float(i) - 11.0
		var b := Vector3(x, 4.85 + 1.15 * x * x / 144.0, 0)
		beam(f, a, b, .044, METAL)
		pennant(f, a.lerp(b, .08), a.lerp(b, .92), .86, [RED, LINEN, INDIGO, YELLOW][i % 4])
		a = b


func _market(f: Transform3D, i: int) -> void:
	food_counter(f, Vector3(0, 1.2, 1.70), 2.47)
	var tint: Color = SALE[i % 4]
	var title: String = ["복숭아", "산지 직송", "초당옥수수", "과수원"][i % 4]
	# Two pitched canvas faces stitched along the ridge.
	for side: float in [-1, 1]:
		for j in 9:
			var stripe := LINEN if j % 2 else tint
			var x := (j - 4) * .70
			box(f, Vector3(x, 3.66, side * .96), Vector3(.7, .12, 2.18), stripe,
					false, Vector3(side * .48, 0, 0))
			box(f, Vector3(x, 2.97, side * 1.9), Vector3(.7, .44, .12), stripe)
			pennant(f, Vector3(x - .35, 2.75, side * 1.9),
					Vector3(x + .35, 2.75, side * 1.9), .24, stripe)
		block(f, Vector3(0, 3.66, side * .96), Vector3(6.3, .12, 2.18), Vector3(side * .48, 0, 0))
		box(f, Vector3(side * 2.79, 1.61, 0), Vector3(.16, 3.22, 3.27), BARK, true)
		for j in 6:
			box(f, Vector3(side * 2.88, .36 + .44 * j, 0), Vector3(.04, .4, 3.23), OAK)
		beam(f, Vector3(side * 2.84, 3.17, -1.85), Vector3(side * 2.84, 4.13, 0), .14, BARK)
		beam(f, Vector3(side * 2.84, 3.17, 1.85), Vector3(side * 2.84, 4.13, 0), .14, BARK)
	box(f, Vector3(0, 1.57, -1.56), Vector3(5.44, 3.14, .16), tint, true)
	box(f, Vector3(0, .56, .99), Vector3(5.42, 1.12, 1.24), OAK, true)
	box(f, Vector3(0, 1.12, 1), Vector3(5.57, .16, 1.4), LINEN)
	for h: float in [.21, .91]:
		box(f, Vector3(0, h, 1.64), Vector3(5.44, .13, .1), BARK)
	box(f, Vector3(0, 3.05, 2), Vector3(3.92, .82, .14), METAL)
	label(f, Vector3(0, 3.05, 2.08), title, Vector2(3.58, .72))
	for j in 4:
		var bin := f.translated_local(Vector3(-1.95 + j * 1.3, 1.2, .97))
		box(bin, Vector3(0, .12, 0), Vector3(1.17, .24, 1.02), BARK)
		for n in 6:
			var at := Vector3((n % 3 - 1) * .355, .38, -.21 if n < 3 else .21)
			var item := bin.translated_local(at)
			if i % 4 == 2:
				_sweet_corn(item.rotated_local(Vector3.FORWARD, .12 if n % 2 else -.12))
			else:
				var tone: Color = FRUIT[(j + i) % (2 if i % 4 == 0 else 3)]
				_orchard_fruit(item.rotated_local(Vector3.UP, float(j * 6 + n)), tone)


func _sweet_corn(f: Transform3D) -> void:
	cylinder(f, Vector3(0, .068, 0), .101, .326, Color("ffc533"), Vector3.ZERO, .083)
	cylinder(f, Vector3(0, .263, 0), .083, .064, Color("ffdc71"), Vector3.ZERO, .051)
	cylinder(f, Vector3(0, -.085, 0), .078, .164, HUSK, Vector3.ZERO, .113)
	for side: float in [-1, 1]:
		cylinder(f, Vector3(side * .109, .029, 0), .062, .26, HUSK, Vector3(0, 0, -.48 * side), .008)


func _orchard_fruit(f: Transform3D, skin: Color) -> void:
	cylinder(f, Vector3(0, -.105, 0), .079, .072, skin, Vector3.ZERO, .143)
	cylinder(f, Vector3(0, -.005, 0), .143, .128, skin, Vector3.ZERO, .16)
	cylinder(f, Vector3(0, .096, 0), .16, .074, skin, Vector3.ZERO, .092)
	beam(f, Vector3(0, .13, 0), Vector3(.026, .22, 0), .027, BARK)
	var leaf := f.translated_local(Vector3(.015, .168, 0)).rotated_local(Vector3.RIGHT, -1.29)
	pennant(leaf, Vector3.LEFT * .042, Vector3.RIGHT * .042, .117, Color("486436"))


func _picnic(f: Transform3D, tint: Color) -> void:
	for x: float in [-1.16, 1.16]:
		for side: float in [-1, 1]:
			beam(f, Vector3(x, 0, .82 * side), Vector3(x, .97, .27 * side), .15, BARK)
		box(f, Vector3(x, .47, 0), Vector3(.15, .15, 2.62), BARK)
	for z: float in [-1.08, 1.08]:
		box(f, Vector3(0, .58, z), Vector3(3.16, .13, .52), OAK)
	block(f, Vector3(0, .4, 0), Vector3(3, .49, 2.58))
	for j in 5:
		box(f, Vector3(0, .98, (j - 2) * .25), Vector3(3.26, .14, .234), OAK)
	block(f, Vector3(0, .88, 0), Vector3(3.22, .33, 1.22))
	cylinder(f, Vector3(0, 1.84, 0), .068, 3.5, METAL)
	cylinder(f, Vector3(0, 2.75, 0), 1.9, .19, LINEN)
	cylinder(f, Vector3(0, 3.14, 0), 1.94, .67, tint, Vector3.ZERO, .34)
	cylinder(f, Vector3(0, 3.5, 0), .38, .15, LINEN)
	box(f, Vector3(.87, 1.23, 0), Vector3(.39, .36, .31), tint)
	for z: float in [-.32, .32]:
		cylinder(f, Vector3(-1, 1.19, z), .093, .28, LINEN, Vector3.ZERO, .126)


func _flowers(f: Transform3D, tint: Color, tall: bool) -> void:
	box(f, Vector3(0, .4, 0), Vector3(4.02, .8, 1.42), BARK, true)
	box(f, Vector3(0, .69, 0), Vector3(4.15, .17, 1.56), OAK)
	for j in 7:
		var x := (j - 3) * .54
		var z := .19 if j % 2 else -.19
		box(f, Vector3(x, .95, z), Vector3(.77, .56, .83), Color("678339"),
				false, Vector3(.18, x, -.23))
		box(f, Vector3(x, 1.23, z), Vector3(.35, .32, .34), tint if j % 3 else LINEN,
				false, Vector3(.53, .42, x))
	if tall:
		cylinder(f, Vector3(0, 1.96, 0), .12, 2.36, BARK)
		for side: float in [-1, 1]:
			cylinder(f, Vector3(.43 * side, 3.1 + side * .34, 0), .85, 1.63,
					Color("68833e") if side < 0 else Color("849740"), Vector3(0, 0, -.35 * side), .28)


func _depot(f: Transform3D, i: int) -> void:
	var paint := INDIGO if i % 2 else GREEN
	box(f, Vector3(0, 2.1, 0), Vector3(8.18, 4.2, 4.33), paint, true)
	box(f, Vector3(0, .31, 0), Vector3(8.26, .62, 4.42), STEEL)
	box(f, Vector3(0, 4.25, 0), Vector3(8.86, .27, 4.94), METAL)
	box(f, Vector3(0, 4.11, 0), Vector3(8.8, .12, 4.9), YELLOW)
	for side: float in [-1, 1]:
		box(f, Vector3(side * 3.88, 2.1, 2.21), Vector3(.17, 4.2, .2), LINEN)
		for n in 8:
			box(f, Vector3(4.1 * side, 2.33, -2 + .56 * n), Vector3(.09, 3.48, .08), METAL)
	box(f, Vector3(-1.16, 1.63, 2.22), Vector3(4.72, 3.26, .13), STEEL)
	for n in 9:
		box(f, Vector3(-1.16, .26 + n * .35, 2.3), Vector3(4.72, .063, .06), METAL)
	box(f, Vector3(2.49, 2.58, 2.21), Vector3(1.8, 1.25, .12), LINEN)
	box(f, Vector3(2.49, 2.58, 2.29), Vector3(1.65, 1.1, .07), INDIGO)
	label(f, Vector3(2.49, 2.58, 2.34), "0%d" % (i + 1), Vector2(1.5, .97))


func _trailer(f: Transform3D, tint: Color) -> void:
	# Drawbar and parking jack at the front, cooling louvres at the rear.
	box(f, Vector3(-.45, .77, 0), Vector3(4.95, .29, 2.22), METAL)
	box(f, Vector3(-.45, 1.72, 0), Vector3(4.76, 1.78, 2.16), tint, true)
	box(f, Vector3(-.45, 2.65, 0), Vector3(4.85, .17, 2.25), LINEN)
	block(f, Vector3(-.74, .47, 0), Vector3(2.36, .93, 2.7))
	for side: float in [-1, 1]:
		for x: float in [-1.32, -.16]:
			cylinder(f, Vector3(x, .52, side * 1.17), .52, .38, METAL, FRONT)
			cylinder(f, Vector3(x, .52, side * 1.37), .29, .11, STEEL, FRONT)
		box(f, Vector3(-.74, 1.09, side * 1.22), Vector3(2.56, .14, .46), LINEN)
		box(f, Vector3(-.45, 2.27, side * 1.09), Vector3(4.71, .16, .08), LINEN)
		for n in 5:
			box(f, Vector3(-1.89, 1.33 + n * .15, side * 1.1), Vector3(1.29, .09, .1), METAL)
		beam(f, Vector3(1.93, .77, side * .93), Vector3(3.16, .65, 0), .16, METAL)
	cylinder(f, Vector3(2.9, .4, 0), .105, .8, STEEL)
	block(f, Vector3(2.44, .62, 0), Vector3(1.2, .34, .82))


func _rack(f: Transform3D, stacked: bool) -> void:
	for side: float in [-1, 1]:
		box(f, Vector3(1.92 * side, .19, 0), Vector3(.34, .38, 2.37), BARK)
		for z: float in [-1.09, 1.09]:
			box(f, Vector3(1.92 * side, .68, z), Vector3(.2, 1.23, .17), YELLOW)
	for n in (3 if stacked else 2):
		var y := 1.72 if n == 2 else .84
		var z := 0.0 if n == 2 else n - .5
		cylinder(f, Vector3(0, y, z), .46, 6, GREEN if stacked else STEEL, AXLE)
		for side: float in [-1, 1]:
			cylinder(f, Vector3(3 * side, y, z), .5, .18, STEEL, AXLE)
			cylinder(f, Vector3(3.1 * side, y, z), .36, .04, METAL, AXLE)
	block(f, Vector3(0, .78, 0), Vector3(6.17, 1.09, 2.03))
	if stacked:
		block(f, Vector3(0, 1.71, 0), Vector3(6.17, .84, .91))


func _cargo(f: Transform3D, variant: int) -> void:
	for x: float in [-1.19, 0, 1.19]:
		box(f, Vector3(x, .14, 0), Vector3(.28, .28, 2.26), BARK)
	box(f, Vector3(0, .3, 0), Vector3(3.19, .16, 2.29), OAK)
	for i in (2 if variant == 0 else 3):
		var x := (i - .5) * 1.5 if i < 2 else (variant - 1.5) * 1.49
		var crate := f.translated_local(Vector3(x, 1 if i < 2 else 2.25, 0))
		box(crate, Vector3.ZERO, Vector3(1.49, 1.25, 2.06), OAK, true)
		for side: float in [-1, 1]:
			box(crate, Vector3(.5 * side, 0, 0), Vector3(.11, 1.28, 2.1), BARK)
			box(crate, Vector3(0, .41 * side, 0), Vector3(1.5, .12, 2.14), BARK)
