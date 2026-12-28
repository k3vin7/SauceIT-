class_name CosmeticShell
extends RefCounted

## 장갑과 신발(2026-12-14, `reports/luxury_economy_plan_2026_12_06.md`의 "이어서 할 일").
##
## 손발 위에 덧씌우는 껍질이다. 캐릭터 메시에서 손(또는 발) 정점을 골라 법선 쪽으로 부풀린 새
## 메시를 만들고, 원래 메시와 같은 Skin으로 같은 뼈대에 묶는다. 그래서 손을 오므리거나 걸을 때도
## 껍질이 손발과 함께 움직인다. 모자처럼 따로 깎은 모형을 뼈에 붙이지 않는다.
## 오리발의 물갈퀴, 토끼 슬리퍼의 귀·눈·코처럼 덧붙이는 부품만 발 뼈에 붙인다(BoneAttachment3D).
##
## 네 캐릭터 모두 뼈에 회전이 없고 메시 공간이 뼈대 공간과 같다(2026-12-14 잼). 그래서 정점의
## 위아래(y)와 앞(+z)을 그대로 쓴다.

const GLOVES_NODE := "CosmeticGloves"
const SHOES_NODE := "CosmeticShoes"
const SHOE_PARTS := "CosmeticShoeParts"
## 손을 담은 메시와 발을 담은 메시(뼈대의 자식 이름). 둘 다 면 0이 살갗("Skin")이다.
const ARM_MESH := "ArmSkin"
const BODY_MESH := "Body"

## 손의 구역: 손(손가락 포함), 손목(커프), 아래팔. 정점을 가장 크게 움직이는 뼈 이름(좌우 접두사 뺀 것)으로 나눈다.
const HAND_BONES := ["Hand", "Mitten", "MittenTip", "Thumb", "ThumbPad"]
const CUFF_BONES := ["Carpal3", "Carpal4", "Carpal5", "Carpal6"]
const ARM_BONES := ["Carpal0", "Carpal1", "Carpal2"]
## 장화 목: 정강이 뼈 정점 가운데 이 높이 아래. 그 위는 바지 안이다.
const BOOT_TOP := 0.30
## 밑창: 발 맨 아래에서 이 높이까지.
const SOLE_HEIGHT := 0.035
## 앞코: 발 길이의 앞쪽 이만큼.
const TOE_SHARE := 0.32
## 같은 자리로 보는 거리: 이음매에서 갈라진 정점(색이나 법선이 다른 같은 자리)을 하나로 묶는다.
const SPOT := 0.0005
## 껍질의 열린 가장자리(손목, 발목)에서 살갗까지 내려오는 띠의 안쪽 끝이 살갗에서 뜨는 거리.
const SKIRT_LIFT := 0.002

## 장갑 모양. 구역마다 [색, 부풀림(m)]; 구역이 없으면 그 구역은 덮지 않는다.
## finish는 거칠기(셰이더의 `finish`), fabric은 천 무늬, metal은 금속 재질인 구역 목록.
const GLOVES := {
	"gloves_rubber": {"hand": [Color("ffd23f"), 0.010], "cuff": [Color("ffd23f"), 0.012],
		"arm": [Color("f4c21f"), 0.012], "finish": 0.22},
	"gloves_white": {"hand": [Color("f6f4ec"), 0.012], "cuff": [Color("ffffff"), 0.030],
		"finish": 0.7, "fabric": true},
	"gloves_oven": {"hand": [Color("d9473a"), 0.030], "cuff": [Color("f1e3c8"), 0.032],
		"finish": 0.8, "fabric": true},
	"gloves_leather": {"hand": [Color("6e4429"), 0.010], "cuff": [Color("3f2a1d"), 0.012],
		"finish": 0.35},
	"gloves_boxing": {"hand": [Color("d4252b"), 0.055], "cuff": [Color("f6f3ea"), 0.030],
		"finish": 0.18},
	"gloves_boxing_gold": {"hand": [Color("ffc93c"), 0.055], "cuff": [Color("2b2b2e"), 0.030],
		"finish": 0.22, "metal": ["hand"]},
}
## 신발 모양. 구역: 밑창(sole), 윗부분(upper), 앞코(toe), 장화 목(shaft).
const SHOES := {
	"shoes_rainboot": {"sole": [Color("2d2a28"), 0.015], "upper": [Color("ffd23f"), 0.015],
		"toe": [Color("ffd23f"), 0.015], "shaft": [Color("ffd23f"), 0.015], "finish": 0.2},
	"shoes_sneaker": {"sole": [Color("f6f4ec"), 0.016], "upper": [Color("3b7dd8"), 0.014],
		"toe": [Color("f6f4ec"), 0.015], "finish": 0.6, "fabric": true},
	"shoes_flipper": {"sole": [Color("1f7a3a"), 0.012], "upper": [Color("2fa84f"), 0.012],
		"toe": [Color("2fa84f"), 0.012], "finish": 0.3, "parts": "flipper"},
	"shoes_bunny": {"sole": [Color("e8c9d4"), 0.030], "upper": [Color("ffe4ee"), 0.032],
		"toe": [Color("ffe4ee"), 0.032], "finish": 0.9, "fabric": true, "parts": "bunny"},
	"shoes_gold": {"sole": [Color("5a3a1a"), 0.012], "upper": [Color("ffc93c"), 0.012],
		"toe": [Color("ffc93c"), 0.012], "finish": 0.22, "metal": ["upper", "toe"]},
}

## (메시, 꾸미기 id) -> 껍질 ArrayMesh. 캐릭터마다 메시가 하나라 한 번만 만든다.
static var _shells := {}
## (색, 거칠기, 천, 금속) -> 재질.
static var _materials := {}


## 캐릭터 모델에 장갑과 신발을 입힌다. id가 ""이면 벗긴다(맨손, 맨발).
static func dress(skeleton: Skeleton3D, gloves: String, shoes: String) -> void:
	if skeleton == null:
		return
	for node_name in [GLOVES_NODE, SHOES_NODE, SHOE_PARTS]:
		var old := skeleton.get_node_or_null(NodePath(node_name))
		if old != null:
			skeleton.remove_child(old)
			old.queue_free()
	if GLOVES.has(gloves):
		_add_shell(skeleton, skeleton.get_node_or_null(ARM_MESH) as MeshInstance3D, gloves, GLOVES_NODE)
	if SHOES.has(shoes):
		var body := skeleton.get_node_or_null(BODY_MESH) as MeshInstance3D
		_add_shell(skeleton, body, shoes, SHOES_NODE)
		var parts := str(SHOES[shoes].get("parts", ""))
		if body != null and parts != "":
			_add_shoe_parts(skeleton, body, shoes, parts)


## 입힌 장갑 껍질, 없으면 null(1인칭 팔이 같은 것을 단다).
static func worn_gloves(skeleton: Skeleton3D) -> MeshInstance3D:
	if skeleton == null:
		return null
	return skeleton.get_node_or_null(GLOVES_NODE) as MeshInstance3D


static func _add_shell(skeleton: Skeleton3D, source: MeshInstance3D, id: String, node_name: String) -> void:
	if source == null or source.mesh == null or source.skin == null:
		return
	var mesh := shell_mesh(skeleton, source, id)
	if mesh == null:
		return
	var shell := MeshInstance3D.new()
	shell.name = node_name
	shell.mesh = mesh
	shell.skin = source.skin
	shell.transform = source.transform
	shell.layers = source.layers
	shell.cast_shadow = source.cast_shadow
	# 몸 얼룩 덧칠(`BodyContamination`)은 꾸미기를 건너뛴다(모자와 같다).
	shell.set_meta("cosmetic", true)
	skeleton.add_child(shell)
	shell.skeleton = shell.get_path_to(skeleton)


## 껍질 메시. 구역마다 면 하나이고, 면마다 그 구역의 색 재질을 단다. 면에는 그 구역이 쓰는 정점만
## 담는다(몸 메시 전체를 구역마다 되풀이하지 않는다).
static func shell_mesh(skeleton: Skeleton3D, source: MeshInstance3D, id: String) -> ArrayMesh:
	var key := "%d:%s" % [source.mesh.get_instance_id(), id]
	if _shells.has(key):
		return _shells[key]
	var style: Dictionary = GLOVES.get(id, SHOES.get(id, {}))
	var feet := SHOES.has(id)
	var arrays := source.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices = arrays[Mesh.ARRAY_INDEX]
	if vertices.is_empty() or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null \
			or arrays[Mesh.ARRAY_NORMAL] == null:
		return null
	if indices == null:
		indices = PackedInt32Array(range(vertices.size()))
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / vertices.size()
	var color := PackedColorArray()
	if arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() == vertices.size():
		color = arrays[Mesh.ARRAY_COLOR]
	else:
		color.resize(vertices.size())
		color.fill(Color.WHITE)
	var zones := _zones(skeleton, source, arrays, feet)
	for vertex in zones.size():
		if zones[vertex] != "" and not style.has(zones[vertex]):
			zones[vertex] = ""
	# 같은 자리의 정점은 하나로 본다(`SPOT`).
	var spot_of := {}
	var spots := PackedInt32Array()
	spots.resize(vertices.size())
	for vertex in vertices.size():
		var spot := Vector3i((vertices[vertex] / SPOT).round())
		if not spot_of.has(spot):
			spot_of[spot] = spot_of.size()
		spots[vertex] = spot_of[spot]
	# 같은 자리의 정점은 같은 방향(법선의 평균)으로, 같은 만큼(그 자리 구역 가운데 가장 큰 값)
	# 부풀린다: 구역 경계와 이음매에 틈이 나지 않게.
	var lift := PackedVector3Array()
	lift.resize(spot_of.size())
	var reach := PackedFloat32Array()
	reach.resize(spot_of.size())
	for vertex in vertices.size():
		if zones[vertex] != "":
			var spot := spots[vertex]
			lift[spot] = lift[spot] + normals[vertex]
			reach[spot] = maxf(reach[spot], float(style[zones[vertex]][1]))
	for spot in lift.size():
		lift[spot] = lift[spot].normalized()
	# 정점 목록: 원래 정점(부풀린 자리) 뒤에 띠의 정점을 잇는다.
	var position := vertices.duplicate()
	var normal := normals.duplicate()
	for vertex in vertices.size():
		if zones[vertex] == "":
			continue
		var push: Vector3 = lift[spots[vertex]] * reach[spots[vertex]]
		if feet:
			# 발은 아래로 부풀리지 않는다: 부풀리면 바닥에 묻힌다.
			push.y = maxf(push.y, 0.0)
		position[vertex] = vertices[vertex] + push
	# 세 정점이 모두 고른 구역에 든 삼각형만 쓴다. 삼각형의 구역은 많은 쪽(같으면 첫 정점).
	# 모서리마다 몇 삼각형이 쓰는지 센다: 하나만 쓰는 모서리가 껍질의 열린 가장자리다.
	var by_zone := {}
	var edge_uses := {}
	var edge_first := {}
	for corner in range(0, indices.size() - 2, 3):
		var a: int = indices[corner]
		var b: int = indices[corner + 1]
		var c: int = indices[corner + 2]
		if zones[a] == "" or zones[b] == "" or zones[c] == "":
			continue
		var zone: String = zones[a]
		if zones[b] == zones[c] and zones[b] != zone:
			zone = zones[b]
		if not by_zone.has(zone):
			by_zone[zone] = []
		(by_zone[zone] as Array).append_array([a, b, c])
		for pair in [[a, b, c], [b, c, a], [c, a, b]]:
			var edge := _edge(spots[pair[0]], spots[pair[1]])
			edge_uses[edge] = int(edge_uses.get(edge, 0)) + 1
			if not edge_first.has(edge):
				edge_first[edge] = [pair[0], pair[1], pair[2], zone]
	if by_zone.is_empty():
		return null
	# 열린 가장자리마다 껍질에서 살갗까지 띠(사각형 하나)를 단다. 부풀린 만큼 벌어진 틈이 보이지 않게.
	# 삼각형 (a, b, c)의 모서리 a→b에 붙는 띠는 b→a로 돌아 껍질과 같은 쪽이 앞면이다(구멍 쪽을 본다).
	for edge in edge_uses:
		if int(edge_uses[edge]) != 1:
			continue
		var first: Array = edge_first[edge]
		var a: int = first[0]
		var b: int = first[1]
		var c: int = first[2]
		var along := position[b] - position[a]
		if along.length() < SPOT:
			continue
		var out := along.cross(lift[spots[a]] + lift[spots[b]]).normalized()
		if out.dot((position[a] + position[b]) * 0.5 - position[c]) < 0.0:
			out = -out
		var base := position.size()
		for corner: int in [a, b, a, b]:
			var rim := position.size() < base + 2
			position.push_back(position[corner] if rim else vertices[corner] + lift[spots[corner]] * SKIRT_LIFT)
			normal.push_back(out)
			color.push_back(color[corner])
			for slot in per:
				bones.push_back(bones[corner * per + slot])
				weights.push_back(weights[corner * per + slot])
		# base: 껍질 쪽 a, b / base + 2: 살갗 쪽 a, b.
		(by_zone[first[3]] as Array).append_array([base + 1, base, base + 2, base + 1, base + 2, base + 3])
	var mesh := ArrayMesh.new()
	var order: Array = by_zone.keys()
	order.sort()
	for zone: String in order:
		var remap := {}
		var surface_position := PackedVector3Array()
		var surface_normal := PackedVector3Array()
		var surface_color := PackedColorArray()
		var surface_bones := PackedInt32Array()
		var surface_weights := PackedFloat32Array()
		var surface_index := PackedInt32Array()
		for old: int in by_zone[zone]:
			if not remap.has(old):
				remap[old] = surface_position.size()
				surface_position.push_back(position[old])
				surface_normal.push_back(normal[old])
				# 셰이더가 정점 색 R을 접촉 그늘로 쓴다: 원래 메시의 색을 그대로 옮긴다.
				surface_color.push_back(color[old])
				for slot in per:
					surface_bones.push_back(bones[old * per + slot])
					surface_weights.push_back(weights[old * per + slot])
			surface_index.push_back(remap[old])
		var surface := []
		surface.resize(Mesh.ARRAY_MAX)
		surface[Mesh.ARRAY_VERTEX] = surface_position
		surface[Mesh.ARRAY_NORMAL] = surface_normal
		surface[Mesh.ARRAY_COLOR] = surface_color
		surface[Mesh.ARRAY_BONES] = surface_bones
		surface[Mesh.ARRAY_WEIGHTS] = surface_weights
		surface[Mesh.ARRAY_INDEX] = surface_index
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface, [], {}, flags)
		mesh.surface_set_name(mesh.get_surface_count() - 1, zone)
		mesh.surface_set_material(mesh.get_surface_count() - 1,
			material(style[zone][0], float(style.get("finish", 0.5)), bool(style.get("fabric", false)),
				zone in style.get("metal", [])))
	_shells[key] = mesh
	return mesh


## 두 자리를 잇는 모서리의 열쇠(순서 없음).
static func _edge(p: int, q: int) -> int:
	return mini(p, q) * 1000003 + maxi(p, q)


## 정점마다 구역 이름("" = 덮지 않음). 손: hand/cuff/arm. 발: sole/upper/toe/shaft.
static func _zones(skeleton: Skeleton3D, source: MeshInstance3D, arrays: Array, feet: bool) -> PackedStringArray:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = (bones as PackedInt32Array).size() / vertices.size()
	var bind_names := PackedStringArray()
	for bind in source.skin.get_bind_count():
		var bone := source.skin.get_bind_bone(bind)
		var bone_name := String(source.skin.get_bind_name(bind))
		if bone >= 0 and bone < skeleton.get_bone_count():
			bone_name = skeleton.get_bone_name(bone)
		bind_names.push_back(bone_name.replace("mixamorig_", "").trim_prefix("Left").trim_prefix("Right"))
	var zones := PackedStringArray()
	zones.resize(vertices.size())
	# 발: 좌우 발마다 맨 아래와 앞뒤 길이를 잰 뒤 나눈다.
	var foot_low := {}
	var foot_back := {}
	var foot_front := {}
	for vertex in vertices.size():
		var strongest := -1
		var strongest_weight := 0.0
		for slot in per:
			var weight: float = weights[vertex * per + slot]
			if weight > strongest_weight:
				strongest_weight = weight
				strongest = bones[vertex * per + slot]
		var bone_name := bind_names[strongest] if strongest >= 0 and strongest < bind_names.size() else ""
		var point := vertices[vertex]
		var zone := ""
		if feet:
			if bone_name == "Foot":
				zone = "upper"
				var side := 1 if point.x > 0.0 else -1
				foot_low[side] = minf(float(foot_low.get(side, INF)), point.y)
				foot_back[side] = minf(float(foot_back.get(side, INF)), point.z)
				foot_front[side] = maxf(float(foot_front.get(side, -INF)), point.z)
			elif bone_name == "Leg" and point.y < BOOT_TOP:
				zone = "shaft"
		elif bone_name in HAND_BONES:
			zone = "hand"
		elif bone_name in CUFF_BONES:
			zone = "cuff"
		elif bone_name in ARM_BONES:
			zone = "arm"
		zones[vertex] = zone
	if feet:
		for vertex in vertices.size():
			if zones[vertex] != "upper":
				continue
			var point := vertices[vertex]
			var side := 1 if point.x > 0.0 else -1
			var back: float = foot_back[side]
			var length: float = float(foot_front[side]) - back
			if point.y < float(foot_low[side]) + SOLE_HEIGHT:
				zones[vertex] = "sole"
			elif point.z > back + length * (1.0 - TOE_SHARE):
				zones[vertex] = "toe"
	return zones


## 캐릭터 몸과 같은 툰 셰이더(`squad.gdshader`) 재질.
static func material(color: Color, finish: float, fabric := false, metal := false) -> ShaderMaterial:
	var key := "%s:%.2f:%s:%s" % [color.to_html(), finish, fabric, metal]
	if _materials.has(key):
		return _materials[key]
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/players/SquadRig/squad.gdshader")
	paint.set_shader_parameter("pigment", color)
	paint.set_shader_parameter("finish", finish)
	paint.set_shader_parameter("skin", false)
	paint.set_shader_parameter("metal", metal)
	paint.set_shader_parameter("fabric", fabric)
	_materials[key] = paint
	return paint


# -- 덧붙이는 부품 -------------------------------------------------------------

## 발마다 발 뼈에 부품을 단다. 자리는 그 발의 정점(쉬는 자세)에서 잰다: 눈과 귀는 그 자리의 신발
## 겉면 위에 얹는다(발 범위의 상자로 어림하면 앞코 위 허공에 뜬다).
static func _add_shoe_parts(skeleton: Skeleton3D, body: MeshInstance3D, id: String, kind: String) -> void:
	var holder := Node3D.new()
	holder.name = SHOE_PARTS
	holder.set_meta("cosmetic", true)
	skeleton.add_child(holder)
	var arrays := body.mesh.surface_get_arrays(0)
	var zones := _zones(skeleton, body, arrays, true)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var style: Dictionary = SHOES[id]
	var thick := float(style["upper"][1])
	for side: int in [1, -1]:
		var points := PackedVector3Array()
		for vertex in vertices.size():
			if zones[vertex] in ["sole", "upper", "toe"] and signf(vertices[vertex].x) == side:
				points.push_back(vertices[vertex])
		if points.is_empty():
			continue
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		var bone := skeleton.find_bone("mixamorig_%sFoot" % ("Left" if side > 0 else "Right"))
		if bone < 0:
			continue
		var mount := BoneAttachment3D.new()
		mount.name = "Foot%d" % side
		mount.bone_name = skeleton.get_bone_name(bone)
		holder.add_child(mount)
		# 부품은 뼈 공간에 둔다: 뼈에 회전이 없으니 쉬는 자세의 위치만 빼면 된다.
		var into := skeleton.get_bone_global_rest(bone).affine_inverse()
		var centre := bounds.get_center()
		# 앞코 끝: 맨 앞 3 cm 안 정점들의 가운데.
		var front := _front_point(points, bounds.end.z)
		match kind:
			"flipper":
				var fin := _box_part(mount, Vector3(bounds.size.x * 1.15, 0.02, bounds.size.z * 0.75),
					material(Color(style["upper"][0]).darkened(0.1), 0.3))
				fin.position = into * Vector3(centre.x, bounds.position.y + 0.012, bounds.end.z + bounds.size.z * 0.3)
			"bunny":
				var pink: Color = style["upper"][0]
				for ear: int in [-1, 1]:
					var x := centre.x + ear * bounds.size.x * 0.2
					var z := centre.z + bounds.size.z * 0.05
					var base := _top_at(points, x, z, 0.07, bounds.end.y) + thick
					var tilt := Basis(Vector3.FORWARD, ear * 0.22) * Basis(Vector3.RIGHT, -0.25)
					var ear_at := Transform3D(tilt, into * Vector3(x, base + 0.08, z))
					_ellipsoid_part(mount, ear_at, Vector3(0.07, 0.20, 0.035), material(pink, 0.9, true))
					_ellipsoid_part(mount, ear_at.translated_local(Vector3(0.0, 0.0, 0.016)),
						Vector3(0.04, 0.15, 0.02), material(Color("ff9fbf"), 0.9))
				# 눈은 앞코 윗면에 눕혀 붙인다(납작한 면이 위·앞을 본다).
				var face := Basis(Vector3.RIGHT, -0.8)
				for eye: int in [-1, 1]:
					var x := front.x + eye * bounds.size.x * 0.17
					var z := front.z - 0.10
					var y := _top_at(points, x, z, 0.05, front.y) + thick * 0.7
					_ellipsoid_part(mount, Transform3D(face, into * Vector3(x, y, z)),
						Vector3(0.035, 0.045, 0.02), material(Color("2a2024"), 0.25))
				_ellipsoid_part(mount, Transform3D(Basis.IDENTITY, into * Vector3(front.x, front.y, front.z + thick * 0.6)),
					Vector3(0.04, 0.03, 0.03), material(Color("ff6f9a"), 0.4))
	for part in holder.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).layers = body.layers
		(part as GeometryInstance3D).cast_shadow = body.cast_shadow


## 점들 가운데 (x, z)에서 `radius` 안에 든 것의 가장 높은 곳. 없으면 `fallback`.
static func _top_at(points: PackedVector3Array, x: float, z: float, radius: float, fallback: float) -> float:
	var top := -INF
	for point in points:
		if Vector2(point.x - x, point.z - z).length() <= radius:
			top = maxf(top, point.y)
	return top if top > -INF else fallback


## 맨 앞(`front_z`)에서 3 cm 안에 든 점들의 가운데.
static func _front_point(points: PackedVector3Array, front_z: float) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for point in points:
		if point.z >= front_z - 0.03:
			sum += point
			count += 1
	return sum / count if count > 0 else Vector3(0.0, 0.0, front_z)


static func _box_part(parent: Node3D, size: Vector3, paint: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh_part(parent, box, paint)


## 크기 `size`의 타원체를 `at`(부모 공간)에 둔다.
static func _ellipsoid_part(parent: Node3D, at: Transform3D, size: Vector3, paint: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var part := _mesh_part(parent, sphere, paint)
	part.transform = Transform3D(at.basis.scaled_local(size), at.origin)
	return part


static func _mesh_part(parent: Node3D, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.set_meta("cosmetic", true)
	parent.add_child(part)
	return part
