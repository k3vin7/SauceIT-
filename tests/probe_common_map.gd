extends SceneTree

# 토마티나에서 공통 부품으로 옮긴 것(2026-12-14)을 확인한다(성능 측정 아님).
#   맵 데이터: 토마티나 맵이 아닌 맵(사무실 연습장의 `AuthoredMap`)에는 피난처와 쓰러진 사람이
#   없고, 사이렌과 소방차는 바닥에서 먼 곳에 있다. 토마티나 맵과 원래 코드 맵은 전과 같다.
#   사람 모델(`human_models.gd`), 몬스터 등장 연기(`SpawnPoof`), 경계 충돌 층(`StageBoundary`).

const HUMANS := preload("res://scripts/human_models.gd")
const CAST := preload("res://scripts/tomatina_human_cast.gd")
const STREET_PROFILE := preload("res://scripts/tomatina_street_profile.gd")
const MAP_SCENE := "res://maps/tomatina/tomatina_map.tscn"

var _failed := false


class FakeWorld:
	extends RefCounted
	var muted := true
	var _feel_rng := RandomNumberGenerator.new()
	var accents := 0

	func _play_contact_accent(_clip: AudioStream, _at: Vector3, _pitch: float, _gain: float) -> void:
		accents += 1


func _initialize() -> void:
	_check_office_map()
	_check_tomatina_map()
	_check_code_map()
	_check_humans()
	# The puffs are placed by global position: wait until the root is in the tree.
	await process_frame
	_check_poofs()
	_check(StageBoundary.GUARD_MASK == 1 << 31, "the boundary layer is not layer 32")
	TomatinaMap.use_authored(null)
	if _failed:
		quit(1)
		return
	print("COMMON_MAP_OK")
	quit(0)


func _check_office_map() -> void:
	var data := PracticeRange.map_data()
	_check(not (data is TomatinaAuthoredMap), "the office map is still a Tomatina map")
	TomatinaMap.use_authored(data)
	var bodies := TomatinaVillageArt.victim_placements()
	_check(bodies.is_empty(), "the office has %d bodies to search" % bodies.size())
	_check(TomatinaMap.safe_rooms().is_empty() and TomatinaMap.safe_room_names().is_empty(),
		"the office has a refuge")
	_check(TomatinaMap.siren_cell() == TomatinaMap.NO_SIREN_CELL, "the office generator is not parked away")
	_check(not TomatinaMap.street_profile_enabled() and not TomatinaMap.uses_festival_entrance()
		and not TomatinaMap.is_production_map(), "the office map turned on a Tomatina feature")
	var middle := PracticeRange.BUILDING.get_center()
	var centre := Vector3(middle.x, 0.0, middle.y)
	var siren := TomatinaMap.at_cell(TomatinaMap.siren_cell())
	var truck: Vector3 = TomatinaMap.fire_truck_box().position
	_check(siren.distance_to(centre) > 300.0 and Vector3(truck.x, 0.0, truck.z).distance_to(centre) > 300.0,
		"the generator or the fire truck is near the office floor")
	_check(is_zero_approx(TomatinaMap.ground_height(centre)), "the office floor is not flat")
	_check(TomatinaMap.floor_cells().size() > 0 and TomatinaMap.roster().size() == PracticeRange.TARGET_ROWS.size(),
		"the office map lost its floor or its targets")


func _check_tomatina_map() -> void:
	var data := TomatinaAuthoredMap.from_scene(load(MAP_SCENE))
	TomatinaMap.use_authored(data)
	_check(data.has_victims and not data.victims.is_empty()
		and TomatinaVillageArt.victim_placements().size() == data.victims.size(),
		"Tomatina lost its authored bodies")
	_check(not data.safe_rooms.is_empty() and TomatinaMap.safe_rooms() == data.safe_rooms
		and TomatinaMap.safe_room_names() == data.safe_room_names, "Tomatina lost its refuges")
	_check(TomatinaMap.siren_cell() == data.siren_cell and data.siren_cell != TomatinaMap.NO_SIREN_CELL,
		"Tomatina lost its siren")
	_check(not data.fire_truck.is_empty() and TomatinaMap.fire_truck_box() == data.fire_truck,
		"Tomatina lost its fire truck")
	_check(data.production_map and TomatinaMap.is_production_map() and TomatinaMap.uses_festival_entrance(),
		"Tomatina is no longer the production map")
	_check(data.street_profile_enabled and TomatinaMap.street_profile_enabled(), "Tomatina lost its street profile")
	for at: Vector3 in data.spawns:
		var expected := STREET_PROFILE.height_at(at, data.safe_rooms) + data.ground_delta(at)
		_check(is_equal_approx(TomatinaMap.ground_height(at), expected), "the street height moved at %s" % at)
	_check(data.relief_bounds().size() == STREET_PROFILE.relief_bounds().size() + data.ground_edits.size(),
		"the relief regions changed")


func _check_code_map() -> void:
	TomatinaMap.use_authored(null)
	_check(TomatinaMap.safe_rooms() == TomatinaMap.SAFE_ROOMS and TomatinaMap.siren_cell() == TomatinaMap.SIREN_CELL,
		"the code map lost its refuges or its siren")
	_check(not TomatinaVillageArt.victim_placements().is_empty(), "the code map lost its scattered bodies")
	_check(TomatinaMap.uses_festival_entrance() and TomatinaMap.street_profile_enabled()
		and not TomatinaMap.is_production_map(), "the code map changed its features")


func _check_humans() -> void:
	var guest := HUMANS.make("Woman", 2)
	_check(guest != null and guest.get_meta(&"human_role") == "Woman" and guest.get_meta(&"human_look") == 2,
		"the common maker did not label its person")
	var skeletons := guest.find_children("*", "Skeleton3D", true, false)
	_check(not skeletons.is_empty(), "the person has no skeleton")
	if not skeletons.is_empty():
		var skeleton := skeletons[0] as Skeleton3D
		var bone := skeleton.find_bone("Thigh.L")
		var before := skeleton.get_bone_pose_rotation(bone)
		HUMANS.bend(skeleton, bone, -79.0)
		_check(bone >= 0 and not skeleton.get_bone_pose_rotation(bone).is_equal_approx(before),
			"bend did not turn the thigh")
	guest.free()
	var ines := HUMANS.make("Ines")
	_check(ines.get_meta(&"human_role") == "Ines", "Ines is not made by the common maker")
	ines.free()
	for name: String in CAST.REFUGE_CAST:
		var role: String = CAST.REFUGE_CAST[name][0]
		_check(role in HUMANS.ROLES or role == "Ines", "%s plays an unknown role %s" % [name, role])
	for role: String in CAST.STREET_CAST + CAST.PLAZA_CAST + CAST.RESCUE_CAST:
		_check(role in HUMANS.ROLES, "the Tomatina crowd has an unknown role %s" % role)
	_check(HUMANS.is_child("Boy") and HUMANS.is_child("Girl") and not HUMANS.is_child("Cook"),
		"the child roles changed")


func _check_poofs() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var fake := FakeWorld.new()
	var poofs := SpawnPoof.new()
	poofs.world = fake
	holder.add_child(poofs)
	poofs.show_at(Vector3(1.0, 2.0, 3.0))
	var first := poofs.get_child(0) as CPUParticles3D if poofs.get_child_count() > 0 else null
	_check(first != null and first.emitting and first.global_position.is_equal_approx(Vector3(1.0, 2.0, 3.0)),
		"the puff did not pop where it was asked")
	_check(fake.accents == 0, "a muted world heard the pop")
	fake.muted = false
	for i in SpawnPoof.POOL + 3:
		poofs.show_at(Vector3.ZERO)
	_check(poofs.get_child_count() == SpawnPoof.POOL, "the puffs are not reused (%d)" % poofs.get_child_count())
	_check(fake.accents == SpawnPoof.POOL + 3, "the pop was not heard every time")
	var sample_parent := Node3D.new()
	holder.add_child(sample_parent)
	poofs.warm(sample_parent)
	_check(sample_parent.get_child_count() == 1 and poofs.get_child_count() == SpawnPoof.POOL,
		"warming did not leave one puff under the warm-up node")
	var spawner := TomatinaSpawner.new()
	spawner.world = fake
	holder.add_child(spawner)
	spawner.show_poof(Vector3.ZERO)
	spawner.warm_poofs(sample_parent)
	var inner := spawner.get_node_or_null("SpawnPoofs") as SpawnPoof
	_check(inner != null and inner.get_child_count() == SpawnPoof.POOL and sample_parent.get_child_count() == 2,
		"the Tomatina spawner does not use the common puff")
	holder.free()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
