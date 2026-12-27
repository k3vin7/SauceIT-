extends Control
## Project shelter names into the local HUD. They have no surfaces in the world.
const Refuge := preload("res://scripts/texas_fair_refuge.gd")
const Tracker := preload("res://scripts/mission_hud.gd")
const Language := preload("res://scripts/i18n/language.gd")
const MAX_WIDTH := 330.
const FONT_SIZE := 29

class Caption extends Label:
	var source: String
	var anchor: Vector3
	var distance: float

	func _draw() -> void:
		var center := Vector2(roundf(size.x * .5), size.y + 2.)
		var tick := PackedVector2Array([center + Vector2(-10, 0), center + Vector2(0, 7), center + Vector2(10, 0)])
		draw_polyline(tick, Tracker.INK, 9., true)
		draw_polyline(tick, Tracker.MINT, 4., true)


var world: Node3D
var labels: Array[Caption] = []


func _ready() -> void:
	name = "ShelterFacilities"
	mouse_filter = MOUSE_FILTER_IGNORE
	for key in Refuge.FACILITIES:
		var line := Caption.new()
		line.source = key
		line.anchor = Refuge.FACILITIES[key]
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		line.add_theme_color_override("font_color", Tracker.WHITE)
		line.add_theme_color_override("font_outline_color", Tracker.WHITE)
		line.add_theme_constant_override("outline_size", 1)
		line.add_theme_color_override("font_shadow_color", Tracker.INK)
		line.add_theme_constant_override("shadow_outline_size", 9)
		line.add_theme_constant_override("shadow_offset_x", 0)
		line.add_theme_constant_override("shadow_offset_y", 1)
		add_child(line)
		labels.append(line)
	_refresh()
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _refresh() -> void:
	for line in labels:
		line.text = Language.t(line.source)
		var font := line.get_theme_font("font")
		var px := FONT_SIZE
		while px > 18 and font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > MAX_WIDTH:
			px -= 1
		line.add_theme_font_size_override("font_size", px)
		line.reset_size()
		line.queue_redraw()


func _process(_delta: float) -> void:
	visible = is_instance_valid(world) and is_instance_valid(world._texas_fair) \
		and world._texas_fair.active_sector == 0 and world._fair_input_available() \
		and world._texas_fair.contains_refuge_player(world._local.player.global_position)
	if not visible:
		return
	var hall: Refuge = world._texas_fair._refuge_interior
	var camera: Camera3D = world._camera
	var player := hall.to_local(world._local.player.global_position)
	var frame: Rect2 = world._view_layout.grow(-10.)
	for i in labels.size():
		var line := labels[i]
		line.visible = _project(line, camera, hall.to_global(line.anchor), player, frame)
		if not line.visible:
			continue
		# At shallow angles only keep the nearer of two overlapping names.
		for j in i:
			var other := labels[j]
			if not other.visible or not line.get_rect().grow(10.).intersects(other.get_rect().grow(10.)):
				continue
			if other.distance <= line.distance:
				line.hide()
				break
			other.hide()


func _project(line: Caption, camera: Camera3D, point: Vector3, player: Vector3, frame: Rect2) -> bool:
	if camera.is_position_behind(point):
		return false
	# Fade even at the ends of the counter, including the stockpot.
	var offset := player - line.anchor
	var distance := Vector2(offset.x, offset.z).length()
	var edge := Vector2(maxf(absf(offset.x) - 4., 0.), offset.z).length()
	var alpha := smoothstep(2.8, 5., edge) * (1. - smoothstep(25., 31., distance))
	if alpha <= 0.:
		return false
	var at := camera.unproject_position(point)
	line.position = (at - Vector2(line.size.x * .5, line.size.y + 14.)).round()
	var area := line.get_rect().grow_individual(5, 5, 5, 14)
	if not frame.encloses(area) or (world._objective_card != null and world._objective_card.visible \
			and world._objective_card.get_rect().intersects(area)):
		return false
	if not world._fair_unobstructed(world._local, point):
		return false
	line.distance = camera.global_position.distance_squared_to(point)
	line.modulate.a = alpha
	return true
