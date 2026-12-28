@tool
extends "res://addons/level_designer/imported_map_mesh.gd"
## The booth and handset were baked together with the eastern food court.
## Keep that model at its original size and give it an independent local origin.
const Sign := preload("res://scripts/world_sign.gd")
const ORIGIN := Vector3(729, 0, 127)
const IRON := Color("394548")
const BRASS := Color("efb957")

@export var footprint: Rect2:
	set(value):
		footprint = value
		_refresh_mesh()


func _refresh_mesh() -> void:
	super()
	if mesh == null or not footprint.has_area():
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var booth := SurfaceTool.new()
	booth.begin(Mesh.PRIMITIVE_TRIANGLES)
	booth.set_material(mesh.surface_get_material(0))
	for i in range(0, indices.size(), 3):
		var point := vertices[indices[i]]
		# The footprint boundary falls entirely in the open space between props.
		if not footprint.has_point(Vector2(point.x, point.z)):
			continue
		for j in 3:
			var index := indices[i + j]
			booth.set_normal(normals[index])
			booth.set_color(colors[index])
			booth.add_vertex(vertices[index] - ORIGIN)
	booth.index()
	mesh = booth.commit()


func _ready() -> void:
	# Extend the handset shelf to the window and brace the player-facing edge.
	_panel(Vector3(0, 1.29, -3.87), Vector3(1.6, .14, .86), Color("ecd0a1"))
	for side: float in [-1.0, 1.0]:
		_panel(Vector3(side * .65, .61, -5.0), Vector3(.13, 1.22, .13), IRON)
		_panel(Vector3(0, 3.74, side * 3.5), Vector3(6.9, 1.12, .12), BRASS)
		_panel(Vector3(0, 3.74, side * 3.56), Vector3(6.72, .96, .05), IRON)
		var sign := Sign.mount(self, "MIDWAY RADIO   /   무전 부스", Vector3(0, 3.74, side * 3.595),
			Vector2(6.26, .85))
		sign.rotation.y = PI if side < 0 else 0.0
		sign.visibility_range_end = 80.0
	_panel(Vector3(0, 4.68, 0), Vector3(8, .2, 7.42), IRON)
	_panel(Vector3(2.65, 4.94, .9), Vector3(.78, .32, .78), BRASS)
	_panel(Vector3(2.65, 6.54, .9), Vector3(.17, 2.88, .17), IRON)
	for i in 3:
		_panel(Vector3(2.65, 6.42 + i * .55, .9), Vector3(2.36 - i * .47, .1, .13), IRON)
	_panel(Vector3(2.65, 8.1, .9), Vector3(.25, .28, .25), Color("e75731"))


func _panel(at: Vector3, size: Vector3, tint: Color) -> void:
	var view := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	view.mesh = shape
	if tint == IRON or tint == BRASS:
		view.material_override = preload("res://scripts/prop_metal.gd").solid(tint)
	else:
		var finish := StandardMaterial3D.new()
		finish.albedo_color = tint
		finish.roughness = .86
		view.material_override = finish
	view.position = at
	add_child(view)
