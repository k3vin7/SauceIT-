extends RefCounted

const ACTOR_MASK := TomatinaMap.BOUNDARY_GUARD_MASK
const WALL_HEIGHT := 18.0
const WALL_DEPTH := 0.34
const PANEL_LENGTH := 3.0
const MAX_PANELS_PER_BATCH := 24
const MODEL := "res://assets/props/Stage3_GardenFence/Stage3_GardenFence.glb"
const SECTORS := preload("res://scripts/texas_fair_sectors.gd")

# Closed outlines follow the outer playable edge of each loaded scene.
# Coordinates are XZ in order: entrance/shelter, exhibits, livestock, midway, stadium.
const OUTLINES := [
	[
		Vector2(-24, 453), Vector2(-24, 419), Vector2(-57, 418), Vector2(-62, 253),
		Vector2(-76, 240), Vector2(-80, 200), Vector2(-68, 164), Vector2(SECTORS.WEST_GATE_X, 147),
		Vector2(SECTORS.WEST_GATE_X, 108), Vector2(-76, 86),
		Vector2(-53, SECTORS.NORTH_GATE_Z), Vector2(62, SECTORS.NORTH_GATE_Z), Vector2(76, 86),
		Vector2(SECTORS.EAST_GATE_X, 105), Vector2(SECTORS.EAST_GATE_X, 154),
		Vector2(68, 164), Vector2(80, 200), Vector2(76, 240),
		Vector2(65, 256), Vector2(57, 418), Vector2(24, 419), Vector2(24, 453),
	],
	[
		Vector2(SECTORS.WEST_GATE_X, 104), Vector2(-117, 113), Vector2(-164, 116), Vector2(-197, 106),
		Vector2(-255, 85), Vector2(-315, 80), Vector2(-393, 85), Vector2(-404, 41),
		Vector2(-426, 7), Vector2(-424, -53), Vector2(-469, -85), Vector2(-488, -89),
		Vector2(-492, -158), Vector2(-670, -166), Vector2(-688, -46), Vector2(-682, 325),
		Vector2(-311, 324), Vector2(-305, 165), Vector2(-256, 151), Vector2(-207, 177),
		Vector2(-136, 174), Vector2(SECTORS.WEST_GATE_X, 155),
	],
	[
		Vector2(-23, SECTORS.NORTH_GATE_Z), Vector2(-57, SECTORS.NORTH_GATE_Z),
		Vector2(-83, 12), Vector2(-118, -22),
		Vector2(-168, -47), Vector2(-227, -75), Vector2(-258, -137), Vector2(-377, -143),
		Vector2(-542, -145), Vector2(-545, -480), Vector2(-68, -480), Vector2(-67, -147),
		Vector2(-198, -139), Vector2(-176, -116), Vector2(-149, -107), Vector2(-88, -77),
		Vector2(-62, -44), Vector2(-30, 0),
	],
	[
		Vector2(SECTORS.EAST_GATE_X, 104), Vector2(114, 107), Vector2(150, 125), Vector2(199, 122),
		Vector2(270, 83), Vector2(343, 111), Vector2(391, 96), Vector2(434, 84),
		Vector2(486, 87), Vector2(537, 50), Vector2(576, 31), Vector2(680, 30),
		Vector2(756, 90), Vector2(797, 155), Vector2(789, 268), Vector2(748, 316),
		Vector2(718, 380), Vector2(676, 411), Vector2(540, 417), Vector2(493, 368),
		Vector2(407, 350), Vector2(348, 329), Vector2(307, 252), Vector2(309, 192),
		Vector2(281, 148), Vector2(225, 181), Vector2(141, 185), Vector2(SECTORS.EAST_GATE_X, 155),
	],
	[
		Vector2(34, SECTORS.NORTH_GATE_Z), Vector2(58, SECTORS.NORTH_GATE_Z),
		Vector2(64, 75), Vector2(120, 43), Vector2(173, 6),
		Vector2(237, -34), Vector2(290, -62), Vector2(357, -109), Vector2(467, -130),
		Vector2(559, -153), Vector2(633, -209), Vector2(657, -283), Vector2(654, -337),
		Vector2(624, -395), Vector2(561, -432), Vector2(471, -462), Vector2(374, -464),
		Vector2(299, -439), Vector2(248, -400), Vector2(222, -335), Vector2(227, -261),
		Vector2(250, -206), Vector2(280, -176), Vector2(280, -147), Vector2(245, -114),
		Vector2(188, -84), Vector2(128, -48), Vector2(73, -5),
		Vector2(44, 22),
	],
]

static var _panel_mesh: Mesh
static var _polygons: Dictionary[int, PackedVector2Array] = {}


static func playable_outline(sector: int) -> PackedVector2Array:
	if not _polygons.has(sector):
		_polygons[sector] = PackedVector2Array(OUTLINES[sector])
	return _polygons[sector]


static func contains(sector: int, position: Vector3) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(position.x, position.z), playable_outline(sector))


static func build(parent: Node3D, sector: int) -> void:
	var boundary := StaticBody3D.new()
	boundary.name = "GardenFenceBoundary"
	boundary.collision_layer = ACTOR_MASK
	boundary.collision_mask = 0
	parent.add_child(boundary)
	var outline := playable_outline(sector)
	var mesh := _get_panel_mesh()
	for index in outline.size():
		var start: Vector2 = outline[index]
		var finish: Vector2 = outline[(index + 1) % outline.size()]
		var direction := finish - start
		var length := direction.length()
		var angle := atan2(-direction.y, direction.x)
		var center := (start + finish) * 0.5

		var wall := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		# Extend past each elbow so the actor collision has no corner seam.
		shape.size = Vector3(length + WALL_DEPTH, WALL_HEIGHT, WALL_DEPTH)
		wall.shape = shape
		wall.position = Vector3(center.x, WALL_HEIGHT * 0.5 - 0.1, center.y)
		wall.rotation.y = angle
		boundary.add_child(wall)

		var cuts: Array[float] = [0.0, length]
		for id in range(1, SECTORS.NAMES.size()):
			var door := SECTORS.door(0, id)
			var point := Vector2(door.x, door.z)
			var along := (point - start).dot(direction / length)
			var half_width := SECTORS.FRAME_WIDTH / 2.0
			if along > half_width and along < length - half_width \
					and absf((point - start).cross(direction / length)) < .01:
				cuts.append(along - half_width)
				cuts.append(along + half_width)
		cuts.sort()
		for span in range(0, cuts.size(), 2):
			_add_panels(parent, mesh, start + direction.normalized() * cuts[span],
				direction.normalized() * (cuts[span + 1] - cuts[span]), angle)


static func _add_panels(parent: Node3D, mesh: Mesh, start: Vector2, direction: Vector2, angle: float) -> void:
	var length := direction.length()
	var panels := maxi(1, roundi(length / PANEL_LENGTH))
	var spacing := length / panels
	var panel_basis := Basis(Vector3.UP, angle).scaled_local(Vector3(spacing / PANEL_LENGTH, 1, 1))
	for first in range(0, panels, MAX_PANELS_PER_BATCH):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = mini(MAX_PANELS_PER_BATCH, panels - first)
		for index_in_batch in batch.instance_count:
			var progress := (first + index_in_batch + 0.5) / panels
			var point := start + direction * progress
			batch.set_instance_transform(index_in_batch, Transform3D(panel_basis, Vector3(point.x, 0, point.y)))
		var visible_fence := MultiMeshInstance3D.new()
		visible_fence.multimesh = batch
		parent.add_child(visible_fence)


static func _get_panel_mesh() -> Mesh:
	if _panel_mesh != null:
		return _panel_mesh
	var scene := load(MODEL) as PackedScene
	var source := scene.instantiate()
	var panel: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	_panel_mesh = panel.mesh
	source.free()
	return _panel_mesh
