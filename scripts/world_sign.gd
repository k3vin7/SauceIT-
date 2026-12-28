@tool
extends Label3D
## Single-sided lettering on the local +Z face of a physical sign.
## Authored labels and runtime mounts both use printable sizes in metres.
const Lettering := preload("res://scripts/fair_lettering.gd")
@export var face_size := Vector2(1.22, 0.36)
var _sample := ""
var _caption := ""
var _args: Array = []


func _ready() -> void:
	_refresh_caption()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_caption()


func _refresh_caption() -> void:
	if not _args.is_empty():
		var localized := _args.duplicate()
		for i in localized.size():
			if localized[i] is String:
				localized[i] = tr(localized[i])
		text = tr(_caption) % localized
	fit(self, face_size, _sample)


static func fit(sign: Label3D, area: Vector2, sample := "") -> void:
	Lettering.print_on(sign)
	sign.outline_size = 0
	sign.double_sided = false
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.no_depth_test = false
	var size := sign.font.get_string_size(sign.tr(sign.text), HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size)
	if not sample.is_empty():
		size = size.max(sign.font.get_string_size(sign.tr(sample), HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size))
	sign.pixel_size = minf(area.x / maxf(size.x, 1.0), area.y / maxf(size.y, 1.0))


static func mount(holder: Node3D, caption: String, at: Vector3, area: Vector2,
		ink := Color("fff1d6"), sample := "", args: Array = []) -> Label3D:
	var sign := new()
	sign.text = caption if args.is_empty() else caption % args
	sign._caption = caption
	sign._args = args
	sign.modulate = ink
	sign.position = at
	sign.face_size = area
	sign._sample = sample
	holder.add_child(sign)
	if not sign.is_node_ready():
		fit(sign, area, sample)
	return sign


## The holder includes this plate in its own mesh paint pass. Reserve the
## widest status up front so countdown digits never resize the lettering.
static func equipment(holder: Node3D, at: Vector3, width: float, sample: String) -> Label3D:
	var plate := _panel(holder, at, Vector3(width, width * 0.218, 0.046), Color("cfa969"))
	plate.name = "EquipmentPlate"
	_panel(plate, Vector3(0, 0, 0.026), Vector3(width * 0.97, width * 0.19, 0.012), Color("20393b"))
	var label := mount(plate, "", Vector3(0, 0, 0.034), Vector2(0.90, 0.155) * width,
		Color("fff1cf"), sample)
	label.visibility_range_end = 11.0
	return label


static func _panel(holder: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var panel := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	var finish := StandardMaterial3D.new()
	finish.albedo_color = tint
	finish.roughness = 0.75
	shape.material = finish
	panel.mesh = shape
	panel.position = at
	holder.add_child(panel)
	return panel
