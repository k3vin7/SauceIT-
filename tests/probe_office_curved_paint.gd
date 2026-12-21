extends SceneTree

const Surface := preload("res://scripts/texas_fair_paint_mesh.gd")
var world
var failures: Array[String] = []

func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func ray_hit(start: Vector3, end: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, end, world.GAMEPLAY_RAY_MASK)
	return world.cast_sauce_ray(root.world_3d.direct_space_state, query)

func mark(start: Vector3, end: Vector3) -> void:
	var hit := ray_hit(start, end)
	var surface := hit.get("collider") as Surface
	check(surface != null, "No curved paint at %s: %s" % [end, hit])
	if surface == null:
		return
	var cell := surface.paint_mayo(hit.position, hit.normal, ContaminationGrid.KIND_KETCHUP)
	check(cell.x >= 0 and surface.painted_cell_count() > 0, "No mark at %s" % end)
	if cell.x >= 0:
		check(surface._paint_faces[cell.x].mesh.get_faces().size() > 6, "Flat quad at %s" % end)
		var snapshot := surface.snapshot_cells(cell.x)
		var address: int = world._wall_index(surface) * world.FACES_PER_WALL + cell.x + 1
		check(surface.wash_at(hit.position, hit.normal, 1.0).x == cell.x, "Wash missed at %s" % end)
		check(world.apply_grid_snapshot_part(address, snapshot) and surface.painted_cell_count() > 0,
			"Snapshot missed at %s" % end)

func run() -> void:
	var room = load(PracticeRange.OFFICE_SCENE).instantiate()
	root.add_child(room)
	world = load("res://office_range.tscn").instantiate()
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	world.embedded_enter(PracticeRange.SPAWN, 0.0, 0.0)
	var lantern := Vector3(-2, 0, -3)
	var prop := OfficeDecor.build("decor_tomato_lantern", true)
	root.add_child(prop)
	prop.position = lantern
	for entry: Array in world.embedded_followers():
		if entry[1] == OfficeDecor.PIECES_NODE + "/decor_tomato_lantern":
			entry[0].global_transform = prop.global_transform * entry[2]
	await physics_frame
	await physics_frame
	var lamp: Vector3 = room.get_node("Lights/Lamp1").global_position + Vector3.UP * 4.5
	mark(lamp + Vector3.DOWN, lamp)
	mark(lamp + Vector3(.3,-1,0), lamp + Vector3(.3,0,0))
	var corner := lamp + Vector3(.42,0,.42)
	check(ray_hit(corner + Vector3.DOWN, corner + Vector3.UP * .2).is_empty(), "Lamp box corner")
	var pot: Vector3 = room.get_node("Decor/PlantCorner/Pot").global_position
	mark(pot + Vector3.FORWARD, pot)
	mark(pot + Vector3(0,.85,-1), pot + Vector3(0,.85,0))
	check(ray_hit(pot + Vector3(.31,0,.6), pot + Vector3(.31,0,.26)).is_empty(), "Pot box corner")
	# The bathhouse fittings render as one mesh. Aim at the red stool, its
	# basin and the hot bath rail through the invisible walking hull.
	var fittings: Node3D = room.get_node("Annex/ShowerRoom/Bathhouse")
	for local in [Vector3(3.55, .30, 2.16), Vector3(4.36, .56, 1.825),
			Vector3(-.68, 1.5, -.658)]:
		var point := fittings.to_global(local)
		mark(point + Vector3.UP, point)
	for basin in ["Hot", "Cold"]:
		var stream := fittings.get_node(basin + "/Cascade") as MeshInstance3D
		var lip := stream.to_global(Vector3(0, .196, -.15))
		mark(lip + Vector3.UP, lip)
	# 잭오랜턴은 부품을 처음 치수로 두고 통째로 키운다(`OfficeDecor._lantern`). 자리는 처음 치수로 적고 그 배율을 곱한다.
	var size: float = (prop.find_child("Lantern", true, false) as Node3D).scale.x
	mark(lantern + Vector3(0,.24,-1) * size, lantern + Vector3(0,.24,0) * size)
	check(ray_hit(lantern + Vector3(.22,.24,-.6) * size, lantern + Vector3(.22,.24,-.19) * size).is_empty(), "Lantern box corner")
	if failures.is_empty():
		print("OFFICE_CURVED_PAINT_OK")
	room.queue_free()
	world.queue_free()
	prop.queue_free()
	await process_frame
	quit(int(not failures.is_empty()))
