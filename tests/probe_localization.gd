extends SceneTree

const Language := preload("res://scripts/i18n/language.gd")
const MapCanvas := preload("res://scripts/office_festival_map.gd")
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(Language.current + " " + why)


func _check_glyphs(code: String, samples: Dictionary) -> void:
	# Shape each distinct character with the same font fallback chain as the UI.
	# Checking Font.has_char() alone would miss OS fallback faces.
	var line := "".join(samples.keys())
	var server := TextServerManager.get_primary_interface()
	var run := server.create_shaped_text()
	var ok := server.shaped_text_add_string(run, line, ThemeDB.fallback_font.get_rids(), 18, {}, code)
	_check(ok and server.shaped_text_shape(run), "could not shape game text")
	var missing := ""
	for glyph in server.shaped_text_get_glyphs(run):
		if (not glyph.font_rid.is_valid() or glyph.index == 0) and glyph.start < line.length():
			missing += line[glyph.start]
	server.free_rid(run)
	_check(missing.is_empty(), "%d missing glyphs: %s" % [missing.length(), missing.left(40)])


func _run() -> void:
	var file := "res://tmp/locale_probe_%d.cfg" % Time.get_ticks_usec()
	var app := (load("res://app.tscn") as PackedScene).instantiate() as SauceApp
	app.save_path_override = file
	root.add_child(app)
	var live_label := Label.new()
	live_label.text = "사무실"
	root.add_child(live_label)
	await process_frame
	_check(Language.current == "ko", "old saves need a Korean default")
	var chart := MapCanvas.new()
	chart.size = OfficeLobby.MAP_SIZE
	root.add_child(chart)
	for id in StageRegistry.available_ids():
		chart.add_pin_button(id, true)
	var options = app.save_store.game_options
	app._open_options()
	var picker := app._options_layer.find_child("Language", true, false) as OptionButton
	if not picker:
		push_error("Missing language picker")
		quit(1)
		return
	_check(picker.item_count == Language.NAMES.size(), "language count")
	for i in picker.item_count:
		var code: String = picker.get_item_metadata(i)
		picker.select(i)
		picker.item_selected.emit(i)
		await process_frame
		await process_frame
		_check(Language.current == code, "preview did not select " + code)
		_check(picker.get_item_text(i) == Language.NAMES[code], "native language name")
		_check(picker.accessibility_name == Language.t("언어 / Language"), "language picker accessibility")
		_check(live_label.get_total_character_count() == Language.t(live_label.text).length(),
			"automatic label translation did not change the displayed text")
		var index := Language.Messages.LOCALES.find(code)
		var samples := {}
		for char_in_name in "".join(Language.NAMES.values()):
			samples[char_in_name] = true
		for key: String in Language.Messages.ROWS:
			var expected: String = key if code == "ko" else Language.Messages.ROWS[key][index]
			_check(Language.t(key) == expected and app.tr(key) == expected, "translation: " + key)
			for character in expected:
				if character.unicode_at(0) >= 32:
					samples[character] = true
		_check_glyphs(code, samples)
		for button: Button in chart.get_children():
			var title := StageRegistry.display_name(button.name)
			_check(button.accessibility_name == Language.t(title), "stale map location " + title)
			_check(Rect2(Vector2.ZERO, chart.size).encloses(button.get_rect()), "map pin outside chart")
		for child in app._options_layer.find_children("*", "PanelContainer", true, false):
			var rect := (child as Control).get_global_rect()
			_check(root.get_visible_rect().grow(1).encloses(rect), "settings outside screen: " + str(rect))
		var saved := ConfigFile.new()
		options.commit()
		options.write_config(saved)
		var restored := preload("res://scripts/game_options.gd").new()
		restored.load_config(saved)
		_check(restored.settings.language == code, "failed locale round trip")
		print("Language ", code, " · ", samples.size(), " characters · failures ", failures.size())
	options.settings.language = "ko"
	app._close_options()
	await process_frame
	_check(Language.current == "ko", "cancel did not restore the last saved language")
	app._open_options()
	picker = app._options_layer.find_child("Language", true, false)
	var target := Language.NAMES.keys().find("pt_BR")
	picker.select(target)
	picker.item_selected.emit(target)
	app._save_options()
	await process_frame
	var reloaded := SauceSaveStore.new(file)
	reloaded.load_data()
	_check(reloaded.game_options.settings.language == "pt_BR", "apply did not survive a reload")
	_check(Language.current == "pt_BR", "apply reverted the selection")
	var invalid := ConfigFile.new()
	invalid.set_value("display", "language", "bad_code")
	options.load_config(invalid)
	_check(options.settings.language == "ko", "invalid language was not reset")
	Language.apply("ko")
	chart.queue_free()
	live_label.queue_free()
	app._title_music.stop()
	app.queue_free()
	await create_timer(0.15).timeout
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for problem in failures.slice(0, 12):
		push_error(problem)
	print("LOCALIZATION ", Language.NAMES.size(), " languages · ", Language.Messages.ROWS.size(),
		" messages · ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
