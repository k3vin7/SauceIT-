extends Label3D
## Keep printed words inside the authored surface as the locale changes.
var area := Vector2.ZERO


func _ready() -> void:
	fit_within(self, area)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		fit_within(self, area)


## Existing baked labels use this too. Always start at the authored scale so a
## long translation does not permanently shrink the next shorter one.
static func fit_within(label: Label3D, bounds: Vector2) -> void:
	if not label.has_meta(&"authored_pixel_size"):
		label.set_meta(&"authored_pixel_size", label.pixel_size)
	var maximum: float = label.get_meta(&"authored_pixel_size")
	var face := label.font if label.font != null else ThemeDB.fallback_font
	var extent := face.get_multiline_string_size(label.tr(label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
	extent += Vector2.ONE * (2 * label.outline_size)
	label.pixel_size = minf(maximum, minf(bounds.x / maxf(1, extent.x), bounds.y / maxf(1, extent.y)))
