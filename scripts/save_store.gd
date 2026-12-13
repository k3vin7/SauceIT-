class_name SauceSaveStore
extends RefCounted

const DEFAULT_PATH := "user://sauce_it.cfg"
var path := DEFAULT_PATH
var tutorial_completed := false
## 팀 진행: 통장, 진열장, 완료 횟수, 해금한 파츠, 도전과제 등(`OfficeEconomy`의 사전 하나).
## 방을 연 사람(방장)의 것이 그 방의 것이다.
var team: Dictionary = OfficeEconomy.empty_state()
## 이 화면에서 통장을 마지막으로 열었을 때 본 줄 번호. 그 뒤에 생긴 줄을 인쇄하듯 찍는다.
## 팀 것이 아니라 이 컴퓨터의 것이다.
var bank_seen := 0
## 팀 통장 잔액(`team.money`). 예전 이름을 쓰는 곳을 위한 것.
var money: int:
	get:
		return int(team.money)
## 해금한 파츠(비트마다 하나, `TomatinaSauceParts.UNLOCK_PRICES`).
var parts: int:
	get:
		return int(team.parts)
	set(value):
		team.parts = value | 1
var clears: Dictionary:
	get:
		return team.clears
var master_volume := 0.8
var bgm_volume := 1.0
## A third of full: the effects were loud against the music at 1.0. Only the
## default -- a volume a player has already saved is kept.
const DEFAULT_SFX_VOLUME := 1.0 / 3.0
var sfx_volume := DEFAULT_SFX_VOLUME
var mouse_sensitivity := 0.09
var game_options := preload("res://scripts/game_options.gd").new()


func _init(custom_path := "") -> void:
	if not custom_path.is_empty():
		path = custom_path


func load_data() -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		game_options.load_config(config)
		return
	game_options.load_config(config)
	tutorial_completed = bool(config.get_value("progress", "tutorial_completed", false))
	bank_seen = maxi(int(config.get_value("progress", "bank_seen", 0)), 0)
	var saved = config.get_value("progress", "team", {}) if config.has_section_key("progress", "team") else null
	if saved is Dictionary:
		team = OfficeEconomy.normalized(saved)
	else:
		# 2026-12-06 전의 저장 파일: 돈은 코인 단위였다. 달러로 바꾸고 전리품·잭팟은 버린다.
		team = OfficeEconomy.empty_state()
		var saved_clears = config.get_value("progress", "clears", {})
		team.clears = (saved_clears as Dictionary).duplicate() if saved_clears is Dictionary else {}
		team.parts = int(config.get_value("progress", "parts", 1)) | 1
		var old_money := maxi(int(config.get_value("progress", "money", 0)), 0)
		if old_money > 0:
			OfficeEconomy.add_line(team, "예전 돈 달러 환산", old_money * OfficeEconomy.OLD_MONEY_RATE)
	master_volume = clampf(float(config.get_value("options", "master_volume", 0.8)), 0.0, 1.0)
	bgm_volume = clampf(float(config.get_value("options", "bgm_volume", 1.0)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value("options", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(config.get_value("options", "mouse_sensitivity", 0.09)), 0.02, 0.3)


func save_progress_complete() -> int:
	tutorial_completed = true
	return _write()


## 팀 진행의 복사본(`OfficeEconomy`의 사전). 고친 뒤 `set_team_state`로 돌려놓는다.
func team_state() -> Dictionary:
	return OfficeEconomy.normalized(team)


## 사무실에서 바뀐 팀 진행(방장의 `MayoNet.team`)을 받아 저장한다.
func set_team_state(state: Dictionary) -> int:
	team = OfficeEconomy.normalized(state)
	return _write()


## 축제 하나의 정산(`FestivalRewards.settle`)을 더해 저장한다. `OfficeEconomy.apply_run`이 돌려준
## 것(진열장에 넣은 수, 넘친 수)을 돌려준다.
func add_reward(stage_id: String, reward: Dictionary) -> Dictionary:
	var outcome := OfficeEconomy.apply_run(team, stage_id, reward)
	outcome["error"] = _write()
	return outcome


## 이 화면에서 통장을 어디까지 봤는가.
func set_bank_seen(line: int) -> int:
	bank_seen = maxi(line, 0)
	return _write()


func save_options(volume: float, sensitivity: float, music: float = -1.0, effects: float = -1.0) -> int:
	if music >= 0: bgm_volume = clampf(music, 0.0, 1.0)
	if effects >= 0: sfx_volume = clampf(effects, 0.0, 1.0)
	master_volume = clampf(volume, 0.0, 1.0)
	mouse_sensitivity = clampf(sensitivity, 0.02, 0.3)
	return _write()


func retry_save() -> int:
	return _write()


func _write() -> int:
	var config := ConfigFile.new()
	config.set_value("progress", "tutorial_completed", tutorial_completed)
	config.set_value("progress", "team", team)
	config.set_value("progress", "bank_seen", bank_seen)
	config.set_value("options", "master_volume", master_volume)
	config.set_value("options", "bgm_volume", bgm_volume)
	config.set_value("options", "sfx_volume", sfx_volume)
	config.set_value("options", "mouse_sensitivity", mouse_sensitivity)
	game_options.write_config(config)
	return config.save(path)
