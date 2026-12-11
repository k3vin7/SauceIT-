@tool
extends MeshInstance3D
## Keep the imported mesh shared while the map owns its placement.
@export var source: PackedScene:
	set(value):
		source = value
		_refresh_mesh()
@export var source_node: NodePath:
	set(value):
		source_node = value
		_refresh_mesh()


func _validate_property(property: Dictionary) -> void:
	if property.name == &"mesh":
		property.usage &= ~PROPERTY_USAGE_STORAGE


func _refresh_mesh() -> void:
	if source == null or source_node.is_empty():
		return
	var state := source.get_state()
	for index in state.get_node_count():
		if state.get_node_path(index) != source_node:
			continue
		for property_index in state.get_node_property_count(index):
			if state.get_node_property_name(index, property_index) == &"mesh":
				mesh = state.get_node_property_value(index, property_index)
				return
		break
	mesh = null
	push_warning("Missing imported mesh %s in %s" % [source_node, source.resource_path])
