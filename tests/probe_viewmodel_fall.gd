extends SceneTree
## Exercise the real slip / impact timers. The visible bottle and both arms
## must stay in the same camera space until the player can act again.
var failures: Array[String] = []


func _initialize() -> void:
	MayoTutorial.disabled = true
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok and not failures.has(message):
		failures.append(message)


func run() -> void:
	var world = preload("res://stage_1_festival.tscn").instantiate()
	world.muted = true
	world.debug_set_input(Vector2.ZERO, false, false)
	root.add_child(world)
	while not world.load_complete:
		await process_frame
	var me = world._local
	var body: MayoPlayer = me.player
	world.set_first_person(true)
	for i in 6:
		await process_frame
	for forward in [true, false]:
		if forward:
			body.begin_slip()
		else:
			body.knock_down_from(body.global_position - body.global_basis.z)
		var phases := {}
		var lowered := false
		var elapsed := 0.
		while elapsed < 4. and body.state != MayoPlayer.State.NORMAL:
			await process_frame
			elapsed += body.get_process_delta_time()
			phases[body.state] = true
			var arms: Node3D = me.first_person_arms
			var bottle: Node3D = me.camera_viewmodel
			check(arms.is_visible_in_tree() and bottle.is_visible_in_tree(), "Detached bottle during fall")
			check(arms.transform.is_equal_approx(bottle.transform), "Grip and bottle transforms disagree")
			if body.state == MayoPlayer.State.DOWN and bottle.position.y < me.weapon.position.y - .05:
				lowered = true
		check(phases.has(MayoPlayer.State.DOWN) and phases.has(MayoPlayer.State.STANDING_UP) and lowered,
			"Missing drop and recovery on " + ("slip" if forward else "impact"))
		for i in 3:
			await process_frame
		check(body.state == MayoPlayer.State.NORMAL and me.camera_viewmodel.position.is_equal_approx(me.weapon.position),
			"Grip did not settle after recovery")
	world.set_first_person(false)
	for i in 2:
		await process_frame
	check(not me.first_person_arms.visible and not me.camera_viewmodel.visible, "Camera grip in third person")
	world.set_first_person(true)
	body.begin_death()
	for i in 3:
		await process_frame
	check(not me.first_person_arms.visible and not me.camera_viewmodel.visible, "Camera grip after death")
	world.queue_free()
	await process_frame
	print("VIEWMODEL_FALL failures=", failures)
	quit(0 if failures.is_empty() else 1)
