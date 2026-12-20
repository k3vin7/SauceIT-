class_name OfficeTransmitter
extends Node3D

const L10n := preload("res://scripts/i18n/language.gd")

## 사무실 물질전송기의 연출(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 진열장에서 물건이 날아와 판에 앉고, 감정하는 동안 빛줄기 속에서 조각으로 흩어졌다 다시
## 모인다. 결과가 나오면 그 위에 진품/가품과 값이 뜬다. 팔면 빛줄기를 타고 위로 사라지고
## (박사에게 간다), 두면 진열장으로 날아간다. 무엇을 언제 보여 줄지는 방장의 감정 상태
## (`MayoNet.appraisal_*`)를 받아 `OfficeLobby`가 정한다. 이 노드는 판 위(`Transmitter/PadTop`)에 있다.

const FLY_SECONDS := 0.8
const LEAVE_SECONDS := 0.6
const BEAM_HEIGHT := 1.5
const ITEM_SCALE := 1.25
const BIT_COUNT := 16

var _item: Node3D
var _clock := 0.0
var _duration := 0.0
var _revealed := false
var _result_title := ""
var _result_price := ""
var _fly_from := Vector3.ZERO
var _leaving := 0.0
var _leave_to := Vector3.INF
var _beam: MeshInstance3D
var _beam_light: StandardMaterial3D
var _bits: Array[MeshInstance3D] = []
var _result: Label3D


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _revealed and is_instance_valid(_result):
		_result.text = L10n.t(_result_title) % _result_price


func _ready() -> void:
	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	var tube := CylinderMesh.new()
	tube.top_radius = 0.4
	tube.bottom_radius = 0.5
	tube.height = BEAM_HEIGHT
	_beam_light = _glow(Color(0.45, 0.95, 1.0, 0.18))
	_beam_light.cull_mode = BaseMaterial3D.CULL_DISABLED
	tube.material = _beam_light
	_beam.mesh = tube
	_beam.position.y = BEAM_HEIGHT * 0.5
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.hide()
	add_child(_beam)
	var bit_mesh := BoxMesh.new()
	bit_mesh.size = Vector3.ONE * 0.07
	bit_mesh.material = _glow(Color(0.6, 1.0, 1.0, 0.85))
	for index in BIT_COUNT:
		var bit := MeshInstance3D.new()
		bit.mesh = bit_mesh
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bit.hide()
		add_child(bit)
		_bits.push_back(bit)
	_result = Label3D.new()
	_result.name = "Result"
	_result.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_result.font_size = 44
	_result.pixel_size = 0.008
	_result.outline_size = 12
	_result.outline_modulate = Color(0.08, 0.06, 0.04)
	_result.position = Vector3(0.0, 1.35, 0.0)
	_result.hide()
	add_child(_result)


## 물건이 올라가 있다(날아오는 중, 감정 중, 결과, 떠나는 중 모두).
func busy() -> bool:
	return _item != null


func revealed() -> bool:
	return _item != null and _revealed


func result_text() -> String:
	return _result.text if _result.visible else ""


## `from`(진열장 칸)에서 날아와 판에 앉는다. `seconds`가 0이면 이미 감정한 것: 결과를 바로 보인다.
func begin(record: Dictionary, from: Vector3, seconds: float) -> void:
	clear_now()
	_item = LuxuryItemViews.build(int(record.get("kind", 0)))
	_item.scale = Vector3.ONE * ITEM_SCALE
	add_child(_item)
	_item.global_position = from if from != Vector3.INF else global_position
	_fly_from = _item.position
	_clock = 0.0
	_duration = maxf(seconds, 0.0)
	_revealed = false
	_leaving = 0.0
	if seconds <= 0.0:
		reveal(record)


## 감정 결과를 보인다.
func reveal(record: Dictionary) -> void:
	if _item == null:
		return
	_revealed = true
	var genuine := bool(record.get("genuine", false))
	_result_title = "진품!\n%s" if genuine else "가품\n%s"
	_result_price = LuxuryItems.money_text(int(record.get("value", 0)))
	_result.text = L10n.t(_result_title) % _result_price
	_result.modulate = Color(1.0, 0.85, 0.35) if genuine else Color(0.78, 0.84, 0.92)
	_result.show()


## 고른 뒤: 팔았으면 빛줄기를 타고 위로, 두었으면 `to`(진열장 칸)로 날아가 사라진다.
func finish(sold: bool, to: Vector3) -> void:
	if _item == null:
		return
	_leaving = LEAVE_SECONDS
	_leave_to = Vector3.INF if sold or to == Vector3.INF else to
	_fly_from = _item.position
	_result.hide()
	for bit in _bits:
		bit.hide()
	_beam.visible = sold


func clear_now() -> void:
	if is_instance_valid(_item):
		_item.queue_free()
	_item = null
	_revealed = false
	_leaving = 0.0
	if _beam != null:
		_beam.hide()
		_result.hide()
		for bit in _bits:
			bit.hide()


func _process(delta: float) -> void:
	if _item == null:
		return
	_clock += delta
	if _leaving > 0.0:
		_leaving = maxf(_leaving - delta, 0.0)
		var t := 1.0 - _leaving / LEAVE_SECONDS
		if _leave_to == Vector3.INF:
			_item.position = _fly_from + Vector3.UP * (t * BEAM_HEIGHT)
			_item.scale = Vector3.ONE * ITEM_SCALE * maxf(1.0 - t, 0.02)
			_beam_light.albedo_color.a = 0.35 * (1.0 - t)
		else:
			_item.position = _fly_from.lerp(to_local(_leave_to), t) + Vector3.UP * sin(t * PI) * 0.6
		if _leaving <= 0.0:
			clear_now()
		return
	var fly := clampf(_clock / FLY_SECONDS, 0.0, 1.0)
	_item.position = _fly_from.lerp(Vector3.ZERO, fly) + Vector3.UP * sin(fly * PI) * 0.7
	_item.rotate_y(delta * (2.4 if not _revealed else 0.8))
	if fly < 1.0 or _revealed:
		_item.scale = Vector3.ONE * ITEM_SCALE
		_item.visible = true
		_beam.hide()
		for bit in _bits:
			bit.hide()
		return
	# 흩어졌다 모인다: 앞 절반에 흩어지고 끝 무렵 다시 모인다.
	var progress := clampf((_clock - FLY_SECONDS) / maxf(_duration - FLY_SECONDS, 0.1), 0.0, 1.0)
	var apart := smoothstep(0.15, 0.5, progress) * (1.0 - smoothstep(0.75, 0.97, progress))
	_beam.show()
	_beam_light.albedo_color.a = 0.12 + 0.07 * sin(_clock * 31.0)
	_item.scale = Vector3.ONE * ITEM_SCALE * (1.0 - 0.85 * apart)
	_item.visible = apart < 0.95 or fmod(_clock, 0.12) < 0.06
	for index in _bits.size():
		var bit := _bits[index]
		bit.visible = apart > 0.05
		var phase := fposmod(_clock * 0.9 + float(index) / float(_bits.size()), 1.0)
		var angle := float(index) * 2.4
		var radius := 0.38 * (1.0 - phase)
		bit.position = Vector3(cos(angle) * radius, 0.15 + phase * BEAM_HEIGHT, sin(angle) * radius)
		bit.scale = Vector3.ONE * maxf((1.0 - phase) * apart, 0.01)


static func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	return material
