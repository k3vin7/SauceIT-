extends SceneTree
## Compare both R8 upload buffers against the dense grid, including the
## overlapping samples at four-way seams and short outer tiles.
var sparse := ContaminationGrid.new()
var dense := ContaminationGrid.new()
var failed := false


func _initialize() -> void:
	sparse.sparse = true
	for grid in [dense, sparse]:
		grid.track_tile_paint = true
		grid.configure(Vector2(6.1, 5.7), .1, Color.WHITE, 8)
		grid.paint_cell(Vector2i(8, 8), .37, 2)
		grid.paint_cell(Vector2i(30, 26), .31, 3, -1, ContaminationGrid.KIND_KETCHUP)
		grid.upload_if_dirty(1)
		grid.paint_cell(Vector2i(7, 8), .22, 1, -1, ContaminationGrid.KIND_MUSTARD)
	_check_masks()
	var saved := sparse.snapshot()
	var saved_dense := dense.snapshot()
	for grid in [dense, sparse]:
		grid.erase_disc(Vector2i(8, 7), .4)
		grid.fill_rect(Vector2i(0, 0), Vector2i(60, 56), 2, ContaminationGrid.KIND_MAYO)
	_check_masks()
	for grid in [dense, sparse]:
		grid.erase_disc(Vector2i(4, 5), .25)
		grid.paint_cell(Vector2i(16, 16), .3, 2, -1, ContaminationGrid.KIND_KETCHUP)
	_check_masks()
	for grid in [dense, sparse]:
		grid.fill_rect(Vector2i(0, 0), Vector2i(60, 56), 0, 0)
	_check_masks()
	if not sparse._sparse_masks.is_empty():
		failed = true
		push_error("Empty sparse tiles retained backing buffers")
	dense.restore_cells(saved_dense)
	if not sparse.restore_cells(saved):
		failed = true
	_check_masks()
	for grid in [dense, sparse]:
		grid.clear()
	_check_masks()
	if not failed:
		print("SPARSE_MASKS_OK")
	quit(1 if failed else 0)


func _check_masks() -> void:
	while sparse.dirty:
		sparse.upload_if_dirty(1)
	dense.upload_if_dirty()
	if sparse._sparse_masks.size() > ContaminationGrid.RECENT_MASK_LIMIT:
		failed = true
		push_error("Retained too many cold tile masks")
	for i in dense.tile_count():
		var sample := dense._tile_samples[i]
		var thickness := dense._tile_bytes(dense.cells, sample)
		var contour := dense._tile_bytes(dense.contour_cells, sample)
		var masks := sparse._sparse_masks.get(i) as ContaminationGrid.SparseMasks
		if masks == null:
			masks = sparse._load_sparse_masks(i, sample)
		if masks.thickness == thickness and masks.contour == contour:
			continue
		failed = true
		push_error("Mask mismatch at tile %d" % i)
