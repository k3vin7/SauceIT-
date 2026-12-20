class_name Minimap
extends Control

const L10n := preload("res://scripts/i18n/language.gd")

const Art := preload("res://scripts/hud_art.gd")
const MapIcons := preload("res://scripts/hud_map_icons.gd")
const UI := preload("res://scripts/sauce_ui.gd")

## The street map in the top-right corner, scrolling under the player.
##
## The streets are baked into a texture once, one pixel per lattice cell, and
## every frame draws a window of it centred on where the player is standing.
## Drawing the cells themselves would be a couple of thousand `draw_rect` calls
## a frame for a picture that never changes; the only things that actually move
## are the handful of markers on top.
##
## North is up rather than the map turning with the player. This is a street map
## of a real place with named streets running north-south and east-west, and a
## map that spins loses that -- which way the promenade runs stops being a fact
## you can learn. The wedge on the player's dot carries which way they are
## facing instead.

const SIZE := 190.0
const MARGIN := 16.0
## How much street to show around the player, in lattice cells. Eighteen is
## about 41 m: far enough to see the next junction and the stalls on the way to
## it, close enough that a single stall is still a distinct mark.
const VIEW_CELLS := 18.0
const MARK_SIZE := SIZE * 0.9 / (VIEW_CELLS * 2.0)
const MAP_REFRESH_INTERVAL := 1.0 / 30.0

const BACKING := Color(0.04, 0.05, 0.06, 0.82)
const EDGE := UI.EDGE
const STREET := Color(0.34, 0.38, 0.43, 1.0)
const STALL := Color("3fc3d4")
const ENEMY := UI.ACCENT
const LANDMARK := Color("f0a500")
const PLAYER := UI.CREAM

var world: Node3D
var frame := Rect2()
var top_inset := 0.0

var _texture: ImageTexture
## Lattice cell that image pixel (0, 0) holds.
var _image_origin := Vector2i.ZERO
var _stall_cells := PackedVector2Array()
var _landmark_cells := PackedVector2Array()
var _plate := UI.box(Color(0.07, 0.11, 0.14, 0.93), UI.EDGE, 10)
var _player_marker: PlayerMarker
var _map_refresh_left := 0.0
var _labels: Array[Rect2] = []
var _occupied: Array[Rect2] = []
var _label_names: Array[String] = []
var _label_colors: Array[Color] = []


class PlayerMarker extends Node2D:
	var festival := false

	func _draw() -> void:
		if festival:
			var arrow := PackedVector2Array([Vector2(11,0),Vector2(-7,7),Vector2(-4,0),Vector2(-7,-7)])
			draw_colored_polygon(arrow, Art.SUN)
			arrow.append(arrow[0])
			draw_polyline(arrow,Art.INK,2,true)
			return
		draw_colored_polygon(PackedVector2Array([
			Vector2(MARK_SIZE * 3.4, 0.0),
			Vector2(0.0, MARK_SIZE * 1.5),
			Vector2(0.0, -MARK_SIZE * 1.5),
		]), Color(PLAYER.r, PLAYER.g, PLAYER.b, 0.45))
		draw_circle(Vector2.ZERO, MARK_SIZE * 1.3, PLAYER)


func _ready() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Cells, not a smear: the streets are a pixel each and the window is drawn
	# at about five pixels to the cell, so anything but nearest is mush.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player_marker = PlayerMarker.new()
	_player_marker.hide()
	add_child(_player_marker)


## Bakes the street picture and the marker positions. Called once, after the
## world is built, because it reads the map's own cell set.
func build() -> void:
	_player_marker.festival = world.map_kind == world.MapKind.TOMATINA and not world.practice_range
	_player_marker.queue_redraw()
	var bounds := StreetMap.bounds()
	# Padded by a full window so the region drawn each frame is always inside
	# the image, whatever corner of the map the player walks into. Without it
	# the edges of the map would sample outside the texture.
	var pad := int(ceil(VIEW_CELLS)) + 2
	_image_origin = bounds.position - Vector2i(pad, pad)
	var width := bounds.size.x + pad * 2
	var height := bounds.size.y + pad * 2

	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for cell in StreetMap.floor_cells():
		var at: Vector2i = cell - _image_origin
		if at.x >= 0 and at.y >= 0 and at.x < width and at.y < height:
			image.set_pixel(at.x, at.y, STREET)
	_texture = ImageTexture.create_from_image(image)

	# The markers never move, so their cells are worked out here rather than by
	# rebuilding the stall list -- which walks the whole map -- every frame.
	_stall_cells = PackedVector2Array()
	if StreetMap.layout_override is TomatinaMap:
		# La Tomatina has no stalls to stock up at: its supply points are the
		# refuges, and the place everyone is headed is the plaza with the hoses.
		for room: Rect2i in TomatinaMap.safe_rooms():
			_stall_cells.push_back(Vector2(room.get_center()))
		_landmark_cells = PackedVector2Array([Vector2(TomatinaMap.PLAZA.get_center())])
		return
	for stall in StreetMap.stall_boxes():
		_stall_cells.push_back(_cell_of(stall["position"]))
	_landmark_cells = PackedVector2Array([
		_cell_of(StreetMap.stage_position()),
		_cell_of(StreetMap.tower_position()),
	])


func set_frame(new_frame: Rect2) -> void:
	frame = new_frame
	queue_redraw()


var _guide := PackedVector3Array()
var _guide_cell := Vector2i(-999, -999)
var _guide_goal := Vector3.INF
var _guide_left := 0.0
var _guide_blocked := false


func _guide_target(at: Vector3) -> Vector3:
	if is_instance_valid(world._truck_arrival) and world._truck_arrival.arrived:
		return world._truck_arrival.final_at
	if world._horde_spawned or TomatinaMap.safe_room_at(StreetMap.cell_at(at)) >= 0:
		return Vector3.INF
	var sector: int = TomatinaMap.sector_at(at)
	if is_instance_valid(world._tomatina_sectors):
		sector = world._tomatina_sectors.active_sector
	if sector == 0 and is_instance_valid(world._rubble_gate) and world._rubble_gate.is_active():
		return world._rubble_gate.prop.global_position
	for door in world._refuge_doors:
		if door.room_index == sector and door.is_entrance:
			return door.to_global(Vector3(0, 0, 2.4))
	if sector == TomatinaMap.safe_rooms().size() and is_instance_valid(world._pump_generator):
		return world._pump_generator.global_position
	return Vector3.INF


func _refresh_guide(at: Vector3) -> void:
	var goal := _guide_target(at)
	var cell := StreetMap.cell_at(at)
	if goal == _guide_goal and cell == _guide_cell and _guide_left > 0.0:
		return
	_guide_cell = cell
	_guide_goal = goal
	_guide_left = 1.5
	_guide.clear()
	_guide_blocked = false
	if goal.is_finite() and is_instance_valid(world._nav):
		var nav: StreetNav = world._nav
		# One search yields either the full path or the reachable side of a gate.
		var a := nav.nearest_walkable(cell)
		var b := nav.nearest_walkable(StreetMap.cell_at(goal))
		if nav.is_walkable(a) and nav.is_walkable(b):
			var cells := nav.grid.get_id_path(a, b, true)
			_guide_blocked = cells.is_empty() or cells[-1] != b
			for step in cells:
				_guide.append(StreetMap.cell_middle(step))


func _draw_guide(box: Rect2, centre: Vector2, unit: float) -> void:
	for i in range(1, _guide.size()):
		var point := box.get_center() + (_cell_of(_guide[i]) - centre) * unit
		if not box.grow(-4).has_point(point):
			break
		draw_circle(point, 1.45, UI.MINT)
	if not _guide_blocked and _guide_goal.is_finite() and not world._horde_spawned and not _guide.is_empty() \
			and not (is_instance_valid(world._rubble_gate) and world._rubble_gate.is_active()) \
			and TomatinaMap.sector_at(world._local.player.global_position) < TomatinaMap.safe_rooms().size():
		_draw_location(box, centre, unit, _guide_goal, MapIcons.Kind.SHELTER, UI.MINT)


func _draw_location(box: Rect2, centre: Vector2, unit: float, at: Vector3, kind: MapIcons.Kind, tint: Color) -> void:
	var point := box.get_center() + (_cell_of(at) - centre) * unit
	if not box.grow(-MapIcons.RADIUS).has_point(point):
		return
	MapIcons.draw(self, point, kind, tint)
	_occupied.append(Rect2(point, Vector2.ZERO).grow(MapIcons.RADIUS))


func _draw_alerts(box: Rect2, centre: Vector2, unit: float) -> void:
	if world._approach_left > 0.0:
		_draw_approach(box, centre, unit, world._approach_at, world._approach_left, L10n.t("진입"), UI.GOLD)
	if world._flank_left > 0.0 and world._hose_wave_pending > 0:
		_draw_approach(box, centre, unit, world._flank_at, world._flank_left, L10n.t("측면"), Color("87dfff"))


func _draw_approach(box: Rect2, centre: Vector2, unit: float, at: Vector3, left: float, label: String, tint: Color) -> void:
	var offset := (_cell_of(at) - centre) * unit
	var point := box.get_center() + offset.limit_length(box.size.x * 0.46)
	draw_arc(point, 6.0 + 6.0 * fmod(left, 1.0), 0, TAU, 24, tint, 2, true)
	_draw_landmark(box, centre, unit, at, label, tint)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(world) or world._local == null:
		return
	# The look arrow follows every drawn frame. The map and its actor markers
	# can refresh separately without rebuilding them for every mouse movement.
	var heading := wrapf(-PI * 0.5 - float(world._aim_yaw), -PI, PI)
	if not is_equal_approx(_player_marker.rotation, heading):
		_player_marker.rotation = heading
	_guide_left -= delta
	_map_refresh_left -= delta
	if _map_refresh_left <= 0.0:
		_map_refresh_left += MAP_REFRESH_INTERVAL
		_map_refresh_left = maxf(_map_refresh_left, 0.0)
		if world.map_kind == world.MapKind.TOMATINA and not world.practice_range:
			_refresh_guide(world._local.player.global_position)
		queue_redraw()


func _draw() -> void:
	if world == null or _texture == null or frame.size.x <= 0.0:
		return
	var player := world.get("_player") as MayoPlayer
	if player == null or not is_instance_valid(player):
		return

	var box := Rect2(
		Vector2(frame.end.x - SIZE - MARGIN - 7.0, frame.position.y + MARGIN + 29.0 + top_inset),
		Vector2(SIZE, SIZE))
	var card := Rect2(box.position - Vector2(7.0, 27.0), box.size + Vector2(14.0, 34.0))
	var tomatina: bool = world.map_kind == world.MapKind.TOMATINA and not world.practice_range
	if tomatina:
		_labels.clear()
		_occupied.clear()
		_label_names.clear()
		_label_colors.clear()
		box.position.y -= 12
		draw_rect(box.grow(8), Art.INK)
		draw_rect(box.grow(5), Art.PAPER)
		draw_rect(box, Color("35272c"))
		for i in range(1,10):
			var p := box.position + Vector2.ONE * (i * SIZE / 10)
			draw_line(Vector2(p.x,box.position.y),Vector2(p.x,box.end.y),Color("ffedd011"))
			draw_line(Vector2(box.position.x,p.y),Vector2(box.end.x,p.y),Color("ffedd011"))
	else:
		draw_style_box(_plate, card)
		draw_string(ThemeDB.fallback_font, card.position + Vector2(10.0, 18.0),
			L10n.t("주변 지도"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, UI.CREAM)
		if world._shooters.size() > 1:
			var team_width := ThemeDB.fallback_font.get_string_size(L10n.t("팀원"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_circle(Vector2(card.end.x - team_width - 18, card.position.y + 13.0), 3.0, UI.MINT)
			draw_string(ThemeDB.fallback_font, Vector2(card.end.x - team_width - 9, card.position.y + 18.0),
				L10n.t("팀원"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, UI.MUTED)
		draw_rect(box, BACKING, true)

	var per_cell := box.size.x / (VIEW_CELLS * 2.0)
	var centre := _cell_of(player.global_position)
	var region := Rect2(
		centre - Vector2(VIEW_CELLS, VIEW_CELLS) - Vector2(_image_origin),
		Vector2(VIEW_CELLS, VIEW_CELLS) * 2.0)
	draw_texture_rect_region(_texture, box, region)

	# Stalls, which are also where the sauce comes from, so they are the thing
	# most worth finding on it.
	var mark := MARK_SIZE
	for cell in _stall_cells:
		_draw_mark(box, centre, per_cell, cell, mark, STALL)
	for cell in _landmark_cells:
		_draw_mark(box, centre, per_cell, cell, mark * 1.4, LANDMARK)

	if tomatina:
		_draw_guide(box, centre, per_cell)
		if is_instance_valid(world._truck_arrival) and world._truck_arrival.arrived:
			_draw_location(box, centre, per_cell, world._truck_arrival.final_at, MapIcons.Kind.EXIT, UI.MINT)
		elif world._hose_ready():
			for slot in world.hose_count():
				if not world._hose_users.has(slot):
					_draw_mark(box, centre, per_cell, _cell_of(world.hose_reel(slot)), mark * 1.7, Color("78dcff"))
		elif is_instance_valid(world._pump_generator):
			if not world._horde_spawned:
				for slot in world.hose_count():
					_draw_mark(box, centre, per_cell, _cell_of(world.hose_reel(slot)), mark * 1.45, Color("78dcff"))
			_draw_location(box, centre, per_cell, world._pump_generator.global_position, MapIcons.Kind.POWER, UI.GOLD)
		if is_instance_valid(world._rubble_gate) and world._rubble_gate.is_active():
			_draw_location(box, centre, per_cell, world._rubble_gate.prop.global_position, MapIcons.Kind.BARRICADE, UI.GOLD)
		if is_instance_valid(world._truck_rescue):
			for van in world._truck_rescue.vans:
				if van.noticed and van.state != TomatinaTruckRescue.State.RESCUED:
					_draw_location(box, centre, per_cell, van.door, MapIcons.Kind.RESCUE, UI.GOLD)
		_draw_alerts(box, centre, per_cell)
	var count: int = world.enemy_count()
	for index in count:
		var enemy := world.enemy_at(index) as MayoEnemy
		if not is_instance_valid(enemy) or not enemy.is_alive() or enemy.get_meta(&"tomatina_suspended", false) or enemy.hidden_in_breakout:
			continue
		_draw_mark(box, centre, per_cell, _cell_of(enemy.global_position), mark * 1.2, ENEMY)
	for teammate in world._shooters.values():
		var ally: MayoPlayer = teammate.player
		if tomatina and ally != player and world.is_tomatina_rescuable(ally):
			_draw_landmark(box, centre, per_cell, ally.global_position, "P%d" % (teammate.spawn_slot + 1), Color("ff7766"))
		elif ally != player and ally.state != MayoPlayer.State.DEAD:
			_draw_mark(box, centre, per_cell, _cell_of(ally.global_position), mark * 1.6, UI.MINT)

	_player_marker.position = box.get_center()
	_player_marker.show()

	if tomatina:
		# Labels stay above moving dots, leaving the centre arrow clear.
		for i in _labels.size():
			var r := _labels[i]
			draw_rect(r, Art.INK)
			Art.lettering(self, _label_names[i], r.position + Vector2(0,13), 12,
				_label_colors[i], r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 0)
		draw_rect(box, Art.INK, false, 2.0)
		draw_set_transform(box.position + Vector2(9,7),-0.62)
		draw_rect(Rect2(-27,-6,54,12), Color("ffce53ee"))
		draw_set_transform(Vector2.ZERO)
		Art.lettering(self, "N", box.position + Vector2(SIZE-20,19),15,Art.PAPER)
		if world._shooters.size() > 1:
			var label_width := maxf(39, ThemeDB.fallback_font.get_string_size(L10n.t("팀원"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 9)
			Art.signboard(self, Rect2(box.end.x-label_width-23,box.end.y-13,label_width+26,23), Art.INK)
			draw_circle(box.end - Vector2(label_width+10,2),4,UI.MINT)
			Art.lettering(self,L10n.t("팀원"),box.end - Vector2(label_width,-3),13,Art.PAPER)
	else:
		draw_rect(box, EDGE, false, 2.0)


func _draw_landmark(box: Rect2, centre: Vector2, unit: float, at: Vector3, text: String, color: Color) -> void:
	var pos := box.get_center() + (_cell_of(at) - centre) * unit
	if not box.grow(-5.0).has_point(pos):
		return
	draw_circle(pos, 5.5, BACKING)
	draw_circle(pos, 3.5, color)
	var size := Vector2(maxf(30, ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8), 17)
	var direction := 1 if pos.y >= box.get_center().y or text.begins_with("P") else -1
	var label := Rect2(Vector2.ZERO, size)
	var centre_marker := Rect2(box.get_center() - Vector2(12,12), Vector2(24,24))
	var margin := box.grow(-3)
	for distance in [18, 37, 56, 75]:
		for sign_y in [direction, -direction]:
			var corner := pos + Vector2(-size.x * 0.5, distance * sign_y - size.y * 0.5)
			label.position = corner.round().clamp(margin.position, margin.end - size)
			if label.intersects(centre_marker) or label.grow(5).has_point(pos):
				continue
			var free := true
			for occupied in _occupied:
				if label.grow(2).intersects(occupied):
					free = false
					break
			if free:
				if distance > 18:
					draw_line(pos, label.get_center(), color, 1.5, true)
				_labels.append(label)
				_occupied.append(label)
				_label_names.append(text)
				_label_colors.append(color)
				return


func _draw_mark(box: Rect2, centre: Vector2, per_cell: float, cell: Vector2,
		size: float, color: Color) -> void:
	var offset := (cell - centre) * per_cell
	# Off the window: nothing is drawn rather than clamped to the rim, because a
	# mark pinned to the edge reads as a stall that is actually there.
	if absf(offset.x) > box.size.x * 0.5 or absf(offset.y) > box.size.y * 0.5:
		return
	var at := box.get_center() + offset
	if _player_marker.festival and (color == ENEMY or color == UI.MINT):
		draw_circle(at, size * 0.55 + 1, Art.INK)
		draw_circle(at, size * 0.55, color)
	else:
		draw_rect(Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), color, true)


## World position to lattice cell, keeping the fraction: the map has to slide
## under the player rather than jump a cell at a time.
func _cell_of(world_position: Vector3) -> Vector2:
	return Vector2(
		world_position.x / StreetMap.CELL + float(StreetMap.ORIGIN_CELL.x),
		world_position.z / StreetMap.CELL + float(StreetMap.ORIGIN_CELL.y))
