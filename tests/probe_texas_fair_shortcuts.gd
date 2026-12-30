extends SceneTree

const FAIR := preload("res://scripts/texas_fair.gd")
const GATES := ["WaterGate", "PowerGate", "RadioGate"]
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	var fair := FAIR.new()
	fair.stream_sectors = not OS.get_cmdline_user_args().has("full")
	root.add_child(fair)
	var player := MayoPlayer.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = MayoPlayer.CAPSULE_RADIUS
	capsule.height = MayoPlayer.CAPSULE_HEIGHT
	shape.shape = capsule
	player.add_child(shape)
	player.collision_mask |= StageBoundary.GUARD_MASK
	root.add_child(player)
	player.set_physics_process(false)
	await physics_frame
	var gates := fair.get_node("MissionShortcuts")
	_check(gates.get_child_count() == FAIR.MISSION_COUNT, "Expected one shortcut per district")
	var reported := 0
	for mission: int in [1, 0, 2]:
		var gate := gates.get_node(GATES[mission]) as Node3D
		var sector := mission + 1
		if fair.stream_sectors:
			fair.change_sector(sector, await fair.prepare_sector(sector))
		await physics_frame
		_check(gate.is_visible_in_tree(), "%s missing in district" % gate.name)
		for label: Label3D in gate.find_children("*", "Label3D", true, false):
			_check(not label.no_depth_test and label.billboard == BaseMaterial3D.BILLBOARD_DISABLED,
				"%s has a floating notice" % gate.name)
		_cross(player, gate, false)
		var pending := reported | (sector << FAIR.MISSION_COUNT)
		fair.apply_state(pending, 7)
		await physics_frame
		_check(fair.progress_state() == Vector3i(pending, 7, 0), "Pending mission snapshot changed")
		_check(fair._gate.position.y == fair._gate_y, "Cotton Bowl opened before the final report")
		_cross(player, gate, true)
		if mission == 1:
			_check_stock_fence(fair, player)
		for other in GATES.size():
			var portal := gates.get_node(GATES[other]) as Node3D
			var shown := not fair.stream_sectors or other == mission
			_check(portal.is_visible_in_tree() == shown, "Wrong district visible for %s" % portal.name)
			_check(portal.get_node("Shutter").visible == (other != mission and (reported & (1 << other)) == 0),
				"Wrong shortcut state for %s" % portal.name)
		reported |= 1 << mission
		fair.apply_state(reported, 7)
		await physics_frame
		_cross(player, gate, true)
		# Reapply the unreported snapshot after a reset as a joining peer would.
		fair.apply_state(0, 0)
		await physics_frame
		_cross(player, gate, false)
		fair.apply_state(pending, 7)
		await physics_frame
		_cross(player, gate, true)
		fair.apply_state(reported, 7)
	_check(fair._gate.position.y > fair._gate_y, "Cotton Bowl stayed closed after three reports")
	if fair.stream_sectors:
		fair.change_sector(2, await fair.prepare_sector(2))
		await physics_frame
		_cross(player, gates.get_node("PowerGate"), true)
	fair.queue_free()
	player.queue_free()
	await process_frame
	if not failed:
		print("TEXAS_FAIR_SHORTCUTS_OK")
	quit(1 if failed else 0)


func _check_stock_fence(fair: FAIR, player: MayoPlayer) -> void:
	# The power gate closes the north end of the livestock street.
	var gate := fair.get_node("MissionShortcuts/PowerGate") as Node3D
	var opening := AABB(gate.position + Vector3(-3.2, .15, -1.5), Vector3(6.4, 3.4, 3.0))
	var part := fair.art.get_node("Sector2/Court") as MeshInstance3D
	var faces := part.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var bounds := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
		if opening.intersects(part.global_transform * bounds):
			_check(false, "Stockyard mesh spans the service opening")
			break
	for approach: float in [-1.0, 1.0]:
		for x: float in [-2.6, 0.0, 2.6]:
			var at := Vector3(gate.position.x + x, MayoPlayer.CAPSULE_HEIGHT * .5 + .16, gate.position.z + approach * 4.0)
			_check(not player.test_move(Transform3D(Basis.IDENTITY, at), Vector3.BACK * (-8.0 * approach)),
				"Player blocked at livestock opening from %s" % at)


func _cross(player: MayoPlayer, gate: Node3D, opened: bool) -> void:
	var shutter := gate.get_node("Shutter") as Node3D
	_check(shutter.is_visible_in_tree() != opened, "Shutter visibility disagrees at %s" % gate.name)
	for approach: float in [-1.0, 1.0]:
		for x: float in [-5.1, -2.6, 0.0, 2.6, 5.1]:
			var at := gate.to_global(Vector3(x, MayoPlayer.CAPSULE_HEIGHT * .5 + .16, approach * 2.5))
			var hit := KinematicCollision3D.new()
			var blocked := player.test_move(Transform3D(Basis.IDENTITY, at), gate.global_basis.z * (-5.0 * approach), hit)
			var wing := absf(x) > 4.0
			if opened and not wing:
				if blocked:
					_check(false, "%s still blocked at %s by %s" % [gate.name, hit.get_position(), hit.get_collider()])
			else:
				var structure := gate if wing else shutter
				_check(blocked and hit.get_collider() is ContaminableObject and structure.is_ancestor_of(hit.get_collider()),
					"No paintable %s obstruction at %s" % [structure.name, at])
