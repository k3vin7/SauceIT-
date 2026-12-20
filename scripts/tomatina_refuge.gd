extends Node3D
## The route enters and leaves each refuge through two separate doorways.
## Entries give the wall side and the distance from the room's top/left in cells.
const WorldSign := preload("res://scripts/world_sign.gd")
const DOORWAYS := [
	{Vector2i.DOWN: 2.15, Vector2i.LEFT: 2.25},
	{Vector2i.RIGHT: 2.5, Vector2i.UP: 0.75},
	{Vector2i.LEFT: 2.1, Vector2i.UP: 3.15},
]
const SIDES := [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT]
const CEILING := 5.5
const WALL_DEPTH := 0.52
const DOOR_WIDTH := 3.7
const DOOR_HEIGHT := 3.48
const TRACK_Z := 0.52
const ACCENTS := [Color("427379"), Color("916136"), Color("874b51")]
const ACTOR_MASK := preload("res://scripts/sauce_parts.gd").MORTAR_PREVIEW_ACTOR_MASK
## The world's corpse layer: found by the sauce, walked through by bodies.
const SAUCE_ONLY_LAYER := 2

var doors: Array[Door] = []
var _plaster := finish(Color("c3ae92"))
var _masonry := finish(Color("776b5b"))
var _timber := finish(Color("523c32"))
var _steel := finish(Color("26373a"))
var _enamel := finish(Color("e9d8ac"))
static var _vertex_color_finishes: Array[StandardMaterial3D] = [null, null]


func build(room: Rect2i, index: int) -> void:
	var span := Vector2(room.size) * StreetMap.CELL
	var accent := finish(ACCENTS[index % ACCENTS.size()])
	position = TomatinaMap.at_cell(Vector2(room.position) + Vector2(room.size) * 0.5)
	box(self, "Ceiling", Vector3(0, CEILING + 0.19, 0), Vector3(span.x + 0.48, 0.38, span.y + 0.48), _plaster, true)
	box(self, "RoofCap", Vector3(0, CEILING + 0.47, 0), Vector3(span.x + 0.92, 0.19, span.y + 0.92), accent)
	var entrances: Dictionary = DOORWAYS[index] if index < DOORWAYS.size() else {}
	var room_names := TomatinaMap.safe_room_names()
	var following := ["%s 방향", [room_names[index + 1]]] if index + 1 < room_names.size() else ["광장 방향", []]
	for side: Vector2i in SIDES:
		var wall := Node3D.new()
		wall.position = Vector3(side.x * span.x * 0.5, 0, side.y * span.y * 0.5)
		wall.rotation.y = atan2(float(side.x), float(side.y))
		add_child(wall)
		var length := span.x if side.x == 0 else span.y
		var end := length * 0.5 + WALL_DEPTH * 0.5
		if entrances.has(side):
			var direction := side.y - side.x
			var offset := (float(entrances[side]) * StreetMap.CELL - length * 0.5) * direction
			_wall_section(wall, -end, offset - DOOR_WIDTH * 0.5, accent)
			_wall_section(wall, offset + DOOR_WIDTH * 0.5, end, accent)
			var door := Door.new()
			door.name = "ShelterDoor"
			door.position.x = offset
			door.room_index = index
			wall.add_child(door)
			door.encounter = TomatinaMap.encounter_at(StreetMap.cell_at(door.global_position + door.global_basis.z))
			# The approach is on the route leg ending at this refuge.
			door.is_entrance = door.encounter == index
			var exterior := ["%02d %s", [index + 1, room_names[index]]]
			var interior := ["이전 구역 방향", []] if door.is_entrance else following
			_build_door(door, 1.0 if offset < 0.0 else -1.0, exterior, interior, accent)
			doors.append(door)
		else:
			_wall_section(wall, -end, end, accent)
		box(wall, "Eaves", Vector3(0, CEILING - 0.16, 0), Vector3(end * 2.0, 0.32, 0.82), _timber)
	for fraction: float in [-0.32, 0.0, 0.32]:
		box(self, "CeilingBeam", Vector3(0, CEILING - 0.16, span.y * fraction),
			Vector3(span.x, 0.34, 0.32), _timber)
	for x: float in [-0.25, 0.25]:
		for z: float in [-0.22, 0.23]:
			_add_lamp(Vector3(span.x * x, CEILING - 0.44, span.y * z))
	# A suspended extractor over the existing brazier vents through the roof.
	box(self, "FireHood", Vector3(0, 3.95, 0), Vector3(2.65, 0.32, 2.65), _steel, true)
	box(self, "Chimney", Vector3(0, 5.45, 0), Vector3(0.85, 2.72, 0.85), _steel)
	box(self, "ChimneyCap", Vector3(0, 6.87, 0), Vector3(1.18, 0.18, 1.18), _masonry)
	_build_counter(TomatinaMap.refuge_counter_at(index) - position, accent)


func _wall_section(wall: Node3D, start: float, end: float, accent: StandardMaterial3D) -> void:
	var width := end - start
	var x := (start + end) * 0.5
	box(wall, "Plaster", Vector3(x, CEILING * 0.5 - 0.15, 0),
		Vector3(width, CEILING + 0.3, WALL_DEPTH), _plaster, true)
	box(wall, "StoneBase", Vector3(x, 0.44, 0), Vector3(width, 0.88, WALL_DEPTH + 0.04), _masonry)
	box(wall, "PaintedTrim", Vector3(x, 0.98, 0), Vector3(width, 0.16, WALL_DEPTH + 0.06), accent)
	if width >= 2.3:
		var repairs := SurfaceTool.new()
		repairs.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index in 4:
			_repair_board(wall, repairs, Vector3(x + (index - 1.5) * 0.46, 4.59 + sin(index * 2.1) * 0.12, 0.32),
				Vector3(0.4, 1.28 - 0.07 * index, 0.15), Color("775943").lightened(index * 0.06),
				(index - 1.5) * 0.045)
		_repair_board(wall, repairs, Vector3(x, 4.53, 0.43), Vector3(1.96, 0.17, 0.11), Color("503d31"), -0.09)
		for index in 3:
			_repair_board(wall, repairs, Vector3(x + (index - 1) * 0.60, 0.58, 0.31),
				Vector3(0.57, 1.15 + 0.12 * (index % 2), 0.10), Color("7c7664").darkened(index * 0.08),
				(index - 1) * 0.045)
		_board_mesh(wall, "SalvagedWallRepairs", repairs)


## One nailed-on board: drawn into the shared mesh, stained on its own box.
func _repair_board(wall: Node3D, repairs: SurfaceTool, at: Vector3, size: Vector3,
		tint: Color, angle: float) -> void:
	append_colored_box(repairs, at, size, tint, angle)
	var stain := paint_box(size, false)
	stain.name = "RepairBoardSauce"
	stain.transform = Transform3D(Basis(Vector3.BACK, angle), at)
	wall.add_child(stain)


static func append_colored_box(surface: SurfaceTool, at: Vector3, size: Vector3, tint: Color, angle := 0.0) -> void:
	var board := BoxMesh.new()
	board.size = size
	var arrays := board.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize(arrays[Mesh.ARRAY_VERTEX].size())
	colors.fill(tint)
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	surface.append_from(mesh, 0, Transform3D(Basis(Vector3.BACK, angle), at))


static func commit_colored_mesh(surface: SurfaceTool, srgb := false) -> ArrayMesh:
	var variant := int(srgb)
	if _vertex_color_finishes[variant] == null:
		var material := finish(Color.WHITE)
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = srgb
		_vertex_color_finishes[variant] = material
	surface.set_material(_vertex_color_finishes[variant])
	return surface.commit()


static func _board_mesh(parent: Node3D, title: String, surface: SurfaceTool) -> void:
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = commit_colored_mesh(surface)
	parent.add_child(visual)


func _add_lamp(at: Vector3) -> void:
	var diffuser := finish(Color("ffe8be"))
	diffuser.emission_enabled = true
	diffuser.emission = Color("ffe0a6")
	var rise := CEILING - (at.y + 0.11)
	for x: float in [-0.88, 0.88]:
		box(self, "LampStem", at + Vector3(x, 0.11 + rise * 0.5, 0), Vector3(0.075, rise, 0.075), _steel)
	box(self, "LampHousing", at, Vector3(2.5, 0.22, 0.66), _steel)
	box(self, "Diffuser", at + Vector3.DOWN * 0.13, Vector3(2.18, 0.08, 0.45), diffuser)
	var light := OmniLight3D.new()
	light.position = at + Vector3.DOWN * 0.3
	light.light_color = Color("ffe1b7")
	light.light_energy = 0.75
	light.omni_range = 10.5
	add_child(light)


func _build_counter(at: Vector3, accent: StandardMaterial3D) -> void:
	box(self, "SupplyCounter", at + Vector3.UP * 0.55, Vector3(3.6, 1.1, 1.12), accent, true)
	box(self, "Countertop", at + Vector3.UP * 1.14, Vector3(3.75, 0.12, 1.26), _timber)
	for x: float in [-1.18, 1.18]:
		box(self, "SupplyCase", at + Vector3(x, 1.38, -0.14), Vector3(0.72, 0.36, 0.52), _steel)
	# Mount the sign on the back lip of the counter, clear of both cases.
	var plaque := at + Vector3(0, 2.23, -0.50)
	for x: float in [-1.12, 1.12]:
		box(self, "SupplyPost", at + Vector3(x, 1.585, -0.50), Vector3(0.11, 0.77, 0.11), _timber)
	box(self, "SupplyPlaque", plaque, Vector3(2.64, 0.52, 0.16), _steel)
	WorldSign.mount(self, "보급 · 장비 개조", plaque + Vector3.BACK * 0.084, Vector2(2.38, 0.42))


func _build_door(door: Door, slide_side: float, exterior: Array, interior: Array,
		accent: StandardMaterial3D) -> void:
	var lintel := CEILING - DOOR_HEIGHT
	box(door, "Header", Vector3(0, DOOR_HEIGHT + lintel * 0.5, 0),
		Vector3(DOOR_WIDTH, lintel, WALL_DEPTH), _steel, true)
	for face: float in [1.0, -1.0]:
		var sign := Node3D.new()
		sign.name = "StreetSign" if face > 0.0 else "RefugeSign"
		sign.position = Vector3(0, 4.43, face * (WALL_DEPTH * 0.5 + 0.075))
		sign.rotation.y = 0.0 if face > 0.0 else PI
		door.add_child(sign)
		box(sign, "PaintedShelterSign", Vector3.ZERO, Vector3(3.60, 0.88, 0.15), accent)
		box(sign, "DirectionPlate", Vector3(0.48, 0, 0.087), Vector3(2.48, 0.71, 0.024), _steel)
		box(sign, "DoorBadge", Vector3(-1.26, 0, 0.087), Vector3(0.84, 0.62, 0.024), _enamel)
		WorldSign.mount(sign, door.route_label(), Vector3(-1.26, 0, 0.103), Vector2(0.68, 0.45), Color("253738"))
		var direction := exterior if face > 0.0 else interior
		if face > 0.0 and not door.is_entrance:
			var services := ["급수 · 세척", "주민 · 물자", "광장 진입 전 보급"]
			direction = ["%02d · %s", [door.room_index + 1, services[door.room_index]]]
		WorldSign.mount(sign, direction[0], Vector3(0.48, 0, 0.103), Vector2(2.36, 0.52),
			Color("fff1d6"), "", direction[1])
	# Stand the rail off the header so the sliding hangers clear the wall.
	var gap := TRACK_Z - 0.10 - WALL_DEPTH * 0.5
	for x: float in [-1.64, 1.64, 5.52]:
		box(door, "RailBracket", Vector3(slide_side * x, DOOR_HEIGHT + 0.13, (WALL_DEPTH + gap) * 0.5),
			Vector3(0.18, 0.14, gap), _steel)
	box(door, "SlideRail", Vector3(slide_side * 1.94, DOOR_HEIGHT + 0.13, TRACK_Z),
		Vector3(8.05, 0.16, 0.20), _steel)
	var leaf := Node3D.new()
	leaf.name = "SalvagedSlidingLeaf"
	leaf.position.z = TRACK_Z
	leaf.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	door.add_child(leaf)
	var panel := SurfaceTool.new()
	panel.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_colored_box(panel, Vector3.UP * (DOOR_HEIGHT * 0.5), Vector3(3.78, 3.39, 0.10), Color("493e33"))
	for index in 8:
		var shade := Color("71634d").lightened(0.045 * ((index * 3) % 5))
		append_colored_box(panel, Vector3((index - 3.5) * 0.48, DOOR_HEIGHT * 0.5 + 0.018, 0),
			Vector3(0.472, DOOR_HEIGHT - 0.065, 0.16), shade)
	for side: float in [-1.0, 1.0]:
		for y: float in [0.56, 2.74]:
			append_colored_box(panel, Vector3(0, y, side * 0.106), Vector3(3.72, 0.21, 0.085), Color("493c30"))
		append_colored_box(panel, Vector3(0, 1.65, side * 0.113), Vector3(3.67, 0.18, 0.082), Color("66513d"), 0.57)
		# Keep the inner grip within the rail's clearance when the leaf slides over plaster.
		append_colored_box(panel, Vector3(-slide_side * 1.22, 1.53, side * 0.15),
			Vector3(0.18, 0.52, 0.16), Color("383b35"))
		append_colored_box(panel, Vector3(side * 1.30, DOOR_HEIGHT - 0.05, 0),
			Vector3(0.23, 0.27, 0.21), Color("383b35"))
	_board_mesh(leaf, "PlankDoor", panel)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	door.add_child(body)
	var blocker := box_shape(Vector3(DOOR_WIDTH + 0.08, DOOR_HEIGHT, 0.46))
	blocker.position = Vector3(0, DOOR_HEIGHT * 0.5, TRACK_Z - 0.08)
	body.add_child(blocker)
	# The blocker stays in the doorway. Paint the moving planks, braces
	# and handle on their own triangles, including during sliding.
	var stain := preload("res://scripts/texas_fair_paint_mesh.gd").new()
	stain.name = "LeafSauce"
	var planks := leaf.get_node("PlankDoor") as MeshInstance3D
	var bounds := planks.mesh.get_aabb()
	stain.position = bounds.get_center()
	stain.size = bounds.size + Vector3.ONE * 0.002
	stain.triangles = Transform3D(Basis(), -stain.position) * planks.mesh.get_faces()
	stain.paint_only = true
	stain.lazy_paint = true
	stain.collision_layer = SAUCE_ONLY_LAYER
	stain.collision_mask = 0
	leaf.add_child(stain)
	body.set_meta(&"sauce_pass_through", true)
	door.configure(blocker, leaf, slide_side)


static func finish(color: Color, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	material.metallic = metallic
	return material


static func box(parent: Node3D, title: String, at: Vector3, size: Vector3,
		material: StandardMaterial3D, solid := false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.position = at
	visual.mesh = mesh
	parent.add_child(visual)
	# Every box takes sauce on its own faces: a solid one through its collider,
	# trim and fittings through a sauce-only box nobody bumps into. Without it
	# the stain lands on the plaster behind a stone base, an eave or a lamp and
	# is hidden. The world gives each the shared grid size and registers it for
	# sync once the room is built.
	visual.add_child(paint_box(size, solid))


## A box collider that takes sauce on its own faces, drawn over the room's art.
## `solid` false: on the sauce-only layer the stream's casts find and everyone
## walks through.
static func paint_box(size: Vector3, solid := true) -> ContaminableObject:
	var body := ContaminableObject.new()
	body.size = size
	body.paint_only = true
	body.lazy_paint = true
	body.collision_mask = 0
	if not solid:
		body.collision_layer = SAUCE_ONLY_LAYER
	return body


static func box_shape(size: Vector3) -> CollisionShape3D:
	var bounds := BoxShape3D.new()
	bounds.size = size
	var shape := CollisionShape3D.new()
	shape.shape = bounds
	return shape


class Door extends Node3D:
	const TRAVEL_TIME := 0.68
	const REACH := 3.25

	var room_index := -1
	var encounter := -1
	var is_entrance := false
	var opened := false
	var authoritative := true
	var _travel := 0.0
	var _blocker: CollisionShape3D
	var _occupancy := PhysicsShapeQueryParameters3D.new()
	var _leaf: Node3D
	var _slide_distance := 0.0

	func configure(blocker: CollisionShape3D, leaf: Node3D, slide_side: float) -> void:
		_blocker = blocker
		_leaf = leaf
		_slide_distance = slide_side * (DOOR_WIDTH + 0.15)
		var space := BoxShape3D.new()
		space.size = Vector3(DOOR_WIDTH + 0.08, DOOR_HEIGHT, 0.48)
		_occupancy.shape = space
		_occupancy.collision_mask = ACTOR_MASK
		set_physics_process(false)

	func in_reach(at: Vector3) -> bool:
		var local := to_local(at)
		return local.y > -0.15 and local.y < DOOR_HEIGHT \
			and Vector2(local.x, local.z).length_squared() <= REACH * REACH

	func interaction_point() -> Vector3:
		return to_global(Vector3(0, 1.6, TRACK_Z))

	func route_label() -> String:
		return "입구" if is_entrance else "출구"

	func is_passable() -> bool:
		return _blocker.disabled

	func is_fully_closed() -> bool:
		return not opened and _travel <= 0.0 and not is_passable()

	func can_cross(radius: float) -> bool:
		return opened and is_passable() and radius + 0.09 < DOOR_WIDTH * 0.5

	func crossing_target(from: Vector3, from_inside: bool, radius: float) -> Vector3:
		var local := to_local(from)
		var side := -1.0 if from_inside else 1.0
		var clearance := DOOR_WIDTH * 0.5 - radius - 0.12
		if absf(local.z) < 3.0 and absf(local.x) < clearance:
			return to_global(Vector3(0, 0, -side * 1.7))
		return to_global(Vector3(0, 0, side * 1.9))

	func try_toggle() -> void:
		if not opened or not _occupied():
			set_open(not opened)

	func set_open(value: bool, instant := false) -> void:
		if opened == value and not instant:
			return
		opened = value
		if instant:
			_travel = float(opened)
			_leaf.position.x = _slide_distance * _travel
			_leaf.reset_physics_interpolation()
			_blocker.set_deferred("disabled", opened)
			set_physics_process(false)
			return
		set_physics_process(true)

	func _physics_process(delta: float) -> void:
		if authoritative and not opened and _occupied():
			opened = true
		_travel = move_toward(_travel, float(opened), delta / TRAVEL_TIME)
		_leaf.position.x = _slide_distance * smoothstep(0.0, 1.0, _travel)
		if _travel == float(opened):
			_blocker.set_deferred("disabled", opened)
			set_physics_process(false)

	func _occupied() -> bool:
		_occupancy.transform = global_transform.translated_local(_blocker.position)
		return not get_world_3d().direct_space_state.intersect_shape(_occupancy, 1).is_empty()
