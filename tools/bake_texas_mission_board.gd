extends SceneTree
## Rebuild after moving the Texas roads, objectives or fairgrounds.
## ./tools/Invoke-GodotCheck.ps1 -Render -Script res://tools/bake_texas_mission_board.gd -ScriptArgs save
## Omit "save" to preview under ../outputs/texas_atlas without changing the game.
const Texas := preload("res://scripts/texas_fair.gd")
const Atlas := preload("res://scripts/texas_mission_atlas.gd")
const Paving := preload("res://scripts/texas_fair_paving.gd")
const OUT := "res://../outputs/texas_atlas/"
## Camera and subject offsets from the four live objective markers.
const SHOTS := [
	# Frame both the pressure dial and the rusted wheel in the wide crop.
	[Vector3(-8.72, 1.49, -.3), Vector3(-19.08, .69, -7.64)],
	[Vector3(-14, 1.55, 8.7), Vector3(-6.5, .03, 0)],
	[Vector3(0, 1.65, 4.3), Vector3(0, 1.05, -6.28)],
	[Vector3(-11, 3.5, 11.5), Vector3(1, .25, -.2)],
]
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _fair := Texas.new()
var _sun := DirectionalLight3D.new()
var _preview := not OS.get_cmdline_user_args().has("save")


## A building or prop can move without changing a single projected pin.
## Keep this offline so opening a briefing never reads the source art.
static func source_versions() -> Dictionary[String, String]:
	var files := PackedStringArray([
		Texas.GARDEN_FENCE.MODEL, Texas.FAIR_WOODLAND.SITES.resource_path, Texas.FAIR_WOODLAND.KIT,
		Texas.FAIR_WOODLAND.TREE_SHADER.resource_path, Texas.MEADOW_PATH, Texas.GRASS_WIND.resource_path,
		Texas.FAIR_SURFACE.resource_path, Texas.GROUND_WEIGHTS.resource_path,
		"res://assets/props/Stage3_TexasFair/texas_prop_toon.gdshaderinc",
		"res://assets/props/Stage3_TexasFair/fair_furniture.gdshader",
		"res://assets/cartoon/prop_metal.gdshaderinc",
		preload("res://scripts/prop_metal.gd").SHADER.resource_path,
		TomatinaVillageArt.TOON_SHADER.resource_path,
		Texas.Objectives.Props.WaterSpray.STREAM.resource_path,
		Texas.Objectives.Props.WaterSpray.FLOW_MESH.resource_path,
		Texas.Objectives.Props.WaterSpray.IMPACT.resource_path,
		Texas.Objectives.Props.WaterFx.SPILL.resource_path, Atlas.resource_path,
		preload("res://scripts/fair_lettering.gd").FACE.resource_path,
		Texas.Objectives.Waterworks.PLANT.resource_path,
		Texas.Objectives.Waterworks.PLANT_SHADER.resource_path,
		Texas.Objectives.Props.WaterFx.BucketSpill.Wet.resource_path,
		Texas.LooseProp.CONTACT.resource_path,
		Texas.FAIR_SUN_DEPTH.resource_path, Texas.FAIR_SUN_COVERAGE.resource_path,
		Texas.FAIRGROUND_SHADE.resource_path, Texas.COURT_EDGE_SHADE.resource_path,
		"res://tools/bake_texas_mission_board.gd",
	])
	for species: String in Texas.FAIR_LIVESTOCK.PENS:
		files.append(Texas.FAIR_LIVESTOCK.ASSET_ROOT + "Stage3_" + species + ".glb")
	for mesh: Mesh in Texas.GARDEN_FENCE.BARRICADE.MODELS + [
			Texas.FAIR_REFUGE.COOLERS, Texas.FAIR_REFUGE.KEGS, Texas.FAIR_REFUGE.LAMP]:
		files.append(mesh.resource_path)
	for script: Script in [Texas.Layout, Texas.SECTORS, Texas.GARDEN_FENCE, Texas.CURBS, Paving,
			Texas.GARDEN_FENCE.BARRICADE, Texas.FAIR_REFUGE, preload("res://scripts/texas_fair_promenade.gd"),
			preload("res://scripts/texas_fair_details.gd"), preload("res://scripts/prop_metal.gd"),
			Texas.MISSION_ROUTES, Texas.Objectives.Props, Texas.Objectives.Waterworks, Texas.Objectives.Order,
			Texas.SignArt, Texas.Lettering, preload("res://scripts/world_sign.gd"),
			Texas.Objectives.Props.WaterFx, Texas.Objectives.Props.WaterSpray,
			Texas.Objectives.Props.WaterFx.BucketSpill, Texas.LooseProp,
			Texas.FAIR_LIVESTOCK, Texas.FAIR_WOODLAND, Texas.FAIR_MEADOW]:
		files.append(script.resource_path)
	for filename in DirAccess.get_files_at(Texas.SECTORS.MAP_SCENES):
		if filename.get_extension() != "tscn":
			continue
		var scene := Texas.SECTORS.MAP_SCENES + filename
		files.append(scene)
		for dependency in ResourceLoader.get_dependencies(scene):
			# Godot supplies either a path or a UID, type and fallback path.
			files.append(dependency.get_slice("::", dependency.get_slice_count("::") - 1))
	for sector in range(1, Texas.SECTORS.NAMES.size()):
		files.append(Texas.SECTORS.SCENES + "CourtPaving%d.res" % sector)
	var versions: Dictionary[String, String] = {}
	files.sort()
	for path in files:
		if versions.has(path):
			continue
		if not FileAccess.file_exists(path):
			push_error("Missing Texas map source " + path)
			return {}
		if path.get_extension() in ["gd", "gdshader", "gdshaderinc", "tscn", "tres"]:
			# The same checkout can use LF or CRLF depending on git settings.
			versions[path] = FileAccess.get_file_as_string(path).replace("\r\n", "\n").sha256_text()
		else:
			versions[path] = FileAccess.get_sha256(path)
		if versions[path].is_empty():
			push_error("Unreadable Texas map source " + path)
			return {}
	return versions


static func stale_sources(atlas: Atlas, current: Dictionary[String, String]) -> PackedStringArray:
	var stale := PackedStringArray()
	for path in current:
		if current[path] != atlas.sources.get(path):
			stale.append(path)
	for path in atlas.sources:
		if not current.has(path):
			stale.append(path)
	return stale


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The atlas requires an isolated render.")
		quit(1)
		return
	var atlas := Atlas.new()
	if not _preview:
		atlas.sources = source_versions()
		if atlas.sources.is_empty():
			quit(1)
			return
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_4X
	_view.mesh_lod_threshold = .01
	_view.size = Vector2i(3072, 2048)
	root.add_child(_view)
	var world := WorldEnvironment.new()
	var env := load("res://assets/cartoon/tomatina_environment.tres").duplicate() as Environment
	world.environment = env
	_view.add_child(world)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.2
	env.adjustment_brightness = 1.28
	env.adjustment_contrast = .99
	env.ambient_light_color = Color("fffaf2")
	env.ambient_light_energy = .88
	_sun.rotation_degrees = Vector3(-52, -28, 0)
	_sun.light_color = Color("fffbf3")
	_sun.light_energy = 1.45
	_view.add_child(_sun)
	_fair.stream_sectors = false
	_fair.set_meta(&"bake_mission_board", true)
	_view.add_child(_fair)
	# The playable stage builds these only while a sector is loaded.
	# Include the real door frames, plaza curbs and each perimeter here too.
	_fair._build_refuge_doors()
	_fair._build_sector_entries()
	for sector in range(1, Texas.SECTORS.NAMES.size()):
		var perimeter := Node3D.new()
		_fair.add_child(perimeter)
		Texas.GARDEN_FENCE.build(perimeter, sector, _fair._paint["fair_palette"])
	# Only the ink is language-dependent. Leave the printed medallions
	# and sign backings attached to their landmark for overview photos.
	for label in _fair.find_children("*", "Label3D", true, false):
		label.text = ""
	for mesh in _fair.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_begin = 0.
		mesh.visibility_range_end = 0.
	_fair.process_mode = Node.PROCESS_MODE_DISABLED
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.near = 30.
	_camera.far = 880.
	_camera.rotation_degrees.x = -Atlas.PITCH
	_camera.position = Atlas.FOCUS + _camera.basis.z * 387.
	_camera.size = Atlas.WIDTH
	_view.add_child(_camera)
	_camera.current = true
	if _preview:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var aerial := await _capture("atlas", Vector2i(1728, 1152))
	var works := _fair._details.get_node("EsplanadeDetails") as Texas.Objectives.Waterworks
	for joint in works.pipeline():
		atlas.water_main.append(_uv(works.to_global(joint)))
	for i in works.valve_sites.size():
		atlas.valve_taps.append(_uv(works.to_global(works._junction(i))))
	atlas.hub = _uv(Texas.REFUGE_INTERIOR.get_center())
	var arch := _fair.art.get_node("FoodStreetArch") as Node3D
	atlas.entrance = _uv(arch.to_global(Vector3(0, 0, arch.entrance_z)))
	var targets := PackedVector3Array()
	for sector in range(1, Texas.SECTORS.NAMES.size()):
		var target := _fair.points[Texas.mission_target(sector)]
		targets.append(target)
		var street := _fair._streets.get_child(sector)
		assert(street.sector == sector)
		atlas.pins.append(_uv(target))
		atlas.routes.append(_route(street.paved_outbound, target))
		atlas.shortcuts.append(_route(street.paved_shortcut, target))
		var outline := Texas.GARDEN_FENCE.playable_outline(sector)
		var district := PackedVector2Array()
		for p in outline:
			district.append(_uv(Vector3(p.x, 0, p.y)))
		atlas.districts.append(district)
		atlas.skylines.append(_skyline(_fair.art.get_node("Sector%d/Court" % sector), outline))
	var desk := Atlas.new()
	desk.sources = atlas.sources
	desk.hub = atlas.hub
	desk.entrance = atlas.entrance
	desk.pins = atlas.pins
	desk.water_main = atlas.water_main
	desk.valve_taps = atlas.valve_taps
	desk.districts = atlas.districts
	desk.skylines = atlas.skylines
	desk.map = _texture(await _print_map(atlas, aerial))
	atlas.map = _texture(aerial)
	print("Texas entrance ", atlas.entrance, " / shelter ", atlas.hub, " / destinations ", atlas.pins)
	# Photos show the actual unsolved props from the approach side.
	_view.size = Vector2i(1536, 544)
	env.adjustment_saturation = 1.06
	env.adjustment_brightness = 1.025
	env.adjustment_contrast = 1.025
	env.ambient_light_energy = .68
	_sun.light_energy = .89
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.near = .15
	_camera.fov = 60.
	for i in SHOTS.size():
		if i == 3:
			env.adjustment_brightness = 1.15
		_camera.look_at_from_position(targets[i] + SHOTS[i][0], targets[i] + SHOTS[i][1])
		atlas.photos.append(_texture(await _capture("photo%d" % (i + 1), Vector2i(768, 272))))
	# Photograph the monument on its own layer for the header.
	var tex := _fair.art.get_node("BigTex") as MeshInstance3D
	tex.layers = 2
	_sun.rotation_degrees = Vector3(-16, 15, 0)
	_sun.light_energy = 1.35
	env.adjustment_brightness = 1.18
	env.ambient_light_energy = 1.0
	_camera.cull_mask = 2
	_view.transparent_bg = true
	_view.size = Vector2i(640, 640)
	var crown := _fair._marker("BigTexCrown").global_position
	_camera.look_at_from_position(crown + Vector3(-3, -5.6, 14), crown + Vector3(0, -6.3, 0))
	atlas.mascot = _texture(await _capture("big_tex", Vector2i(240, 240)))
	_view.queue_free()
	await process_frame
	if not _preview:
		if atlas.sources != source_versions():
			push_error("Texas map sources changed during capture. Rebuild from the final layout.")
			quit(1)
			return
		if not _save(atlas, Atlas.PATH) or not _save(desk, Atlas.PRINT_PATH):
			quit(1)
			return
	quit()


func _uv(at: Vector3) -> Vector2:
	return _camera.unproject_position(at) / Vector2(_view.size)


func _route(road: PackedVector2Array, target: Vector3) -> PackedVector2Array:
	var path := PackedVector2Array()
	if road.is_empty():
		return path
	for p in road:
		path.append(_uv(Vector3(p.x, Paving.COURT_HEIGHT, p.y)))
	# The last paved point of the stadium is its tunnel, not the transmitter.
	path.append(_uv(target))
	return path


## Project the tall parts of each court above its footprint. Each metre-wide
## column holds the visible span down to the ground, including the gaps
## between the wheel's spokes. No 3D scene or raycasts are needed on hover.
func _skyline(court: MeshInstance3D, outline: PackedVector2Array) -> PackedVector2Array:
	var profile := PackedVector2Array()
	profile.resize(ceili(Atlas.WIDTH))
	profile.fill(Vector2(1, 0))
	# A long rim or roof edge can span several columns between vertices.
	# Sample those edges at most one column apart, so the stadium cannot
	# be picked through the wheel's spokes.
	var triangles := court.global_transform * court.mesh.get_faces()
	for t in range(0, triangles.size(), 3):
		var a := triangles[t + 2]
		for i in 3:
			var b := triangles[t + i]
			if maxf(a.y, b.y) >= 1.:
				_project_edge(profile, outline, a, b)
			a = b
	return profile


func _project_edge(profile: PackedVector2Array, outline: PackedVector2Array, a: Vector3, b: Vector3) -> void:
	var steps := maxi(1, ceili(absf(b.x - a.x) * profile.size() / Atlas.WIDTH))
	for j in steps:
		var at := a.lerp(b, float(j) / steps)
		if at.y < 1. or not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), outline):
			continue
		var top := _uv(at)
		var x := floori(top.x * profile.size())
		if x < 0 or x >= profile.size():
			continue
		var bottom := _uv(Vector3(at.x, 0, at.z))
		profile[x] = Vector2(minf(top.y, profile[x].x), maxf(bottom.y, profile[x].y))


## A small, language-independent print with the same outbound roads as
## the briefing. Draw once at full size before reducing it for the desk.
func _print_map(atlas: Atlas, aerial: Image) -> Image:
	var paper := SubViewport.new()
	paper.size = aerial.get_size()
	paper.disable_3d = true
	paper.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(paper)
	var ink := Node2D.new()
	paper.add_child(ink)
	var photo := ImageTexture.create_from_image(aerial)
	ink.draw.connect(func():
		ink.draw_texture(photo, Vector2.ZERO)
		for route in atlas.routes:
			var line := PackedVector2Array()
			for uv in route:
				line.append(uv * Vector2(paper.size))
			ink.draw_polyline(line, Color("fff2c5"), 15., true)
			ink.draw_polyline(line, Color("873b2c"), 8., true)
		atlas.draw_water_main(ink, Vector2(paper.size))
		var hub := atlas.hub * Vector2(paper.size)
		ink.draw_circle(hub, 32., Color("fff2c5"), true, -1., true)
		ink.draw_circle(hub, 26., Color("164d49"), true, -1., true)
		ink.draw_line(hub - Vector2(15, 0), hub + Vector2(15, 0), Color.WHITE, 8.)
		ink.draw_line(hub - Vector2(0, 15), hub + Vector2(0, 15), Color.WHITE, 8.)
		var gate := atlas.entrance * Vector2(paper.size)
		ink.draw_circle(gate, 22., Color("fff2c5"), true, -1., true)
		ink.draw_circle(gate, 17., Color("164d49"), true, -1., true)
		ink.draw_polyline(PackedVector2Array([gate + Vector2(-9, 5), gate + Vector2(0, -6),
			gate + Vector2(9, 5)]), Color("ffcf63"), 6., true))
	await RenderingServer.frame_post_draw
	var print_map := paper.get_texture().get_image()
	paper.queue_free()
	print_map.convert(Image.FORMAT_RGB8)
	_resize(print_map, Vector2i(576, 384))
	if _preview:
		print_map.save_png(ProjectSettings.globalize_path(OUT + "print.png"))
	return print_map


func _capture(tag: String, dimensions: Vector2i) -> Image:
	_camera.force_update_transform()
	for i in 2:
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		await RenderingServer.frame_post_draw
	var frame := _view.get_texture().get_image()
	if not _view.transparent_bg:
		frame.convert(Image.FORMAT_RGB8)
	_resize(frame, dimensions)
	if _preview:
		frame.save_png(ProjectSettings.globalize_path(OUT + tag + ".png"))
	return frame


func _resize(frame: Image, dimensions: Vector2i) -> Image:
	frame.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_LANCZOS)
	return frame


func _texture(frame: Image) -> Texture2D:
	frame.generate_mipmaps()
	var texture := PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer = true
	texture.create_from_image(frame, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, .96)
	return texture


func _save(atlas: Atlas, path: String) -> bool:
	var error := ResourceSaver.save(atlas, path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error(error_string(error))
		return false
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Atlas
	if loaded == null or loaded.map == null or loaded.map.get_size() != atlas.map.get_size() \
			or loaded.sources != atlas.sources \
			or loaded.pins != atlas.pins or loaded.photos.size() != atlas.photos.size() \
			or loaded.districts != atlas.districts or loaded.skylines != atlas.skylines \
			or loaded.routes != atlas.routes or loaded.shortcuts != atlas.shortcuts \
			or loaded.water_main != atlas.water_main or loaded.valve_taps != atlas.valve_taps \
			or loaded.entrance != atlas.entrance or loaded.hub != atlas.hub:
		push_error("Could not read back " + path)
		return false
	print("Saved ", path, " ", loaded.map.get_size(), " ", loaded.photos.size(), " photos")
	return true
