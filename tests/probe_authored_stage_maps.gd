extends SceneTree

const FESTIVAL := "res://maps/festival_street/festival_street_map.tscn"
const TOMATINA := "res://maps/tomatina/tomatina_map.tscn"
const TEXAS := "res://maps/texas_fair/texas_fair_map.tscn"
const ROUND_TRIP := "res://.godot/street_edit_round_trip.tscn"

var failures := PackedStringArray()


func _initialize() -> void:
	_check_festival_navigation()
	_check_tomatina_data()
	_check_texas_placements()
	for failure in failures:
		push_error(failure)
	print("AUTHORED_STAGE_MAPS_OK" if failures.is_empty() else "AUTHORED_STAGE_MAPS_FAILED")
	quit(0 if failures.is_empty() else 1)


func _check_festival_navigation() -> void:
	StreetMap.layout_override = null
	var floor_before := StreetMap.floor_cells()
	var bounds_before := StreetMap.bounds()
	var paths_before := StreetMap.walkable_cells()
	var map := (load(FESTIVAL) as PackedScene).instantiate() as Node3D
	StreetMap.layout_override = FestivalStreetLayout.new(map)
	_check(StreetMap.bounds() == bounds_before, "Festival Street bounds")
	_check(StreetMap.floor_cells() == floor_before, "Festival Street floor")
	_check(StreetMap.walkable_cells() == paths_before, "Festival Street walkable cells")
	StreetMap.layout_override = null
	map.free()


func _check_tomatina_data() -> void:
	TomatinaMap.use_authored(null)
	StreetMap.layout_override = TomatinaMap.new()
	var floor_before := TomatinaMap.floor_cells()
	var roster_before := TomatinaMap.roster()
	var blocked_before := TomatinaMap.blocked_cells()
	var entrance_before := TomatinaMap.entrance_obstacles()
	var map := (load(TOMATINA) as PackedScene).instantiate()
	var authored := TomatinaAuthoredMap.from_root(map)
	TomatinaMap.use_authored(authored)
	_check(TomatinaMap.floor_cells() == floor_before, "Tomatina floor")
	_check(TomatinaMap.entrance_obstacles() == entrance_before, "Tomatina entrance")
	_check(TomatinaMap.blocked_cells() == blocked_before, "Tomatina blocking")
	var roster_after := TomatinaMap.roster()
	_check(roster_before.size() == roster_after.size(), "Tomatina roster size")
	for index in mini(roster_before.size(), roster_after.size()):
		var before: Array = roster_before[index]
		var after: Array = roster_after[index]
		_check(before[0] == after[0] and (before[1] as Vector2).is_equal_approx(after[1])
			and before.slice(2) == after.slice(2), "Tomatina roster entry %d" % index)
	TomatinaMap.use_authored(null)
	StreetMap.layout_override = null
	var scene := load(map.get_node("Art/Streets/Leg0").scene_file_path) as PackedScene
	_round_trip(scene)
	map.free()


func _round_trip(scene: PackedScene) -> void:
	var zone := scene.instantiate() as Node3D
	var pieces := zone.find_children("*", "MeshInstance3D", true, false)
	_check(pieces.size() >= 2, "Selectable street placements")
	var removed_path := zone.get_path_to(pieces[0])
	pieces[0].free()
	var moved := pieces[1] as TomatinaArtPiece
	_check(TomatinaMapEditor.can_regenerate(moved, zone), "Untouched generated placement")
	moved.set_meta(&"map_locked", true)
	_check(not TomatinaMapEditor.can_regenerate(moved, zone), "Locked generated placement")
	moved.remove_meta(&"map_locked")
	moved.position += Vector3(1, 0, 2)
	moved.rotation.y += 0.5
	_check(not TomatinaMapEditor.can_regenerate(moved, zone), "Manually transformed placement")
	moved.set_meta(&"map_locked", true)
	var copy := moved.duplicate() as Node3D
	copy.name = "RoundTripCopy"
	moved.get_parent().add_child(copy)
	copy.owner = zone
	_check(not TomatinaMapEditor.can_regenerate(copy, zone), "Manually duplicated placement")
	var moved_path := zone.get_path_to(moved)
	var copy_path := zone.get_path_to(copy)
	var transform := moved.transform
	var packed := PackedScene.new()
	if packed.pack(zone) != OK or ResourceSaver.save(packed, ROUND_TRIP) != OK:
		failures.append("Save edited zone")
	else:
		var loaded := (ResourceLoader.load(ROUND_TRIP, "PackedScene",
			ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		var reopened := loaded.get_node_or_null(moved_path) as Node3D
		_check(reopened != null and reopened.transform.is_equal_approx(transform)
			and reopened.has_meta(&"map_locked"), "Saved move, rotation and lock")
		_check(loaded.has_node(copy_path) and not loaded.has_node(removed_path), "Saved duplicate and deletion")
		loaded.free()
	zone.free()


func _check_texas_placements() -> void:
	var map := (load(TEXAS) as PackedScene).instantiate()
	var total := 0
	for zone in map.get_children():
		for piece: MeshInstance3D in zone.find_children("*", "MeshInstance3D", true, false):
			_check(piece.mesh != null and piece.source != null, "Texas mesh: %s" % piece.name)
			total += 1
	_check(total == 955, "Texas baked mesh count")
	map.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
