extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func run() -> void:
	var world = load("res://main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var me = world._local
	var peer: int = me.peer_id
	var mate = world.create_avatar(22, 1, false)
	for actor in [me, mate]:
		actor.player.set_physics_process(false)
		actor.aim_yaw = 0.0
		actor.aim_pitch = 0.0
	me.player.global_position = Vector3(0, 30, 0)
	mate.player.global_position = Vector3(0, 30, -1.65)
	world._update_aim(me)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	world.tomato_action(peer, world.JAB_ACTION)
	check(not me.jab.active(), "bottle")
	world.tomato_action(peer, 11)
	world.item_slots(peer)[1] = 1
	world.tomato_action(peer, world.JAB_ACTION)
	check(not me.jab.active(), "tomato")
	world.item_slots(peer)[1] = 0
	world.set_first_person(true)
	for side in 2:
		mate.player.reset_state()
		mate.aim_yaw = PI if side == 0 else 0.0
		world._update_aim(mate)
		await physics_frame
		await process_frame
		world._unhandled_input(click)
		check(me.jab.active() and me.jab.arm() == side, "alternate arm")
		world._advance_jab(me, .1, true)
		check(mate.player.state == MayoPlayer.State.NORMAL, "early contact")
		world._advance_jab(me, .05, true)
		check(mate.player.state == MayoPlayer.State.FALLING, "fall")
		check(mate.player.fall_direction == (1.0 if side == 0 else -1.0), "fall sign")
		check(mate.player.health == mate.player.max_health, "friendly damage")
		world._unhandled_input(click)
		check(me.jab.arm() == side, "cooldown")
		var motion = me.procedural_motion
		motion._process_modification()
		var arm := "LeftHand" if side == 0 else "RightHand"
		var wrist: int = motion.bones[arm]
		check(motion.get_skeleton().get_bone_global_pose(wrist).origin.z > .8, "body reach")
		me.first_person_arms.refresh_pose(null)
		check(me.first_person_arms._rig.get_bone_global_pose(wrist).origin.z < -1.4, "camera reach")
		var state: PackedFloat32Array = world.embedded_state()
		check(state.size() == MayoNet.RANGE_STATE_SIZE and state[20] == -1 and state[23] == side + 1, "office sync")
		check(world.player_motion_state()[2] == world.Jab.MOTION_LEFT + side, "stage sync")
		world._advance_jab(me, .3, true)
	mate.player.position.x = 10
	var enemy: MayoEnemy = world._enemies[0]
	enemy.set_physics_process(false)
	enemy.global_position = world.player_eye_position(me) + Vector3.FORWARD * 1.5
	await physics_frame
	await physics_frame
	var hp := enemy.health
	world._unhandled_input(click)
	world._advance_jab(me, .15, true)
	world._advance_jab(me, .25, true)
	check(is_equal_approx(hp - enemy.health, world.Jab.DAMAGE), "one enemy hit")
	var push := enemy._blast_push
	check(push.dot(Vector3.FORWARD) > 0.0, "jab pushes enemy away")
	check(is_equal_approx(push.length(), world.Jab.KNOCKBACK_SPEED * enemy.blast_push_share()), "knockback resistance")
	enemy.global_position.x = 30.0
	await check_low_bodies(world, me)
	world.set_character_variant(peer, 0)
	me.player.global_position = Vector3(0, 30, 0)
	me.aim_pitch = 0.0
	world._update_aim(me)
	enemy.global_position = world.player_eye_position(me) + Vector3.FORWARD * 1.5
	await physics_frame
	await physics_frame
	world._unhandled_input(click)
	world.tomato_action(peer, 10)
	world._advance_jab(me, .15, true)
	check(me.jab.cancelled and is_equal_approx(hp - enemy.health, world.Jab.DAMAGE), "equip interrupts")
	world.queue_free()
	await process_frame
	if errors.is_empty():
		print("EMPTY_HAND_JAB_OK")
	quit(int(not errors.is_empty()))


## 땅에 선 토마토는 눈보다 1.4 m 넘게 낮다. 그래도 바로 앞에 있으면 어느 캐릭터의 주먹이든 맞아야 하고,
## 멀거나 옆·뒤에 있거나 벽 너머에 있거나 위를 보고 뻗으면 맞지 않아야 한다.
func check_low_bodies(world, me) -> void:
	var spot := Vector3(60, 30, 0)
	var grunts: Array[MayoEnemy] = []
	for _i in 2:
		var grunt: MayoEnemy = world.enemy_at(world._add_tomatina_enemy(MayoTutorial.KIND_TOMATO_GRUNT, spot))
		grunt.set_physics_process(false)
		grunts.push_back(grunt)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(4, 4, 0.1)
	shape.shape = slab
	wall.add_child(shape)
	world.add_child(wall)
	var low := spot.y - MayoPlayer.CAPSULE_HEIGHT * 0.5 + grunts[0].stand_height()
	var checked := 0
	for variant in 4:
		world.set_character_variant(me.peer_id, variant)
		world.item_slots(me.peer_id)[1] = 0
		world.tomato_action(me.peer_id, 11)
		me.player.global_position = spot
		var touching: float = MayoPlayer.CAPSULE_RADIUS * float(world.PLAYER_CHARACTER_SIZE_MULTIPLIERS[variant]) \
			+ grunts[0].radius
		# [이름, 몸 사이의 거리, 옆으로 벗어난 거리, 보는 각도, 벽이 있는가, 맞는가]
		for case: Array in [["touching", 0.0, 0.0, 0.0, false, true],
				["a step away", 0.3, 0.0, -30.0, false, true],
				["at arm's length", 0.55, 0.0, 0.0, false, true],
				["out of reach", 1.3, 0.0, 0.0, false, false],
				["to the side", -touching, 1.6, 0.0, false, false],
				["behind", -touching * 2.0, 0.0, 0.0, false, false],
				["below an upward punch", 0.0, 0.0, 50.0, false, false],
				["behind a wall", 0.3, 0.0, 0.0, true, false]]:
			me.aim_yaw = 0.0
			me.aim_pitch = deg_to_rad(case[3])
			world._update_aim(me)
			grunts[0].global_position = Vector3(spot.x + float(case[2]), low, spot.z - touching - float(case[1]))
			grunts[1].global_position = Vector3(spot.x, low, spot.z - 12.0)
			wall.global_position = Vector3(spot.x, spot.y, spot.z - touching + grunts[0].radius - 0.15) if case[4] \
				else spot + Vector3.UP * 40.0
			var took: float = await punch(world, me, grunts[0])
			check(took == (world.Jab.DAMAGE if case[5] else 0.0),
				"character %d, a tomato %s took %.1f" % [variant + 1, case[0], took])
			checked += 1
		# 둘이 겹쳐 있으면 가까운 쪽만 맞는다.
		me.aim_pitch = 0.0
		world._update_aim(me)
		wall.global_position = spot + Vector3.UP * 40.0
		grunts[0].global_position = Vector3(spot.x + 0.2, low, spot.z - touching - 0.5)
		grunts[1].global_position = Vector3(spot.x, low, spot.z - touching - 0.05)
		var before := grunts[0].health
		check(await punch(world, me, grunts[1]) == world.Jab.DAMAGE and grunts[0].health == before,
			"character %d hits the farther of two tomatoes" % (variant + 1))
	check(checked == 32, "only %d of the 32 punches at low bodies were thrown" % checked)
	for grunt in grunts:
		grunt.global_position = spot + Vector3(0, 0, 60)
	wall.queue_free()


## 한 번 때리고 `target`이 잃은 체력을 돌려준다.
func punch(world, me, target: MayoEnemy) -> float:
	await physics_frame
	await physics_frame
	target.health = target.max_health
	me.jab.start(me.jab.serial + 1)
	world._advance_jab(me, world.Jab.CONTACT + 0.01, true)
	me.jab.age = world.Jab.DURATION
	return target.max_health - target.health
