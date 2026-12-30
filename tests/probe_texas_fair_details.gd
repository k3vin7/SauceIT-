extends SceneTree
## Each solid must follow its district and leave existing scenery, guests and
## street edges clear, even after re-entering the plaza through a shelter.
const Fair := preload("res://scripts/texas_fair.gd")
const Works := preload("res://scripts/texas_waterworks.gd")
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fair := Fair.new()
	fair.stream_sectors = true
	root.add_child(fair)
	await physics_frame
	var refuge := fair.art.get_node("Refuge")
	_check(fair._details.get_child_count() == Fair.SECTORS.NAMES.size(), "Missing districts")
	for sector in [0, 1, 2, 3, 4, 0]:
		if sector != fair.active_sector:
			fair.change_sector(sector, await fair.prepare_sector(sector))
			await physics_frame
		for group in fair._details.get_children():
			var active: bool = group.sector == sector
			_check(group.visible == active and group.can_process() == active, str(group.name))
		for target in fair.paint_targets:
			if target.get_parent() != fair._gate:
				var active: bool = target.get_parent() == refuge or target.get_meta(&"fair_sector") == sector
				if target.visible != active or target.can_process() != active:
					_check(false, "Paint target in wrong sector: %s" % target.get_path())
					break
		_verify(fair, sector)
		_check_fair_props(fair, sector)
		if sector == 1:
			_check_pool_guests(fair)
			_check_water_models(fair._details.get_child(sector))
		_check_ambush_sites(fair, sector)
	fair.queue_free()
	await process_frame
	if not failed:
		print("TEXAS_FAIR_DETAILS_OK")
	quit(1 if failed else 0)


func _check_fair_props(fair: Fair, sector: int) -> void:
	# An overturned produce cart has no 'tomato' in its name. Check the
	# actual mesh source, including multi-mesh batches and the distant view.
	for view: GeometryInstance3D in fair.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh
		if view is MeshInstance3D:
			mesh = view.mesh
		elif view is MultiMeshInstance3D and view.multimesh != null:
			mesh = view.multimesh.mesh
		if mesh:
			var source := ("%s %s %s" % [mesh.resource_path, mesh.resource_name, view.name]).to_lower()
			_check(not source.contains("stage2_tomatinavillage") and not source.contains("tomato")
				and not source.contains("토마토"), "Tomatina scenery at %s" % view.get_path())
	if sector == 0:
		var furniture := fair._refuge_interior.get_node("ShelterFurniture")
		var coolers := 0
		for prop in furniture.get_children():
			if prop is MeshInstance3D and prop.mesh == Fair.FAIR_REFUGE.COOLERS:
				coolers += 1
		_check(coolers == 2, "Missing shelter cooler stacks")
	var block := fair._sector_entries.get_node_or_null("SurvivorBarricade")
	if sector not in [0, 1, 3]:
		_check(block == null, "Unexpected road closure in district %d" % sector)
		return
	var bays := 0
	if block:
		for group: MultiMeshInstance3D in block.get_children():
			var mesh := group.multimesh.mesh
			_check(mesh.resource_path.contains("/Stage3_FairGear/"), "Foreign barrier mesh " + mesh.resource_path)
			if mesh == Fair.GARDEN_FENCE.BARRICADE.RAIL:
				bays += group.multimesh.instance_count
	_check(bays == [16, 8, 0, 9, 0][sector], "Wrong number of fair rails in district %d" % sector)
	var panels := Fair.GARDEN_FENCE.barricade_placements(sector)
	var space := fair.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	# Check scenery above the paving, excluding the intentional actor guard.
	query.collision_mask = 1
	var panel := BoxShape3D.new()
	query.shape = panel
	for pose: Transform3D in panels.get(Fair.GARDEN_FENCE.BARRICADE.RAIL, []):
		_check(Fair.GARDEN_FENCE.contains(sector, pose.origin + pose.basis.z)
			and not Fair.GARDEN_FENCE.contains(sector, pose.origin - pose.basis.z),
			"Road closure off its boundary or facing away from the fair at %s" % pose.origin)
		panel.size = Vector3(pose.basis.x.length() * Fair.GARDEN_FENCE.PANEL_LENGTH, 1.54, .68)
		query.transform = fair.global_transform * pose.orthonormalized().translated_local(Vector3.UP * 1.03)
		for hit in space.intersect_shape(query, 1):
			_check(false, "Scenery crosses fair rail at %s: %s" % [pose.origin, hit.collider.get_path()])


func _check_water_models(works: Works) -> void:
	var counts := {}
	for view in works.get_children():
		if not view is MultiMeshInstance3D:
			continue
		var batch: MultiMesh = view.multimesh
		var name := batch.mesh.resource_name
		if not name.begins_with("Stage3_"):
			continue
		var finish := view.material_override as ShaderMaterial
		_check(finish != null and finish.shader == Works.PLANT_SHADER and finish.get_shader_parameter("use_tint"),
			"Lost metal finish on " + name)
		_check(batch.use_colors and batch.use_custom_data, "Missing paint channels on " + name)
		# The headless renderer has no MultiMesh buffer to read back.
		if DisplayServer.get_name() != "headless":
			for i in batch.instance_count:
				_check(batch.get_instance_color(i) == Color.WHITE, "Darkened vertex paint on " + name)
		counts[name] = counts.get(name, 0) + batch.instance_count
	# Attraction names belong to the localized tracker. A change of locale
	# must never put another floating nameplate over the physical fittings.
	for sign: Label3D in works.find_children("*", "Label3D", true, false):
		_check(sign.text not in Works.STATIONS, "Unexpected attraction nameplate " + sign.text)
	var required := {"Reservoir": 6, "Jacket": 2, "Pedestal": 5, "Tee": 5,
			"ValveGauge": 5, "WaveTile": 2, "PoolSteps": 3, "PoolCaution": 3, "SunSail": 2,
			"Mushroom": 1, "Blaster": 4, "Arch": 3, "Bearing": 2}
	for part: String in required:
		_check(counts.get("Stage3_" + part, 0) == required[part], "Wrong number of " + part)
	for part: String in ["Pipe", "Union", "Elbow", "Port", "Arrow"]:
		_check(counts.has("Stage3_" + part), "Missing water main fitting " + part)


func _check_pool_guests(fair: Fair) -> void:
	# A fallen guest's centre can be clear even if a hand is on the other
	# side of a wall. Sample the surface above the paving and pool floor.
	var space := fair.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = .09
	query.shape = probe
	query.collision_mask = 1 | StageBoundary.GUARD_MASK
	for guest: MeshInstance3D in fair.art.find_children("FairGuest_*", "MeshInstance3D", true, false):
		var cells := {}
		var pose := guest.global_transform
		for surface in guest.mesh.get_surface_count():
			var vertices: PackedVector3Array = guest.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var at := pose * vertex
				var cell := Vector3i(at * 6.)
				if at.y < .305 or cells.has(cell):
					continue
				cells[cell] = true
				query.transform.origin = at
				if not space.intersect_shape(query, 1).is_empty():
					_check(false, "Guest %s intersects water district scenery at %s" % [guest.name, at])
					break


func _check_ambush_sites(fair: Fair, sector: int) -> void:
	var space := fair.get_world_3d().direct_space_state
	# Each throw footprint must fit for every facing, including the back lane.
	var field := CylinderShape3D.new()
	field.radius = 3.
	field.height = 2.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1 | StageBoundary.GUARD_MASK
	query.shape = field
	for point: Vector2 in Fair.MISSION_ROUTES.POPLOTES[sector]:
		var at := fair.to_global(Vector3(point.x, 0., point.y))
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, 1))
		_check(not floor_hit.is_empty() and floor_hit.collider.is_in_group("mayo_floor")
			and absf(floor_hit.position.y - at.y) < .1, "Bad PopLote floor at %s" % point)
		query.transform.origin = at + Vector3.UP * 1.5
		_check(space.intersect_shape(query, 1).is_empty(), "Blocked popcorn scatter at %s" % point)


func _verify(fair: Fair, sector: int) -> void:
	var group := fair._details.get_child(sector)
	var space := fair.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1 | StageBoundary.GUARD_MASK
	var exclude: Array[RID] = []
	var pieces := 0
	var hulls := 0
	var batches := 0
	for item in group.get_children():
		if item is MultiMeshInstance3D:
			pieces += item.multimesh.instance_count
		if item is ContaminableObject:
			_check(item.get_meta(&"fair_sector") == sector and item in fair.paint_targets,
					"Unregistered surface %s" % item.name)
			exclude.append(item.get_rid())
			hulls += 1
		elif item is StaticBody3D and item.name.begins_with("FurnitureHull_"):
			_check(item.collision_layer == StageBoundary.GUARD_MASK and item.collision_mask == 0,
				"Solid proxy intercepted sauce rays")
			hulls += item.get_shape_owners().size()
			batches += 1
			exclude.append(item.get_rid())
	query.exclude = exclude
	_check(pieces > 0 and hulls == group._blocks.size() and not exclude.is_empty(),
			"Incomplete district %s" % group.name)
	print("%s  pieces %d  shapes %d in %d bodies (%d grouped)" % [group.name, pieces, hulls, exclude.size(), batches])
	var protected := PackedVector3Array()
	for guest in fair.art.find_children("FairGuest_*", "MeshInstance3D", true, false):
		protected.append(guest.global_transform * guest.get_aabb().get_center())
	var guards: Array = Fair.MISSION_ROUTES.STANDING[sector] + Fair.MISSION_ROUTES.BURGERS[sector]
	guards.append_array(Fair.MISSION_ROUTES.CHILI_DOGS[sector])
	guards.append_array(Fair.MISSION_ROUTES.STREET_MIX[sector].values())
	for point in guards:
		protected.append(Vector3(point.x, 1, point.y))
	var probe := BoxShape3D.new()
	query.shape = probe
	for data in group._blocks:
		var frame: Transform3D = data[0]
		var size: Vector3 = data[1]
		var cylinder: bool = data.size() > 2 and data[2] == group.Hull.CYLINDER
		var disk := cylinder and absf(frame.basis.z.y) > .99
		for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
			if disk:
				corner = Vector3(corner.x, corner.z, 0)
			var pos := frame * (size * corner * .5)
			_check(Fair.GARDEN_FENCE.contains(sector, pos), "Outside district %s" % pos)
		if frame.origin.y - (size.z if disk else size.y) * .5 < 2.0:
			var inverse := frame.affine_inverse()
			for point in protected:
				var gap := ((inverse * point).abs() - size * .5).max(Vector3.ZERO)
				var distance := Vector2(gap.x, gap.z).length()
				if disk:
					distance = Vector2(gap.x, gap.y).length()
				if cylinder and absf(frame.basis.y.y) > .99:
					var relative := inverse * point
					distance = Vector2(relative.x, relative.z).length() - size.x * .5
				_check(distance > .75, "Crowded actor at %s by %s" % [point, frame.origin])
		# Allow for pavement and the seams of adjoining panels.
		probe.size = (size - Vector3(.02, .15, .02)).max(Vector3.ONE * .02)
		query.shape = probe
		if cylinder:
			var drum := CylinderShape3D.new()
			drum.radius = probe.size.x * .5
			drum.height = probe.size.y
			query.shape = drum
		query.transform = frame
		for hit in space.intersect_shape(query, 4):
			_check(false, "Overlap in %s at %s with %s" % [group.name, frame.origin, hit.collider.get_path()])


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
