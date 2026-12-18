@tool
extends Label3D
## Single-sided lettering on the local +Z face of a physical sign.
## Authored labels and runtime mounts both use printable sizes in metres.
@export var face_size := Vector2(1.22, 0.36)


func _ready() -> void:
	fit(self, face_size)


static func fit(sign: Label3D, area: Vector2, sample := "") -> void:
	sign.font = ThemeDB.fallback_font
	sign.font_size = 64
	sign.outline_size = 0
	sign.double_sided = false
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.no_depth_test = false
	var line := sign.text if sample.is_empty() else sample
	var size := sign.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size)
	sign.pixel_size = minf(area.x / maxf(size.x, 1.0), area.y / maxf(size.y, 1.0))


static func mount(holder: Node3D, caption: String, at: Vector3, area: Vector2,
		ink := Color("fff1d6"), sample := "") -> Label3D:
	var sign := Label3D.new()
	sign.text = caption
	sign.modulate = ink
	sign.position = at
	fit(sign, area, sample)
	holder.add_child(sign)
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
