extends SceneTree

## 소스통과 주먹은 벽을 뚫지 않는다. 남이 보는 몸에서도, 내 화면에서도.
## 벽 앞에서는 소스통과 두 손이 몸 쪽으로 당겨지며 세워지고(`player_procedural_motion.gd`의 `tuck`), 트인
## 곳과 적·동료 앞에서는 그대로 앞을 겨눈다. 쏜 소스도 얇은 벽을 넘어가지 않는다.

## 월드의 다른 것과 닿지 않는 높은 곳에 따로 깐 바닥.
const DECK := Vector3(0, 60, 0)
const WALL := 0.1
## 손목에서 주먹 끝까지: 남이 보는 몸과 내 화면.
const FIST := 0.2
const OWN_FIST := 0.1

var failures: Array[String] = []
var world
var me
var motion
## 끝까지 확인한 캐릭터 수. 중간에 스크립트가 끊겨도 통과로 보이지 않게 센다.
var finished := 0


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures.push_back(message)
		push_error(message)


func box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = size
	shape.shape = form
	body.add_child(shape)
	world.add_child(body)
	body.global_position = at
	return body


## 제자리에 서서 `pitch`(도)로 앞(-Z)을 본다. `held`는 그동안 그 자리에 세워 둘 몸이다.
func settle(pitch: float, held: Node3D = null, at := Vector3.ZERO) -> void:
	for _i in 18:
		me.player.global_position = DECK + Vector3.UP * 1.285
		me.player.velocity = Vector3.ZERO
		world.debug_set_aim(0.0, pitch)
		if held != null:
			held.global_position = at
		await physics_frame
	await process_frame
	motion._process_modification()


func bone_at(name: String) -> Vector3:
	var skeleton: Skeleton3D = motion.get_skeleton()
	return skeleton.to_global(skeleton.get_bone_global_pose(motion.bones[name]).origin)


func bottle_tip() -> Vector3:
	var skeleton: Skeleton3D = motion.get_skeleton()
	var pose: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(motion.bones["SauceTubeSocket"])
	return pose.origin + pose.basis.z.normalized() * (motion.BOTTLE_LENGTH * skeleton.global_basis.get_scale().y
		+ world.SauceParts.tip_reach(me.sauce_part))


func run() -> void:
	world = load("res://main.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await process_frame
	world._stage_input_enabled = true
	world.set_first_person(true)
	me = world._local
	box(Vector3(14, 1, 14), DECK + Vector3.DOWN * 0.5)
	var enemy: MayoEnemy = world._enemies[0]
	enemy.set_physics_process(false)
	var mate = world.create_avatar(22, 1, false)
	mate.player.set_physics_process(false)
	for variant in 4:
		world.set_character_variant(me.peer_id, variant)
		world.tomato_action(me.peer_id, 10)
		motion = me.procedural_motion
		await check_character(variant, enemy, mate)
	check(finished == 4, "only %d of the four characters were checked to the end" % finished)
	if failures.is_empty():
		print("BOTTLE_WALL_OK")
	quit(int(not failures.is_empty()))


func check_character(variant: int, enemy: MayoEnemy, mate) -> void:
	var who := "character %d: " % (variant + 1)
	var radius := MayoPlayer.CAPSULE_RADIUS * float(world.PLAYER_CHARACTER_SIZE_MULTIPLIERS[variant])
	var middle := DECK.z
	# 트인 곳: 앞을 보든 발밑을 보든 그대로 겨눈다.
	for pitch in [0.0, -60.0]:
		await settle(pitch)
		check(motion.tuck == 0.0, who + "the bottle is raised in the open at pitch %d" % int(pitch))
	var reach := middle - bottle_tip().z
	await settle(0.0)
	var aimed: float = me.weapon_sway.transform.basis.get_euler().x
	# 적과 동료는 쏠 대상이다.
	var near := middle - radius
	await settle(0.0, enemy, Vector3(0, DECK.y + enemy.stand_height(), near - enemy.radius - 0.05))
	check(motion.tuck == 0.0, who + "the bottle is raised at an enemy")
	enemy.global_position = DECK + Vector3(40, 0, 0)
	await settle(0.0, mate.player, Vector3(0, DECK.y + 1.285, near - MayoPlayer.CAPSULE_RADIUS - 0.05))
	check(motion.tuck == 0.0, who + "the bottle is raised at a teammate")
	mate.player.global_position = DECK + Vector3(-40, 0, 0)
	# 피난처 문과 거리 소품은 몸을 막는 상자에 소스가 지나가는 표시가 있다. 그래도 벽이다.
	var door := box(Vector3(5, 4, WALL), Vector3(0, DECK.y + 2.0, near - WALL * 0.5 - 0.02))
	door.set_meta("sauce_pass_through", true)
	await settle(0.0)
	check(bottle_tip().z > near - 0.02, who + "the bottle goes through a closed door")
	door.free()

	for case in [[0.0, 0.0], [0.0, -35.0], [0.0, 35.0], [0.5, 0.0]]:
		var plane: float = near - float(case[0])
		var label := who + "gap %.1f pitch %d: " % [case[0], int(case[1])]
		var wall := box(Vector3(5, 4, WALL), Vector3(0, DECK.y + 2.0, plane - WALL * 0.5))
		await settle(case[1])
		check(motion.tuck > 0.0, label + "the bottle is not drawn in")
		for point: Array in [["bottle", bottle_tip()], ["left wrist", bone_at("LeftHand")],
				["right wrist", bone_at("RightHand")], ["launch point", world.part_launch_origin(me, me.sauce_part)]]:
			check(point[1].z > plane, label + "the %s is %.2f m into the wall" % [point[0], plane - point[1].z])
		check(bottle_tip().z > middle - reach + 0.1, label + "the bottle still reaches out in front")
		if case == [0.0, 0.0]:
			world._apply_nozzle_sway(me)
			check(me.weapon_sway.transform.basis.get_euler().x > aimed + 0.5, label + "the own view does not show it")
			await check_shots(plane, label)
			await check_spread(label)
		await check_direction(case[1], plane, label)
		wall.free()
	await check_low(near, who)
	await settle(0.0)
	check(motion.tuck < 0.5, who + "the bottle does not come down again")

	# 빈손의 주먹은 벽 앞에서 멈춘다. 벽이 어느 쪽으로 비스듬해도, 뻗은 손도 얼굴 앞에 든 손도.
	world.tomato_action(me.peer_id, 11)
	for case: Array in [[0.3, 0.0], [0.6, 0.0], [0.3, 40.0], [0.3, -40.0]]:
		var turn := deg_to_rad(case[1])
		var off := Vector3(sin(turn), 0.0, cos(turn))
		var room: float = radius + case[0]
		var wall := box(Vector3(6, 4, WALL), Vector3(0, DECK.y + 2.0, middle) - off * (room + WALL * 0.5))
		wall.rotation.y = turn
		for pitch in [0.0, 35.0]:
			await settle(pitch)
			me.jab.start(1, 0.145)
			motion._process_modification()
			me.first_person_arms.refresh_pose(null)
			var rig: Skeleton3D = me.first_person_arms._rig
			var label := who + "punch at gap %.1f turned %d pitch %d: " % [case[0], int(case[1]), int(pitch)]
			for hand: String in ["LeftHand", "RightHand"]:
				var fist := room + (bone_at(hand) - DECK).dot(off) - FIST * radius / MayoPlayer.CAPSULE_RADIUS
				check(fist > 0.0, label + "the %s is %.2f m into the wall" % [hand, -fist])
				var seen := room + (rig.to_global(rig.get_bone_global_pose(motion.bones[hand]).origin) - DECK).dot(off) - OWN_FIST
				check(seen > 0.0, label + "the own %s is %.2f m into the wall" % [hand, -seen])
			me.jab.age = me.jab.DURATION
		wall.free()
	world.tomato_action(me.peer_id, 10)
	finished += 1


## 낮은 카운터에 붙으면 소스통은 서도 소스는 조준점으로 나간다. 그 바로 뒤가 벽이면 벽처럼 들린다.
func check_low(plane: float, who: String) -> void:
	var counter := box(Vector3(5, 1.1, 0.6), Vector3(0, DECK.y + 0.55, plane - 0.3))
	for pitch: float in [0.0, -35.0, 35.0]:
		var label := who + "counter pitch %d: " % int(pitch)
		await settle(pitch)
		check(me.attack_direction.dot(me.view_direction) > 0.999, label + "the aim is raised")
		if pitch == 0.0:
			check(motion.tuck > 0.0, label + "the bottle goes through the counter")
		me.sauce = 1.0
		me.points.clear()
		Input.action_press("fire_mayo")
		for _i in 14:
			me.player.global_position = DECK + Vector3.UP * 1.285
			me.player.velocity = Vector3.ZERO
			me.aim_pitch = deg_to_rad(pitch)
			await physics_frame
			await process_frame
		Input.action_release("fire_mayo")
		check(not me.points.is_empty(), label + "no sauce came out")
		if pitch == 0.0:
			var furthest := plane
			for point in me.points:
				furthest = minf(furthest, point.position.z)
			check(furthest < plane - 0.7, label + "the sauce does not cross the counter")
		me.player.reset_state()
	var wall := box(Vector3(5, 4, WALL), Vector3(0, DECK.y + 2.0, plane - 0.1 - WALL * 0.5))
	await settle(0.0)
	check(me.attack_direction.y > me.view_direction.y + 0.3, who + "a wall behind a counter does not raise the aim")
	wall.free()
	counter.free()


## 들린 소스통의 소스는 조준점이 아니라 노즐이 보는 쪽으로 나간다. 쏘는 동안에도 소스통은 들린 채이고,
## 내 화면의 소스통도 같은 쪽을 본다.
func check_direction(pitch: float, plane: float, label: String) -> void:
	await settle(pitch)
	var held: float = motion.tuck
	me.sauce = 1.0
	me.points.clear()
	Input.action_press("fire_mayo")
	for _i in 14:
		me.player.global_position = DECK + Vector3.UP * 1.285
		me.player.velocity = Vector3.ZERO
		me.aim_pitch = deg_to_rad(pitch)
		await physics_frame
		await process_frame
	Input.action_release("fire_mayo")
	check(motion.tuck > held - 0.1, label + "firing brings the bottle down")
	check(world.part_launch_origin(me, me.sauce_part).z > plane, label + "firing puts the nozzle in the wall")
	check(not me.points.is_empty(), label + "no sauce came out")
	if me.points.is_empty():
		return
	var sauce: Vector3 = me.points.back().launch_direction
	var off := rad_to_deg(sauce.angle_to(world._world_nozzle_forward(me)))
	check(off < 6.0, label + "the sauce leaves %.0f degrees off the nozzle" % off)
	check(sauce.y > me.view_direction.y + 0.3, label + "the sauce does not go up with the bottle")
	var own := rad_to_deg((-me.weapon_sway.global_basis.z).angle_to(me.attack_direction))
	check(own < 8.0, label + "the own bottle points %.0f degrees off" % own)
	me.player.reset_state()


## 선 소스통에서도 3갈래는 벌어지고, 곧은 부품의 탄도 위로 나간다.
func check_spread(label: String) -> void:
	me.sauce_part = world.SauceParts.Part.FAN
	me.sauce = 1.0
	await settle(0.0)
	Input.action_press("fire_mayo")
	for _i in 6:
		await physics_frame
	Input.action_release("fire_mayo")
	var lanes: Array = me.side_points
	check(lanes.size() == 2 and not lanes[0].is_empty() and not lanes[1].is_empty(), label + "the side strands are missing")
	if lanes.size() == 2 and not lanes[0].is_empty() and not lanes[1].is_empty():
		var open := rad_to_deg(lanes[0].back().launch_direction.angle_to(lanes[1].back().launch_direction))
		check(open > 20.0, label + "the three strands are only %.0f degrees wide" % open)
	for part: int in [world.SauceParts.Part.CANNON, world.SauceParts.Part.SNIPER, world.SauceParts.Part.BURST, world.SauceParts.Part.ARC]:
		me.sauce_part = part
		await settle(0.0)
		var way: Vector3 = world._part_aim_direction(me, world.part_launch_origin(me, part))
		check(way.y > 0.8, label + "part %d shoots at %.0f degrees" % [part, rad_to_deg(asin(way.y))])
	me.sauce_part = world.SauceParts.Part.STANDARD
	me.player.reset_state()


## 얇은 벽에 붙어 쏜 줄기와 부품의 탄은 벽 너머로 가지 않는다.
func check_shots(plane: float, label: String) -> void:
	var beyond := plane - WALL - 0.05
	for part: int in [world.SauceParts.Part.STANDARD, world.SauceParts.Part.ARC, world.SauceParts.Part.CANNON]:
		me.sauce_part = part
		me.sauce = 1.0
		me.points.clear()
		await settle(0.0)
		var past := 0
		if world.SauceParts.PROJECTILES.has(part):
			world._sauce_parts.reset()
			world._fire_part_volley(me)
			for _i in 6:
				for shot in world._sauce_parts._projectiles:
					past += int(shot.head.z < beyond)
				await physics_frame
			world._sauce_parts.reset()
		else:
			Input.action_press("fire_mayo")
			for _i in 10:
				await physics_frame
				for point in me.points:
					past += int(point.position.z < beyond)
			Input.action_release("fire_mayo")
		check(past == 0, label + "sauce of part %d goes through the wall" % part)
		me.player.reset_state()
	me.sauce_part = world.SauceParts.Part.STANDARD
