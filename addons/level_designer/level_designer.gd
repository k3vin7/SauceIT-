@tool
extends EditorPlugin

const ART_PIECE := preload("res://addons/level_designer/tomatina_art_piece.tscn")
const TOMATINA := "res://maps/tomatina/tomatina_map.tscn"
const ENEMY := "토마토 졸개 (스폰 마커)"

var dock: ScrollContainer
var controls: VBoxContainer
var zones: OptionButton
var palette: OptionButton
var preview: TextureRect
var status: Label
var placement: CheckButton
var ground_placement: CheckButton
var brush: CheckButton
var snap: CheckButton
var random_rotation: CheckButton
var avoid_overlap: CheckButton
var min_scale: SpinBox
var max_scale: SpinBox
var density: SpinBox
var spacing: SpinBox
var seed_value: SpinBox
var rng := RandomNumberGenerator.new()
var opened: Node
var saved_ground: TomatinaAuthoredMap
var saved_ground_timestamp := 0
var last_stamp := Vector3.INF


func _enter_tree() -> void:
	dock = ScrollContainer.new()
	dock.name = "레벨 편집"
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	controls = VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock.add_child(controls)
	zones = OptionButton.new()
	controls.add_child(zones)
	for index in TomatinaMapEditor.NAMED_REGIONS.size():
		var leg: String = TomatinaMapEditor.NAMED_REGIONS[index]
		zones.add_item("구역 %d (%s)" % [index, leg])
		zones.set_item_metadata(index, leg)
	_button("선택한 구역 열기", _open_zone)
	_button("선택 구역 재생성", _regenerate)
	_button("씬에 저장", _save)
	_button("이동 가능 영역 검사", _check_navigation)
	_button("바닥 격자 전환", _toggle_floor_grid)
	ground_placement = _check("Shift+클릭으로 높이점 추가", false)
	_button("선택 프랍 잠금 전환", _toggle_lock)
	_button("현재 구역의 같은 모델 교체", _replace_model)
	palette = OptionButton.new()
	palette.clip_text = true
	controls.add_child(palette)
	palette.item_selected.connect(func(_index: int) -> void: _preview_model())
	_button("선택한 경로를 따라 배치", _place_along_path)
	preview = TextureRect.new()
	preview.custom_minimum_size.y = 72
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	controls.add_child(preview)
	placement = _check("Shift+클릭으로 프랍 배치", false)
	ground_placement.toggled.connect(func(enabled: bool) -> void:
		if enabled:
			placement.button_pressed = false
			status.text = "전체 맵의 도로를 Shift+클릭한 뒤 높이점을 위아래로 옮기세요.")
	placement.toggled.connect(func(enabled: bool) -> void:
		if enabled:
			ground_placement.button_pressed = false)
	brush = _check("드래그로 연속 배치", false)
	snap = _check("지면 높이에 맞춤", true)
	random_rotation = _check("수평 회전 무작위", false)
	avoid_overlap = _check("메시 경계가 겹치면 건너뛰기", false)
	min_scale = _number("최소 크기 배율", 0.1, 5.0, 0.05, 1.0)
	max_scale = _number("최대 크기 배율", 0.1, 5.0, 0.05, 1.0)
	density = _number("한 번에 놓을 프랍 수", 1, 24, 1, 1)
	spacing = _number("최소 간격 (m)", 0.25, 64.0, 0.25, 2.0)
	seed_value = _number("무작위 시드", 0, 2147483647, 1, 42)
	rng.seed = int(seed_value.value)
	seed_value.value_changed.connect(func(value: float) -> void: rng.seed = int(value))
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_child(status)
	add_control_to_dock(DOCK_SLOT_RIGHT_BL, dock)
	scene_changed.connect(_scene_changed)
	set_input_event_forwarding_always_enabled()
	_load_palette.call_deferred()


func _exit_tree() -> void:
	scene_changed.disconnect(_scene_changed)
	remove_control_from_docks(dock)
	dock.queue_free()


func _button(label_text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label_text
	button.pressed.connect(callback)
	controls.add_child(button)


func _check(label_text: String, enabled: bool) -> CheckButton:
	var control := CheckButton.new()
	control.text = label_text
	control.button_pressed = enabled
	controls.add_child(control)
	return control


func _number(label_text: String, low: float, high: float, step: float, value: float) -> SpinBox:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.step = step
	box.value = value
	row.add_child(box)
	controls.add_child(row)
	return box


func _load_palette() -> void:
	if not is_instance_valid(palette):
		return
	palette.add_item(ENEMY)
	var models := TomatinaArtPiece.kit()._meshes.keys()
	models.sort()
	for key in models:
		palette.add_item(key)
	_scene_changed(EditorInterface.get_edited_scene_root())


func _preview_model() -> void:
	preview.texture = null
	if palette.selected <= 0:
		return
	var mesh := TomatinaArtPiece.kit().mesh_for(palette.get_item_text(palette.selected))
	if mesh != null:
		var images := EditorInterface.make_mesh_previews([mesh], 96)
		if not images.is_empty():
			preview.texture = images[0]


func _scene_changed(root: Node) -> void:
	opened = root
	saved_ground = null
	last_stamp = Vector3.INF
	if opened == null or not is_instance_valid(status):
		return
	if opened.has_meta(&"tomatina_street_zone"):
		zones.select(TomatinaMapEditor.NAMED_REGIONS.find(opened.get_meta(&"tomatina_street_zone")))
	status.text = "프랍을 배치하거나 재생성하려면 토마티나 거리 구역 씬을 여세요."


func _open_zone() -> void:
	var leg: String = zones.get_selected_metadata()
	EditorInterface.open_scene_from_path("res://maps/tomatina/streets_%s.tscn" % leg.to_lower())


func _save() -> void:
	status.text = "저장할 씬 탭을 먼저 여세요."
	if is_instance_valid(opened) and not opened.scene_file_path.is_empty():
		var error := EditorInterface.save_scene()
		status.text = "%s 저장 완료" % opened.scene_file_path if error == OK \
			else "씬을 저장하지 못했습니다 (%s)." % error_string(error)


func _toggle_lock() -> void:
	var undo := get_undo_redo()
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	if not is_instance_valid(opened) or nodes.is_empty():
		return
	undo.create_action("프랍 잠금 전환", UndoRedo.MERGE_DISABLE, opened)
	for node in nodes:
		if node.owner != opened or not node is Node3D:
			continue
		var had_lock := node.has_meta(&"map_locked")
		if had_lock:
			undo.add_do_method(node, &"remove_meta", &"map_locked")
			undo.add_undo_method(node, &"set_meta", &"map_locked", true)
		else:
			undo.add_do_method(node, &"set_meta", &"map_locked", true)
			undo.add_undo_method(node, &"remove_meta", &"map_locked")
	undo.commit_action()
	status.text = "프랍 잠금 상태를 변경했습니다. 씬을 저장하세요."


func _regenerate() -> void:
	if not is_instance_valid(opened) or not opened.has_meta(&"tomatina_street_zone"):
		status.text = "재생성할 거리 구역 씬을 먼저 여세요."
		return
	var layout := ResourceLoader.load(TOMATINA, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if layout == null:
		status.text = "저장된 토마티나 맵을 열 수 없습니다."
		return
	var previous_layout = StreetMap.layout_override
	var previous_map = TomatinaMap.authored
	TomatinaMap.use_authored(TomatinaAuthoredMap.from_scene(layout))
	StreetMap.layout_override = TomatinaMap.new()
	var art := TomatinaVillageArt.new()
	var draft := Node3D.new()
	if art.load_kit():
		art.recording = true
		art.record_tag = "street"
		art._build_frontages()
		art.record_tag = "arcade"
		art.add_arcades()
		TomatinaMapEditor.add_street_pieces(draft, art.recorded)
	StreetMap.layout_override = previous_layout
	TomatinaMap.use_authored(previous_map)
	var leg: String = opened.get_meta(&"tomatina_street_zone")
	var undo := get_undo_redo()
	var changes := 0
	undo.create_action("토마티나 %s 재생성" % leg, UndoRedo.MERGE_DISABLE, opened)
	for group in opened.get_children():
		for piece in group.get_children():
			if not piece is TomatinaArtPiece or not TomatinaMapEditor.can_regenerate(piece, opened):
				continue
			var target := draft.get_node_or_null("%s/%s/%s" % [group.name, leg, piece.name]) as TomatinaArtPiece
			if target == null or target.model != piece.model or target.transform.is_equal_approx(piece.transform):
				continue
			# A shift larger than a tile can mean the generator reordered this model's placements.
			if target.position.distance_to(piece.position) > StreetMap.CELL:
				continue
			undo.add_do_property(piece, &"transform", target.transform)
			undo.add_do_method(piece, &"set_meta", &"generated_transform", target.transform)
			undo.add_undo_property(piece, &"transform", piece.transform)
			undo.add_undo_method(piece, &"set_meta", &"generated_transform", piece.transform)
			changes += 1
	undo.commit_action()
	draft.free()
	status.text = "%s의 자동 배치 %d개를 저장된 바닥과 경로에 맞춰 갱신했습니다." % [leg, changes]


func _replace_model() -> void:
	if not is_instance_valid(opened) or not opened.has_meta(&"tomatina_street_zone") or palette.selected <= 0:
		return
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size() != 1 or not selected[0] is TomatinaArtPiece:
		status.text = "기존 프랍 하나를 선택하고 목록에서 교체할 모델을 고르세요."
		return
	var source: String = selected[0].model
	var target := palette.get_item_text(palette.selected)
	var undo := get_undo_redo()
	var count := 0
	undo.create_action("%s 모델 교체" % source, UndoRedo.MERGE_DISABLE, opened)
	for piece in opened.find_children("*", "MeshInstance3D", true, false):
		if piece is TomatinaArtPiece and piece.model == source and TomatinaMapEditor.can_regenerate(piece, opened):
			undo.add_do_property(piece, &"model", target)
			undo.add_undo_property(piece, &"model", source)
			count += 1
	undo.commit_action()
	status.text = "자동 배치된 프랍 %d개의 모델을 교체했습니다." % count


func _toggle_floor_grid() -> void:
	if not is_instance_valid(opened) or not opened is TomatinaMapEditor:
		status.text = "토마티나 전체 맵 씬을 여세요."
		return
	var floor_map := opened.get_node_or_null("Floor") as GridMap
	if floor_map == null:
		return
	var undo := get_undo_redo()
	undo.create_action("바닥 격자 표시 전환", UndoRedo.MERGE_DISABLE, opened)
	undo.add_do_property(floor_map, &"visible", not floor_map.visible)
	undo.add_undo_property(floor_map, &"visible", floor_map.visible)
	undo.commit_action()
	if floor_map.visible:
		EditorInterface.edit_node(floor_map)
	status.text = "Floor 타일을 칠하면 도로의 포장과 이동 범위가 바뀝니다." if floor_map.visible \
		else "실제 지형 표면 표시 중"


func _ground_click(camera: Camera3D, event: InputEventMouseButton) -> int:
	if not is_instance_valid(opened) or not opened is TomatinaMapEditor:
		status.text = "높이점을 배치하려면 토마티나 전체 맵 씬을 여세요."
		return AFTER_GUI_INPUT_STOP
	if not event.pressed:
		return AFTER_GUI_INPUT_STOP
	var ground := TomatinaAuthoredMap.read_ground(opened)
	var origin: Vector3 = opened.to_local(camera.project_ray_origin(event.position))
	var direction: Vector3 = opened.global_basis.inverse() * camera.project_ray_normal(event.position)
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)
	if hit == null:
		return AFTER_GUI_INPUT_STOP
	# Refine the projected position on an existing slope.
	for index in 4:
		var height := ground.ground_height(hit)
		var refined = Plane(Vector3.UP, height).intersects_ray(origin, direction)
		if refined == null:
			break
		hit = refined
	if not ground.floor_legs.has(StreetMap.cell_at(hit)):
		status.text = "칠해진 바닥 위를 Shift+클릭하세요."
		return AFTER_GUI_INPUT_STOP
	var undo := get_undo_redo()
	var parent := opened.get_node_or_null("GroundHeights") as Node3D
	if parent != null and _node_locked(parent):
		return AFTER_GUI_INPUT_STOP
	undo.create_action("지형 높이점 추가", UndoRedo.MERGE_DISABLE, opened)
	var marker := TomatinaAuthoredMap.GROUND_POINT.new() as Marker3D
	marker.name = "GroundHeight"
	hit.y = ground.base_ground_height(hit)
	if parent == null:
		parent = Node3D.new()
		parent.name = "GroundHeights"
		_add_placement(undo, opened, parent)
		marker.position = hit
	else:
		marker.position = parent.to_local(opened.to_global(hit))
	_add_placement(undo, parent, marker)
	undo.commit_action()
	EditorInterface.edit_node(marker)
	status.text = "높이점의 Y 위치와 인스펙터의 Radius(반경)를 조절하세요."
	return AFTER_GUI_INPUT_STOP


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if ground_placement.button_pressed and event is InputEventMouseButton \
			and event.shift_pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return _ground_click(camera, event)
	if not is_instance_valid(opened) or not placement.button_pressed:
		return AFTER_GUI_INPUT_PASS
	if not event is InputEventMouse or not event.shift_pressed:
		return AFTER_GUI_INPUT_PASS
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	var stroke: bool = event is InputEventMouseMotion and brush.button_pressed \
		and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if not click and not stroke:
		return AFTER_GUI_INPUT_PASS
	if click and not event.pressed:
		last_stamp = Vector3.INF
		return AFTER_GUI_INPUT_STOP
	if palette.selected < 0:
		return AFTER_GUI_INPUT_PASS
	var parent := _placement_parent()
	if parent == null or _node_locked(parent):
		return AFTER_GUI_INPUT_PASS
	var origin := camera.project_ray_origin(event.position)
	var direction := camera.project_ray_normal(event.position)
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)
	if hit == null:
		return AFTER_GUI_INPUT_STOP
	if last_stamp.is_finite() and last_stamp.distance_to(hit) < spacing.value:
		return AFTER_GUI_INPUT_STOP
	last_stamp = hit
	_stamp(parent, hit)
	return AFTER_GUI_INPUT_STOP


func _placement_parent() -> Node3D:
	if palette.selected == 0:
		return opened.get_node_or_null("Enemies") as Node3D if opened is TomatinaMapEditor else null
	if not opened.has_meta(&"tomatina_street_zone"):
		return null
	var selection := EditorInterface.get_selection().get_selected_nodes()
	if selection.size() == 1 and selection[0].get_parent() == opened and selection[0] is Node3D:
		return selection[0]
	return opened


func _node_locked(node: Node) -> bool:
	while node != null:
		if node.has_meta(&"map_locked"):
			return true
		node = node.get_parent()
	return false


func _place_along_path() -> void:
	if not is_instance_valid(opened) or palette.selected <= 0:
		return
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.size() != 1 or not selected[0] is Path3D:
		status.text = "씬 트리에서 Path3D를 선택하고 목록에서 모델을 고르세요."
		return
	var path := selected[0] as Path3D
	var parent := opened.get_node_or_null("Art") as Node3D
	if parent == null and opened.has_meta(&"tomatina_street_zone"):
		parent = opened
	if parent == null or path.curve == null or _node_locked(parent) or _node_locked(path):
		return
	var length := path.curve.get_baked_length()
	if length <= 0.0:
		return
	var undo := get_undo_redo()
	undo.create_action("경로를 따라 프랍 배치", UndoRedo.MERGE_DISABLE, opened)
	var occupied_bounds := _prop_bounds()
	var ground := _placement_ground() if snap.button_pressed else null
	var count := 0
	for index in range(floori(length / spacing.value) + 1):
		var at := minf(length, index * spacing.value)
		var point := path.to_global(path.curve.sample_baked(at))
		var before := path.to_global(path.curve.sample_baked(maxf(0.0, at - 0.1)))
		var after := path.to_global(path.curve.sample_baked(minf(length, at + 0.1)))
		var heading := after - before
		var piece := _make_prop()
		if not random_rotation.button_pressed:
			piece.rotation.y = atan2(heading.x, heading.z) - parent.global_rotation.y
		if snap.button_pressed:
			point.y = _snap_height(point, ground)
		piece.position = parent.to_local(point)
		if _has_overlap(piece, parent, occupied_bounds):
			piece.free()
			continue
		_add_placement(undo, parent, piece)
		count += 1
	undo.commit_action()
	status.text = "%s 경로에 프랍 %d개를 배치했습니다." % [path.name, count]


func _check_navigation() -> void:
	if not is_instance_valid(opened):
		return
	var previous_layout = StreetMap.layout_override
	var previous_map = TomatinaMap.authored
	if opened is TomatinaMapEditor:
		TomatinaMap.use_authored(TomatinaAuthoredMap.from_root(opened))
		StreetMap.layout_override = TomatinaMap.new()
	elif opened.scene_file_path == "res://maps/festival_street/festival_street_map.tscn":
		StreetMap.layout_override = FestivalStreetLayout.new(opened)
	else:
		status.text = "토마티나 또는 페스티벌 거리의 전체 맵 씬을 여세요."
		return
	var walkable := StreetMap.walkable_cells()
	StreetMap.layout_override = previous_layout
	TomatinaMap.use_authored(previous_map)
	var points := opened.get_node_or_null("Enemies" if opened is TomatinaMapEditor else "EnemySpawns")
	var blocked := 0
	for marker in points.find_children("*", "Node3D", true, false):
		if (marker is Marker3D or marker is TomatinaMapEnemy) \
				and not walkable.has(StreetMap.cell_at(marker.global_position)):
			blocked += 1
	status.text = "이동 가능 타일 %d개, 이동 영역 밖 적 마커 %d개" % [walkable.size(), blocked]


func _placement_ground() -> TomatinaAuthoredMap:
	if opened is TomatinaMapEditor:
		return TomatinaAuthoredMap.read_ground(opened)
	var timestamp := FileAccess.get_modified_time(TOMATINA)
	if saved_ground != null and saved_ground_timestamp == timestamp:
		return saved_ground
	var layout := ResourceLoader.load(TOMATINA, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if layout == null:
		return null
	var root := layout.instantiate()
	saved_ground = TomatinaAuthoredMap.read_ground(root)
	saved_ground_timestamp = timestamp
	root.free()
	return saved_ground


func _snap_height(point: Vector3, ground: TomatinaAuthoredMap) -> float:
	if ground == null:
		return TomatinaMap.STREET_PROFILE.height_at(point, TomatinaMap.SAFE_ROOMS)
	if opened is TomatinaMapEditor:
		var local_point: Vector3 = opened.to_local(point)
		local_point.y = ground.ground_height(local_point)
		return opened.to_global(local_point).y
	return ground.ground_height(point)


func _make_prop() -> TomatinaArtPiece:
	var piece := ART_PIECE.instantiate() as TomatinaArtPiece
	piece.model = palette.get_item_text(palette.selected)
	piece.name = piece.model.validate_node_name()
	var low := minf(min_scale.value, max_scale.value)
	var high := maxf(min_scale.value, max_scale.value)
	piece.scale = Vector3.ONE * rng.randf_range(low, high)
	if random_rotation.button_pressed:
		piece.rotation.y = rng.randf_range(0, TAU)
	return piece


func _add_placement(undo: EditorUndoRedoManager, parent: Node3D, node: Node3D) -> void:
	undo.add_do_method(parent, &"add_child", node, true)
	undo.add_do_method(node, &"set_owner", opened)
	undo.add_do_reference(node)
	undo.add_undo_method(parent, &"remove_child", node)


func _prop_bounds() -> Array[AABB]:
	var occupied: Array[AABB] = []
	if avoid_overlap.button_pressed:
		for piece in opened.find_children("*", "MeshInstance3D", true, false):
			if piece is TomatinaArtPiece and piece.mesh != null:
				occupied.append(piece.global_transform * piece.mesh.get_aabb())
	return occupied


func _has_overlap(piece: TomatinaArtPiece, parent: Node3D, occupied: Array[AABB]) -> bool:
	if not avoid_overlap.button_pressed:
		return false
	var mesh := TomatinaArtPiece.kit().mesh_for(piece.model)
	if mesh == null:
		return false
	var bounds: AABB = (parent.global_transform * piece.transform) * mesh.get_aabb()
	for previous in occupied:
		if bounds.intersects(previous):
			return true
	occupied.append(bounds)
	return false


func _stamp(parent: Node3D, hit: Vector3) -> void:
	var undo := get_undo_redo()
	var occupied := PackedVector3Array()
	for node in opened.find_children("*", "MeshInstance3D", true, false):
		if node is TomatinaArtPiece or node is TomatinaMapEnemy:
			occupied.append(node.global_position)
	undo.create_action("맵 프랍 배치", UndoRedo.MERGE_DISABLE, opened)
	var occupied_bounds := _prop_bounds()
	var ground := _placement_ground() if snap.button_pressed else null
	var count := 0
	for index in int(density.value):
		var point := hit
		if index > 0:
			var angle := rng.randf_range(0, TAU)
			var radius := spacing.value * sqrt(float(index) + 1.0)
			point += Vector3(cos(angle), 0, sin(angle)) * radius
		if snap.button_pressed:
			point.y = _snap_height(point, ground)
		var clear := true
		for previous in occupied:
			if Vector2(previous.x - point.x, previous.z - point.z).length() < spacing.value:
				clear = false
				break
		if not clear:
			continue
		var node: Node3D
		if palette.selected == 0:
			var enemy := TomatinaMapEnemy.new()
			enemy.always_spawn = true
			enemy.name = "SpawnTomatoGrunt"
			node = enemy
		else:
			node = _make_prop()
		node.position = parent.to_local(point)
		if node is TomatinaArtPiece and _has_overlap(node, parent, occupied_bounds):
			node.free()
			continue
		_add_placement(undo, parent, node)
		occupied.append(point)
		count += 1
	undo.commit_action()
	status.text = "%d개를 배치했습니다. 최소 간격은 이 씬의 프랍 원점 기준입니다." % count
