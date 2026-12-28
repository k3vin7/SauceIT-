class_name ContaminableObject
extends StaticBody3D

## Box obstacle whose six faces each carry their own contamination grid, drawn
## on their own quad. Same grid code and same shader as the floor; walls are
## purely visual and are never queried for slipping.

# Per face: outward normal, u axis, v axis. Chosen so u.cross(v) == normal.
const FACE_BASIS := [
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
]

@export var size := Vector3(5.0, 2.2, 0.18)
@export var body_color := Color("8e6f63")
## Collision/paint can stay active behind an authored prop whose own mesh is
## the visible surface.  Ordinary walls keep rendering their generated quads.
@export var visible_surface := true
var paint_only := false
var metal_finish := false
var lazy_paint := false
## Prop-only footprint bevel; ordinary walls retain exact box collision.
var collision_corner_cut := 0.0
## 비어 있지 않으면 충돌은 상자가 아니라 이 삼각형들이다(세 점씩, 이 벽 기준 좌표).
## 자국 칠하기와 `size`는 그대로 상자를 쓴다.
var collision_faces := PackedVector3Array()

@export_group("Contamination Grid")
@export_range(0.05, 0.5, 0.005, "suffix:m") var cell_size := 0.1
@export_range(0.05, 1.5, 0.01, "suffix:m") var brush_radius := 0.4
@export var mayo_color := Color("fff0a8")

var grids: Array[ContaminationGrid] = []
var _paint_faces: Array[MeshInstance3D] = []


func _ready() -> void:
	add_to_group("mayo_wall")
	# What the strand looks for: anything it can mark, walls and bodies alike.
	add_to_group("mayo_contaminable")
	_rebuild()


func _process(_delta: float) -> void:
	for grid in grids:
		if grid != null:
			grid.upload_if_dirty()
	set_process(false)


func configure(new_cell_size: float, new_brush_radius: float) -> void:
	var grid_changed := not is_equal_approx(cell_size, new_cell_size)
	cell_size = new_cell_size
	brush_radius = new_brush_radius
	if grid_changed and is_node_ready():
		_rebuild()


## Marks the impact on whichever face `world_normal` points out of. Called when
## the raycast hits, not when a point lands, so the stain does not depend on how
## long the strand point survives.
## Returns (face, cell_x, cell_y) for the splat, or (-1, -1, -1) if it missed.
## The floor's note on why the centre cell alone goes over the wire applies here
## too; `paint_mayo_cell` is the replay side.
func paint_mayo(world_position: Vector3, world_normal: Vector3,
		kind := ContaminationGrid.KIND_MAYO, brush := ContaminationGrid.BRUSH_POOL) -> Vector3i:
	if grids.is_empty():
		return Vector3i(-1, -1, -1)
	var local_normal := (global_transform.basis.inverse() * world_normal).normalized()
	var face := _face_for_normal(local_normal)
	if face < 0:
		return Vector3i(-1, -1, -1)
	var local := to_local(world_position)
	var u_axis: Vector3 = FACE_BASIS[face][1]
	var v_axis: Vector3 = FACE_BASIS[face][2]
	# The brush clips at the face border instead of wrapping around the box
	# edge; a strand hitting a corner marks only the face it hit.
	var cell := _ensure_face(face).paint(Vector2(local.dot(u_axis), local.dot(v_axis)),
		brush_radius, 1, -1, kind, brush)
	if cell.x < 0:
		return Vector3i(-1, -1, -1)
	_queue_face_upload(face)
	return Vector3i(face, cell.x, cell.y)


func paint_mayo_cell(face: int, cell: Vector2i, kind := ContaminationGrid.KIND_MAYO,
		brush := ContaminationGrid.BRUSH_POOL) -> void:
	if face < 0 or face >= grids.size():
		return
	_ensure_face(face).paint_cell(cell, brush_radius, 1, -1, kind, brush)
	_queue_face_upload(face)


func position_brush(world_position: Vector3, world_normal: Vector3, brush: int) -> int:
	var face := _face_for_normal((global_basis.inverse() * world_normal).normalized())
	if face < 0 or face >= grids.size():
		return brush
	var at := to_local(world_position)
	var local := Vector2(at.dot(FACE_BASIS[face][1]), at.dot(FACE_BASIS[face][2]))
	return _ensure_face(face).position_brush(local, brush)


func paint_tangent(world_normal: Vector3, travel: Vector3) -> Vector2:
	var into_face := global_basis.inverse()
	var face := _face_for_normal((into_face * world_normal).normalized())
	if face < 0:
		return Vector2.ZERO
	var local := into_face * travel
	return Vector2(local.dot(FACE_BASIS[face][1]), local.dot(FACE_BASIS[face][2]))


## Washes a round patch of the face that points along `world_normal`.
## Returns (face, cell_x, cell_y)
## when there was anything there to wash, so the patch can be replayed on the
## peers with `wash_cell`; (-1, -1, -1) when it was already clean or missed.
func wash_at(world_position: Vector3, world_normal: Vector3, radius_meters: float) -> Vector3i:
	if grids.is_empty():
		return Vector3i(-1, -1, -1)
	var face := _face_for_normal((global_transform.basis.inverse() * world_normal).normalized())
	if face < 0 or grids[face] == null:
		return Vector3i(-1, -1, -1)
	var local := to_local(world_position)
	var cell := grids[face].cell_of(Vector2(local.dot(FACE_BASIS[face][1]), local.dot(FACE_BASIS[face][2])))
	if not wash_cell(face, cell, radius_meters):
		return Vector3i(-1, -1, -1)
	return Vector3i(face, cell.x, cell.y)


func wash_cell(face: int, cell: Vector2i, radius_meters: float) -> bool:
	if face < 0 or face >= grids.size() or grids[face] == null or not grids[face].erase_disc(cell, radius_meters):
		return false
	_queue_face_upload(face)
	return true


func _queue_face_upload(face: int) -> void:
	if paint_only and visible_surface:
		_paint_faces[face].visible = grids[face].painted_cell_count() > 0
	set_process(true)


func cells_md5() -> String:
	var parts := PackedStringArray()
	for grid in grids:
		var has_mask := grid != null and (not lazy_paint or grid.painted_cell_count() > 0)
		parts.push_back(grid.cells_md5() if has_mask else "")
	return "|".join(parts)


func snapshot_cells(face: int) -> PackedByteArray:
	return grids[face].snapshot() if grids[face] != null else PackedByteArray()


func restore_cells(face: int, cells: PackedByteArray) -> bool:
	if face < 0 or face >= grids.size():
		return false
	if lazy_paint and cells.is_empty():
		if grids[face] != null:
			grids[face].clear()
			_queue_face_upload(face)
		return true
	if not _ensure_face(face).restore_cells(cells):
		return false
	_queue_face_upload(face)
	return true


func face_count() -> int:
	return grids.size()


func painted_face_cell_count(face: int) -> int:
	return grids[face].painted_cell_count() if grids[face] != null else 0


func painted_cell_count() -> int:
	var total := 0
	for grid in grids:
		if grid != null:
			total += grid.painted_cell_count()
	return total


func reset_debug_counters() -> void:
	for grid in grids:
		if grid != null:
			grid.reset_debug_counters()


func debug_paint_calls() -> int:
	var total := 0
	for grid in grids:
		if grid != null:
			total += grid.paint_calls
	return total


func debug_texture_uploads() -> int:
	var total := 0
	for grid in grids:
		if grid != null:
			total += grid.texture_uploads
	return total


func _face_for_normal(local_normal: Vector3) -> int:
	var best := -1
	var best_dot := 0.0
	for i in FACE_BASIS.size():
		var dot: float = local_normal.dot(FACE_BASIS[i][0])
		if dot > best_dot:
			best_dot = dot
			best = i
	return best


func _extent_along(axis: Vector3) -> float:
	return absf(axis.x) * size.x + absf(axis.y) * size.y + absf(axis.z) * size.z


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	grids.clear()
	grids.resize(FACE_BASIS.size())
	_paint_faces.clear()
	_paint_faces.resize(FACE_BASIS.size())
	set_process(false)

	if not lazy_paint:
		for i in FACE_BASIS.size():
			_ensure_face(i)

	var collision := CollisionShape3D.new()
	collision.name = "WallCollision"
	collision.shape = _build_collision_shape()
	add_child(collision)


func _build_collision_shape() -> Shape3D:
	if not collision_faces.is_empty():
		# 그려진 모형의 면 그대로인 충돌(토마티나의 주차된 차, `MayoPrototype._parked_truck_faces`).
		var faces := ConcavePolygonShape3D.new()
		faces.set_faces(collision_faces)
		faces.backface_collision = true
		return faces
	if collision_corner_cut > 0.0:
		var half := size * 0.5
		var cut := minf(collision_corner_cut, minf(half.x, half.z) * 0.4)
		var outline := [Vector2(-half.x+cut,-half.z),Vector2(half.x-cut,-half.z),
			Vector2(half.x,-half.z+cut),Vector2(half.x,half.z-cut),
			Vector2(half.x-cut,half.z),Vector2(-half.x+cut,half.z),
			Vector2(-half.x,half.z-cut),Vector2(-half.x,-half.z+cut)]
		var points := PackedVector3Array()
		for y in [-half.y,half.y]:
			for point: Vector2 in outline:
				points.append(Vector3(point.x,y,point.y))
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		hull.margin = 0.01
		return hull
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	return box_shape


func _ensure_face(index: int) -> ContaminationGrid:
	if grids[index] != null:
		return grids[index]
	var normal: Vector3 = FACE_BASIS[index][0]
	var u_axis: Vector3 = FACE_BASIS[index][1]
	var v_axis: Vector3 = FACE_BASIS[index][2]
	var face_extent := Vector2(_extent_along(u_axis), _extent_along(v_axis))
	var grid := ContaminationGrid.new()
	grid.configure(face_extent, cell_size, body_color)
	grid.material.set_shader_parameter("paint_only", paint_only)
	grid.material.set_shader_parameter("wall_face", true)
	if metal_finish and not paint_only:
		grid.material.set_shader_parameter("metal_finish", true)
	grids[index] = grid
	var face := MeshInstance3D.new()
	face.name = "Face%d" % index
	face.mesh = _build_face_quad(normal, u_axis, v_axis, face_extent)
	face.material_override = grid.material
	face.visible = visible_surface and not paint_only
	if paint_only:
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face)
	_paint_faces[index] = face
	return grid


func _build_face_quad(normal: Vector3, u_axis: Vector3, v_axis: Vector3, face_extent: Vector2) -> ArrayMesh:
	# Paint-only quads sit just outside meshes built flush with the collider.
	var centre := normal * (_extent_along(normal) * 0.5 + (0.006 if paint_only else 0.0))
	var half_u := u_axis * (face_extent.x * 0.5)
	var half_v := v_axis * (face_extent.y * 0.5)
	# The same +extent/2 offset is used here and in ContaminationGrid.cell_of,
	# so cell (0,0) is the (-u, -v) corner in both.
	var corner_signs := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var positions := []
	var uvs := []
	for sign_pair in corner_signs:
		positions.push_back(centre + half_u * sign_pair.x + half_v * sign_pair.y)
		uvs.push_back(Vector2((sign_pair.x + 1.0) * 0.5, (sign_pair.y + 1.0) * 0.5))

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var texture_uvs := PackedVector2Array()
	for index in [0, 1, 2, 0, 2, 3]:
		vertices.push_back(positions[index])
		normals.push_back(normal)
		texture_uvs.push_back(uvs[index])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = texture_uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
