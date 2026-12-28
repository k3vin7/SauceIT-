extends RefCounted

const ACTOR_MASK := StageBoundary.GUARD_MASK
const WALL_HEIGHT := 18.0
const WALL_DEPTH := 0.34
const PANEL_LENGTH := 3.0
const MAX_PANELS_PER_BATCH := 24
const MODEL := "res://assets/props/Stage3_GardenFence/Stage3_GardenFence.glb"
const SECTORS := preload("res://scripts/texas_fair_sectors.gd")
const BARRICADE := preload("res://scripts/festival_barricade.gd")

# Closed outlines follow the outer playable edge of each loaded scene.
# Coordinates are XZ in order: entrance/shelter, exhibits, livestock, midway, stadium.
const OUTLINES := [
	[
		Vector2(-57, 347), Vector2(-62, 253), Vector2(-76, 240), Vector2(-80, 200),
		Vector2(-70, 173), Vector2(-32, 155), Vector2(-28, 137), Vector2(-24, 135),
		Vector2(-24, 105), Vector2(24, 105), Vector2(24, 135), Vector2(28, 137),
		Vector2(32, 155), Vector2(70, 173), Vector2(80, 200), Vector2(76, 240),
		Vector2(65, 256), Vector2(57, 347),
	],
	[
		Vector2(-24, 110), Vector2(-40, 100), Vector2(-57, 98), Vector2(-60, 79),
		Vector2(-143, 79), Vector2(-148, 94), Vector2(-148, 169), Vector2(-60, 170),
		Vector2(-31, 145), Vector2(-24, 130),
	],
	[
		Vector2(-24, 105), Vector2(-35, 96), Vector2(-56, 93), Vector2(-69, 75),
		Vector2(-112, 75), Vector2(-115, -25), Vector2(-3, -25), Vector2(-3, 95),
		Vector2(-6, 105),
	],
	[
		Vector2(24, 108), Vector2(38, 88), Vector2(64, 81), Vector2(124, 77),
		Vector2(143, 91), Vector2(143, 173), Vector2(70, 176), Vector2(36, 153),
		Vector2(24, 130),
	],
	[
		Vector2(6, 105), Vector2(24, 105), Vector2(25, 87), Vector2(53, 77),
		Vector2(60, 57), Vector2(138, 56), Vector2(159, 20), Vector2(157, -54),
		Vector2(25, -56), Vector2(7, -25), Vector2(3, 50),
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


static func build(parent: Node3D, sector: int, palette: Material) -> void:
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

		# The refuge facade supplies the visible boundary on these edges.
		var rear_wall := start.y == SECTORS.REAR_WALL_Z and finish.y == start.y
		var side_wall := absf(start.x) == SECTORS.SIDE_WALL_X and finish.x == start.x
		if rear_wall or side_wall:
			continue
		var panels := maxi(1, roundi(length / PANEL_LENGTH))
		var spacing := length / panels
		var panel_basis := Basis(Vector3.UP, angle).scaled_local(Vector3(spacing / PANEL_LENGTH, 1, 1))
		var span := _road_span(sector, start, finish, panels)
		_add_fence_panels(parent, mesh, panel_basis, start, direction, panels, 0, span.x)
		_add_fence_panels(parent, mesh, panel_basis, start, direction, panels, span.y, panels)
	_add_barricade_batches(parent, barricade_placements(sector), palette)


static func barricade_placements(sector: int) -> Dictionary:
	var batches := {}
	var outline := playable_outline(sector)
	for index in outline.size():
		var start := outline[index]
		var finish := outline[(index + 1) % outline.size()]
		var direction := finish - start
		var length := direction.length()
		var panels := maxi(1, roundi(length / PANEL_LENGTH))
		var span := _road_span(sector, start, finish, panels)
		if span.x == span.y:
			continue
		# The two side courts wind in opposite directions. Face the visitor.
		var basis := Basis(Vector3.UP, atan2(-direction.y, direction.x))
		var center := (start + finish) * .5
		if not contains(sector, Vector3(center.x, 0, center.y) + basis.z):
			basis = basis.rotated(Vector3.UP, PI)
		basis = basis.scaled_local(Vector3(length / (panels * PANEL_LENGTH), 1, 1))
		for i in range(span.x, span.y):
			var at := start + direction * ((i + .5) / panels)
			var frame := Transform3D(basis, Vector3(at.x, 0, at.y))
			BARRICADE.add_panel(batches, frame, i - span.x, span.y - span.x)
	return batches


# Half-open range of bays on the former roads. Both fence styles use the
# original continuous boundary, including at the two end posts.
static func _road_span(sector: int, start: Vector2, finish: Vector2, panels: int) -> Vector2i:
	var center: float
	if sector == 0 and (start == Vector2(-70, 173) or start == Vector2(32, 155)):
		center = start.distance_to(finish) * .5
	elif (sector == 1 and start == Vector2(-148, 94)) or (sector == 3 and start == Vector2(143, 91)):
		center = 120. - start.y
	else:
		return Vector2i(panels, panels)
	var spacing := start.distance_to(finish) / panels
	return Vector2i(maxi(0, floori((center - 11.) / spacing)), mini(panels, ceili((center + 11.) / spacing)))


static func _add_fence_panels(parent: Node3D, mesh: Mesh, panel_basis: Basis, start: Vector2,
		direction: Vector2, panels: int, start_panel: int, end_panel: int) -> void:
	for first in range(start_panel, end_panel, MAX_PANELS_PER_BATCH):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = mini(MAX_PANELS_PER_BATCH, end_panel - first)
		for index_in_batch in batch.instance_count:
			var progress := (first + index_in_batch + 0.5) / panels
			var point := start + direction * progress
			batch.set_instance_transform(index_in_batch, Transform3D(panel_basis, Vector3(point.x, 0, point.y)))
		var visible_fence := MultiMeshInstance3D.new()
		visible_fence.multimesh = batch
		parent.add_child(visible_fence)


static func _add_barricade_batches(parent: Node3D, batches: Dictionary, finish: Material) -> void:
	if batches.is_empty():
		return
	var barricade := Node3D.new()
	barricade.name = "SurvivorBarricade"
	parent.add_child(barricade)
	for mesh: Mesh in batches:
		var transforms: Array = batches[mesh]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = transforms.size()
		for index in transforms.size():
			batch.set_instance_transform(index, transforms[index])
		var visual := MultiMeshInstance3D.new()
		visual.multimesh = batch
		visual.name = mesh.resource_name
		visual.material_override = finish
		barricade.add_child(visual)


static func _get_panel_mesh() -> Mesh:
	if _panel_mesh != null:
		return _panel_mesh
	var scene := load(MODEL) as PackedScene
	var source := scene.instantiate()
	var panel: MeshInstance3D = source.find_children("*", "MeshInstance3D", true, false)[0]
	# Keep the sandstone and the original imported resource intact.
	_panel_mesh = panel.mesh.duplicate()
	for i in _panel_mesh.get_surface_count():
		var slot := _panel_mesh.surface_get_material(i) as BaseMaterial3D
		if slot and slot.resource_name in ["Iron", "RaisedIron"]:
			_panel_mesh.surface_set_material(i, preload("res://scripts/prop_metal.gd").from_surface(slot))
	source.free()
	return _panel_mesh
