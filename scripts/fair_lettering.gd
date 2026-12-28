@tool
extends RefCounted
## Display type for physical lettering and its HUD counterparts. The local
## face covers Hangul and tabular figures. Keep Godot's full fallback chain
## for other scripts, with a little extra weight for distance reading.
const FACE := preload("res://assets/fonts/FairLettering/SauceFair.res")
const PRINT_SIZE := 96
static var _display: FontVariation
static var _screen: FontVariation


static func display() -> Font:
	if not is_instance_valid(_display):
		var other := FontVariation.new()
		other.base_font = ThemeDB.fallback_font
		other.variation_embolden = .57
		_display = FontVariation.new()
		_display.base_font = FACE
		_display.fallbacks = [other]
	return _display


static func print_on(label: Label3D) -> void:
	label.font = display()
	label.font_size = PRINT_SIZE
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func screen() -> Font:
	# Small HUD text needs crisp edges at a fixed resolution. Let Godot
	# choose a mip level only for the angled, physical signs.
	if not is_instance_valid(_screen):
		_screen = display().duplicate()
		var face: FontFile = FACE.duplicate()
		face.generate_mipmaps = false
		face.hinting = TextServer.HINTING_LIGHT
		face.force_autohinter = true
		_screen.base_font = face
	return _screen


static func heading(label: Control) -> void:
	label.add_theme_font_override("font", screen())
	label.add_theme_constant_override("outline_size", 0)
