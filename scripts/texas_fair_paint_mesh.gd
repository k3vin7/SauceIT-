extends ContaminableObject

## Use the authored triangles for both contact and the six existing paint grids.
## Each stain is clipped to its triangles, including on sloped cloth and rims.
var triangles: PackedVector3Array
var face_lift := 0.006
var _paint_triangles: Array[PackedVector3Array] = []


# Static scenery only needs collision faces until the first mark. Avoid
# classifying the whole village and retaining two copies of every triangle.
func _prepare_paint_faces() -> void:
	if not _paint_triangles.is_empty():
		return
	_paint_triangles.resize(FACE_BASIS.size())
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var face := _face_for_normal((c - a).cross(b - a))
		if face >= 0:
			_paint_triangles[face].append(a)
			_paint_triangles[face].append(b)
			_paint_triangles[face].append(c)


func _build_collision_shape() -> Shape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(triangles)
	return shape


func _build_face_quad(normal: Vector3, u_axis: Vector3, v_axis: Vector3,
		face_extent: Vector2) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	_prepare_paint_faces()
	var points := _paint_triangles[_face_for_normal(normal)]
	for i in range(0, points.size(), 3):
		var outward := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		for j in range(i, i + 3):
			var point := points[j]
			vertices.append(point + outward * face_lift)
			normals.append(outward)
			uvs.append(Vector2(point.dot(u_axis), point.dot(v_axis)) / face_extent + Vector2(0.5, 0.5))
	var mesh := ArrayMesh.new()
	if not vertices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
