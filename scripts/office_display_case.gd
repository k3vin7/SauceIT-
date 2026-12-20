class_name OfficeDisplayCase
extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")

## 사무실 진열장 10칸(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 팀 진행의 `case`(`OfficeEconomy`)를 칸마다 물건 모형과 이름표로 보여 준다. 칸의 자리는
## 방 씬의 `TrophyShelf/CaseSlots/Slot0..9`가 정한다(에디터에서 옮긴다). 진품이든 가품이든
## 올려 두고, 이름표에는 감정 전이면 `???`, 감정하면 진품/가품과 값이 적힌다
## (`LuxuryItems.tag_text`). 물질전송기에 올라가 있는 칸은 비워 보인다.

## 칸의 물건 크기. 거리 바닥(`LuxuryItemViews.FLOOR_SCALE`)보다 작고 선반 높이에 맞다.
const ITEM_SCALE := 1.25
const EMPTY_TAG := "빈칸"
const TAG_PIXEL := 0.0055
## 이네스의 물건은 이름이 길어 옆 칸 이름표와 겹친다. 이름을 두 줄로 나누고 이만큼 작게 적는다.
const LONG_TAG_PIXEL := 0.0041

var _markers: Array[Node3D] = []
## 칸마다 지금 보이는 것: {"key": 기록을 줄인 글, "view": Node3D, "tag": Label3D}
var _shown: Array[Dictionary] = []


## `markers`: 방 씬의 칸 자리 10개, 순서대로.
func setup(markers: Array[Node3D]) -> void:
	_markers = markers
	_shown.clear()
	for index in _markers.size():
		var tag := Label3D.new()
		tag.name = "Tag%d" % index
		tag.pixel_size = TAG_PIXEL
		tag.font_size = 30
		tag.outline_size = 8
		tag.modulate = Color(1.0, 0.96, 0.86)
		tag.outline_modulate = Color(0.12, 0.08, 0.05)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_markers[index].add_child(tag)
		# 선반 앞 모서리, 물건 발치에 붙은 종이표.
		tag.position = Vector3(0.0, -0.02, 0.34)
		var plate := MeshInstance3D.new()
		plate.name = "Plate"
		var box := BoxMesh.new()
		box.size = Vector3(0.62, 0.04, 0.42)
		var felt := StandardMaterial3D.new()
		felt.albedo_color = Color("3a2430")
		felt.roughness = 0.95
		box.material = felt
		plate.mesh = box
		_markers[index].add_child(plate)
		plate.position = Vector3(0.0, 0.02, 0.0)
		_shown.push_back({"key": "", "view": null, "tag": tag})


## 칸 `index`의 물건이 놓이는 자리(세계 좌표). 없으면 INF.
func slot_position(index: int) -> Vector3:
	if index < 0 or index >= _markers.size():
		return Vector3.INF
	return _markers[index].global_position


## 팀 진행의 `case`대로 다시 놓는다. 바뀐 칸만 새로 만든다. `away`는 전송기에 올라가 있는 칸.
func refresh(records: Array, away := -1) -> void:
	for index in _markers.size():
		var record: Dictionary = records[index] if index < records.size() and records[index] is Dictionary else {}
		var key := "empty"
		if not record.is_empty():
			key = "away" if index == away else "%d/%d/%d/%d" % [int(record.get("kind", 0)),
				int(record.get("state", 0)), int(record.get("value", 0)), int(bool(record.get("genuine", false)))]
		var shown: Dictionary = _shown[index]
		if shown.key == key and shown.get("locale") == L10n.current:
			continue
		shown.locale = L10n.current
		var tag: Label3D = shown.tag
		var occupied := key != "empty" and key != "away"
		var caption := LuxuryItems.tag_text(record) if occupied else L10n.t("전송기 위" if key == "away" else EMPTY_TAG)
		_fit_tag(tag, caption, occupied and LuxuryItems.is_ines(int(record.kind)))
		if shown.key == key:
			continue
		shown.key = key
		if is_instance_valid(shown.view):
			shown.view.queue_free()
		shown.view = null
		if key == "empty" or key == "away":
			tag.modulate = Color(0.75, 0.72, 0.68)
			continue
		var view := LuxuryItemViews.build(int(record.kind))
		view.scale = Vector3.ONE * ITEM_SCALE
		_markers[index].add_child(view)
		view.position = Vector3(0.0, 0.04, -0.02)
		view.rotation.y = 0.35 if index % 2 == 0 else -0.35
		shown.view = view
		var known := int(record.get("state", 0)) >= 2
		tag.modulate = Color(1.0, 0.96, 0.86) if not known \
			else (Color(1.0, 0.86, 0.42) if bool(record.get("genuine", false)) else Color(0.8, 0.84, 0.9))


## 칸 `index`에 지금 보이는 물건 모형(없으면 null). 시험이 묻는다.
func view_at(index: int) -> Node3D:
	if index < 0 or index >= _shown.size():
		return null
	var view = _shown[index].view
	return view if is_instance_valid(view) else null


func tag_at(index: int) -> String:
	return str(_shown[index].tag.text) if index >= 0 and index < _shown.size() else ""


func _fit_tag(tag: Label3D, caption: String, long_name: bool) -> void:
	var lines := caption.split("\n")
	if long_name:
		var name_line := lines[0]
		var split_at := -1
		for pos in range(1, name_line.length() - 1):
			if name_line[pos] == " " and (split_at < 0 or \
					absi(2 * pos - name_line.length()) < absi(2 * split_at - name_line.length())):
				split_at = pos
		if split_at > 0:
			lines[0] = name_line.left(split_at)
			lines.insert(1, name_line.substr(split_at + 1))
	tag.text = "\n".join(lines)
	var font := ThemeDB.fallback_font
	var widest := 1.0
	for line in lines:
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size).x)
	tag.pixel_size = minf(LONG_TAG_PIXEL if long_name else TAG_PIXEL, 0.91 / (widest + 2 * tag.outline_size))
