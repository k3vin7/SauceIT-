extends SceneTree
## Rebuild from the saved district scenes with Invoke-GodotCheck.ps1.
## Only the supplemental spray surfaces are written. Never re-save the map.
const Fair := preload("res://scripts/texas_fair.gd")
const Faces := preload("res://scripts/texas_prop_faces.gd")
var fair: Fair
var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var data: Faces
var covered := 0
var sector := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	fair = Fair.new()
	fair.set_meta(&"bake_prop_paint", true)
	fair.stream_sectors = true
	root.add_child(fair)
	space = fair.get_world_3d().direct_space_state
	ray.collision_mask = 3
	var args := OS.get_cmdline_user_args()
	for id in Fair.SECTORS.NAMES.size():
		if not args.is_empty() and not args.has(str(id)):
			continue
		sector = id
		if sector != fair.active_sector:
			fair.change_sector(sector, await fair.prepare_sector(sector))
		await physics_frame
		await physics_frame
		data = Faces.new()
		covered = 0
		_collect()
		data.shape = ConcavePolygonShape3D.new()
		data.shape.set_faces(data.triangles)
		if data.triangles.is_empty() or ResourceSaver.save(data, Faces.PATH % sector, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("Could not write district %d" % sector)
			quit(1)
			return
		print("PROP_PAINT district=%d triangles=%d covered=%d cells=%d" % [
			sector, data.triangles.size()/3, covered, data.cells.size()])
		data = null
	quit()


func _collect() -> void:
	# The shared shell is present in every streamed scene. Its prop clusters
	# are assigned by position, just like the original authored receivers.
	for view: MeshInstance3D in fair.art.get_children().filter(func(v): return v is MeshInstance3D):
		if view.name in [&"BigTex", &"ParkHorizon", &"ParkGround__Wide"]:
			continue
		_view(view, true)
	for view: MeshInstance3D in fair._sector_art.find_children("*", "MeshInstance3D", true, false):
		var key := String(view.name).get_slice("__", 0)
		if key.begins_with("FairGuest_") or key.begins_with("GrassBlades_") or key.begins_with("EntranceBalloons") \
				or key.contains("Planting") or key in ["EntranceGrove", "EntranceWoodlandFloor"]:
			continue
		_view(view)
	if sector == 3:
		for view: MeshInstance3D in fair._midway_festival_details.get_parent().find_children("*", "MeshInstance3D", true, false):
			if not view.name.begins_with("MidwayFloatingBalloons"):
				_view(view)
	var curb := fair._sector_entries.get_node_or_null("PlantingCurbs") as MeshInstance3D
	if curb:
		_view(curb)
	if sector == 0:
		for view: MeshInstance3D in fair._refuge_interior.get_node("ShelterFurniture").find_children("*", "MeshInstance3D", true, false):
			_view(view)
		for view: MeshInstance3D in fair._refuge_doors.find_children("*", "MeshInstance3D", true, false):
			if view.get_parent().name != &"FinalSectorLock":
				_view(view)
	for view: MeshInstance3D in fair._stands.find_children("*", "MeshInstance3D", true, false):
		_view(view)
	# Read the placements that built each batch, not GPU instance buffers.
	var box := BoxMesh.new().get_faces()
	for street in fair._streets.get_children():
		if street.sector == sector:
			for pose: Transform3D in street._parts:
				_add((street.global_transform * pose) * box)
	for district in fair._details.get_children():
		if district.sector != sector:
			continue
		var shapes := {}
		for key: Vector3i in district._tiles:
			for piece: Array in district._tiles[key]:
				var radii: Color = piece[2]
				var shape := Vector3(key.z, radii.r, radii.g)
				if not shapes.has(shape):
					var points: PackedVector3Array = district._shape(key.z).get_faces()
					if key.z >= 0:
						for i in points.size():
							var r := radii.g if points[i].y > 0. else radii.r
							points[i] *= Vector3(r, 1., r)
					shapes[shape] = points
				_add((district.global_transform * piece[0]) * shapes[shape])


func _view(view: MeshInstance3D, shared := false) -> void:
	if view.is_visible_in_tree() and view.mesh != null:
		_add(view.global_transform * view.mesh.get_faces(), shared)


func _add(points: PackedVector3Array, shared := false) -> void:
	for i in range(0, points.size(), 3):
		var a := points[i]
		var b := points[i + 1]
		var c := points[i + 2]
		var center := (a + b + c) / 3.
		if center.y < .044 or center.y > (38. if sector == 4 else 13.):
			continue
		if shared and Fair.SECTORS.at_position(center) != sector:
			continue
		var normal := (c - a).cross(b - a)
		# Skip sub-cell details and undersides resting against the ground.
		if normal.length_squared() < .002 ** 2:
			continue
		normal = normal.normalized()
		if normal.y < -.85 and center.y < .38:
			continue
		ray.from = center + normal * .012
		ray.to = center - normal * .005
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and not hit.collider.has_meta(&"sauce_pass_through") \
				and (hit.collider is ContaminableObject or hit.collider.is_in_group("mayo_floor")):
			covered += 1
			continue
		var index := data.triangles.size()
		data.triangles.append(a)
		data.triangles.append(b)
		data.triangles.append(c)
		var low := Vector3i((a.min(b).min(c) / Faces.CELL).floor())
		var high := Vector3i((a.max(b).max(c) / Faces.CELL).floor())
		for x in range(low.x, high.x + 1):
			for z in range(low.z, high.z + 1):
				for y in range(low.y, high.y + 1):
					var cell := Vector3i(x, y, z)
					if not data.cells.has(cell):
						data.cells[cell] = PackedInt32Array()
					data.cells[cell].append(index)
