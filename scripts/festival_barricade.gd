extends RefCounted

const STONE := &"CollapsedStoneWall"
const TIMBER := &"BrokenFestivalBarrier"
const BOARDS := &"BrokenBoards"
const CART := &"OverturnedHandcart"
const CRATE := &"TomatoCrateWreck"
const BARRELS := &"MarketBarrels"
const RUBBLE := &"Rubble"
const MODELS := [STONE, TIMBER, BOARDS, CART, CRATE, BARRELS, RUBBLE]

static var _meshes: Dictionary[StringName, Mesh] = {}
static var _finishes := {}


class Piece:
	var mesh: Mesh
	var position: Vector3
	var rotation: Vector3
	var size: Vector3

	func visual_transform() -> Transform3D:
		var bounds := mesh.get_aabb()
		var scale_factor := size / bounds.size
		return Transform3D(Basis.from_scale(scale_factor), -bounds.get_center() * scale_factor)


static func material() -> Material:
	return TomatinaVillageArt.finish_for(String(STONE), _finishes)


# Local X runs along the roadblock, local Z points toward the visible apron.
static func pile(width: float, tall: bool, seed: int) -> Array[Piece]:
	_load_meshes()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var pieces: Array[Piece] = []
	var divisions := maxi(1, roundi(width / 3.5))
	var spacing := width / divisions
	for index in divisions:
		var x := -width * .5 + spacing * (index + .5)
		var z := rng.randf_range(-.33, .33)
		_add(pieces, STONE, Vector3(x, 0, z), Vector3(spacing * 1.24, 1.62, 2.55), rng, .13)
		_add(pieces, [CART, TIMBER, CRATE, TIMBER][(index + seed) % 4],
			Vector3(x + rng.randf_range(-.32, .32), 1.0, z - .23),
			Vector3(spacing * 1.16, rng.randf_range(1.55, 2.4), 1.8), rng, .25)
		_add(pieces, RUBBLE, Vector3(x + .25, 0, 1.72 + z),
			Vector3(spacing * .95, .62, 1.48), rng, .22)
		_add(pieces, [BOARDS, CRATE, BARRELS][(index + seed) % 3],
			Vector3(x - .3, .05, z + 1.17), Vector3(spacing * .68, .83, 1.16), rng, .31)
		if tall:
			_add(pieces, STONE, Vector3(x, .17, z - 1.14),
				Vector3(spacing * 1.22, 2.5, 2.2), rng, .12)
			_add(pieces, TIMBER if index % 3 else STONE,
				Vector3(x - .25, 2.12, z - 1.15),
				Vector3(spacing * 1.19, rng.randf_range(1.6, 2.35), 2.05), rng, .21)
			_add(pieces, [BOARDS, CRATE, STONE][index % 3],
				Vector3(x + .2, rng.randf_range(3.28, 3.63), z - .84),
				Vector3(spacing * .88, rng.randf_range(.78, 1.86), 1.62), rng, .32)
	return pieces


static func _add(pieces: Array[Piece], model: StringName, base: Vector3, size: Vector3,
		rng: RandomNumberGenerator, tilt: float) -> void:
	var piece := Piece.new()
	piece.mesh = _meshes[model]
	piece.size = size
	piece.rotation = Vector3(rng.randf_range(-tilt, tilt), rng.randf_range(-.48, .48),
		rng.randf_range(-tilt, tilt))
	var basis := Basis.from_euler(piece.rotation)
	var height := absf(basis.x.y) * size.x + absf(basis.y.y) * size.y + absf(basis.z.y) * size.z
	piece.position = base + Vector3.UP * height * .5
	pieces.append(piece)


static func _load_meshes() -> void:
	if not _meshes.is_empty():
		return
	var kit := (load(TomatinaVillageArt.KIT_PATH) as PackedScene).instantiate()
	for model: StringName in MODELS:
		var source := kit.find_child(String(model), true, false) as MeshInstance3D
		_meshes[model] = source.mesh
	kit.free()
