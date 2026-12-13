extends SceneTree

# A player's body is contaminable too, and the grid on it is the same grid the
# floor and the walls use -- the body unwrapped about its own axis, u the angle
# and v the height. What that has to get right:
#   * spraying a body marks it, and marks the side that was actually hit
#   * the u axis is a loop: a splat at the seam carries on round the far side
#     instead of being clipped in half
#   * the mask follows the body when it walks and turns, because it is stored in
#     the body's own space
#   * a splat replayed from its centre cell reproduces the same mask, so a body
#     travels over the network the way the floor does
#   * the floor is untouched by any of it: bodies are cosmetic, and slipping
#     still reads the floor alone
#   * sauce in front of the eyes lands on the glasses, sauce behind the head
#     does not, and a wipe takes it off at the end rather than the start
#   * your own sauce can come back on you once it is clear of you -- fired
#     straight up it lands on your own face -- but never as it leaves the muzzle

var failures: Array[String] = []


func _initialize() -> void:
	# The opening sequence is not what this file is about, and it would change the
	# street under it: it places its own bodies and keeps the standing roster off
	# the map. Switched off here, before the world is built -- the world builds
	# itself in `_ready()`, so there is no later chance to ask for this.
	MayoTutorial.disabled = true
	if OS.get_cmdline_user_args().has("--render-visor"):
		call_deferred("_probe_visor_render")
	else:
		call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


## Fires at `target` from wherever the shooter is until the strand has had time
## to get there and land, and returns how many new cells appeared on the body.
func _spray_at(scene, body, target: Vector3, frames: int) -> int:
	var before: int = body.painted_cell_count()
	scene.debug_aim_at(target)
	for _f in frames:
		scene._emit_point()
		scene._simulate_points(1.0 / 60.0)
		await physics_frame
	return body.painted_cell_count() - before


func _run() -> void:
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await physics_frame
	scene.set_process_unhandled_input(false)
	scene.set_physics_process(false)

	# A second body to shoot at: the strand never hits the shooter's own, which
	# is excluded from the cast so the muzzle is not firing into their chest.
	var mark = scene.create_avatar(2, 1, false)
	var target_player = mark.player
	var body = target_player.contamination
	# The height a body stands at, taken from the world rather than written
	# down, so resizing the player does not quietly bury these bodies.
	var stand: float = scene.spawn_position_for(0).y
	target_player.global_position = Vector3(0.0, stand, -1.6)
	await physics_frame
	print("body grid: %dx%d cells of %.3f m, brush %.3f m" % [
		body.grid.width, body.grid.height, body.cell_size, body.brush_radius])
	_check(body.grid.wrap_x, "the body grid does not wrap, so its seam will clip splats")
	_check(body.painted_cell_count() == 0, "the body started out already dirty")

	# A splash below the feet still reaches the front of the shirt. Replay
	# the actual outgoing cells to check that other players see the same stain.
	var splash_start: int = scene._pending_splats.size()
	var splash_source: Vector3 = target_player.to_global(Vector3(0, -1.4, -1.0))
	scene._blast_players(splash_source, 1.9, 0.0, 0.0, ContaminationGrid.KIND_KETCHUP)
	var shirt: int = int(body.grid.height * 0.35) * body.grid.width
	_check(body.grid.cells[shirt] != 0, "ground splash missed the front of the shirt")
	_check(body.grid.cells[shirt + body.grid.width / 2] == 0, "front splash painted the back")
	var splash_hash: String = body.cells_md5()
	body.clear()
	scene.apply_splats(scene._pending_splats.slice(splash_start))
	_check(body.cells_md5() == splash_hash, "splash replay changed the shirt stain")
	scene._pending_splats.resize(splash_start)
	body.clear()

	var floor_before: int = scene._floor.grid.painted_cell_count()

	# --- spraying a body marks it, on the side that was hit ---
	var chest: Vector3 = target_player.global_position + Vector3(0.0, 0.2, body.radius)
	var marked: int = await _spray_at(scene, body, chest, 60)
	print("sprayed the near side: %d cells marked, %.1f%% of the body" % [
		marked, body.coverage() * 100.0])
	_check(marked > 0, "spraying a body did not mark it at all")
	_check(body.coverage() < 0.5,
		"one burst covered %.0f%% of the body, so the brush is far too big"
			% (body.coverage() * 100.0))

	# The hit came from +Z, so the mark belongs in the +Z half of the unwrap:
	# u is the angle about Y, and atan2(0, +1) is 0, the middle column.
	var near_column: int = body.grid.width / 2
	var near := 0
	var far := 0
	for y in body.grid.height:
		for x in body.grid.width:
			if body.grid.cells[y * body.grid.width + x] == 0:
				continue
			# Distance round the loop, not across it.
			var gap: int = absi(x - near_column)
			gap = mini(gap, body.grid.width - gap)
			if gap <= body.grid.width / 4:
				near += 1
			else:
				far += 1
	print("marks on the side facing the shooter: %d, on the far side: %d" % [near, far])
	_check(near > 0, "nothing was marked on the side the strand came from")
	# Not zero: the brush is the world's, four cells across a body only forty
	# cells round, so it genuinely reaches a little past the quarter that counts
	# as "the near side". What matters is that the far side is a rounding error.
	_check(float(far) / float(maxi(near + far, 1)) < 0.05,
		"%d of %d marked cells landed on the side away from the strand" % [far, near + far])

	# --- the seam is a loop, not an edge ---
	# Painted straight at the back of the body, whose unwrap sits at the seam:
	# the splat has to appear on both ends of the grid, not be cut in half.
	var fresh = scene.create_avatar(3, 1, false)
	var seam_body = fresh.player.contamination
	fresh.player.global_position = Vector3(4.0, stand, 0.0)
	await physics_frame
	# Local -Z is the far side of the unwrap, where column 0 and the last column
	# meet, so this is the splat that would be clipped without the wrap.
	seam_body.paint_mayo(fresh.player.to_global(Vector3(0.0, 0.0, -seam_body.radius)), Vector3.BACK)
	var left_edge := 0
	var right_edge := 0
	for y in seam_body.grid.height:
		if seam_body.grid.cells[y * seam_body.grid.width] > 0:
			left_edge += 1
		if seam_body.grid.cells[y * seam_body.grid.width + seam_body.grid.width - 1] > 0:
			right_edge += 1
	print("seam splat: %d cells in the first column, %d in the last" % [left_edge, right_edge])
	_check(left_edge > 0 and right_edge > 0,
		"a splat on the seam only reached one side of it (%d / %d)" % [left_edge, right_edge])

	# --- the mask is in the body's own space, so it travels with the body ---
	var before_move: String = body.cells_md5()
	target_player.global_position += Vector3(3.0, 0.0, 2.0)
	target_player.rotation.y += 1.1
	await physics_frame
	print("after walking and turning: mask unchanged=%s" % str(body.cells_md5() == before_move))
	_check(body.cells_md5() == before_move,
		"the stain changed when the body moved, so it is not stored on the body")

	# --- a body replays from centre cells like every other surface ---
	var replay = scene.create_avatar(4, 1, false)
	var replay_body = replay.player.contamination
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x424f4459
	var source = scene.create_avatar(5, 1, false)
	var source_body = source.player.contamination
	for _i in 40:
		var cell := Vector2i(rng.randi_range(-4, source_body.grid.width + 4),
			rng.randi_range(0, source_body.grid.height - 1))
		source_body.paint_mayo_cell(cell)
		replay_body.paint_mayo_cell(cell)
	print("replayed body: %s vs %s" % [source_body.cells_md5(), replay_body.cells_md5()])
	_check(source_body.cells_md5() == replay_body.cells_md5(),
		"two bodies given the same centre cells came out different")
	_check(source_body.painted_cell_count() > 100,
		"the replay test only marked %d cells" % source_body.painted_cell_count())

	# --- sauce in front of the eyes lands on the glasses ---
	# The visor is a metre grid like the body. The same mask is also what the
	# player cannot see through.
	var visor = target_player.visor
	_check(visor != null, "the player has no glasses")
	_check(is_equal_approx(visor.cell_size, body.cell_size),
		"the glasses do not use the body's cell size")
	_check(is_equal_approx(visor.brush_radius, body.brush_radius),
		"the glasses do not use the body's brush radius")
	_check(visor.painted_cell_count() == 0, "the glasses started out dirty")
	# Straight ahead and above the centre of the physical lens.
	visor.paint_from_hit(Vector3(0.0, 0.25, -1.0))
	var ahead: int = visor.painted_cell_count()
	# And from behind: not in front of your eyes, so it does not blind you.
	visor.paint_from_hit(Vector3(0.0, 0.0, 1.0))
	print("glasses: %d cells from a hit ahead, %d after one from behind, %.0f%% blind" % [
		ahead, visor.painted_cell_count(), visor.coverage() * 100.0])
	_check(ahead > 0, "a hit in front of the eyes did not reach the glasses")
	_check(visor.painted_cell_count() == ahead,
		"a hit from behind the head put sauce on the lenses")
	# The world's brush marks a substantial part of the physical lens: enough to
	# be worth wiping, but not so much that one hit covers the whole screen.
	_check(visor.coverage() > 0.1 and visor.coverage() < 0.5,
		"a splat in the face left the player %.0f%% blind" % (visor.coverage() * 100.0))

	# --- the lenses others see carry the mask the right way round ---
	# Turning the quad to face forward is easy to do about the wrong axis, and
	# the mask then comes out mirrored: sauce on the wearer's right drawn on
	# their left, and upside down with it. Nothing about the wearer's own view
	# would change, so only this catches it.
	var lens: MeshInstance3D = visor.get_node("LensMount/LensHinge/Lenses")
	var lens_arrays: Array = lens.mesh.surface_get_arrays(0)
	var lens_verts: PackedVector3Array = lens_arrays[Mesh.ARRAY_VERTEX]
	var lens_uvs: PackedVector2Array = lens_arrays[Mesh.ARRAY_TEX_UV]
	var far_u := 0
	var far_v := 0
	for i in lens_verts.size():
		if lens_uvs[i].x > lens_uvs[far_u].x:
			far_u = i
		if lens_uvs[i].y > lens_uvs[far_v].y:
			far_v = i
	# The mask's own axes: a hit from the upper right fills its far x and far y,
	# so u=1 has to sit on the wearer's right and v=1 above them. Measure from
	# the lens centre in the fitted mount's axes.
	var mount := visor.get_node("LensMount") as Node3D
	var to_mount := mount.global_basis.inverse() * lens.global_basis
	var u_end := to_mount * lens_verts[far_u]
	var v_end := to_mount * lens_verts[far_v]
	print("lenses: u=1 at %.2v, v=1 at %.2v (wearer's +x is their right, +y up)" % [u_end, v_end])
	_check(u_end.x > 0.0,
		"the lenses are mirrored left to right: u=1 sits at x=%.2f" % u_end.x)
	_check(v_end.y > 0.0,
		"the lenses are upside down: v=1 sits at y=%.2f" % v_end.y)
	_check(to_mount.z.z < 0.0, "the lenses are not facing out of the front of the head")

	# --- and a wipe takes it off, with the firing lock that pays for it ---
	# Sauce on the face, under the glasses. The hand that wipes the glasses wipes
	# this too (2026-12-13), and nothing else on the body.
	var face_top: Transform3D = mark.face_anchor.global_transform * mark.face_frame
	var face_at: Vector3 = face_top.origin + Vector3.DOWN * mark.face_width * mark.player_visual.scale.x * 0.28 \
		+ (face_top.basis * Vector3.FORWARD).normalized() * 0.05
	var face_cell: Vector2i = body.paint_mayo(face_at, (face_top.basis * Vector3.FORWARD).normalized())
	_check(face_cell.x >= 0 and body.grid.cells[face_cell.y * body.grid.width + face_cell.x] > 0,
		"sauce on the face left no mark on the body")
	var elsewhere: int = body.painted_cell_count()
	var wiper = target_player
	# Through the authority's entry point, which is what R reaches: it is also
	# what remembers to broadcast the clear when the timer runs out.
	_check(scene.begin_wipe_for(2), "the player could not start wiping dirty lenses")
	_check(wiper.is_wiping(), "the wipe did not start")
	_check(visor.painted_cell_count() > 0,
		"the lenses were cleared the instant the wipe started, not at the end of it")
	var lifted := 0.0
	var frames := 0
	while wiper.is_wiping() and frames < 300:
		await physics_frame
		frames += 1
		scene._update_visor(mark)
		lifted = maxf(lifted, absf(visor.wipe_lift()))
	scene._finish_wipes()
	print("wipe: %d frames (expected ~%d), lenses lifted %.0f deg, %d cells left" % [
		frames, int(wiper.wipe_duration * 60.0), rad_to_deg(lifted),
		visor.painted_cell_count()])
	_check(absi(frames - int(wiper.wipe_duration * 60.0)) <= 3,
		"the wipe took %d frames, expected about %d" % [
			frames, int(wiper.wipe_duration * 60.0)])
	_check(lifted > deg_to_rad(20.0),
		"the lenses only tipped %.0f deg, so nobody can see the wipe" % rad_to_deg(lifted))
	_check(visor.painted_cell_count() == 0, "the wipe left the lenses dirty")
	_check(not scene.begin_wipe_for(2), "clean lenses can still be wiped")
	# Wiping the glasses wipes the face under them, and leaves the rest of the body.
	print("face: %d body cells before the wipe, %d after; the face cell is %s" % [
		elsewhere, body.painted_cell_count(),
		"clean" if body.grid.cells[face_cell.y * body.grid.width + face_cell.x] == 0 else "still dirty"])
	_check(body.grid.cells[face_cell.y * body.grid.width + face_cell.x] == 0,
		"the wipe left the sauce on the face")
	_check(body.painted_cell_count() > 0 and body.painted_cell_count() < elsewhere,
		"the wipe cleared the stain on the rest of the body as well (%d of %d cells left)" % [
			body.painted_cell_count(), elsewhere])

	# --- and none of it touched the floor ---
	print("floor cells before %d, after %d" % [
		floor_before, scene._floor.grid.painted_cell_count()])
	_check(scene._floor.grid.painted_cell_count() == floor_before,
		"spraying a body painted the floor as well")

	# --- your own sauce can come back on you ---
	# Fired straight up it goes a long way up -- about eighteen metres at this
	# reach -- so the case that really happens is walking back under your own
	# falling stream. Either way it must never hit you on the way out: the muzzle
	# sits inside your own capsule.
	var self_visor = scene._local.player.visor
	var self_body = scene._local.player.contamination
	self_visor.clear()
	_check(self_body.painted_cell_count() == 0,
		"the shooter was already dirty before firing at themselves")
	scene.debug_set_aim(0.0, 85.0)
	await physics_frame
	for _f in 30:
		scene._emit_point()
		scene._simulate_points(1.0 / 60.0)
		await physics_frame
	var on_the_way_out: int = self_body.painted_cell_count()
	# Now walk under it while it comes down.
	#
	# **Waited for, not counted out.** This was a flat 180 frames, which used to
	# be enough and silently stopped being enough: the sauce leaves the muzzle at
	# about 14 m/s and falls back under a 9.8 m/s^2 droplet gravity, so the round
	# trip is nearer four seconds than three, and the loop was ending with the
	# stream still thirteen metres overhead. That read as "my own sauce does not
	# mark me" when what it actually measured was the test giving up early --
	# nothing was wrong with the spray at all. Waiting on the sauce being down
	# makes it independent of the stream's reach, which is what moved.
	var frames_waited := 0
	var came_down := false
	for _f in 1200:
		scene._simulate_points(1.0 / 60.0)
		var centre := Vector3.ZERO
		var airborne := 0
		for point in scene._points:
			if point.phase == 0:
				centre += point.position
				airborne += 1
		if airborne == 0:
			came_down = true
			break
		centre /= float(airborne)
		# Stood under whatever is still in the air, so it lands on the head.
		scene._local.player.global_position = Vector3(
			centre.x, scene._local.player.global_position.y, centre.z)
		frames_waited += 1
		await physics_frame
	print("own sauce: %d cells on self while leaving the muzzle, %d after walking under it (%d frames, all down=%s), %.0f%% blind" % [
		on_the_way_out, self_body.painted_cell_count(), frames_waited,
		str(came_down), self_visor.coverage() * 100.0])
	_check(on_the_way_out == 0,
		"%d cells were marked on the shooter as the strand left the muzzle" % on_the_way_out)
	# Kept as its own check so a stream that simply never lands fails here, on
	# the reason, rather than further down on a mask that was never painted.
	_check(came_down, "the sauce fired straight up never came back down at all")
	_check(self_body.painted_cell_count() > 0,
		"walking into your own falling sauce did not mark you")
	# A falling stream can hit the body while passing behind the posed lens.
	# Check that a returning hit through the visible lens can still fog it.
	self_visor.clear()
	var self_shooter = scene._local
	var face: Transform3D = self_shooter.face_anchor.global_transform * self_shooter.face_frame
	var lens_height: float = self_shooter.face_width * VisorContamination.LENS_SIZE.y
	var lens_centre := face * Vector3(0.0, -lens_height * 0.5, 0.0)
	var incoming := face.basis.z.normalized()
	scene._record_visor_splat(self_shooter.player, lens_centre + incoming * 0.1,
		ContaminationGrid.KIND_MAYO, incoming)
	_check(self_visor.painted_cell_count() > 0, "a returning hit through the lens did not fog it")

	var surfaces := {
		"a body": load("res://scripts/body_contamination.gdshader"),
		"the glasses on screen": load("res://scripts/visor_overlay.gdshader"),
		# The same mask again, on the lens others look at. It has its own shader
		# because clean glass is not drawn there, and a threshold that drifted
		# from the overlay's would put the stain others see somewhere other than
		# where the wearer is blinded.
		"the lenses others see": load("res://scripts/visor_lens.gdshader"),
		"a stall roof": load("res://scripts/roof_contamination.gdshader"),
		"the monster overlay": load("res://scripts/enemy_contamination_overlay.gdshader"),
		"the floor and walls": load("res://scripts/contamination.gdshader"),
	}
	for where in surfaces:
		var shader: Shader = surfaces[where]
		var shader_source := shader.code
		if shader_source.contains("visor_surface.gdshaderinc"):
			shader_source = FileAccess.get_file_as_string("res://scripts/visor_surface.gdshaderinc")
		_check(shader_source.contains("stain_contour(contour_texture,"),
			"%s does not draw the filtered stain contour" % where)

	_finish("MAYO_BODY_OK")


# Run with a rendering driver and `-- --render-visor` to check the pixels.
func _probe_visor_render() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "the visor render probe needs a rendering driver")
		_finish("VISOR_RENDER_OK")
		return
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.size = Vector2i(1000, 600)
	root.add_child(viewport)
	var visor := VisorContamination.new()
	viewport.add_child(visor)
	var overlay := VisorOverlay.new()
	viewport.add_child(overlay)
	overlay.bind(visor)
	overlay.set_frame(Rect2(Vector2.ZERO, Vector2(viewport.size)))

	for sauce in 3:
		for column in 9:
			var cell := Vector2i(column, sauce * 2)
			visor.grid.fill_rect(cell, cell + Vector2i.DOWN, 1 + int(float(column) / 3.0), sauce)
	var image := await _render_visor(viewport, visor)
	for sauce in 3:
		var y := 500 - sauce * 200
		_check(absf(image.get_pixel(150, y).a - 0.5) < 0.02 \
			and absf(image.get_pixel(450, y).a - 0.8) < 0.02 and image.get_pixel(750, y).a > 0.98,
			"the visor lost the one-, two-, or three-coat opacity for sauce %d" % sauce)
		var largest_jump := 0.0
		for x in range(150, 750):
			largest_jump = maxf(largest_jump, absf(image.get_pixel(x + 1, y).a - image.get_pixel(x, y).a))
		_check(largest_jump < 0.025, "the visor opacity jumped on a cell edge for sauce %d" % sauce)
	for y in [200, 400]:
		_check(image.get_pixel(450, y).a > 0.77, "neighbouring sauces left a clear seam")
	var mayo := image.get_pixel(750, 500)
	var mustard := image.get_pixel(750, 300)
	_check(mayo.b > mayo.r * 0.85 and mustard.b < mustard.r * 0.65,
		"thick mayo lost its wall-like ivory color or mustard lost its yellow color")
	var darkest_mayo := 1.0
	var brightest_mayo := 0.0
	for y in range(460, 541, 4):
		for x in range(730, 871, 4):
			var blue := image.get_pixel(x, y).b
			darkest_mayo = minf(darkest_mayo, blue)
			brightest_mayo = maxf(brightest_mayo, blue)
	_check(brightest_mayo - darkest_mayo < 0.045, "the mayo patch has visible speckling")
	visor.clear()
	image = await _render_visor(viewport, visor)
	_check(image.get_pixel(450, 100).a < 0.01, "wiped lenses still draw on the screen")

	overlay.hide()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	var camera := Camera3D.new()
	camera.environment = environment
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VisorContamination.LENS_SIZE.y
	camera.position.z = -2.0
	camera.rotation.y = PI
	viewport.add_child(camera)
	camera.make_current()
	visor.grid.fill_rect(Vector2i(3, 2), Vector2i(6, 3), 2, ContaminationGrid.KIND_KETCHUP)
	image = await _render_visor(viewport, visor)
	_check(image.get_pixel(500, 300).a > 0.98 and image.get_pixel(20, 20).a < 0.01,
		"the physical lens did not draw the ketchup patch over clean glass")
	visor.clear()
	visor.grid.fill_rect(Vector2i(3, 2), Vector2i(6, 3), 3, ContaminationGrid.KIND_MAYO)
	image = await _render_visor(viewport, visor)
	var lens_mayo := image.get_pixel(500, 300)
	_check(lens_mayo.a > 0.98 and lens_mayo.r > 0.0 and lens_mayo.b > lens_mayo.r * 0.85,
		"the physical lens did not draw thick ivory mayo (%s)" % lens_mayo)
	viewport.queue_free()
	_finish("VISOR_RENDER_OK")


func _render_visor(viewport: SubViewport, visor: VisorContamination) -> Image:
	visor.grid.upload_if_dirty()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _finish(success: String) -> void:
	if failures.is_empty():
		print(success)
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)
