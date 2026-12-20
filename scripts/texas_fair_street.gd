@tool
extends Node3D
## One authored district. The ribbons use the same centre lines as the
## planting clearances. The plaza slab under them is the walking surface.
const Sign := preload("res://scripts/world_sign.gd")
const Gate := preload("res://scripts/texas_fair_shortcuts.gd")
const TITLES := ["BIG TEX   /   대피소", "ESPLANADE   /   급수장", "LIVESTOCK   /   발전기", "MIDWAY   /   무전 부스"]
const BRASS := Color("efb957")
const IVORY := Color("f0dab2")
const IRON := Color("394548")
const CLAY := Color("be8d68")
const RIM := Color("a05f47")

@export_range(0, 3) var sector := 0
## Zero keeps the outbound lane clear without covering the existing plaza floor.
@export var road_width := 9.0
@export var outbound: PackedVector2Array
@export var shortcut: PackedVector2Array
## Brick junctions stored as x, z, radius in metres.
@export var landings: PackedVector3Array
## Start/end pairs in the XZ plane. Fences meet the gate wings, leaving
## the movable shutter as the only solid across the shortcut.
@export var fences: PackedVector2Array
## Each sign is stored as x, z, heading in degrees.
@export var signs: PackedVector3Array
@export var seating: PackedVector3Array
@export var reservoirs: PackedVector2Array
var _tanks: Array[MeshInstance3D] = []
## Mission end first, shelter end second.
@export var trailheads: PackedVector3Array
var _notices: Array[Label3D] = []
var _is_open := false

var _floor := PackedVector3Array()
var _solids: Array[Array] = []
var _parts: Array[Transform3D] = []
var _colors: Array[Color] = []
var _tint: Color


func _ready() -> void:
	_tint = Gate.COLORS[sector - 1] if sector else Color("344f66")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if road_width > 0.0:
		_pave(surface, outbound, road_width, .102, false)
	if not shortcut.is_empty():
		_pave(surface, shortcut, 6.6, .112, true)
	for landing in landings:
		_junction(surface, Vector2(landing.x, landing.y), landing.z)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = .92
	if not _floor.is_empty():
		var paving := MeshInstance3D.new()
		paving.name = "Paving"
		paving.mesh = surface.commit()
		paving.material_override = finish
		paving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(paving)
	for i in range(0, fences.size(), 2):
		_fence(fences[i], fences[i + 1])
	for pose in seating:
		_bench(Vector3(pose.x, 0, pose.y), deg_to_rad(pose.z))
	for base in reservoirs:
		_reservoir(Vector3(base.x, 0, base.y))
	for pose in trailheads:
		_trailhead(Vector3(pose.x, 0, pose.y), deg_to_rad(pose.z))
	set_open(false)
	for pose in signs:
		_board(Vector3(pose.x, 0, pose.y), deg_to_rad(pose.z), TITLES[sector])
	if has_node("PumpGenerator"):
		var view := $PumpGenerator.find_child("Stage2_PumpGenerator", true, false) as MeshInstance3D
		view.material_override = TomatinaVillageArt.finish_for("toon", {})
		_power_pad($PumpGenerator.position)
	# Posts, trim, bases and panels share one box batch per district.
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = BoxMesh.new()
	batch.instance_count = _parts.size()
	for i in _parts.size():
		batch.set_instance_transform(i, _parts[i])
		batch.set_instance_color(i, _colors[i])
	var details := MultiMeshInstance3D.new()
	details.name = "StreetFurniture"
	details.multimesh = batch
	details.material_override = finish
	add_child(details)


func register_surfaces(fair: Node3D) -> void:
	if has_node("Paving"):
		$Paving.material_override = fair._paint["fair_palette"]
		fair._ground_faces.append_array(_floor)
	for tank in _tanks:
		fair.register_mesh_paint(tank, sector)
	if has_node("PumpGenerator"):
		var view := $PumpGenerator.find_child("Stage2_PumpGenerator", true, false) as MeshInstance3D
		fair.register_mesh_paint(view, sector)
	for box in _solids:
		var target := ContaminableObject.new()
		target.position = box[0]
		target.size = box[1]
		target.rotation.y = box[2]
		fair._register_paint_target(self, target, true)
		target.set_meta(&"fair_sector", sector)
		if box.size() > 3:
			target.set_meta(&"sauce_pass_through", true)


func _pave(surface: SurfaceTool, path: PackedVector2Array, width: float, height: float, service: bool) -> void:
	# Mitred joins keep the coloured edges continuous around bends.
	var half_width := width * .5
	var offsets := [-half_width, .36 - half_width, .52 - half_width,
		half_width - .52, half_width - .36, half_width]
	var border := _tint if service else RIM
	var base := Color("918f83") if service else CLAY
	var palette := [border, BRASS if service else IVORY, base, BRASS if service else IVORY, border]
	var last: PackedVector3Array
	for i in path.size():
		var at: Vector2 = path[i]
		var incoming := (at - Vector2(path[maxi(0, i - 1)])).normalized()
		var outgoing := (Vector2(path[mini(i + 1, path.size() - 1)]) - at).normalized()
		var tangent := (incoming + outgoing).normalized()
		var cross := Vector2(-tangent.y, tangent.x) / maxf(.6, tangent.dot(outgoing if i == 0 else incoming))
		var row := PackedVector3Array()
		for offset: float in offsets:
			var point := at + cross * offset
			row.push_back(Vector3(point.x, height, point.y))
		if i > 0:
			for j in palette.size():
				surface.set_normal(Vector3.UP)
				surface.set_color(Color(palette[j], (14.0 if service else 13.0) / 255.0))
				for p in [last[j], row[j], row[j + 1], last[j], row[j + 1], last[j + 1]]:
					surface.add_vertex(p)
			_floor.append_array(PackedVector3Array([last[0], row[0], row[-1], last[0], row[-1], last[-1]]))
		last = row


## End both sets of stripes at a common brick landing. The paint receiver
## follows the same outer fan, without duplicating the decorative courses.
func _junction(surface: SurfaceTool, at: Vector2, radius: float) -> void:
	const SIDES := 48
	const COURSES := [CLAY, IVORY, RIM]
	var radii := [0.0, radius - .52, radius - .36, radius]
	var center := Vector3(at.x, .122, at.y)
	surface.set_normal(Vector3.UP)
	for i in SIDES:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / SIDES)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * ((i + 1) % SIDES) / SIDES)
		for j in COURSES.size():
			var inner: float = radii[j]
			var outer: float = radii[j + 1]
			surface.set_color(Color(COURSES[j], 13.0 / 255.0))
			surface.add_vertex(center + a * inner)
			surface.add_vertex(center + b * outer)
			surface.add_vertex(center + a * outer)
			if j > 0:
				surface.add_vertex(center + a * inner)
				surface.add_vertex(center + b * inner)
				surface.add_vertex(center + b * outer)
		_floor.append_array(PackedVector3Array([center, center + b * radius, center + a * radius]))


func _part(at: Vector3, size: Vector3, yaw: float, tint: Color, solid := false) -> void:
	_parts.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), at))
	_colors.append(tint)
	if solid:
		_solids.append([at, size, yaw])


func _fence(a: Vector2, b: Vector2) -> void:
	var delta := b - a
	var yaw := -delta.angle()
	var count := ceili(delta.length() / 4.0)
	var span := delta.length() / count
	var start := Vector3(a.x, 0, a.y)
	var step := Vector3(delta.x, 0, delta.y) / count
	for i in count + 1:
		var at := start + step * i
		_part(at + Vector3.UP * 1.60, Vector3(.24, 3.2, .38), yaw, IRON)
		_part(at + Vector3.UP * 3.23, Vector3(.32, .12, .44), yaw, BRASS)
		if i == count:
			break
		var mid := at + step * .5
		var canvas := _tint.lightened(.14 if i % 2 else .10)
		_part(mid + Vector3.UP * 1.52, Vector3(span, 3.04, .22), yaw, canvas)
		_part(mid + Vector3.UP * .32, Vector3(span, .64, .32), yaw, Color("9d8161"))
		_part(mid + Vector3.UP * 2.79, Vector3(span, .16, .25), yaw, IVORY)
		_part(mid + Vector3.UP * 3.06, Vector3(span, .12, .32), yaw, IRON)
	# Split long runs into paintable panels so a single splat only allocates
	# a small local grid, even along the back of the Ferris wheel.
	for i in range(0, count, 4):
		var n := mini(4, count - i)
		_solids.append([start + step * (i + .5 * n) + Vector3.UP * 1.56,
			Vector3(span * n + .02, 3.12, .32), yaw, true])


func _board(at: Vector3, yaw: float, title: String) -> void:
	var frame := Basis(Vector3.UP, yaw)
	for side: float in [-1.0, 1.0]:
		var foot := at + frame.x * 1.72 * side
		_part(foot + Vector3.UP * 1.56, Vector3(.19, 3.12, .19), yaw, IRON, true)
		_part(foot + Vector3.UP * .26, Vector3(.43, .52, .43), yaw, Color("b4926a"))
	var center := at + Vector3.UP * 2.83
	_part(center, Vector3(4.65, 1.13, .24), yaw, IVORY, true)
	_part(center, Vector3(4.49, .97, .28), yaw, _tint)
	_part(center + Vector3.UP * .62, Vector3(4.84, .12, .55), yaw, IRON)
	for side: float in [-1.0, 1.0]:
		var caption := title
		if side < 0.0 and title == TITLES[sector]:
			caption = TITLES[0] if sector else "푸드트럭 광장"
		var sign := Sign.mount(self, caption, center + frame.z * (.15 * side), Vector2(4.12, .76))
		sign.rotation.y = yaw + (PI if side < 0.0 else 0.0)
		sign.visibility_range_end = 90.0


func _bench(at: Vector3, yaw: float) -> void:
	var frame := Basis(Vector3.UP, yaw)
	for side: float in [-1.0, 1.0]:
		var foot := at + frame.x * side * 2.45
		_part(foot + Vector3.UP * 1.62, Vector3(.17, 3.24, .17), yaw, IRON, true)
		_part(foot + Vector3.UP * .26, Vector3(.42, .52, .42), yaw, Color("b4926a"))
		_part(at + frame.x * side * 1.5 + Vector3.UP * .27, Vector3(.19, .54, .78), yaw, IRON)
	_part(at + Vector3.UP * 3.15, Vector3(5.65, .22, 2.92), yaw, IRON, true)
	for i in 9:
		var stripe := at + frame.x * (i - 4) * .65
		var cloth := IVORY if i % 2 else _tint
		_part(stripe + Vector3.UP * 3.29, Vector3(.65, .09, 3.2), yaw, cloth)
		for side: float in [-1.0, 1.0]:
			_part(stripe + Vector3.UP * 3.12 + frame.z * side * 1.55, Vector3(.65, .42, .10), yaw, cloth)
	for i in 4:
		_part(at + frame.z * (i - 1.5) * .22 + Vector3.UP * .58,
			Vector3(4.1, .13, .20), yaw, Color("94552e"))
	_solids.append([at + Vector3.UP * .35, Vector3(4.1, .64, .89), yaw, true])
	_part(at - frame.z * .42 + Vector3.UP * .97, Vector3(4.1, .76, .15), yaw, Color("86502e"), true)


func _trailhead(at: Vector3, yaw: float) -> void:
	var frame := Basis(Vector3.UP, yaw)
	_part(at + Vector3.UP * 1.47, Vector3(.20, 2.94, .20), yaw, IRON, true)
	_part(at + Vector3.UP * .25, Vector3(.45, .50, .45), yaw, Color("a68c6a"))
	var center := at + Vector3.UP * 2.58
	_part(center, Vector3(4.2, .98, .26), yaw, BRASS, true)
	_part(center, Vector3(4.08, .86, .30), yaw, IRON)
	var notice := Sign.mount(self, "", center + frame.z * .16, Vector2(3.78, .62), IVORY, "대피소 지름길  /  잠김")
	notice.rotation.y = yaw
	notice.visibility_range_end = 95.0
	_notices.append(notice)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		set_open(_is_open)


func set_open(opened: bool) -> void:
	_is_open = opened
	for i in _notices.size():
		var destination := tr(Gate.SHORTCUTS[0 if i == 0 else sector])
		_notices[i].text = destination + "  /  " + tr("개방" if opened else "잠김")
		Sign.fit(_notices[i], Vector2(3.78, .62))
		_notices[i].modulate = Color("86f0ae") if opened else IVORY


func _reservoir(at: Vector3) -> void:
	# The water tanks frame the original pump and leave its service loop open.
	var tank := MeshInstance3D.new()
	var shell := CylinderMesh.new()
	shell.height = 8.2
	shell.top_radius = 3.5
	shell.bottom_radius = 3.5
	shell.radial_segments = 16
	shell.rings = 0
	var finish := StandardMaterial3D.new()
	finish.albedo_color = _tint
	finish.roughness = .82
	shell.material = finish
	tank.mesh = shell
	tank.position = at + Vector3.UP * 4.1
	add_child(tank)
	_tanks.append(tank)
	for y: float in [.36, 2.35, 5.7, 7.95]:
		for i in 16:
			var yaw := TAU * (i + .5) / 16
			var band := at + Vector3(0, y, 3.46).rotated(Vector3.UP, yaw)
			_part(band, Vector3(1.40, .62 if y < 1.0 else .19, .12), yaw, IRON if y < 1.0 else IVORY)
	for side: float in [-1.0, 1.0]:
		_part(at + Vector3(side * .5, 4.37, 3.65), Vector3(.085, 8.7, .085), 0, BRASS)
		for y: float in [.6, 4.2, 7.8]:
			_part(at + Vector3(side * .5, y, 3.5), Vector3(.085, .085, .36), 0, IRON)
	for i in 19:
		_part(at + Vector3(0, .57 + .43 * i, 3.65), Vector3(.99, .07, .07), 0, BRASS)
	_part(at + Vector3(0, 8.36, 0), Vector3(1.4, .32, 1.4), 0, IRON)


func _power_pad(generator: Vector3) -> void:
	var at := Vector3(generator.x, 0, generator.z)
	_part(at + Vector3.UP * .10, Vector3(5.4, .20, 3.8), 0, Color("a59780"), true)
	for x: float in [-2.25, 2.25]:
		for z: float in [-1.56, 1.56]:
			var foot := at + Vector3(x, 0, z)
			_part(foot + Vector3.UP * .74, Vector3(.25, 1.08, .25), 0, BRASS, true)
			_part(foot + Vector3.UP * 1.05, Vector3(.26, .16, .26), 0, IRON)
	_board(at + Vector3.FORWARD * 1.5, 0, "STOCKYARD   /   발전기")
