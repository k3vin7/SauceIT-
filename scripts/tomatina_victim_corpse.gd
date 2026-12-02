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
var _bone_colliders: Array[CollisionShape3D] = []
var _hit_skeleton: Skeleton3D
var _hit_bones := PackedInt32Array()
var _hit_offsets: Array[Transform3D] = []


func use_character_collision(skeleton: Skeleton3D) -> void:
	if _hit_skeleton == skeleton:
		return
	for shape in _bone_colliders:
		remove_child(shape)
		shape.queue_free()
	_bone_colliders.clear()
	_hit_bones.clear()
	_hit_offsets.clear()
	_hit_skeleton = skeleton
	get_node("WallCollision").disabled = true
	# Bone positions already include the authored proportions. Follow the
	# animated pose with capsules instead of a box through the empty gaps.
	_add_character_capsule("Head", .238, .30, .36)
	_add_character_capsule("Body", .228, .35, .36)
	for side in [".L", ".R"]:
		_add_character_capsule("Upper" + side, .108, .49)
		_add_character_capsule("Fore" + side, .098, .35)
		_add_character_capsule("Hand" + side, .071, .19)
		_add_character_capsule("Thigh" + side, .135, .59)
		_add_character_capsule("Shin" + side, .119, .48)
		_add_character_capsule("Foot" + side, .095, .25)
	update_character_collision()


func _add_character_capsule(bone_name: String, radius: float, length: float, offset := -1.0) -> void:
	var bone := _hit_skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var hit := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(radius * 2.0, length + radius)
	hit.shape = capsule
	add_child(hit)
	_bone_colliders.append(hit)
	_hit_bones.append(bone)
	_hit_offsets.append(Transform3D(Basis.IDENTITY, Vector3.UP * (length * .5 if offset < 0.0 else offset)))


func update_character_collision() -> void:
	if not is_instance_valid(_hit_skeleton):
		return
	var into_box := global_transform.affine_inverse() * _hit_skeleton.global_transform
	for i in _bone_colliders.size():
		_bone_colliders[i].transform = into_box * _hit_skeleton.get_bone_global_pose(_hit_bones[i]) * _hit_offsets[i]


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
	update_character_collision()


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
		_refresh_overlay()
		var overlay := _overlay if grids[TOP_FACE].painted_cell_count() > 0 else null
		if _view.material_overlay != overlay:
			_view.material_overlay = overlay


func _refresh_overlay() -> void:
	if _overlay == null or grids.size() <= TOP_FACE or grids[TOP_FACE] == null:
		return
	_overlay.set_shader_parameter("mask_texture", grids[TOP_FACE].texture)
	if grids[TOP_FACE].contour_texture != null:
		_overlay.set_shader_parameter("contour_texture", grids[TOP_FACE].contour_texture)
	if is_inside_tree():
		_overlay.set_shader_parameter("world_to_box", global_transform.affine_inverse())
