class_name TomatinaVictimCorpse
extends ContaminableObject
## A festival-goer lying in the street, as something the sauce lands on.
##
## The collision follows the fallen mesh. The box only defines the stain
## coordinates. Sauce and water find the body on the corpse layer, and the
## wall index addresses its stains and wash patches on every peer.
##
## **Everything goes on the top face.** The body lies flat and is seen from
## above, and the overlay on its mesh projects the top face straight down onto
## it. A strand coming in low from the side would otherwise land on a side face
## that nothing draws.

const OVERLAY_SHADER := preload("res://scripts/victim_contamination_overlay.gdshader")
const TOP_FACE := 2

var _view: MeshInstance3D
var _overlay: ShaderMaterial
var body_shape: ConcavePolygonShape3D
var body_shape_transform := Transform3D.IDENTITY


## Draws this box's sauce on `view`, the body lying in it. The overlay goes on
## at the first stain rather than now, so a clean body costs no extra pass.
func attach_view(view: MeshInstance3D) -> void:
	_view = view
	_overlay = ShaderMaterial.new()
	_overlay.shader = OVERLAY_SHADER
	_overlay.set_shader_parameter("box_size", size)
	_overlay.set_shader_parameter("mayo_color", mayo_color)
	_refresh_overlay()


## For a body that is not lying down: the stain shows on the side facing away
## from the box's top as well.
func show_both_sides(value: bool) -> void:
	if _overlay != null:
		_overlay.set_shader_parameter("both_sides", value)


## Stands the stain this far off the body's own surface, for a body whose
## material would otherwise be drawn over it (see the overlay's `lift`).
func lift_stain(metres: float) -> void:
	if _overlay != null:
		_overlay.set_shader_parameter("lift", metres)


## For a body that moves: the box goes with it, and the overlay is aimed again.
func move_to(place: Transform3D) -> void:
	global_transform = place
	if _overlay != null:
		_overlay.set_shader_parameter("world_to_box", place.affine_inverse())


func paint_mayo(world_position: Vector3, _world_normal: Vector3,
		kind := ContaminationGrid.KIND_MAYO, brush := ContaminationGrid.BRUSH_POOL) -> Vector3i:
	return super.paint_mayo(world_position, global_transform.basis.y, kind, brush)


func position_brush(world_position: Vector3, _world_normal: Vector3, brush: int) -> int:
	return super.position_brush(world_position, global_transform.basis.y, brush)


func paint_tangent(_world_normal: Vector3, travel: Vector3) -> Vector2:
	return super.paint_tangent(global_basis.y, travel)


func wash_at(world_position: Vector3, _world_normal: Vector3, radius_meters: float) -> Vector3i:
	return super.wash_at(world_position, global_transform.basis.y, radius_meters)


func _rebuild() -> void:
	super._rebuild()
	if body_shape != null:
		var collision := get_node("WallCollision") as CollisionShape3D
		collision.shape = body_shape
		collision.transform = body_shape_transform
	_refresh_overlay()


func _queue_face_upload(face: int) -> void:
	super._queue_face_upload(face)
	if face == TOP_FACE and is_instance_valid(_view):
		var overlay := _overlay if grids[TOP_FACE].painted_cell_count() > 0 else null
		if _view.material_overlay != overlay:
			_view.material_overlay = overlay


func _refresh_overlay() -> void:
	if _overlay == null or grids.size() <= TOP_FACE:
		return
	_overlay.set_shader_parameter("mask_texture", grids[TOP_FACE].texture)
	_overlay.set_shader_parameter("fine_contours", grids[TOP_FACE].contour_texture != null)
	if grids[TOP_FACE].contour_texture != null:
		_overlay.set_shader_parameter("contour_texture", grids[TOP_FACE].contour_texture)
	if is_inside_tree():
		_overlay.set_shader_parameter("world_to_box", global_transform.affine_inverse())
