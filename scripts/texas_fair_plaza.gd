@tool
extends "res://scripts/texas_fair_promenade.gd"
## Furniture around Big Tex. Poses share the promenade's X, Z, yaw convention.
@export var monument: Vector2
@export var stone_beds: PackedVector2Array
@export var patio_borders: PackedVector3Array
@export var west_lamps: PackedVector3Array
@export var east_lamps: PackedVector3Array
@export var benches: PackedVector3Array
@export_group("Aftermath")
@export var fruit_crates: PackedVector3Array
@export var tipped_bins: PackedVector3Array
@export var popcorn: PackedVector3Array
@export var trays: PackedVector3Array
@export var lost_cups: PackedVector3Array
@export var paper_drifts: PackedVector3Array

const NAVY := Color("284968")
const SCARLET := Color("c6342e")
const PORCELAIN := Color("fff3d6")
const BRASS := Color("e9ad51")
const IRON := Color("2c393c")
const CEDAR := Color("b96132")
const BULB := Color(1.0, .83, .49, 7.0 / 255.0)
const LEAVES := [Color("486436"), Color("699035"), Color("87a542"), Color("365a38")]
const BLOOMS := [Color("ffbc24"), Color("ef4727"), Color("ffdf55"), PORCELAIN]
const STAR := -3
const FAN := -4
const KERNEL := -5
const LooseProp := preload("res://scripts/texas_loose_prop.gd")

class ContainerBatch:
	var kind: LooseProp.Kind
	var mesh: Mesh
	var sites: Array[Transform3D] = []

var _containers: Dictionary[String, ContainerBatch] = {}
var _current: ContainerBatch
var _surface: SurfaceTool


func _build() -> void:
	_metal_colors.assign([METAL, STEEL, IRON, BRASS])
	super()
	var center := Vector3(monument.x, 0, monument.y)
	# The imported plinth has twelve sides with a vertex facing the entrance.
	for i in 12:
		var face := Transform3D(Basis(Vector3.UP, (i + .5) * TAU / 12), center)
		_plinth_face(face, i)
	for angle: float in [0.0, PI]:
		_nameplate(Transform3D(Basis(Vector3.UP, angle), center))
	_arcade(west_lamps)
	_arcade(east_lamps)
	for item in benches:
		_park_bench(pose(item))
	for i in stone_beds.size():
		_stone_bed(stone_beds[i], i)
	# Ground the hedge canopies where the side courts meet the lawn.
	for i in patio_borders.size():
		_garden(pose(patio_borders[i]), 6, 10 + i)
	_aftermath()


## Finish the four 10.2 × 3.1 m stone blocks in the imported plaza. Their
## original hulls and their sight lines stay in place under the coping.
func _stone_bed(at: Vector2, index: int) -> void:
	var f := Transform3D(Basis.IDENTITY, Vector3(at.x, 0, at.y))
	box(f, Vector3(0, .23, 0), Vector3(10.26, .32, 3.16), BARK)
	box(f, Vector3(0, .51, 0), Vector3(10.27, .36, 3.17), CEDAR)
	box(f, Vector3(0, .81, 0), Vector3(10.34, .24, 3.24), LINEN)
	box(f, Vector3(0, .94, 0), Vector3(9.6, .06, 2.5), BARK)
	for side: float in [-1, 1]:
		for x in range(-5, 6, 2):
			box(f, Vector3(x, .51, side * 1.59), Vector3(.11, .38, .06), BARK)
		_garden(f.translated_local(Vector3(0, .96, side * .55)), 22, index * 2 + int(side > 0))


func _plinth_face(f: Transform3D, index: int) -> void:
	# Swags on the top step and gold-edged stone coping on the middle one.
	var stone := 7.4 * cos(PI / 12)
	box(f, Vector3(0, 2.02, stone), Vector3(3.83, .15, .12), BARK)
	box(f, Vector3(0, 2.09, stone), Vector3(3.86, .055, .16), BRASS)
	var cloth := 6.1 * cos(PI / 12)
	for layer in 3:
		var scale := 1.0 - layer * .25
		var size := Vector3(1.46 * scale, .84 * scale, 1.0)
		var anchor := Vector3(0, 3.10, cloth + .04 + layer * .013)
		_piece(f * Transform3D(Basis.from_scale(size), anchor), [SCARLET, PORCELAIN, NAVY][layer], FAN)
	box(f, Vector3(0, 3.13, cloth), Vector3(3.18, .10, .18), BRASS)
	_star(f, Vector3(0, 2.93, cloth + .09), .165)

	# Each bed is a single low collision and sauce surface. Facets fit around
	# the original solid base without adding a wall above the flowers.
	box(f, Vector3(0, .30, 9.42), Vector3(4.96, .49, 1.28), BARK, true)
	box(f, Vector3(0, .32, 10.04), Vector3(5.34, .30, .13), CEDAR)
	box(f, Vector3(0, .54, 10.08), Vector3(5.4, .14, .23), LINEN)
	for x: float in [-2.4, -1.2, 0, 1.2, 2.4]:
		box(f, Vector3(x, .305, 10.122), Vector3(.085, .34, .055), BARK)
	_garden(f.translated_local(Vector3(0, .53, 9.43)), 12, index)


func _garden(f: Transform3D, count: int, seed_index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5252 + seed_index
	for i in count:
		var x := (i - (count - 1) * .5) * .42
		for row in 2:
			var z := (-.22 if row == 0 else .22) + rng.randf_range(-.06, .06)
			var height := rng.randf_range(.19, .32) + (.12 if row == 0 else 0.0)
			var tilt := Vector3(rng.randf_range(-.3, .3), rng.randf_range(-.6, .6), .27)
			box(f, Vector3(x, height * .46, z), Vector3(.57, height, .56), LEAVES[rng.randi() % 4], false, tilt)
			var blossom := Vector3(x + rng.randf_range(-.08, .08), height + .051, z)
			var color: Color = BLOOMS[(i / 3 + row + seed_index) % 4]
			var axis := Vector3(.57 + row * .45, tilt.y, .21)
			cylinder(f, blossom, .108, .16, color, axis, .185)
			cylinder(f, blossom + Basis.from_euler(axis).y * .09, .068, .043, BARK, axis)


func _nameplate(f: Transform3D) -> void:
	box(f, Vector3(0, 1.56, 7.17), Vector3(5.66, 1.12, .56), BARK)
	box(f, Vector3(0, 1.56, 7.47), Vector3(5.55, 1.02, .10), BRASS)
	box(f, Vector3(0, 1.56, 7.53), Vector3(5.39, .87, .05), NAVY)
	label(f, Vector3(0, 1.56, 7.58), "빅 텍스", Vector2(3.35, 1.03), PORCELAIN)
	for x: float in [-2.18, 2.18]:
		_star(f, Vector3(x, 1.56, 7.58), .32, BRASS)


func _arcade(lamps: PackedVector3Array) -> void:
	for i in lamps.size():
		var f := pose(lamps[i])
		_lamp(f, i)
		if i == 0:
			continue
		# Keep both approaches open. Only the flank posts share a cable.
		var start := pose(lamps[i - 1]).origin + Vector3.UP * 5.43
		var end := f.origin + Vector3.UP * 5.43
		var a := start
		for j in 18:
			var t := (j + 1) / 18.0
			var b := start.lerp(end, t) + Vector3.DOWN * 4.1 * t * (1.0 - t)
			beam(Transform3D.IDENTITY, a, b, .039, IRON)
			var tint: Color = [SCARLET, YELLOW, PORCELAIN, GREEN, NAVY][(i + j) % 5]
			pennant(Transform3D.IDENTITY, a.lerp(b, .10), a.lerp(b, .90), .66, tint)
			if j != 17:
				cylinder(Transform3D.IDENTITY, b + Vector3.DOWN * .10, .041, .20, IRON)
				cylinder(Transform3D.IDENTITY, b + Vector3.DOWN * .255, .084, .14, BULB, Vector3.ZERO, .057)
			a = b


func _lamp(f: Transform3D, index: int) -> void:
	# Planters anchor the uprights. The centre of each banner sits over its pole.
	box(f, Vector3(0, .43, 0), Vector3(1.88, .82, 1.48), BARK, true)
	box(f, Vector3(0, .44, 0), Vector3(1.91, .55, 1.51), OAK)
	box(f, Vector3(0, .82, 0), Vector3(2, .15, 1.58), LINEN)
	_garden(f.translated_local(Vector3(0, .88, .03)), 4, index)
	cylinder(f, Vector3(0, 3.21, 0), .116, 4.94, IRON)
	block(f, Vector3(0, 3.21, 0), Vector3(.23, 4.94, .23))
	for h: float in [1.38, 4.68, 5.32]:
		cylinder(f, Vector3(0, h, 0), .18, .14, BRASS)
	cylinder(f, Vector3(0, 5.60, 0), .23, .27, IRON, Vector3.ZERO, .43)
	cylinder(f, Vector3(0, 5.98, 0), .32, .59, BULB, Vector3.ZERO, .4)
	cylinder(f, Vector3(0, 6.43, 0), .56, .34, IRON, Vector3.ZERO, .16)
	cylinder(f, Vector3(0, 6.70, 0), .135, .26, BRASS, Vector3.ZERO, .016)
	box(f, Vector3(0, 4.42, 0), Vector3(1.86, .115, .48), BRASS)
	for angle: float in [0.0, PI]:
		var banner := f.rotated_local(Vector3.UP, angle)
		box(banner, Vector3(0, 3.58, .164), Vector3(1.51, 1.58, .06), NAVY)
		_star(banner, Vector3(0, 3.58, .21), .584)
		for side: float in [-1, 1]:
			var tint := PORCELAIN if side < 0.0 else SCARLET
			box(banner, Vector3(.3775 * side, 2.305, .164), Vector3(.755, .98, .06), tint)
			pennant(banner, Vector3(.3775 * side - .3775, 1.82, .188),
				Vector3(.3775 * side + .3775, 1.82, .188), .32, tint)


func _park_bench(f: Transform3D) -> void:
	for x: float in [-1.46, 1.46]:
		for z: float in [-.31, .31]:
			box(f, Vector3(x, .41, z), Vector3(.13, .77, .13), IRON)
		box(f, Vector3(x, .83, 0), Vector3(.16, .11, .91), IRON)
		box(f, Vector3(x, .86, -.36), Vector3(.11, .98, .13), IRON, false, Vector3(-.16, 0, 0))
	for j in 4:
		box(f, Vector3(0, .57, -.24 + j * .175), Vector3(3.42, .11, .153), CEDAR)
	for j in 3:
		box(f, Vector3(0, .805 + .20 * j, -.28 - j * .033), Vector3(3.42, .176, .10), OAK)
	block(f, Vector3(0, .37, 0), Vector3(3.38, .52, .76))
	block(f, Vector3(0, .97, -.31), Vector3(3.38, .68, .13), Vector3(-.16, 0, 0))


func _paving_height(at: Vector3) -> float:
	var p := Vector2(at.x, at.z) - monument
	# Match the stepped paving underneath the new brick pattern.
	if (p / Vector2(19, 17)).length_squared() < 1.0:
		return .060
	return .057 if (p / Vector2(25, 23)).length_squared() < 1.0 else .044


func _on_paving(item: Vector3) -> Transform3D:
	var f := pose(item)
	f.origin.y = _paving_height(f.origin)
	return f


func _aftermath() -> void:
	# The spilled food and paper stay put. The empty containers can move.
	# Keep all scatter independent of the gameplay RNG.
	var rng := RandomNumberGenerator.new()
	rng.seed = 19361
	for item in fruit_crates:
		_fallen_crate(_on_paving(item), rng)
	for item in tipped_bins:
		_fallen_bin(_on_paving(item))
	for item in popcorn:
		_popcorn_spill(_on_paving(item), rng)
	for item in trays:
		_dropped_fries(_on_paving(item), rng)
	for i in lost_cups.size():
		_soda(_on_paving(lost_cups[i]), SALE[i % SALE.size()])
	for i in paper_drifts.size():
		_scraps(pose(paper_drifts[i]), rng, i % 3 != 1)
	for i in [0, 3, 4]:
		var seat := pose(benches[i]).translated_local(Vector3(.82, .625, .045))
		_soda(seat.rotated_local(Vector3.UP, 1.64), SALE[i % 4])


func _fallen_crate(f: Transform3D, rng: RandomNumberGenerator) -> void:
	# Open side facing the fruit trail. This is a slatted market crate,
	# separate from the interactive shipping crates.
	block(f, Vector3(0, .45, 0), Vector3(1.36, .90, .82))
	box(f, Vector3(0, .45, -.37), Vector3(1.34, .86, .075), BARK)
	for side: float in [-1, 1]:
		for z: float in [-.32, .32]:
			box(f, Vector3(side * .59, .45, z), Vector3(.1, .86, .10), BARK)
		for n in 4:
			box(f, Vector3(side * .65, .13 + .21 * n, 0), Vector3(.06, .169, .82), OAK)
			box(f, Vector3(0, .45 + side * .414, -.3 + n * .2), Vector3(1.34, .074, .175), OAK)
		box(f, Vector3(side * .687, .46, -.02), Vector3(.025, .29, .47), LINEN)
		_star(f.rotated_local(Vector3.UP, side * PI * .5), Vector3(side * .02, .46, .705), .125, NAVY)
	beam(f, Vector3(-.65, .87, .42), Vector3(.19, .72, .44), .096, BARK)
	var pile := PackedVector2Array()
	for i in 34:
		var z := -.10 + pow(rng.randf(), 1.6) * 3.75
		var pos := Vector2(rng.randf_range(-1, 1) * (.42 + z * .41), z)
		var close := false
		for other in pile:
			if pos.distance_squared_to(other) < .105:
				close = true
				break
		if close:
			continue
		pile.append(pos)
		var center := Vector3(pos.x, .143 + (.075 if z < .46 else 0.0), pos.y)
		var turn := Vector3(rng.randf_range(-.9, .9), z * 4, rng.randf_range(-.75, .75))
		var fruit := f * Transform3D(Basis.from_euler(turn), center)
		_orchard_fruit(fruit, FRUIT[rng.randi_range(0, 2)])


func _fallen_bin(f: Transform3D) -> void:
	# A rolled rim, dark mouth and separate lid make the open end readable.
	var hub := Vector3(0, .51, 0)
	block(f, hub, Vector3(.93, .93, 1.25))
	cylinder(f, hub, .44, 1.19, GREEN, FRONT, .48)
	for z: float in [-.56, .43, .59]:
		cylinder(f, hub + Vector3.BACK * z, .51, .062, IRON, FRONT)
	cylinder(f, hub + Vector3.BACK * .628, .434, .021, Color("191f20"), FRONT)
	cylinder(f, Vector3(-1.05, .063, .54), .52, .123, GREEN, Vector3.ZERO, .42)
	box(f, Vector3(-1.05, .15, .54), Vector3(.29, .089, .086), IRON)
	for i in 5:
		var at := Vector3(sin(i * 3.7) * .48, .18, .88 + i * .29)
		box(f, at, Vector3(.39, .25, .35), [LINEN, BARK, PORCELAIN][i % 3], false, Vector3(.28, i, .32))
	_soda(f.translated_local(Vector3(.86, 0, 1.3)).rotated_local(Vector3.UP, .7), SCARLET)


func _popcorn_spill(f: Transform3D, rng: RandomNumberGenerator) -> void:
	# Striped paper carton on its side with a crushed lip.
	var site := f
	f = _start_container("Popcorn", LooseProp.Kind.CARTON, site)
	box(f, Vector3(0, .26, -.317), Vector3(.62, .49, .033), RED)
	for side: float in [-1, 1]:
		box(f, Vector3(.302 * side, .26, .025), Vector3(.035, .49, .7), PORCELAIN)
		box(f, Vector3(.324 * side, .26, .025), Vector3(.011, .24, .7), SCARLET)
		for i in 7:
			var length := rng.randf_range(.65, .74)
			box(f, Vector3((i - 3) * .09, .26 + side * .24, length * .5 - .32),
				Vector3(.09, .035, length), SCARLET if i % 2 == 0 else PORCELAIN)
	_finish_container()
	f = site
	for i in 40:
		var z := .08 + pow(rng.randf(), 2.1) * 2.30
		var x := rng.randf_range(-1, 1) * (.22 + z * .32)
		var at := Vector3(x, .058 + maxf(0, .73 - z) * rng.randf() * .37, z)
		var kernel := f * Transform3D(Basis(Vector3.UP, i * 2.4), at)
		_piece(kernel, LINEN if i % 3 else BRASS, KERNEL)
		_piece(kernel.translated_local(Vector3(.044, .026, -.01)), PORCELAIN, KERNEL)


func _dropped_fries(f: Transform3D, rng: RandomNumberGenerator) -> void:
	var site := f
	f = _start_container("Fries", LooseProp.Kind.CARTON, site)
	box(f, Vector3(0, .025, 0), Vector3(.51, .04, .63), PORCELAIN)
	box(f, Vector3(0, .13, -.29), Vector3(.51, .21, .04), RED)
	for side: float in [-1, 1]:
		box(f, Vector3(side * .26, .10, 0), Vector3(.041, .20, .63), SCARLET, false, Vector3(0, 0, -.26 * side))
	box(f, Vector3(0, .20, -.085), Vector3(.59, .039, .46), SCARLET, false, Vector3(.1, 0, 0))
	_star(f.rotated_local(Vector3.RIGHT, -PI * .5), Vector3(0, .08, .231), .135)
	_finish_container()
	f = site
	for i in 15:
		var z := .19 + rng.randf() * 1.52
		var splay := clampf(z - .3, .0, 1.0)
		var x := rng.randf_range(-1, 1) * (.16 + splay * .55)
		var tilt := Vector3(.015, rng.randf_range(-1.8, 1.8) * splay, .16)
		box(f, Vector3(x, .086 if z < .52 else .039, z), Vector3(.061, .065, rng.randf_range(.28, .47)),
			BRASS if i % 3 == 0 else Color("ffd35e"), false, tilt)


func _soda(f: Transform3D, tint: Color) -> void:
	var cup := f.translated_local(Vector3(0, .16, 0)).rotated_local(Vector3.RIGHT, 1.46)
	_cup_art(_start_container("Cup" + tint.to_html(false), LooseProp.Kind.CUP, cup), tint)
	_finish_container()


# Use the same shapes as the editor preview. At runtime combine the pieces
# once in local coordinates so they leave no baked paint or shade behind.
func _start_container(id: String, type: LooseProp.Kind, frame: Transform3D) -> Transform3D:
	if Engine.is_editor_hint():
		return frame
	if not _containers.has(id):
		_containers[id] = ContainerBatch.new()
		_containers[id].kind = type
		_surface = SurfaceTool.new()
		_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_current = _containers[id]
	_current.sites.append(frame)
	return Transform3D.IDENTITY


func _finish_container() -> void:
	if _surface:
		_surface.generate_normals()
		_surface.index()
		_current.mesh = _surface.commit()
		_surface = null
	_current = null


func register_surfaces(fair: Node3D) -> void:
	super(fair)
	var count := 0
	for group: ContainerBatch in _containers.values():
		count += group.sites.size()
	if count == 0:
		return
	var shadows := LooseProp.contact_layer(self, count)
	var index := 0
	for id in _containers:
		var group := _containers[id]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = group.mesh
		batch.instance_count = group.sites.size()
		var view := MultiMeshInstance3D.new()
		view.name = id
		view.multimesh = batch
		view.material_override = fair._paint["fair_palette"]
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_end = 52.
		view.visibility_range_end_margin = 4.
		add_child(view)
		for i in group.sites.size():
			var prop := LooseProp.new()
			prop.name = "%s%d" % [id, i]
			add_child(prop)
			prop.build_plaza(group.kind, global_transform * group.sites[i], batch, i, shadows, index)
			prop.register_paint(fair, sector)
			index += 1
	_containers.clear()


func _piece(placement: Transform3D, tint: Color, shape: int) -> void:
	if not _current:
		super(placement, tint, shape)
	elif _surface:
		_surface.set_color(tint)
		for point in _shape(shape).get_faces():
			_surface.add_vertex(placement * point)


func _cup_art(cup: Transform3D, tint: Color) -> void:
	cylinder(cup, Vector3.ZERO, .132, .46, tint, Vector3.ZERO, .178)
	cylinder(cup, Vector3(0, -.175, 0), .144, .049, PORCELAIN)
	cylinder(cup, Vector3(0, .22, 0), .196, .051, PORCELAIN)
	cylinder(cup, Vector3(0, .26, 0), .161, .044, LINEN)
	beam(cup, Vector3(0, .28, 0), Vector3(.045, .55, -.08), .031, SCARLET)
	_star(cup.rotated_local(Vector3.UP, PI), Vector3(0, .024, .163), .094)


func _scraps(f: Transform3D, rng: RandomNumberGenerator, programme: bool) -> void:
	# Paper catches against furniture with lighter scraps carried farther.
	for i in rng.randi_range(8, 15):
		var item := f.translated_local(Vector3(rng.randf_range(-1.05, 1.05), 0, rng.randf_range(-.7, 2.5)))
		item.origin.y = _paving_height(item.origin) + .01
		item = item.rotated_local(Vector3.UP, rng.randf_range(-PI, PI))
		if i == 0 and programme:
			# A folded fair programme.
			box(item, Vector3(0, .008, 0), Vector3(.49, .015, .64), LINEN)
			box(item, Vector3(0, .022, -.056), Vector3(.43, .015, .46), NAVY)
			box(item, Vector3(0, .022, .232), Vector3(.43, .015, .07), SCARLET)
			_star(item.rotated_local(Vector3.RIGHT, -PI * .5), Vector3(0, .06, .04), .192)
		elif i < 4:
			var fold := .5 + .35 * cos(item.origin.x * 9.0)
			box(item, Vector3(0, .025, 0), Vector3(.31, .018, .24), PORCELAIN, false, Vector3(.20, 0, 0))
			var corner := Vector3(.015, .062 * sin(fold), .118 + .062 * cos(fold))
			box(item, corner, Vector3(.265, .018, .124), LINEN, false, Vector3(-fold, 0, 0))
		else:
			box(item, Vector3.ZERO, Vector3(.079, .017, rng.randf_range(.11, .255)), SALE[i % 4], false, Vector3(.08, 0, .04))


func _star(f: Transform3D, at: Vector3, radius: float, tint := PORCELAIN) -> void:
	_piece(f * Transform3D(Basis.from_scale(Vector3.ONE * radius), at), tint, STAR)


func _shape(kind: int) -> Mesh:
	if kind == KERNEL:
		var kernel := SphereMesh.new()
		kernel.radius = .054
		kernel.height = .114
		kernel.radial_segments = 6
		kernel.rings = 2
		return kernel
	if kind != STAR and kind != FAN:
		return super(kind)
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := 10 if kind == STAR else 16
	for i in points:
		cloth.add_vertex(Vector3.ZERO)
		for j in [i, i + 1]:
			if kind == STAR:
				var angle := TAU * float(j) / points
				cloth.add_vertex(Vector3(sin(angle), cos(angle), 0) * (1.0 if j % 2 == 0 else .382))
			else:
				var angle := PI * float(j) / points
				cloth.add_vertex(Vector3(cos(angle), -sin(angle), 0))
	cloth.generate_normals()
	return cloth.commit()
