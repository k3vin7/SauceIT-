@tool
extends Node3D
## Static fair furniture. Author district poses in the scene, then batch the
## pieces by tile. Only the substantial parts need a solid paint receiver.
const LETTERING := preload("res://scripts/world_sign.gd")
const PropMetal := preload("res://scripts/prop_metal.gd")
const BodyBoundary := preload("res://scripts/stage_boundary.gd")
const BODY_TILE := 24.
enum Hull { BOX, CYLINDER }
const TILE_SIZE := 56.0
# Reserve -1 through -63 for the generated shapes, including plaza flags.
const FIRST_MODEL := -64
@export_range(0, 4) var sector := 0

var _metal_colors: Array[Color] = []
var _tiles := {}
var _blocks: Array[Array] = []
var _counters: Array[Dictionary] = []
var _models: Array[Mesh] = []
var _model_finishes: Array[Material] = []


func _ready() -> void:
	_build()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = .9
	var meshes := {}
	for key: Vector3i in _tiles:
		var pieces: Array = _tiles[key]
		if not meshes.has(key.z):
			meshes[key.z] = _shape(key.z)
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		var authored := key.z <= FIRST_MODEL
		# Authored meshes carry their own vertex colours. Pass per-instance
		# enamel in a separate channel to leave the metal hardware untouched.
		batch.use_colors = true
		batch.use_custom_data = authored or (key.z >= 0 and not Engine.is_editor_hint())
		batch.mesh = meshes[key.z]
		batch.instance_count = pieces.size()
		var origin := Vector3(key.x * TILE_SIZE, 0, key.y * TILE_SIZE)
		for i in pieces.size():
			var placement: Transform3D = pieces[i][0]
			placement.origin -= origin
			batch.set_instance_transform(i, placement)
			if authored:
				batch.set_instance_color(i, Color.WHITE)
				batch.set_instance_custom_data(i, pieces[i][1])
			else:
				batch.set_instance_color(i, pieces[i][1])
				if batch.use_custom_data:
					batch.set_instance_custom_data(i, pieces[i][2])
		var view := MultiMeshInstance3D.new()
		view.position = origin
		view.multimesh = batch
		view.material_override = _model_finishes[FIRST_MODEL - key.z] if authored else finish
		if authored:
			view.name = "%s_%d_%d" % [batch.mesh.resource_name, key.x, key.y]
		view.visibility_range_end = 220
		view.visibility_range_end_margin = 10
		add_child(view)
	if not get_parent().has_meta(&"bake_prop_paint"):
		_tiles.clear()


func _build() -> void:
	pass


func register_surfaces(fair: Node3D) -> void:
	for piece in get_children():
		if piece is MultiMeshInstance3D and not _models.has(piece.multimesh.mesh):
			if piece.multimesh.use_custom_data:
				if not fair._paint.has("fair_cylinders"):
					var finish: ShaderMaterial = fair._paint["fair_palette"].duplicate()
					finish.set_shader_parameter("taper_cylinders", true)
					fair._paint["fair_cylinders"] = finish
				piece.material_override = fair._paint["fair_cylinders"]
			else:
				piece.material_override = fair._paint["fair_palette"]
	for counter in _counters:
		fair.refill_stations.append(counter)
	# A movement proxy never receives sauce. Give nearby ones a single
	# static body and reuse identical primitives. This avoids six empty
	# paint faces and a network wall index per post, leg or railing.
	var bodies: Dictionary[Vector2i, StaticBody3D] = {}
	var boxes: Dictionary[Vector3, Shape3D] = {}
	var drums: Dictionary[Vector3, Shape3D] = {}
	for data in _blocks:
		if data.size() > 2:
			var pose_local: Transform3D = data[0]
			var size: Vector3 = data[1]
			var tile := Vector2i(floori(pose_local.origin.x / BODY_TILE), floori(pose_local.origin.z / BODY_TILE))
			if not bodies.has(tile):
				var batch := StaticBody3D.new()
				batch.name = "FurnitureHull_%d_%d" % [tile.x, tile.y]
				batch.collision_layer = BodyBoundary.GUARD_MASK
				batch.collision_mask = 0
				batch.position = Vector3(tile.x + .5, 0, tile.y + .5) * BODY_TILE
				add_child(batch)
				bodies[tile] = batch
			var body := bodies[tile]
			var slot := body.create_shape_owner(body)
			pose_local.origin -= body.position
			body.shape_owner_set_transform(slot, pose_local)
			if data[2] == Hull.CYLINDER:
				if not drums.has(size):
					var cylinder_shape := CylinderShape3D.new()
					cylinder_shape.radius = size.x * .5
					cylinder_shape.height = size.y
					drums[size] = cylinder_shape
				body.shape_owner_add_shape(slot, drums[size])
			else:
				if not boxes.has(size):
					var shape := BoxShape3D.new()
					shape.size = size
					boxes[size] = shape
				body.shape_owner_add_shape(slot, boxes[size])
			continue
		var target := ContaminableObject.new()
		target.transform = data[0]
		target.size = data[1]
		fair._register_paint_target(self, target, true)
		target.set_meta(&"fair_sector", sector)


# Extra food stalls have no encounter windows. Register their actual shelf
# edge, independently of any neighbouring scripted vendor.
func food_counter(frame: Transform3D, edge: Vector3, half_width: float) -> void:
	# The shadow baker builds detached scenery and has no gameplay counters.
	if not is_inside_tree():
		return
	var pose_world := global_transform * frame
	_counters.append({
		"position": pose_world * edge,
		"facing": pose_world.basis.z,
		"service_half_width": half_width,
		"sector": sector,
		"kiosk": false,
	})


func pose(item: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(item.z)), Vector3(item.x, 0, item.y))


func box(frame: Transform3D, at: Vector3, size: Vector3, tint: Color, solid := false,
		rotation := Vector3.ZERO) -> void:
	var placement := frame * Transform3D(Basis.from_euler(rotation), at)
	if solid:
		_blocks.append([placement, size])
	placement.basis = placement.basis.scaled_local(size)
	_piece(placement, tint, -1)


func block(frame: Transform3D, at: Vector3, size: Vector3, rotation := Vector3.ZERO) -> void:
	# This is a movement hull around a group of parts. Spray can pass
	# between chair legs, wheels, etc. and land on the drawn parts.
	_blocks.append([frame * Transform3D(Basis.from_euler(rotation), at), size, Hull.BOX])


func round_block(frame: Transform3D, at: Vector3, radius: float, height: float, rotation := Vector3.ZERO) -> void:
	_blocks.append([frame * Transform3D(Basis.from_euler(rotation), at),
		Vector3(radius * 2., height, radius * 2.), Hull.CYLINDER])


func cylinder(frame: Transform3D, at: Vector3, radius: float, height: float, tint: Color,
		rotation := Vector3.ZERO, top_radius := -1.0) -> void:
	var ratio := 1.0 if top_radius < 0 else top_radius / radius
	var basis := Basis.from_euler(rotation).scaled_local(Vector3(radius, height, radius))
	_piece(frame * Transform3D(basis, at), tint, roundi(ratio * 100.0))


func beam(frame: Transform3D, a: Vector3, b: Vector3, thickness: float, tint: Color) -> void:
	var axis := b - a
	if axis.length_squared() < .00001:
		return
	var up := Vector3.FORWARD if absf(axis.normalized().y) > .99 else Vector3.UP
	var basis := Basis.looking_at(axis, up).scaled_local(Vector3(thickness, thickness, axis.length()))
	_piece(frame * Transform3D(basis, (a + b) * .5), tint, -1)


func pennant(frame: Transform3D, a: Vector3, b: Vector3, drop: float, tint: Color) -> void:
	var dx := b - a
	var normal := dx.cross(Vector3.UP).normalized()
	var basis := Basis(dx, Vector3.UP * drop, normal)
	_piece(frame * Transform3D(basis, (a + b) * .5), tint, -2)


func label(frame: Transform3D, at: Vector3, caption: String, area: Vector2,
		ink := Color("fff1d6")) -> Label3D:
	var sign := LETTERING.mount(self, caption, frame * at, area, ink)
	sign.basis = frame.basis
	sign.visibility_range_end = 65
	return sign


func _piece(placement: Transform3D, tint: Color, shape: int) -> void:
	var radii := Color.WHITE
	if shape >= 0 and not Engine.is_editor_hint():
		# All tapers share one cylinder per tile. Fit the larger rim inside
		# the unit cylinder so its bounds cover the shader-deformed shape.
		var top := float(shape) * .01
		var outer := maxf(1.0, top)
		radii = Color(1.0 / outer, top / outer, 0.0)
		placement.basis = placement.basis.scaled_local(Vector3(outer, 1.0, outer))
		shape = 100
	var point := placement.origin
	var key := Vector3i(floori(point.x / TILE_SIZE), floori(point.z / TILE_SIZE), shape)
	if not _tiles.has(key):
		_tiles[key] = []
	# Leave custom shapes (cloth, pennants, popcorn) and authored models
	# with their own finishes even when they share a hardware colour.
	if shape >= -1 and tint in _metal_colors:
		tint.a = PropMetal.FAIR_METAL
	_tiles[key].append([placement, tint, radii])


func model(frame: Transform3D, mesh: Mesh, finish: Material, tint := Color.TRANSPARENT) -> void:
	# Model slots are local to a district. Both bakers replay the placements.
	var slot := _models.find(mesh)
	if slot < 0:
		slot = _models.size()
		_models.append(mesh)
		_model_finishes.append(finish)
	_piece(frame, tint, FIRST_MODEL - slot)


func _shape(kind: int) -> Mesh:
	if kind <= FIRST_MODEL:
		return _models[FIRST_MODEL - kind]
	if kind == -2:
		# Two faces share the same palette and culling tiles as their supports.
		var cloth := SurfaceTool.new()
		cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
		for direction: float in [-.5, .5]:
			cloth.add_vertex(Vector3(direction, 0, 0))
			cloth.add_vertex(Vector3(-direction, 0, 0))
			cloth.add_vertex(Vector3.DOWN)
		cloth.generate_normals()
		return cloth.commit()
	if kind < 0:
		return BoxMesh.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = 1.0
	mesh.top_radius = float(kind) * .01
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 0
	return mesh
