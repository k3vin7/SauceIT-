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
	world._unhandled_input(click)
	world.tomato_action(peer, 10)
	world._advance_jab(me, .15, true)
	check(me.jab.cancelled and is_equal_approx(hp - enemy.health, world.Jab.DAMAGE), "equip interrupts")
	world.queue_free()
	await process_frame
	if errors.is_empty():
		print("EMPTY_HAND_JAB_OK")
	quit(int(not errors.is_empty()))
