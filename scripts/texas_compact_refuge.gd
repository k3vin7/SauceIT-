@tool
extends "res://scripts/texas_fair_details.gd"
## The hall is shared by the five streamed sectors. Only the south arcade
## is walk-through. The other four doors transfer players between scenes.
const SECTORS := preload("res://scripts/texas_fair_sectors.gd")
const HALF := SECTORS.SIDE_WALL_X
const FRONT := SECTORS.FRONT_WALL_Z
const REAR := SECTORS.REAR_WALL_Z
const CENTER := SECTORS.SIDE_DOOR_Z
const HEIGHT := 13.2
const ARCADE := 13.0
const WALL := Color("ecd0a1")
const STONE := Color("d9b993")
const SHADE := Color("bda17d")
const IRON := Color("3f4c53")
const NAVY := Color("1b3842")
const BRASS := Color("e7aa46")
const IVORY := Color("f6e4bf")
const WOOD := Color("925d3b")
const ROOF := Color("4a545a")
const STRIPES := [Color("b64835"), IVORY, Color("316082"), BRASS]
const WORLD := Transform3D.IDENTITY

@export var portal_colors: PackedColorArray
@export var banner_posts: PackedVector3Array
@export var pendant_rows: PackedFloat32Array


func _build() -> void:
	_metal_colors.assign([IRON, BRASS])
	# Continuous solids behind all four sector doors prevent a jump or
	# a diagonal squeeze into the unmounted sector on the other side.
	box(WORLD, Vector3(0, HEIGHT * .5, REAR), Vector3(2 * HALF, HEIGHT, .62), WALL, true)
	for side: float in [-1.0, 1.0]:
		box(WORLD, Vector3(side * HALF, HEIGHT * .5, CENTER),
			Vector3(.67, HEIGHT, FRONT - REAR), WALL, true)
		box(WORLD, Vector3(side * 8, 9.16, REAR + .57), Vector3(2.78, 5.72, .32),
			STRIPES[2] if side < 0 else STRIPES[0])
		box(WORLD, Vector3(side * 8, 7.22, REAR + .77), Vector3(2.81, .17, .15), BRASS)
		var unit := Transform3D(Basis.IDENTITY, Vector3(15 * side, HEIGHT + 1, 114))
		box(unit, Vector3.UP * .475, Vector3(4.7, .95, 3.6), Color("607079"))
		for i in 6:
			box(unit, Vector3(-1.7 + i * .68, .99, 0), Vector3(.34, .08, 2.88), IRON)
	box(WORLD, Vector3(0, HEIGHT + .5, CENTER), Vector3(49, 1, 31), ROOF, true)
	for id in range(1, SECTORS.DOORS.size()):
		var inward := SECTORS.inside(0, id)
		var frame := Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.z)), SECTORS.door(0, id))
		_door_trim(frame, portal_colors[id - 1])
	_facade()
	_lighting()


func _door_trim(f: Transform3D, tint: Color) -> void:
	# The runtime door leaf, lock and captions sit on the same centre line.
	for x: float in [-2.51, 2.51]:
		box(f, Vector3(x, 2.34, .04), Vector3(.59, 4.68, 1.0), tint)
		box(f, Vector3(x, .31, .04), Vector3(.67, .42, 1.12), BRASS)
	box(f, Vector3(0, 4.36, .02), Vector3(6.2, 1.23, 1.08), tint)
	box(f, Vector3(0, 5.02, .02), Vector3(6.58, .16, 1.16), BRASS)
	box(f, Vector3(0, .108, 1.63), Vector3(4.4, .01, 2.55), tint)


func _facade() -> void:
	var f := Transform3D(Basis.IDENTITY, Vector3(0, 0, FRONT))
	var span := HALF - ARCADE * .5
	for s: float in [-1.0, 1.0]:
		box(f, Vector3(s * (HALF - span * .5), HEIGHT * .5, 0),
			Vector3(span, HEIGHT, .82), WALL, true)
		for i in 3:
			var x := s * (8.25 + 7 * i)
			box(f, Vector3(x, 6.89, .51), Vector3(1.18, 13.78, 1.32), STONE, true)
			box(f, Vector3(x, .38, .51), Vector3(1.49, .76, 1.46), SHADE)
			if i < 2:
				x += 3.5 * s
				box(f, Vector3(x, 5.11, .47), Vector3(2.15, 5.02, .16), Color("476570"), true)
				box(f, Vector3(x, 5.02, .59), Vector3(2.22, .18, .13), IRON)
				box(f, Vector3(x, 2.55, .56), Vector3(2.52, .22, .36), SHADE)
		cylinder(f, Vector3(s * 6.8, 4.42, 1.75), .27, 8.76, STONE)
		block(f, Vector3(s * 6.8, 4.42, 1.75), Vector3(.48, 8.76, .48))
	box(f, Vector3(0, 11.225, 0), Vector3(ARCADE, 3.95, 1), STONE, true)
	for i in range(-3, 4):
		var h := 3.25 + (3 - absi(i)) * .94
		box(f, Vector3(i * 2.09, HEIGHT - 2 + h * .5, .15), Vector3(1.54, h, 2.27), WALL, true)
	box(f, Vector3(0, 8.99, .55), Vector3(13.84, .56, 4.2), SHADE, true)
	box(f, Vector3(0, 11.1, 1.57), Vector3(11.28, 2.86, .3), NAVY, true)
	for y: float in [9.71, 12.55]:
		box(f, Vector3(0, y, 1.57), Vector3(11.5, .12, .37), BRASS)
	box(f, Vector3(0, 8.095, 2.48), Vector3(12.9, 1.31, .27), STRIPES[2], true)
	box(f, Vector3(0, 7.51, 2.48), Vector3(12.91, .11, .31), BRASS)
	_garland(f, -6.5, 7.25, 2.3, 13.0)
	for post in banner_posts:
		var stand := pose(post)
		box(stand, Vector3(0, .4, 0), Vector3(2.7, .68, 1.32), WOOD, true)
		box(stand, Vector3(0, .78, 0), Vector3(2.87, .12, 1.51), SHADE)
		cylinder(stand, Vector3(0, 3.59, 0), .12, 5.74, IRON)
		cylinder(stand, Vector3(0, 6.42, 0), .32, .53, BRASS)
		box(stand, Vector3(0, 3.56, 0), Vector3(1.72, 3.41, .44),
			STRIPES[2] if post.x < 0 else STRIPES[0], true)
		box(stand, Vector3(0, 2.13, .23), Vector3(1.77, .17, .05), IVORY)


func _lighting() -> void:
	for z in pendant_rows:
		for x: float in [-21, -7, 7, 21]:
			beam(WORLD, Vector3(x, 8.74, z), Vector3(x, HEIGHT, z), .052, IRON)
			cylinder(WORLD, Vector3(x, 8.65, z), .87, .18, IRON)
			cylinder(WORLD, Vector3(x, 8.49, z), .81, .16, IVORY)
			if x < 21:
				_garland(WORLD, x, 8.74, z, 14)


func _garland(f: Transform3D, x: float, y: float, z: float, width: float) -> void:
	var a := Vector3(x, y, z)
	for i in 12:
		var t := (i + 1) / 12.0
		var b := Vector3(x + width * t, y - 2.5 * t * (1.0 - t), z)
		beam(f, a, b, .036, IRON)
		pennant(f, a.lerp(b, .13), a.lerp(b, .87), .63, STRIPES[i % STRIPES.size()])
		a = b
