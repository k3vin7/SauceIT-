extends RefCounted

enum Shape { DISC, LANE, SECTOR, RING }


# The horizontal vector supplies the heading and range. Its y component holds
# the lane half-width, sector half-angle in radians, or ring inner radius.
static func contains(shape: int, direction: Vector3, offset: Vector3) -> bool:
	var span := Vector2(direction.x, direction.z)
	var flat := Vector2(offset.x, offset.z)
	if shape == Shape.LANE:
		var facing := span.normalized()
		var forward := flat.dot(facing)
		return forward >= 0.0 and forward <= span.length() and absf(facing.cross(flat)) <= direction.y
	if flat.length_squared() > span.length_squared():
		return false
	if shape == Shape.SECTOR:
		return flat.is_zero_approx() or flat.normalized().dot(span.normalized()) >= cos(direction.y)
	return shape != Shape.RING or flat.length_squared() >= direction.y * direction.y


static func mesh(shape: int, direction: Vector3, fill: Color, edge: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var forward := Vector3(direction.x, 0.0, direction.z)
	var reach := forward.length()
	if shape == Shape.LANE:
		var side := Vector3.UP.cross(forward.normalized()) * direction.y
		var corners := PackedVector3Array([-side, forward - side, forward + side, side])
		_quad(surface, corners[0], corners[1], corners[2], corners[3], fill)
		for i in corners.size():
			var a := corners[i]
			var b := corners[(i + 1) % corners.size()]
			var inset := Vector3.UP.cross((b - a).normalized()) * 0.10
			_quad(surface, a, b, b + inset, a + inset, edge, .012)
		return surface.commit()
	var sector := shape == Shape.SECTOR
	var half_angle := direction.y if sector else PI
	var inner := direction.y if shape == Shape.RING else 0.0
	var slices := 16 if sector else 36
	var heading := forward.normalized()
	for i in slices:
		var a := heading.rotated(Vector3.UP, lerpf(-half_angle, half_angle, float(i) / slices))
		var b := heading.rotated(Vector3.UP, lerpf(-half_angle, half_angle, float(i + 1) / slices))
		_quad(surface, a * inner, a * reach, b * reach, b * inner, fill)
		_quad(surface, a * (reach - .105), a * reach, b * reach, b * (reach - .105), edge, .012)
		if inner > 0.0:
			_quad(surface, a * inner, a * (inner + .105), b * (inner + .105), b * inner, edge, .012)
		if sector and (i == 0 or i == slices - 1):
			var side := a if i == 0 else b
			var inset := side.rotated(Vector3.UP, .034 if i == 0 else -.034)
			_quad(surface, Vector3.ZERO, side * reach, inset * reach, Vector3.ZERO, edge, .014)
	return surface.commit()


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		color: Color, lift := 0.0) -> void:
	for point: Vector3 in [a, b, c, a, c, d]:
		surface.set_color(color)
		surface.add_vertex(point + Vector3.UP * lift)
