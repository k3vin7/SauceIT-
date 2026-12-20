extends SceneTree

## Static render check. Run only via tools/Invoke-GodotCheck.ps1 -Render.
const UI := preload("res://scripts/sauce_ui.gd")
const Options := preload("res://scripts/game_options.gd")
const OUTPUT := "res://.godot/isolated-render.png"


func _initialize() -> void:
	if DisplayServer.get_name() == "headless" or not root.unfocusable:
		push_error("Requires the isolated render launcher")
		quit(1)
		return
	call_deferred("_check_render")


func _check_render() -> void:
	var before := Input.mouse_mode
	var original_mode := root.mode
	var options := Options.new()
	options.settings.window_mode = 1
	options.apply_window(root)
	UI.set_mouse_captured(true)
	if Input.mouse_mode != before or root.mode != original_mode or root.mode != Window.MODE_WINDOWED:
		push_error("Unexpected window state. mouse %d->%d, mode %d->%d, root no focus %s, driver no focus %s"
			% [before, Input.mouse_mode, original_mode, root.mode, root.unfocusable,
				DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS)])
		quit(1)
		return
	UI.set_mouse_captured(false)
	# Verify a real viewport readback without taking a desktop screenshot.
	var tile := ColorRect.new()
	tile.color = Color("24d784")
	tile.size = Vector2(200, 200)
	root.add_child(tile)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or not root.unfocusable or Input.mouse_mode != before:
		push_error("Missing image or no-focus protection")
		quit(1)
		return
	var pixel := image.get_pixel(30, 30)
	if pixel.g < .6 or pixel.r > .4 or image.save_png(OUTPUT) != OK:
		push_error("Incorrect rendered pixels or output path")
		quit(1)
		return
	print("ISOLATED_RENDER_OK ", image.get_size(), " no_focus=", root.unfocusable, " mouse_unchanged=true")
	quit()
