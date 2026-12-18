extends SceneTree
## Run after moving the fairgrounds scenes. Only this small world-space
## overlay changes, the original terrain and sun atlases stay intact.
const SCENE := preload("res://maps/texas_fair/fairgrounds.tscn")
const OUTPUT := "res://assets/props/Stage3_TexasFair/FairgroundShade.res"
const ORIGIN := Vector2(-416, -464)
const EXTENT := Vector2i(1088, 800)
const SUN := Vector2(.367, -.690)
const SAMPLES := 6


var overflow := false


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	var scene := SCENE.instantiate()
	var image := Image.create_empty(EXTENT.x * SAMPLES, EXTENT.y * SAMPLES, false, Image.FORMAT_R8)
	var shapes := {}
	for district in scene.get_children():
		district._build()
		for key: Vector3i in district._tiles:
			if not shapes.has(key.z):
				var mesh: Mesh = district._shape(key.z)
				shapes[key.z] = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for piece in district._tiles[key]:
				_project(image, shapes[key.z], piece[0])
	scene.free()
	if overflow:
		push_error("New scenery outside the ground shade atlas")
		quit(1)
		return
	image.shrink_x2()
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	var error := ResourceSaver.save(texture, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error(error_string(error))
	else:
		print("FAIRGROUND_SHADE_OK ", texture.get_size())
	quit(error)


func _project(image: Image, vertices: PackedVector3Array, frame: Transform3D) -> void:
	var points := PackedVector2Array()
	for vertex in vertices:
		var p := frame * vertex
		points.append((Vector2(p.x, p.z) + p.y * SUN - ORIGIN) * SAMPLES)
	# All source primitives are convex. Scan each silhouette just once.
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4:
		return
	var bounds := Rect2(hull[0], Vector2.ZERO)
	for p in hull:
		bounds = bounds.expand(p)
	if not Rect2(Vector2.ZERO, image.get_size()).encloses(bounds):
		overflow = true
		return
	for y in range(roundi(bounds.position.y), roundi(bounds.end.y)):
		var left := bounds.end.x
		var right := bounds.position.x
		for i in range(1, hull.size()):
			var a := hull[i - 1]
			var b := hull[i]
			if (a.y > y + .5) != (b.y > y + .5):
				var x := lerpf(a.x, b.x, inverse_lerp(a.y, b.y, y + .5))
				left = minf(left, x)
				right = maxf(right, x)
		for x in range(roundi(left), roundi(right)):
			image.set_pixel(x, y, Color.WHITE)
