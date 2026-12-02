extends Resource

## Position, size, yaw and physical-collision flag for each authored box.
@export var boxes: PackedFloat32Array
## Deflate-compressed float records: movement flag, vertex count and clockwise triangles.
@export var mesh_payload: String
## Service position, yaw, window half-width, sauce, menu, sign position and size.
@export var vendors: PackedFloat32Array
@export var menu_names: PackedStringArray
## World position, sauce, brush and horizontal travel for each authored impact.
@export var floor_splats: PackedFloat32Array
