extends SceneTree
## Each solid must follow its district and leave existing scenery, guests and
## street edges clear, even after re-entering the plaza through a shelter.
const Fair := preload("res://scripts/texas_fair.gd")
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
		_check_ambush_sites(fair, sector)
	fair.queue_free()
	await process_frame
	if not failed:
		print("TEXAS_FAIR_DETAILS_OK")
	quit(1 if failed else 0)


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
	for item in group.get_children():
		if item is MultiMeshInstance3D:
			pieces += item.multimesh.instance_count
		if item is ContaminableObject:
			_check(item.get_meta(&"fair_sector") == sector and item in fair.paint_targets,
					"Unregistered surface %s" % item.name)
			exclude.append(item.get_rid())
	query.exclude = exclude
	_check(pieces > 0 and exclude.size() == group._blocks.size() and not exclude.is_empty(),
			"Incomplete district %s" % group.name)
	print("%s  pieces %d  solids %d" % [group.name, pieces, exclude.size()])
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
		for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
			var pos := frame * (size * corner * .5)
			_check(Fair.GARDEN_FENCE.contains(sector, pos), "Outside district %s" % pos)
		if frame.origin.y - size.y * .5 < 2.0:
			var inverse := frame.affine_inverse()
			for point in protected:
				var gap := ((inverse * point).abs() - size * .5).max(Vector3.ZERO)
				_check(Vector2(gap.x, gap.z).length() > .75, "Crowded actor at %s" % point)
		# Allow for pavement and the seams of adjoining panels.
		probe.size = (size - Vector3(.02, .15, .02)).max(Vector3.ONE * .02)
		query.transform = frame
		for hit in space.intersect_shape(query, 4):
			_check(false, "Overlap in %s at %s with %s" % [group.name, frame.origin, hit.collider.get_path()])


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
