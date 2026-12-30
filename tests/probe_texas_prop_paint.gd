extends SceneTree

## Real spray casts against the authored props. Use their placements rather
## than the baked triangles so stale or shifted paint surfaces fail here.
const Fair := preload("res://scripts/texas_fair.gd")
const Layer := preload("res://scripts/texas_prop_paint.gd")
const WORKBENCH_FACE := 5 # The workshop faces north, toward the cross aisle.
var world
var fair: Fair
var failed := false
var marks := 0
var contacts := []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func _run() -> void:
	world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	fair = world._texas_fair
	world.set_physics_process(false)
	world._local.player.set_physics_process(false)
	var hub := PackedByteArray()
	for sector in [0, 1, 2, 3, 4, 0]:
		if sector != fair.active_sector:
			fair.change_sector(sector, await fair.prepare_sector(sector))
		await physics_frame
		await physics_frame
		for item in fair._prop_paint:
			_check((item._collision.shape != null) == (item.sector == sector)
				and item.collision_layer == 2 and item.collision_mask == 0, "Unloaded or solid spray collider")
		var district = fair._details.get_child(sector)
		var layer := fair._prop_paint[sector]
		contacts.clear()
		if sector == 0 and not hub.is_empty():
			_check(hub == layer.snapshot_cells(WORKBENCH_FACE), "Shelter mark changed when returning")
			var before := layer.cells_md5()
			_check(layer.restore_cells(WORKBENCH_FACE, PackedByteArray()) and layer.painted_face_cell_count(WORKBENCH_FACE) == 0,
				"Could not clear prior shelter marks")
			_check(layer.cells_md5() != before, "Cleared shelter marks missing from paint hash")
			_check(layer.restore_cells(WORKBENCH_FACE, hub) and layer.snapshot_cells(WORKBENCH_FACE) == hub
				and layer.cells_md5() == before,
				"Could not restore shelter marks")
			break
		match sector:
			0:
				_mark("Workbench", Vector3(-15, 1.08, 128.95), Vector3.FORWARD)
				_mark("Cot blanket", Vector3(10, .905, 130.1), Vector3.UP)
				for side in ["West", "East"]:
					var cooler := fair._refuge_interior.get_node(
						"ShelterFurniture/Stage3_ShelterCoolers" + side) as MeshInstance3D
					_mark("Cooler lid " + side, cooler.to_global(Vector3(-.675, 1.552, 0)), Vector3.UP)
				# A deleted receiver can still block the spray even when the
				# player capsule walks through the space it once occupied.
				for y in [.7, 1.13, 1.25, 2.87]:
					_check(_cast(Vector3(5.5, y, 128), Vector3(5.5, y, 123)).is_empty(),
						"Spray hit the removed shelter desk at y=%s" % y)
				# Neither the old overhead plates nor the posts may catch sauce.
				for center: Vector3 in [Vector3(-7, 3.82, 110.83), Vector3(7, 4.29, 110.81),
						Vector3(14.5, 5.2, 133.7), Vector3(-10.1, 2., 110.83),
						Vector3(9.7, 2.55, 110.81), Vector3(16.6, 3.8, 133.7)]:
					_check(_cast(center + Vector3.BACK * .45, center + Vector3.FORWARD * .45).is_empty(),
						"Spray hit a removed shelter sign at %s" % center)
				var antenna := _cast(Vector3(9.7, 2., 111.26), Vector3(9.7, 2., 110.2))
				_check(not antenna.is_empty() and absf(antenna.position.z - 110.364) < .025,
					"Spray should reach the radio antenna behind the removed post")
				var pot := Fair.FAIR_REFUGE.STOCKPOT_AT
				var clear := pot + Vector3.UP * (Fair.FAIR_REFUGE.STOCKPOT_HEIGHT + .11)
				_check(_cast(clear + Vector3.BACK * 1.4, clear).is_empty(), "Old pot rim still caught spray")
				var rim := pot + Vector3.UP * (Fair.FAIR_REFUGE.STOCKPOT_HEIGHT - .04)
				_check(not _cast(rim + Vector3.BACK * 1.4, rim).is_empty(), "Lowered pot missing spray contact")
				var seat: Transform3D = district.pose(district.benches[0])
				_mark("Slatted seat", seat * Vector3(-.7, .625, .11), Vector3.UP)
				var top := seat * Vector3(.7, .901, .11)
				var cup := _cast(top + Vector3.UP * .52, top - Vector3.UP * .04)
				var receiver := cup.get("collider") as Fair.LooseProp.Coat
				_check(receiver != null, "Cup on bench is missing its moving receiver")
				if receiver:
					world._pending_splats.clear()
					world._record_splat(receiver, cup.position, cup.normal, world._local, false, ContaminationGrid.KIND_KETCHUP)
					_check(world._pending_splats.size() == 4 and receiver.painted_cell_count() > 0, "Cup did not replicate")
					marks += 1
				var gap := _cast(seat * Vector3(.5, .29, .6), seat * Vector3(.5, .29, -.6))
				_check(gap.is_empty(), "Spray hit the empty space below a bench")
				hub = layer.snapshot_cells(WORKBENCH_FACE)
				_check(not hub.is_empty(), "Missing workbench snapshot")
			1:
				var table: Transform3D = district.pose(district.umbrellas[0])
				_mark("Market box", table * Vector3(.87, 1.41, 0), Vector3.UP)
				_mark("Drink rim", table * Vector3(-1, 1.19, .43), table.basis.z)
				_mark("Water main", Vector3(-62.4, 6.04, 140.94), Vector3.UP)
				_mark("Tank wall", Vector3(-125.9, 3.21, 124.68), Vector3.BACK)
			2:
				var tractor: Transform3D = district.pose(district.tractors[0])
				_mark("Tractor hub", tractor * Vector3(1.92, 1.29, -1.38), tractor.basis.x)
				_mark("Engine grille", tractor * Vector3(0, 1.8, 2.815), tractor.basis.z)
			3:
				var picnic: Transform3D = district.pose(district.parasols[0])
				_mark("Picnic table", picnic * Vector3(.56, 1.05, 0), Vector3.UP)
				_mark("Parasol pole", picnic * Vector3(0, 1.91, .087), picnic.basis.z)
			4:
				var grill: Transform3D = district.pose(district.cookouts[0])
				_mark("Smoker shelf", grill * Vector3(-1.1, 1.135, 1.15), Vector3.UP)
				_mark("Exhaust pipe", grill * Vector3(-2.7, 2.7, -.21), grill.basis.z)
		await process_frame
		for frame in contacts.size() + 1:
			var previous := layer._views.size()
			await process_frame
			_check(layer._views.size() - previous <= Layer.NEW_MESHES_PER_FRAME, "Unbounded prop mesh uploads")
			if layer._dirty.is_empty():
				break
		_check(not layer._views.is_empty() and layer._dirty.is_empty(), "No visible marks in district %d" % sector)
		for view in layer._views.values():
			_check(view.visible and view.mesh.get_surface_count() == 1,
				"Missing clipped surface at %s" % view.position)
		for contact: Array in contacts:
			var view: MeshInstance3D = layer._views[contact[0]]
			var point: Vector3 = view.to_local(contact[1])
			var normal: Vector3 = contact[2]
			var faces := view.mesh.get_faces()
			var found := false
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(point + normal * .012, point - normal * .002,
						faces[i], faces[i+1], faces[i+2]) != null:
					found = true
					break
			_check(found, "The mark is not on the visible face of %s" % contact[3])
	if not failed:
		print("TEXAS_PROP_PAINT_OK marks=", marks)
	quit(1 if failed else 0)


func _cast(a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b, world.GAMEPLAY_RAY_MASK)
	return world.cast_sauce_ray(world.get_world_3d().direct_space_state, query)


func _mark(label: String, at: Vector3, normal: Vector3) -> void:
	var hit := _cast(at + normal * .52, at - normal * .04)
	var layer := fair._prop_paint[fair.active_sector]
	if hit.get("collider") != layer or at.distance_to(hit.position) > .035:
		_check(false, "%s missed %s, hit %s" % [label, at, hit])
		return
	var before := layer.painted_cell_count()
	world._pending_splats.clear()
	world._record_splat(layer, hit.position, hit.normal, world._local, false, ContaminationGrid.KIND_KETCHUP)
	var packet: PackedInt32Array = world._pending_splats
	if packet.size() != 4 or layer.painted_cell_count() <= before:
		_check(false, "%s did not paint a replicated cell" % label)
		return
	var face: int = packet[1] % world.FACES_PER_WALL
	var original := layer.snapshot_cells(face)
	var mirror := Layer.new()
	mirror.cell_size = layer.cell_size
	mirror.brush_radius = layer.brush_radius
	mirror.paint_mayo_cell(face, Vector2i(packet[2], packet[3]), ContaminationGrid.KIND_KETCHUP,
		packet[0] >> world.SPLAT_BRUSH_SHIFT)
	var key: Vector4i = mirror._patches.keys()[0]
	contacts.append([key, hit.position, hit.normal, label])
	_check(layer._patches.has(key) and layer._patches[key].snapshot() == mirror._patches[key].snapshot(),
		"%s did not replay at the same depth" % label)
	_check(not original.is_empty(), "%s could not be serialized" % label)
	mirror.free()
	marks += 1
