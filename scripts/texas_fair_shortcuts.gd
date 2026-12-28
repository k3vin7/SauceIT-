@tool
extends Node3D
## Local +Z faces the mission and -Z faces the shelter.
const SIGN := preload("res://scripts/world_sign.gd")
const DISTRICTS := ["급수장", "가축관", "미드웨이"]
const SHORTCUTS := ["대피소 지름길", "급수장 지름길", "가축관 지름길", "미드웨이 지름길"]
const CONDITIONS := ["급수 설비 복구 후 개방", "발전기 가동 후 개방", "무전기 회수 후 개방"]
const COLORS := [Color("28676d"), Color("86532b"), Color("973d2d")]
const TRIM := Color("ead5aa")
const IRON := Color("383e41")
const HEIGHT := 4.5
const WIDTH := 7.2
const LANE_HALF_WIDTH := 6.0

@export_enum("Water", "Power", "Radio") var mission := 0

var _shutter: Node3D
var _solids: Array[MeshInstance3D] = []
var _light := StandardMaterial3D.new()


func _ready() -> void:
	# The masonry piers support a roller housing above the full jump clearance.
	var color: Color = COLORS[mission]
	var wing_width := LANE_HALF_WIDTH - (WIDTH * .5 + .66)
	for side: float in [-1.0, 1.0]:
		var wing_x := side * (LANE_HALF_WIDTH - wing_width * .5)
		_box(self, Vector3(wing_x, 1.69, 0), Vector3(wing_width, 3.38, .48), TRIM, true)
		_box(self, Vector3(wing_x, 3.42, 0), Vector3(wing_width, .16, .62), color)
		_box(self, Vector3(wing_x, .31, 0), Vector3(wing_width, .62, .56), Color("b99068"))
		for edge: float in [-1.0, 1.0]:
			_box(self, Vector3(wing_x + edge * .46, 2.58, 0), Vector3(.14, 1.56, .52), color)
		var x := side * (WIDTH * .5 + .33)
		_box(self, Vector3(x, HEIGHT * .5, 0), Vector3(.66, HEIGHT, .94), TRIM, true)
		_box(self, Vector3(x, .31, 0), Vector3(.78, .62, 1.04), Color("b99068"))
		_box(self, Vector3(x, HEIGHT - .14, 0), Vector3(.75, .28, 1.03), color)
		_box(self, Vector3(x - side * .28, HEIGHT * .5, 0), Vector3(.12, HEIGHT, .42), IRON)
	_box(self, Vector3(0, HEIGHT + .53, 0), Vector3(WIDTH + 1.32, 1.06, .94), color, true)
	_box(self, Vector3(0, HEIGHT + 1.12, 0), Vector3(WIDTH + 1.58, .14, 1.16), TRIM)
	_box(self, Vector3(0, HEIGHT + .04, 0), Vector3(WIDTH + 1.43, .09, 1.02), TRIM)
	_shutter = Node3D.new()
	_shutter.name = "Shutter"
	add_child(_shutter)
	_box(_shutter, Vector3(0, HEIGHT * .5, 0), Vector3(WIDTH, HEIGHT, .24), Color("787d76"), true)
	for rib in range(1, 15):
		_box(_shutter, Vector3(0, rib * HEIGHT / 15.0, 0), Vector3(WIDTH, .04, .27), Color("555c58"))
	_box(_shutter, Vector3(0, .10, 0), Vector3(WIDTH, .20, .39), IRON)
	for side: float in [-1.0, 1.0]:
		var title: String = SHORTCUTS[0 if side > 0 else mission + 1]
		var lettering := SIGN.mount(self, title, Vector3(0, HEIGHT + .55, side * .478), Vector2(4.9, .85))
		lettering.rotation.y = PI if side < 0 else 0.0
		lettering.visibility_range_end = 115.0
		for x: float in [-3.85, 3.85]:
			_box(self, Vector3(x, HEIGHT + .55, side * .51), Vector3(.46, .46, .10), IRON)
			var lamp := _box(self, Vector3(x, HEIGHT + .55, side * .58), Vector3(.32, .32, .08), TRIM)
			lamp.material_override = _light
		_box(_shutter, Vector3(0, 2.13, side * .18), Vector3(4.15, .76, .10), TRIM)
		_box(_shutter, Vector3(0, 2.13, side * .24), Vector3(4.05, .66, .03), IRON)
		var notice := SIGN.mount(_shutter, CONDITIONS[mission], Vector3(0, 2.13, side * .26), Vector2(3.85, .54))
		notice.rotation.y = lettering.rotation.y
		notice.visibility_range_end = 55.0
	set_open(false)


func register_surfaces(fair: Node3D) -> void:
	# Register once in mission order so every sector and peer uses the same
	# paint indices. The shutter's collider follows its parent on retraction.
	for panel in _solids:
		var target := ContaminableObject.new()
		target.position = panel.position
		target.size = panel.mesh.size
		fair._register_paint_target(panel.get_parent(), target, true)
		target.set_meta(&"fair_sector", mission + 1)


func set_open(opened: bool) -> void:
	_shutter.visible = not opened
	_shutter.process_mode = Node.PROCESS_MODE_DISABLED if opened else Node.PROCESS_MODE_INHERIT
	_light.albedo_color = Color("6ee8a5") if opened else Color("ff6742")
	_light.emission_enabled = true
	_light.emission = _light.albedo_color


func _box(holder: Node3D, at: Vector3, size: Vector3, tint: Color, solid := false) -> MeshInstance3D:
	var panel := SIGN._panel(holder, at, size, tint)
	if tint == IRON:
		panel.material_override = preload("res://scripts/prop_metal.gd").solid(tint)
	panel.visibility_range_end = 170.0
	if solid:
		_solids.append(panel)
	return panel
