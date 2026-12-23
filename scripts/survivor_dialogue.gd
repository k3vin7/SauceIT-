extends PanelContainer
## A local HUD caption shared by the two festival shelters. Each stage owns
## the speaker, language updates, animation and lifetime of its conversation.
const UI := preload("res://scripts/sauce_ui.gd")

var content := VBoxContainer.new()
var speaker := UI.eyebrow("", UI.GOLD)
var line := Label.new()


func mount(layer: CanvasLayer) -> void:
	name = "SurvivorDialogue"
	theme = UI.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UI.box(Color("27322df5"), Color("ae9a72"), 8, 16))
	hide()
	layer.add_child(self)
	anchor_left = 0.22
	anchor_right = 0.78
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -230.0
	offset_bottom = -138.0
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	content.add_child(speaker)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 19)
	content.add_child(line)
