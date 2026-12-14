extends SceneTree

# 토마티나의 주차된 차에 서면 차 모양대로 서는가(2026-12-14, 성능 측정 아님).
# 지도의 상자는 모두 3×3.2×6.4 m인데 차 모형은 그보다 낮고 짧으며 보닛과 짐칸은 더 낮아서, 차 위에
# 오른 사람이 지붕 위 허공에 떠 있었다. 이제 충돌은 그려진 차 모형의 삼각형 그대로다.
# 그려진 차의 범위와 면은 검사가 지도 씬과 모형 묶음에서 따로 잰다(고친 코드의 답을 쓰지 않는다).
#   * 주차된 차의 벽은 모두 삼각형 충돌 하나로 충돌한다
#   * 차 위 20 cm 간격 격자에서 충돌 윗면이 그려진 윗면보다 5 cm 넘게 높은 곳이 없다
#   * 차 한가운데 줄을 따라 위에서 내려 쏜 광선이 그려진 지붕보다 높은 곳에 맞지 않는다(전에는 3.2 m)
#   * 보닛·짐칸처럼 낮은 곳은 낮게 맞는다(차 절반 이상)
#   * 그려진 차 끝보다 0.15 m 바깥(전 상자의 남는 길이)에는 아무것도 없다
#   * 지붕 위에 내려놓은 사람은 지붕에 발을 딛고 선다

var failures: Array[String] = []
var world


func _initialize() -> void:
	MayoTutorial.disabled = true
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.push_back(message)


## 지도 씬에서 주차된 차마다 그려진 모형의 범위(세계 좌표)와 지도 상자의 가운데.
func _drawn_vans() -> Array:
	var map: Node3D = load("res://maps/tomatina/tomatina_map.tscn").instantiate()
	var data = TomatinaAuthoredMap.from_root(map)
	var art := TomatinaVillageArt.new()
	_check(art.load_kit(), "the village art kit did not load")
	var out: Array = []
	for box in data.parked:
		var prop: Node = map.get_node(box.node_path)
		var drawn := AABB()
		var faces := PackedVector3Array()
		var first := true
		for piece in prop.find_children("*", "", true, false):
			if not piece is TomatinaArtPiece:
				continue
			var mesh := art.kit_mesh(piece.model)
			if mesh == null:
				continue
			var placement := TomatinaAuthoredMap.relative_transform(piece, map)
			faces.append_array(placement * mesh.get_faces())
			var placed: AABB = placement * mesh.get_aabb()
			drawn = placed if first else drawn.merge(placed)
			first = false
		if not first:
			out.append({"name": box.name, "centre": box.position, "drawn": drawn, "faces": faces})
	map.free()
	return out


## 그려진 면 가운데 이 자리(x, z)에서 가장 높은 곳. 없으면 -INF.
func _visual_top(faces: PackedVector3Array, at: Vector3) -> float:
	var best := -INF
	for index in range(0, faces.size() - 2, 3):
		var hit = Geometry3D.ray_intersects_triangle(Vector3(at.x, 30.0, at.z), Vector3.DOWN,
			faces[index], faces[index + 1], faces[index + 2])
		if hit != null:
			best = maxf(best, hit.y)
	return best


func _wall_at(centre: Vector3) -> Node:
	for wall in world._walls:
		if String(wall.name).begins_with("Prop") \
				and Vector2(wall.global_position.x - centre.x, wall.global_position.z - centre.z).length() < 0.01:
			return wall
	return null


func _ray_down(space: PhysicsDirectSpaceState3D, at: Vector3, wall: Node) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at + Vector3.DOWN * 6.0, 1)
	query.exclude = [world._local.player.get_rid()]
	var hit := space.intersect_ray(query)
	return hit.position.y if not hit.is_empty() and hit.collider == wall else -INF


func _run() -> void:
	var vans := _drawn_vans()
	_check(vans.size() >= 10, "expected the parked vans, found %d" % vans.size())
	world = load("res://stage_2_tomatina.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	for _index in 4:
		await physics_frame
	world.set_gameplay_input_enabled(false)
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var low_parts := 0
	var tested: Array = []
	for van in vans:
		var wall := _wall_at(van.centre)
		if wall == null:
			_check(false, "no wall for %s at %s" % [van.name, van.centre])
			continue
		var shapes := 0
		for child in wall.get_children():
			if child is CollisionShape3D and child.shape is ConcavePolygonShape3D:
				shapes += 1
		_check(shapes == 1, "%s does not collide as the drawn van's faces" % wall.name)
		var drawn: AABB = van.drawn
		# 격자: 충돌 윗면이 그려진 윗면(없으면 바닥)보다 높은 곳.
		var worst := 0.0
		var gx := drawn.position.x + 0.1
		while gx < drawn.end.x:
			var gz := drawn.position.z + 0.1
			while gz < drawn.end.z:
				var hit_y := _ray_down(space, Vector3(gx, 0.0, gz), wall)
				if hit_y > -INF:
					var top := _visual_top(van.faces, Vector3(gx, 0.0, gz))
					worst = maxf(worst, hit_y - (top if top > -INF else drawn.position.y))
				gz += 0.2
			gx += 0.2
		_check(worst <= 0.05, "%s: collision stands %.2f m over the drawn van" % [wall.name, worst])
		var long_x := drawn.size.x > drawn.size.z
		var centre := drawn.get_center()
		var lowest := INF
		var highest := -INF
		for step in 13:
			var t := (float(step) + 0.5) / 13.0
			var at := centre
			if long_x:
				at.x = drawn.position.x + drawn.size.x * t
			else:
				at.z = drawn.position.z + drawn.size.z * t
			var height := _ray_down(space, at, wall)
			if height == -INF:
				continue
			lowest = minf(lowest, height)
			highest = maxf(highest, height)
		_check(highest <= drawn.end.y + 0.02,
			"%s: a ray from above stops at %.2f, over the drawn roof at %.2f" % [wall.name, highest, drawn.end.y])
		if lowest < drawn.end.y - 0.8:
			low_parts += 1
		# 그려진 차 끝에서 0.15 m 바깥, 허리 높이: 전 상자는 여기까지 있었다.
		for side in [-1.0, 1.0]:
			var beyond := Vector3(centre.x, drawn.position.y + drawn.size.y * 0.5, centre.z)
			if long_x:
				beyond.x = (drawn.end.x + 0.15) if side > 0.0 else (drawn.position.x - 0.15)
			else:
				beyond.z = (drawn.end.z + 0.15) if side > 0.0 else (drawn.position.z - 0.15)
			var across := Vector3(0.0, 0.0, 1.0) if long_x else Vector3(1.0, 0.0, 0.0)
			var query := PhysicsRayQueryParameters3D.create(beyond - across, beyond + across, 1)
			query.exclude = [world._local.player.get_rid()]
			var hit := space.intersect_ray(query)
			_check(hit.is_empty() or hit.collider != wall,
				"%s: something unseen %.2f m past the drawn end" % [wall.name, 0.15])
		tested.append([wall, drawn])
	_check(low_parts * 2 >= tested.size(),
		"only %d of %d vans have a lower hood or bed under a ray" % [low_parts, tested.size()])

	# 사람을 첫 승합차의 지붕 가운데 위에 내려놓는다. 몸은 발밑 원(반지름 0.3 m) 안의 가장 높은 곳을
	# 딛으므로 그 높이와 비교한다(짐을 실은 트럭의 울퉁불퉁한 토마토 더미에서도 맞는 기준).
	var pick := -1
	for index in tested.size():
		if String(tested[index][0].name).ends_with("_ParkedVan"):
			pick = index
			break
	_check(pick >= 0, "no parked van to stand on")
	if pick >= 0:
		var wall: Node = tested[pick][0]
		var drawn: AABB = tested[pick][1]
		var spot := drawn.get_center()
		var roof := -INF
		for dx in [-0.3, -0.15, 0.0, 0.15, 0.3]:
			for dz in [-0.3, -0.15, 0.0, 0.15, 0.3]:
				if Vector2(dx, dz).length() <= 0.3:
					roof = maxf(roof, _ray_down(space, spot + Vector3(dx, 0.0, dz), wall))
		var player: MayoPlayer = world._local.player
		player.teleport_to(Vector3(spot.x, maxf(roof, drawn.end.y) + MayoPlayer.CAPSULE_HEIGHT * 0.5 + 0.6, spot.z))
		for _index in 90:
			await physics_frame
		var feet := player.global_position.y - MayoPlayer.CAPSULE_HEIGHT * 0.5
		print("%s: drawn roof %.2f, ray roof %.2f, feet %.2f, on floor %s; %d of %d vans have a lower part" % [
			wall.name, drawn.end.y, roof, feet, player.is_on_floor(), low_parts, tested.size()])
		_check(player.is_on_floor() and feet <= drawn.end.y + 0.08 and absf(feet - roof) < 0.1,
			"the player stands at %.2f over a drawn roof at %.2f (ray %.2f)" % [feet, drawn.end.y, roof])

	if failures.is_empty():
		print("PARKED_VAN_COLLISION_OK")
	else:
		for failure in failures:
			printerr(failure)
	quit(0 if failures.is_empty() else 1)
