extends MeshInstance3D

## The reflected view needs its own camera-facing stream, after the character's
## animated hand and nozzle sockets have settled for this frame.
signal drawing_reflection(camera: Camera3D)

const AVATAR_LAYER := 18
const SURFACE_LAYER := 19
const AVATAR_MASK := 1 << (AVATAR_LAYER - 1)
const VIEWMODEL_MASK := 1 << (preload("res://scripts/player_viewmodel_arms.gd").VIEWMODEL_LAYER - 1)
const MAX_DISTANCE := 13.0
const CAMERA_CLIP := 0.015
const MIN_RENDER_WIDTH := 576
const MAX_RENDER_WIDTH := 2304
const RENDER_WIDTH_STEP := 288
const IDLE_REFRESH := 1.0 / 30.0
const SIZE_REFRESH := 0.10
const EYE_STEP_SQUARED := 0.018 * 0.018
## The glass is sampled on this grid; the reflection renders only while the eye
## has a clear line to at least one sample. Without it the whole building was
## drawn a second time for anyone facing the mirror through a wall (the hub and
## the office's hall side, 2026-12-07).
const SIGHT_COLUMNS := 5
const SIGHT_ROWS := 3
## The room's solid boxes.
const SIGHT_MASK := 1
const SIGHT_LIFT := 0.03

var _reflection: SubViewport
var _camera: Camera3D
var _half_size: Vector2
var _visible_last_frame := false
var _last_rendered_eye := Vector3.INF
var _refresh_left := 0.0
var _size_left := 0.0
var _in_sight := false


func _ready() -> void:
	var quad := mesh as QuadMesh
	_half_size = quad.size * 0.5
	if DisplayServer.get_name() == "headless":
		set_process(false)
		set_physics_process(false)
		return
	layers = 1 << (SURFACE_LAYER - 1)
	process_priority = 1 # Read this frame's eye after the player's camera update.
	_reflection = SubViewport.new()
	# Keep the render target at the glass's aspect ratio.
	_reflection.size = _render_size(MIN_RENDER_WIDTH)
	_reflection.msaa_3d = Viewport.MSAA_2X
	_reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_reflection)
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.set_cull_mask_value(SURFACE_LAYER, false)
	_camera.cull_mask &= ~VIEWMODEL_MASK
	_reflection.add_child(_camera)
	_camera.make_current()
	RenderingServer.frame_pre_draw.connect(_prepare_reflection)

	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(0.95, 0.97, 1.0)
	glass.albedo_texture = _reflection.get_texture()
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	# The virtual camera looks out of the glass, reversing its horizontal axis.
	glass.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	glass.uv1_offset = Vector3.RIGHT
	material_override = glass


func _physics_process(_delta: float) -> void:
	var viewer := get_viewport().get_camera_3d()
	_in_sight = viewer != null and sees_glass_from(viewer.get_camera_transform().origin)


## Whether an eye at `eye` is in front of the glass, in range, and not walled off
## from all of it. Rays go to a grid of points just off the glass.
func sees_glass_from(eye: Vector3) -> bool:
	var centre := global_position
	var frame := global_basis.orthonormalized()
	var relative := eye - centre
	if relative.dot(frame.z) < 0.05 or relative.length_squared() > MAX_DISTANCE * MAX_DISTANCE:
		return false
	var space := get_world_3d().direct_space_state
	for column in SIGHT_COLUMNS:
		for row in SIGHT_ROWS:
			var across := (float(column) / float(SIGHT_COLUMNS - 1) - 0.5) * 1.92
			var up := (float(row) / float(SIGHT_ROWS - 1) - 0.5) * 1.92
			var point := centre + frame.x * _half_size.x * across + frame.y * _half_size.y * up \
				+ frame.z * SIGHT_LIFT
			var query := PhysicsRayQueryParameters3D.create(eye, point, SIGHT_MASK)
			if space.intersect_ray(query).is_empty():
				return true
	return false


func _process(delta: float) -> void:
	var viewer := get_viewport().get_camera_3d()
	var centre := global_position
	var frame := global_basis.orthonormalized()
	var normal := frame.z
	var eye := viewer.get_camera_transform().origin if viewer != null else centre
	var relative := eye - centre
	var depth := relative.dot(normal)
	if viewer == null or depth < 0.05 or relative.length_squared() > MAX_DISTANCE * MAX_DISTANCE \
			or not _in_sight:
		_stop_reflection()
		return
	var radius := _half_size.length()
	for plane in viewer.get_frustum():
		if plane.distance_to(centre) > radius:
			_stop_reflection()
			return

	_size_left -= delta
	if not _visible_last_frame or _size_left <= 0.0:
		_update_render_size(viewer, centre, frame)
		_size_left = SIZE_REFRESH
	_refresh_left -= delta
	var moved := _last_rendered_eye.distance_squared_to(eye) > EYE_STEP_SQUARED
	if _visible_last_frame and not moved and _refresh_left > 0.0:
		_reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_visible_last_frame = true
	_last_rendered_eye = eye
	_refresh_left = IDLE_REFRESH if moved else minf(_refresh_left + IDLE_REFRESH, IDLE_REFRESH)
	# Match the virtual eye's rays to the four edges of the glass. Placing the
	# near plane just past its face clips the wall behind the virtual camera.
	var reflected := eye - normal * (depth * 2.0)
	var basis := Basis(-frame.x, frame.y, -normal)
	_camera.global_transform = Transform3D(basis, reflected)
	var near := depth + CAMERA_CLIP
	var projected := near / depth
	var offset := Vector2(relative.dot(frame.x), -relative.dot(frame.y)) * projected
	_camera.set_frustum(_half_size.y * 2.0 * projected, offset, near, near + 25.0)
	_reflection.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _prepare_reflection() -> void:
	if is_inside_tree() and _visible_last_frame and _reflection.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		drawing_reflection.emit(_camera)


func _stop_reflection() -> void:
	if _visible_last_frame:
		_reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_visible_last_frame = false


func _render_size(width: int) -> Vector2i:
	return Vector2i(width, roundi(width * _half_size.y / _half_size.x))


func _update_render_size(viewer: Camera3D, centre: Vector3, frame: Basis) -> void:
	var right := frame.x * _half_size.x
	var up := frame.y * _half_size.y
	var corners := [centre - right + up, centre + right + up,
		centre - right - up, centre + right - up]
	var projected := PackedVector2Array()
	for corner: Vector3 in corners:
		if viewer.is_position_behind(corner):
			# At close grazing angles the projected edge can cross the near plane.
			if _reflection.size.x != MAX_RENDER_WIDTH:
				_reflection.size = _render_size(MAX_RENDER_WIDTH)
			return
		projected.append(viewer.unproject_position(corner))
	var viewport := viewer.get_viewport()
	var pixel_scale := viewport.get_texture().get_size() / viewport.get_visible_rect().size
	var top := ((projected[1] - projected[0]) * pixel_scale).length()
	var bottom := ((projected[3] - projected[2]) * pixel_scale).length()
	var left := ((projected[2] - projected[0]) * pixel_scale).length()
	var right_edge := ((projected[3] - projected[1]) * pixel_scale).length()
	var width := maxf(maxf(top, bottom), maxf(left, right_edge) * _half_size.x / _half_size.y)
	var target := clampi(ceili(width / RENDER_WIDTH_STEP) * RENDER_WIDTH_STEP,
		MIN_RENDER_WIDTH, MAX_RENDER_WIDTH)
	var current := _reflection.size.x
	# Separate resize thresholds prevent reallocating the target as the camera bobs.
	if target > current or (target < current and width < current * 0.70):
		_reflection.size = _render_size(target)
