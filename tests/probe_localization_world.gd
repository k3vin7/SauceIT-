extends SceneTree

## Exercise messages assembled at runtime without booting a stage or starting a server.
const Language := preload("res://scripts/i18n/language.gd")
const Drink := preload("res://scripts/office_drink.gd")
const Sign := preload("res://scripts/world_sign.gd")
const Texas := preload("res://scripts/texas_fair.gd")
const Water := Texas.Objectives.Waterworks
const Signs := Texas.SignArt
const MissionHud := preload("res://scripts/mission_hud.gd")
const Refuge := preload("res://scripts/texas_fair_refuge.gd")
const FacilityHud := preload("res://scripts/texas_refuge_labels.gd")
const Dialogue := preload("res://scripts/doctor_dialogue.gd")
const Advance := preload("res://scripts/cutscene_text_advance.gd")


class SignWorld extends Texas:
	func _ready() -> void:
		pass


class DialogueOnly extends Refuge:
	# Test the live caption without instantiating the actors and stage.
	func _play_survivor(_index: int, _speaking: bool) -> void:
		pass


var problems: Array[String] = []
var korean := RegEx.new()
var checks := 0


func _initialize() -> void:
	korean.compile("[가-힣ㄱ-ㅎㅏ-ㅣ]")
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		problems.append(Language.current + " " + why)


func _caption(text: String) -> void:
	_check(not text.strip_edges().is_empty() and (Language.current == "ko" or korean.search(text) == null)
		and not text.contains("%s") and not text.contains("%d"), "incomplete text " + text)


# Font.has_char() ignores OS fallback. Inspect the resolved glyphs, since
# missing CJK glyphs can still produce plausible label widths.
func _glyphs(caption: String, font: Font, size: int) -> void:
	_caption(caption)
	var line := TextLine.new()
	line.add_string(caption, font, size)
	var glyphs := TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid())
	_check(not glyphs.is_empty(), "empty sign " + caption)
	for glyph in glyphs:
		_check(glyph.font_rid.is_valid() and glyph.index > 0, "missing glyph on " + caption)


func _printed(sign: Label3D) -> void:
	var caption := sign.tr(sign.text)
	_glyphs(caption, sign.font, sign.font_size)
	var bounds := sign.get_aabb()
	var radius := bounds.position.abs().max(bounds.end.abs())
	_check(bounds.size.x > 0 and bounds.size.y > 0 and radius.x * 2. <= Texas.PORTAL_AREA.x + .02
		and radius.y * 2. <= Texas.PORTAL_AREA.y + .02, "outside sign " + caption)
	var badge := sign.get_node("FairMedallion") as Sprite3D
	var right := badge.position.x + badge.pixel_size * badge.texture.get_width() * .5
	_check(right < bounds.position.x and not badge.double_sided and not badge.no_depth_test,
		"overlapping or detached emblem " + caption)


func _missions(fair: SignWorld) -> void:
	fair.stream_sectors = true
	for state in range(Texas.ALL_MISSIONS + 1):
		fair.missions = state
		for sector in range(4):
			fair.active_sector = sector
			fair.pending_mission = -1
			_caption(fair.objective_text())
		for mission in Texas.MISSION_COUNT:
			if state & (1 << mission):
				continue
			fair.pending_mission = mission
			var objective := fair.objective_text()
			_caption(objective)
			_check(objective.contains(Language.t(Texas.TARGETS[mission][1]))
				and objective.contains("[%s]" % MayoTutorial.key_name("interact")), "missing target or report key")
	var key := "[%s]" % MayoTutorial.key_name("interact")
	for i in Texas.TARGETS.size():
		var prompt := fair.action_prompt("texas_fair", i)
		_caption(prompt)
		_check(prompt.begins_with(key) and prompt.contains(Language.t(Texas.TARGETS[i][1])), "target %d" % i)
	fair.pending_mission = 1
	for kind in ["fair_stew", "stew_full", "fair_report", "fair_wait"]:
		var hint := fair.action_prompt(kind, 0)
		_caption(hint)
		_check(hint.begins_with(key) == (kind in ["fair_stew", "fair_report"]), "wrong prompt key " + kind)
	_check(fair.action_prompt("texas_fair", Texas.HUB_SUPPLY).contains(Language.t("마요네즈 보충")),
		"mission report replaced the tins")
	_caption(fair.action_prompt("shop", 1))
	var map_hint := fair.action_prompt("fair_board", -1)
	_caption(map_hint)
	_check(map_hint.begins_with(key), "map prompt missing interact key")
	fair.active_sector = 0
	fair.pending_mission = -1
	for sector in range(1, 5):
		fair.missions = Texas.ALL_MISSIONS if sector == 4 else 0
		fair.track_sector(sector)
		_caption(fair.objective_text())
		_check(fair.objective_text().contains(Language.t(Texas.SECTORS.NAMES[sector])), "missing map selection")
	fair.track_sector(0)
	_caption(fair.action_prompt("fair_sector", 2))
	_caption(fair.action_prompt("fair_sector", 2, true))
	fair.missions = 0
	for status in [fair.action_prompt("fair_sector", 4), fair.action_prompt("fair_sector", 2, true, true)]:
		_caption(status)
		_check(not status.begins_with(key), "locked or confirmed door still offers interact")
	for i in Refuge.PEOPLE.size():
		var person: Array = Refuge.PEOPLE[i]
		var talk := fair.action_prompt("survivor", i)
		_caption(talk)
		_check(talk.begins_with(key) and talk.contains(Language.t(person[0])), "speaker missing from prompt")
		_caption(Language.t(person[5]))


func _local_messages(net: MayoNet) -> void:
	for i in Drink.NAMES.size():
		var product := Language.t(Drink.NAMES[i])
		_caption(product)
		var purchase := OfficeEconomy.ledger_caption("%s 구입" % Drink.NAMES[i])
		_caption(purchase)
		_check(purchase == Language.t("%s 구입") % product, "drink missing in account")
		for remaining in range(1, Drink.SIPS + 1):
			var hint := Drink.controls(Drink.code(i, remaining))
			_caption(hint)
			_check(hint.contains(product) and hint.contains("%d/3" % remaining), "missing product or sip counter")
			_check(ThemeDB.fallback_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x < 760,
				"drink controls too long")
	for id in StageRegistry.available_ids():
		net._set_status("loading %s", [id])
		_check(net.status() == "loading " + id, "stage id changed on the wire")
		_check(net.display_status().contains(Language.t(StageRegistry.display_name(id))), "localized stage name")
		var memo := "%s 수당" % StageRegistry.short_name(id)
		_caption(OfficeEconomy.ledger_caption(memo))
	net._set_status("player %d connected", [42])
	_check(net.status() == "player 42 connected", "localized diagnostic")
	_check(net.display_status() == Language.t("플레이어 %d님이 접속했습니다.") % 42, "wrong localized player")
	_caption(net.display_status("room is full"))
	net.lobby_code = "ZX91"
	net._set_status("hosting on port %d%s, waiting for a player", [19210, " · ZX91"])
	var hosting := net.display_status()
	_check(hosting.contains("19210") and hosting.contains("ZX91"), "connection parameters lost")
	_caption(hosting)
	var name := LuxuryItems.name_of(LuxuryItems.Kind.BAG)
	_check(OfficeEconomy.ledger_caption("%s 판매" % name) == Language.t("%s 판매") % Language.t(name),
		"saved item memo")
	_check(OfficeEconomy.ledger_caption("Custom entry 01") == "Custom entry 01", "custom memo changed")
	for line in MayoTutorial.LINES:
		var text := MayoTutorial.spell_keys(line[0])
		_caption(text)
		_check(not text.contains("{"), "unresolved tutorial key " + text)


func _run() -> void:
	var fair := SignWorld.new()
	root.add_child(fair)
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	root.add_child(view)
	var layer := CanvasLayer.new()
	view.add_child(layer)
	var shelter := DialogueOnly.new()
	fair.add_child(shelter)
	shelter.build_dialogue(layer)
	shelter.talk(11)
	var panel := shelter._talk
	var labels: Array[Label3D] = []
	var facilities := FacilityHud.new()
	layer.add_child(facilities)
	var tracker := MissionHud.new()
	layer.add_child(tracker)
	var signs: Array[Label3D] = []
	for id in Texas.SECTORS.NAMES.size():
		var entrance := fair._add_sign(Texas.SECTORS.NAMES[id], Vector3.ZERO, .43, 0., Texas.PORTAL_AREA)
		Signs.mount(entrance, Signs.DISTRICT + id, -2.23, .665)
		signs.append(entrance)
	var map_signs: Array[Label3D] = []
	for i in Texas.MISSION_COUNT:
		map_signs.append(Sign.mount(fair, Texas.TARGETS[i][1], Vector3.ZERO, Texas.FAIR_REFUGE.BOARD_CAPTION_SIZE))
	for caption: String in Texas.MENU_CAPTIONS.values():
		labels.append(fair._add_sign(caption, Vector3.ZERO, .27, 0, Vector2(2.4, .57)))
	var direction := Sign.mount(fair, "%s 방향", Vector3.ZERO, Vector2(3.2, .68),
		Color.WHITE, "", ["중앙 대피소"])
	var cabinet := OfficeDisplayCase.new()
	fair.add_child(cabinet)
	var marker := Node3D.new()
	cabinet.add_child(marker)
	cabinet.setup([marker])
	var records := [{"kind": LuxuryItems.Kind.BAG, "state": 2, "genuine": true, "value": 512}]
	cabinet.refresh(records)
	var model := cabinet.view_at(0)
	var radio := Dialogue.new()
	root.add_child(radio)
	var distress := "P%d 대원이 쓰러졌네!\n어서 구해 주게!"
	radio.set_dialogue(distress, 380, [3])
	var advance := Advance.new()
	root.add_child(advance)
	advance.present(1, "안내 닫기")
	advance.mark_text_complete()
	var net := MayoNet.new()
	var truck := TruckLobby.new()
	truck.session = net
	truck._status_label = Label.new()
	truck.add_child(truck._status_label)
	net.status_changed.connect(truck._on_status)
	for code in Language.NAMES:
		Language.apply(code)
		cabinet.refresh(records)
		await process_frame
		await process_frame
		_check(panel.visible and panel.speaker.text == Language.t(Refuge.PEOPLE[11][0])
			and panel.line.text == Language.t(Refuge.PEOPLE[11][5]), "stale shelter dialogue")
		_check(is_equal_approx(panel.get_rect().get_center().x, view.size.x * .5)
			and panel.get_rect().end.y <= view.size.y - 138.0
			and panel.get_rect().encloses(panel.line.get_global_rect()), "shelter caption out of bounds")
		_check(model != null and cabinet.view_at(0) == model, "language change replaced the item")
		_check(cabinet.tag_at(0) == LuxuryItems.tag_text(records[0]), "stale display case caption")
		_caption(cabinet.tag_at(0))
		_check(radio._message.text == Language.t(distress) % 3, "stale rescue radio")
		_check(radio.size.y > radio._message.position.y + radio._message.size.y, "short radio panel")
		advance.place_below(radio)
		_check(advance.text == Language.t("Space / E · %s") % Language.t("안내 닫기"), "stale cutscene prompt")
		_check(direction.text == Language.t("%s 방향") % Language.t("중앙 대피소"), "stale directional sign")
		_check(direction.get_aabb().size.x <= 3.22, "direction too wide")
		_check(facilities.labels.size() == 4, "missing floating facility labels")
		for line in facilities.labels:
			_caption(line.text)
			_check(line.text == Language.t(line.source) and line.get_line_count() == 1
				and line.size.x > 0. and line.size.x <= FacilityHud.MAX_WIDTH + 1.,
				"stale or oversized shelter label " + line.text)
		for station in Water.STATIONS.size():
			var name := Language.t(Water.STATIONS[station])
			var progress := Texas.Objectives.valve_caption(station, Water.COATS)
			_check(progress.contains(name) and Signs.icon(station) != null, "missing attraction " + name)
			_glyphs(progress, Texas.Lettering.screen(), 24)
			var card := Texas.Objectives.briefing(1, Texas.Objectives.INSTALLED, false, station)
			tracker.present(Language.t(Texas.SECTORS.NAMES[1]) + "\n" + card.hint,
				PackedInt32Array(), false, station, 0)
			_check(tracker.rows.size() == 2 and tracker.rows[0].text.contains(name)
				and tracker.rows[0].get_line_count() == 1 and tracker.rows[1].get_line_count() == 1,
				"wrapped attraction or isolated valve count " + card.hint)
		for plate in signs:
			_printed(plate)
		for sign: Sign in map_signs:
			_caption(sign.tr(sign.text))
			var extent := sign.get_aabb().size
			_check(extent.x > 0. and extent.x <= sign.face_size.x + .025 and extent.y <= sign.face_size.y + .025,
				"map lettering outside paper " + sign.tr(sign.text))
		for label in labels:
			_caption(label.tr(label.text))
			var size := label.get_aabb().size
			_check(size.x > 0 and size.x <= 2.42 and size.y > 0 and size.y <= .59,
				"vendor lettering %s %s" % [label.tr(label.text), size])
		_missions(fair)
		_local_messages(net)
		_check(truck._status_label.text == net.display_status(), "new event showed a raw network message")
	Language.apply("ko")
	shelter.dismiss()
	view.queue_free()
	advance.queue_free()
	radio.queue_free()
	truck.free()
	net.free()
	fair.queue_free()
	await process_frame
	for problem in problems.slice(0, 15):
		push_error(problem)
	print("LOCALIZATION_WORLD ", checks, " checks · ", problems.size(), " failures")
	quit(0 if problems.is_empty() else 1)
