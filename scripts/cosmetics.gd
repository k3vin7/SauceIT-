class_name Cosmetics
extends RefCounted

## 캐릭터 꾸미기(모자, 2026-12-14부터 장갑·신발)와 소스통 꾸미기(2026-12-06,
## `reports/luxury_economy_plan_2026_12_06.md`).
##
## 정가로 산다. 랜덤 상자는 없다. 산 것은 팀 것이고(`OfficeEconomy`의 `owned`), 무엇을 쓸지는
## 캐릭터마다 정한다(`outfits`: 캐릭터 번호 -> {"hat": id, "bottle": id, "hands": id, "feet": id}).
## 한 방에서 한 캐릭터는 한 사람만 고르므로 그 캐릭터를 고른 사람이 정한다. 모자·장갑·신발은 락커에서,
## 소스통은 작업대에서 사고 바꾸며, 입은 모습은 샤워실 거울로 본다. 장갑과 신발의 모양은 `CosmeticShell`.
##
## 모자는 머리 꼭대기에 얹는 작은 모자다. 네 캐릭터 중 셋은 모델에 이미 모자(요리사 모자, 야구
## 모자, 종이 모자)를 쓰고 있어서 그 위에 얹는다. 자리는 모델에서 잰다: 머리 뼈에 붙은 정점(모델의
## 모자 포함)의 맨 위 가운데에, 그 머리 폭에 비례한 크기로 단다(`_measure_crown`).
## 소스통 꾸미기는 통의 색만 바꾼다. 통은 반투명 그대로라 안의 소스(남은 양)는 계속 보인다.

const SLOT_HAT := "hat"
const SLOT_BOTTLE := "bottle"
const SLOT_HANDS := "hands"
const SLOT_FEET := "feet"
const SLOTS: Array[String] = [SLOT_HAT, SLOT_BOTTLE, SLOT_HANDS, SLOT_FEET]

## 이름, 값(0은 팔지 않음: 도전과제 보상). 값 순서.
const HATS := {
	"hat_tomato": ["토마토 모자", 0],
	"hat_party": ["고깔모자", 1000],
	"hat_beret": ["베레모", 1500],
	"hat_fedora": ["중절모", 2000],
	"hat_cowboy": ["카우보이 모자", 3000],
	"hat_tophat": ["실크햇", 4000],
	"hat_crown": ["왕관", 5000],
}
## 장갑과 신발(2026-12-14): 이름, 값. 모양과 색은 `CosmeticShell`. 능력은 없고 모습만 바뀐다.
const GLOVES := {
	"gloves_rubber": ["고무장갑", 1000],
	"gloves_white": ["하얀 장갑", 1200],
	"gloves_oven": ["오븐 장갑", 1500],
	"gloves_leather": ["가죽 장갑", 2000],
	"gloves_boxing": ["권투 장갑", 2500],
	"gloves_boxing_gold": ["황금 권투 장갑", 5000],
}
const SHOES := {
	"shoes_rainboot": ["고무장화", 1000],
	"shoes_sneaker": ["운동화", 1500],
	"shoes_flipper": ["오리발", 2000],
	"shoes_bunny": ["토끼 슬리퍼", 3000],
	"shoes_gold": ["황금 구두", 4000],
}
## 이름, 값, 통 색, 뚜껑 색, 뚜껑 금속성, 뚜껑 거칠기, 빛(알파 0이면 없음).
const BOTTLES := {
	"bottle_mint": ["민트 병", 500, Color("c4f5e4"), Color("2fb487"), 0.0, 0.45, Color(0, 0, 0, 0)],
	"bottle_cherry": ["체리 병", 700, Color("ffc9d2"), Color("d8284a"), 0.0, 0.40, Color(0, 0, 0, 0)],
	"bottle_night": ["밤하늘 병", 1000, Color("a9b6ff"), Color("2a3477"), 0.2, 0.35, Color(0, 0, 0, 0)],
	"bottle_chrome": ["크롬 병", 1500, Color("e3e9f0"), Color("d5dde6"), 0.45, 0.18, Color(0, 0, 0, 0)],
	"bottle_glow": ["형광 병", 2000, Color("d9ff8f"), Color("6fe82a"), 0.0, 0.35, Color("9dff3a")],
	"bottle_gold": ["황금 병", 2500, Color("ffecb0"), Color("ffc93c"), 0.45, 0.28, Color(0, 0, 0, 0)],
}
## 통의 다섯 면(`Production_SauceTube_S1`, 네 캐릭터 모두 같은 순서): 겉 통, 안쪽 벽, 뚜껑,
## 뚜껑 밝은 곳, 노즐 안.
const TUBE_SURFACES := 2
const CAP_SURFACE := 2
const CAP_HIGHLIGHT_SURFACE := 3
const NOZZLE_SURFACE := 4

const HAT_MOUNT := "CosmeticHatMount"
const HEAD_BONE := "mixamorig_Head"
## 모자 크기의 기준: 머리(머리 뼈에 붙은 정점) 폭에 대한 비율. 모자 모양은 폭 1에 맞춰 만든다.
const HAT_SHARE := 1.0
## 모델 꼭대기 아래로 얼마나 파묻는가(머리 높이에 대한 비율).
const HAT_SINK := 0.03
## 모델마다 모자 크기를 조금 맞춘다. 요리사(1번)는 머리 뼈에 붙은 것이 요리사 모자뿐이라 잰 폭이
## 좁고, 4번은 머리가 몸만큼 크다(정적 캡처로 확인, 2026-12-06).
const HAT_SCALE_BY_MODEL := {
	"res://assets/players/Character_1/Character_1.glb": 1.35,
	"res://assets/players/Character_4/Character_4.glb": 0.9,
}
## 금속은 반사할 하늘이 없으면 검게 보여서 반만 금속으로 한다.
const PropMetal := preload("res://scripts/prop_metal.gd")
const GOLD := Color("ffc93c")

## 모델(장면 경로) -> [머리 뼈 공간의 모자 자리] 또는 [](잴 수 없음). 한 번만 잰다.
static var _crowns := {}
## 칠한 소스통 재질은 그 소스통의 부모 노드가 이 메타로 들고 있는다({소스통 id: [재질...]}).
## 소스통만 들고 있으면 모델이 지워질 때 재질이 먼저 풀려, 렌더링 서버가 이미 없는 재질을 찾는다
## ("Parameter "material" is null", 2026-12-06 헤드리스 검사). 부모는 자식보다 늦게 지워진다.
const PAINT_META := &"cosmetic_paint"


static func slot_of(id: String) -> String:
	for slot in SLOTS:
		if _table(slot).has(id):
			return slot
	return ""


static func name_of(id: String) -> String:
	var table := _table(slot_of(id))
	return str(table[id][0]) if table.has(id) else "기본"


## 정가. 0이면 팔지 않는다(도전과제 보상).
static func price_of(id: String) -> int:
	var table := _table(slot_of(id))
	return int(table[id][1]) if table.has(id) else 0


static func _table(slot: String) -> Dictionary:
	match slot:
		SLOT_HAT:
			return HATS
		SLOT_BOTTLE:
			return BOTTLES
		SLOT_HANDS:
			return GLOVES
		SLOT_FEET:
			return SHOES
	return {}


## 그 자리의 꾸미기 전부(값 순서, 보상 먼저).
static func ids(slot: String) -> Array[String]:
	var found: Array[String] = []
	var table := _table(slot)
	for id in table:
		found.push_back(id)
	found.sort_custom(func(a: String, b: String) -> bool: return price_of(a) < price_of(b))
	return found


## 팀 진행에서 캐릭터 `index`의 꾸미기(`outfits`).
static func outfit_of(state: Dictionary, index: int) -> Dictionary:
	var outfits = state.get("outfits", {})
	if outfits is Dictionary and (outfits as Dictionary).has(index):
		return outfits[index]
	return {}


## 저장 파일이나 네트워크에서 온 `outfits`를 다듬는다: 캐릭터 번호는 0~7, 쓴 것은 가진 것만.
static func clean_outfits(source, owned: PackedStringArray) -> Dictionary:
	var outfits := {}
	if not source is Dictionary:
		return outfits
	for key in source:
		var index := int(key)
		var outfit = source[key]
		if index < 0 or index > 7 or not outfit is Dictionary:
			continue
		var clean := {}
		for slot in SLOTS:
			var id := str((outfit as Dictionary).get(slot, ""))
			if slot_of(id) == slot and owned.has(id):
				clean[slot] = id
		if not clean.is_empty():
			outfits[index] = clean
	return outfits


# -- 입히기 ----------------------------------------------------------------------

## 캐릭터 모델(`visual`)에 꾸미기를 입힌다. 이미 입힌 것은 벗기고 다시 입힌다. 새 모자는 모델의
## 다른 부분과 같은 렌더 층에 그려진다(사무실 거울 층 등).
static func dress(visual: Node3D, outfit: Dictionary) -> void:
	if visual == null or not is_instance_valid(visual):
		return
	var skeleton := _skeleton(visual)
	if skeleton != null:
		var old := skeleton.get_node_or_null(HAT_MOUNT)
		if old != null:
			skeleton.remove_child(old)
			old.queue_free()
		var hat := str(outfit.get(SLOT_HAT, ""))
		var pony := skeleton.get_node_or_null("Ponytail") as Node3D
		if pony != null:
			pony.visible = not HATS.has(hat)
		if HATS.has(hat):
			_attach_hat(visual, skeleton, hat)
		CosmeticShell.dress(skeleton, str(outfit.get(SLOT_HANDS, "")), str(outfit.get(SLOT_FEET, "")))
	for found in visual.find_children("*SauceTube_Bottle*", "MeshInstance3D", true, false):
		paint_bottle(found as MeshInstance3D, str(outfit.get(SLOT_BOTTLE, "")))


## 입힌 모자(`HAT_MOUNT` 아래의 모델), 없으면 null.
static func worn_hat(visual: Node3D) -> Node3D:
	var skeleton := _skeleton(visual)
	if skeleton == null:
		return null
	var mount := skeleton.get_node_or_null(HAT_MOUNT)
	if mount == null or mount.get_child_count() == 0:
		return null
	return mount.get_child(0) as Node3D


## 소스통 통의 색을 꾸미기대로 칠한다. `skin`이 ""면 원래 색. `darken`은 1인칭 소스통처럼 화면
## 가까이에서 너무 밝게 보이는 것을 누르는 정도(`MayoPrototype._build_weapon`).
static func paint_bottle(mesh: MeshInstance3D, skin: String, darken := 0.0) -> void:
	if mesh == null or mesh.mesh == null:
		return
	var entry: Array = BOTTLES.get(skin, [])
	var painted: Array = []
	for surface in mesh.mesh.get_surface_count():
		var source := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if source == null:
			continue
		if entry.is_empty() and darken <= 0.0:
			if mesh.get_surface_override_material(surface) != null:
				mesh.set_surface_override_material(surface, null)
			continue
		var material := _painted_material(source, surface, entry, darken)
		mesh.set_surface_override_material(surface, material)
		painted.push_back(material)
	# 새 재질로 바꾼 뒤에 옛 재질을 놓는다: 그때는 아무것도 옛 재질을 쓰지 않는다.
	var keeper := mesh.get_parent()
	if keeper != null:
		var held: Dictionary = keeper.get_meta(PAINT_META, {})
		if painted.is_empty():
			held.erase(mesh.get_instance_id())
		else:
			held[mesh.get_instance_id()] = painted
		if held.is_empty():
			keeper.remove_meta(PAINT_META)
		else:
			keeper.set_meta(PAINT_META, held)


static func _painted_material(source: StandardMaterial3D, surface: int, entry: Array, darken: float) -> Material:
	var material := source.duplicate() as StandardMaterial3D
	if not entry.is_empty():
		var tube: Color = entry[2]
		var cap: Color = entry[3]
		var glow: Color = entry[6]
		if surface < TUBE_SURFACES:
			material.albedo_color = Color(tube, source.albedo_color.a)
		elif surface == CAP_SURFACE:
			material.albedo_color = cap
		elif surface == CAP_HIGHLIGHT_SURFACE:
			material.albedo_color = cap.lightened(0.25)
		elif surface == NOZZLE_SURFACE:
			material.albedo_color = cap.darkened(0.35)
		if surface >= CAP_SURFACE:
			material.metallic = float(entry[4])
			material.roughness = float(entry[5])
		if glow.a > 0.0 and surface != NOZZLE_SURFACE:
			material.emission_enabled = true
			material.emission = glow
			material.emission_energy_multiplier = 0.5 if surface < TUBE_SURFACES else 0.9
	if darken > 0.0:
		material.albedo_color = Color(material.albedo_color.darkened(darken), material.albedo_color.a)
		material.emission_energy_multiplier *= 0.30
	# Chrome and gold caps share the prop finish. Preserve the translucent
	# tube, unpainted model, fluorescent and non-metallic cap materials.
	if not entry.is_empty() and surface >= CAP_SURFACE and material.metallic >= 0.4:
		return PropMetal.from_surface(material)
	return material


static func _skeleton(visual: Node3D) -> Skeleton3D:
	if visual == null:
		return null
	var found := visual.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


static func _attach_hat(visual: Node3D, skeleton: Skeleton3D, hat: String) -> void:
	var head := skeleton.find_bone(HEAD_BONE)
	if head < 0:
		return
	var key := visual.scene_file_path if not visual.scene_file_path.is_empty() else str(visual.name)
	if not _crowns.has(key):
		var crown := skeleton.find_bone("Crown")
		if crown >= 0:
			var frame := skeleton.get_bone_global_rest(crown)
			frame.origin.y -= .04
			var index := int(visual.get("variant"))
			frame.basis = Basis.from_scale(Vector3.ONE * float([1.22,.78,1.0,1.46][index]))
			_crowns[key] = [skeleton.get_bone_global_rest(head).affine_inverse() * frame]
		else:
			_crowns[key] = _measure_crown(visual, skeleton, head)
	var measured: Array = _crowns[key]
	if measured.is_empty():
		return
	var mount := BoneAttachment3D.new()
	mount.name = HAT_MOUNT
	mount.bone_name = HEAD_BONE
	skeleton.add_child(mount)
	var model := build_hat(hat)
	model.transform = measured[0]
	mount.add_child(model)
	# 모델의 나머지와 같은 층·그림자로(사무실의 내 몸은 거울에만 비친다).
	var like: GeometryInstance3D = null
	for found in visual.find_children("*", "GeometryInstance3D", true, false):
		if not mount.is_ancestor_of(found):
			like = found as GeometryInstance3D
			break
	for part in model.find_children("*", "GeometryInstance3D", true, false):
		var geometry := part as GeometryInstance3D
		if like != null:
			geometry.layers = like.layers
			geometry.cast_shadow = like.cast_shadow


## 머리 꼭대기를 잰다: 머리 뼈(와 그 아래 뼈)에 주로 붙은 정점을 쉬는 자세의 모델 공간으로 옮겨,
## 맨 위 가운데와 머리 폭을 찾는다. 돌려주는 것은 머리 뼈 공간의 모자 자리(크기 포함)다.
## 정점을 읽을 수 없으면 뼈만으로 어림한다(`mixamorig_HeadTop_End`, 목).
static func _measure_crown(visual: Node3D, skeleton: Skeleton3D, head: int) -> Array:
	var head_bones := {head: true}
	var queue: Array[int] = [head]
	while not queue.is_empty():
		for child in skeleton.get_bone_children(queue.pop_back()):
			head_bones[child] = true
			queue.push_back(child)
	var to_model := skeleton.transform
	var above := skeleton.get_parent()
	while above != null and above != visual:
		to_model = (above as Node3D).transform * to_model
		above = above.get_parent()
	var cloud := PackedVector3Array()
	for found in visual.find_children("*", "MeshInstance3D", true, false):
		var part := found as MeshInstance3D
		if part.skin == null or part.mesh == null or String(part.name).contains("Sauce"):
			continue
		var bind_bone := PackedInt32Array()
		for bind in part.skin.get_bind_count():
			var bone := part.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skeleton.find_bone(part.skin.get_bind_name(bind))
			bind_bone.push_back(bone)
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null or vertices.is_empty():
				continue
			var per: int = bones.size() / vertices.size()
			for vertex in vertices.size():
				var share := 0.0
				var strongest := -1
				var strongest_weight := 0.0
				for slot in per:
					var bind: int = bones[vertex * per + slot]
					var weight: float = weights[vertex * per + slot]
					if bind < 0 or bind >= bind_bone.size() or weight <= 0.0:
						continue
					if head_bones.has(bind_bone[bind]):
						share += weight
						if weight > strongest_weight:
							strongest_weight = weight
							strongest = bind
				if share < 0.6 or strongest < 0:
					continue
				cloud.push_back(to_model * (skeleton.get_bone_global_rest(bind_bone[strongest])
					* (part.skin.get_bind_pose(strongest) * vertices[vertex])))
	var head_rest := to_model * skeleton.get_bone_global_rest(head)
	var crown := Transform3D()
	if cloud.size() >= 8:
		var low := cloud[0]
		var high := cloud[0]
		for point in cloud:
			low = low.min(point)
			high = high.max(point)
		var tall := high.y - low.y
		var centre := Vector3.ZERO
		var counted := 0
		for point in cloud:
			if point.y >= high.y - tall * 0.05:
				centre += point
				counted += 1
		centre /= maxf(counted, 1)
		var width := maxf(high.x - low.x, high.z - low.z)
		var share := HAT_SHARE * float(HAT_SCALE_BY_MODEL.get(visual.scene_file_path, 1.0))
		crown = Transform3D(Basis.from_scale(Vector3.ONE * width * share),
			Vector3(centre.x, high.y - tall * HAT_SINK, centre.z))
	else:
		var top := skeleton.find_bone("mixamorig_HeadTop_End")
		var neck := skeleton.find_bone("mixamorig_Neck")
		var head_at := head_rest.origin
		var top_at := (to_model * skeleton.get_bone_global_rest(top)).origin if top >= 0 else head_at
		var neck_at := (to_model * skeleton.get_bone_global_rest(neck)).origin if neck >= 0 else head_at
		if top_at.y <= head_at.y + 0.001:
			top_at = head_at + Vector3.UP * maxf(head_at.y - neck_at.y, 0.001)
		var size := maxf(top_at.y - neck_at.y, 0.001) * 0.45
		crown = Transform3D(Basis.from_scale(Vector3.ONE * size), top_at)
	return [head_rest.affine_inverse() * crown]


# -- 모자 모양 -------------------------------------------------------------------
# 모두 폭 1(머리 폭)에 맞춘 작은 모자. 원점은 머리에 닿는 자리, +Y 위, +Z 캐릭터의 앞.

static func build_hat(id: String) -> Node3D:
	var hat := Node3D.new()
	hat.name = id
	match id:
		"hat_tomato":
			_part(hat, _sphere(0.2, 0.3), Vector3(0, 0.13, 0), _material(Color("e2352c"), 0.0, 0.35))
			for leaf in 5:
				var turn := Basis(Vector3.UP, TAU * leaf / 5.0) * Basis(Vector3.RIGHT, -0.35)
				var blade := _part(hat, _box(Vector3(0.05, 0.015, 0.16)), Vector3.ZERO, _material(Color("3f9a3a")))
				blade.transform = Transform3D(turn, Vector3(0, 0.27, 0) + turn * Vector3(0, 0, 0.07))
			_part(hat, _cylinder(0.02, 0.02, 0.08), Vector3(0, 0.31, 0), _material(Color("2f7a2c")))
		"hat_party":
			var tilt := Node3D.new()
			tilt.rotation = Vector3(0.0, 0.0, -0.2)
			hat.add_child(tilt)
			_part(tilt, _cylinder(0.0, 0.17, 0.45), Vector3(0, 0.225, 0), _material(Color("ff5fa2")))
			_part(tilt, _cylinder(0.172, 0.172, 0.04), Vector3(0, 0.05, 0), _material(Color("ffe066")))
			_part(tilt, _cylinder(0.11, 0.115, 0.035), Vector3(0, 0.19, 0), _material(Color("6fd3ff")))
			_part(tilt, _sphere(0.055, 0.11), Vector3(0, 0.46, 0), _material(Color("ffe066")))
		"hat_beret":
			var tilt := Node3D.new()
			tilt.rotation = Vector3(0.05, 0.0, 0.25)
			hat.add_child(tilt)
			_part(tilt, _sphere(0.25, 0.13), Vector3(0, 0.04, 0), _material(Color("2b2d42"), 0.0, 0.8))
			_part(tilt, _cylinder(0.015, 0.015, 0.05), Vector3(0, 0.11, 0), _material(Color("2b2d42"), 0.0, 0.8))
		"hat_fedora":
			_part(hat, _cylinder(0.15, 0.17, 0.18), Vector3(0, 0.1, 0), _material(Color("5b4636"), 0.0, 0.75))
			_part(hat, _cylinder(0.3, 0.3, 0.02), Vector3(0, 0.01, 0), _material(Color("5b4636"), 0.0, 0.75))
			_part(hat, _cylinder(0.173, 0.173, 0.045), Vector3(0, 0.04, 0), _material(Color("7a1f1f")))
		"hat_cowboy":
			var leather := _material(Color("b07a45"), 0.0, 0.7)
			_part(hat, _cylinder(0.15, 0.18, 0.2), Vector3(0, 0.11, 0), leather)
			_part(hat, _cylinder(0.3, 0.3, 0.02), Vector3(0, 0.01, 0), leather)
			for side in [-1.0, 1.0]:
				var flap := _part(hat, _box(Vector3(0.14, 0.02, 0.5)), Vector3.ZERO, leather)
				flap.transform = Transform3D(Basis(Vector3.BACK, side * 0.6), Vector3(side * 0.34, 0.05, 0))
			_part(hat, _cylinder(0.183, 0.183, 0.04), Vector3(0, 0.04, 0), _material(Color("3b2a1a")))
		"hat_tophat":
			var silk := _material(Color("1d1d22"), 0.0, 0.3)
			_part(hat, _cylinder(0.15, 0.15, 0.34), Vector3(0, 0.18, 0), silk)
			_part(hat, _cylinder(0.25, 0.25, 0.02), Vector3(0, 0.01, 0), silk)
			_part(hat, _cylinder(0.153, 0.153, 0.05), Vector3(0, 0.05, 0), _material(Color("b3262e")))
		"hat_crown":
			var gold := PropMetal.solid(GOLD)
			var ring := _cylinder(0.2, 0.2, 0.12)
			ring.cap_top = false
			_part(hat, ring, Vector3(0, 0.06, 0), gold)
			for point in 5:
				var angle := TAU * point / 5.0
				_part(hat, _cylinder(0.0, 0.05, 0.13), Vector3(sin(angle) * 0.185, 0.185, cos(angle) * 0.185), gold)
			_part(hat, _sphere(0.032, 0.064), Vector3(0, 0.06, 0.202), _material(Color("d81e3c"), 0.0, 0.1))
			for side in [-1.0, 1.0]:
				_part(hat, _sphere(0.026, 0.052), Vector3(side * 0.202, 0.06, 0), _material(Color("2c6fe0"), 0.0, 0.1))
	return hat


static func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.set_meta("cosmetic", true)
	part.material_override = material
	parent.add_child(part)
	return part


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	return mesh


static func _sphere(radius: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 12
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _material(color: Color, metallic := 0.0, roughness := 0.6) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material
