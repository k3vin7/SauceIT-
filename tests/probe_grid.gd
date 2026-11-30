extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	# The opening sequence is not what this file is about, and it would change the
	# street under it: it places its own bodies and keeps the standing roster off
	# the map. Switched off here, before the world is built -- the world builds
	# itself in `_ready()`, so there is no later chance to ask for this.
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


func _run() -> void:
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var floor_node: FloorContamination = scene._floor
	var grid: ContaminationGrid = floor_node.grid
	print("floor grid %dx%d at %.2f m/cell, brush radius %.2f m" % [
		grid.width, grid.height, grid.cell_size, floor_node.brush_radius])

	var code: String = grid.material.shader.code
	_check(code.contains("stain_contour(contour_texture, mask_uv)"),
		"the floor shader does not sample the stain contour")
	_check(grid.contour_texture != null, "the floor did not allocate a contour texture")
	_check(not grid.image.has_mipmaps(), "the grid generated mipmaps")
	_check(grid.image.get_format() == Image.FORMAT_R8, "the grid image is not R8")

	var local := Vector2(2.0, 2.0)
	var at := floor_node.to_global(Vector3(local.x, 0.0, local.y))
	var cell := floor_node.paint_mayo(at)
	var index := cell.y * grid.width + cell.x
	_check(cell.x >= 0 and floor_node.is_mayo_at(at), "one splat did not mark the floor")
	_check(grid.contour_cells[index] >= 128, "one splat left no visible contour")
	_check(floor_node.thickness_at(at) < floor_node.slip_thickness,
		"one layer reached the slip threshold")
	grid.upload_if_dirty()
	_check(grid.bytes_uploaded > 0, "the new stain did not upload")

	var snapshot := grid.snapshot()
	grid.clear()
	_check(grid.cells[index] == 0 and grid.contour_cells[index] == 0,
		"clearing the floor left a visible or physical mark")
	_check(grid.restore_cells(snapshot) and grid.snapshot() == snapshot,
		"restoring the floor lost paint data")

	if failures.is_empty():
		print("MAYO_GRID_OK")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)
