extends "res://tools/bake_texas_prop_paint.gd"

## Sample the same authored faces with and without the extra spray body.
## No asset writes. Includes static instances before MultiMesh batching.
var caster := preload("res://scripts/mayo_prototype.gd").new()
var candidates := 0
var reached := 0
var prior := 0
var cursor := 0
var missed := []
var direct := 0
var occluded := 0
var blockers := {}


func _run() -> void:
	fair = Fair.new()
	fair.set_meta(&"bake_prop_paint", true)
	fair.stream_sectors = true
	root.add_child(fair)
	fair._register_prop_paint()
	space = fair.get_world_3d().direct_space_state
	ray.collision_mask = caster.GAMEPLAY_RAY_MASK
	var complete := true
	for id in Fair.SECTORS.NAMES.size():
		sector = id
		if sector != fair.active_sector:
			fair.change_sector(sector, await fair.prepare_sector(sector))
		await physics_frame
		await physics_frame
		candidates = 0
		reached = 0
		prior = 0
		direct = 0
		occluded = 0
		blockers.clear()
		missed.clear()
		_collect()
		print("PROP_AUDIT district=%s samples=%d existing=%d with_props=%d missed=%s" % [
			sector, candidates, prior, reached, missed])
		print("PROP_RAYS district=%s direct=%d nearer=%d blockers=%s" % [sector, direct, occluded, blockers])
		complete = complete and candidates > 0 and reached == candidates and reached > prior \
			and blockers.is_empty() and direct + occluded == candidates
	caster.free()
	quit(0 if complete else 1)


func _add(points: PackedVector3Array, shared := false) -> void:
	const STEP := 131
	var start := cursor
	cursor = posmod(start - points.size() / 3, STEP)
	var exclude: Array[RID] = [fair._prop_paint[sector].get_rid()]
	for i in range(start * 3, points.size(), STEP * 3):
		var a := points[i]
		var b := points[i+1]
		var c := points[i+2]
		var center := (a + b + c) / 3.
		# Sample sides and tops at player height, excluding tiny trim.
		if center.y < .10 or center.y > 5. or (shared and Fair.SECTORS.at_position(center) != sector):
			continue
		var normal := (c-a).cross(b-a)
		if normal.length_squared() < .003 ** 2:
			continue
		normal = normal.normalized()
		if normal.y < -.25:
			continue
		candidates += 1
		ray.from = center + normal * .018
		ray.to = center - normal * .012
		ray.exclude = exclude
		var old := caster.cast_sauce_ray(space, ray)
		if _paints(old):
			prior += 1
		ray.exclude = []
		var hit := caster.cast_sauce_ray(space, ray)
		if _paints(hit):
			reached += 1
		elif missed.size() < 5:
			missed.append(center)
		# Also approach from a normal firing distance. Some authored points
		# are hidden inside other props, so count nearer surfaces separately.
		ray.from = center + normal * 1.5
		hit = caster.cast_sauce_ray(space, ray)
		if _paints(hit):
			if hit.position.distance_to(center) < .025:
				direct += 1
			else:
				occluded += 1
		else:
			var path := str(hit.collider.get_path()) if not hit.is_empty() else "empty"
			blockers[path] = blockers.get(path, 0) + 1


func _paints(hit: Dictionary) -> bool:
	return not hit.is_empty() and (hit.collider is ContaminableObject or hit.collider.is_in_group("mayo_floor"))
