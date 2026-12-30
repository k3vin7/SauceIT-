extends SceneTree
## Functional checks on real waterworks floor geometry, not estimated deceleration.
const Toy := preload("res://scripts/texas_loose_prop.gd")
const Grid := preload("res://scripts/contamination_grid.gd")
var world
var problems: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		problems.append(reason)


func _run() -> void:
	world = preload("res://stage_3_texas_fair.tscn").instantiate()
	world.stream_texas_fair_sectors = false
	world.muted = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	var fair = world._texas_fair
	var works = fair.objectives._props._works
	var toys: Array[Toy] = works.toys
	check(toys.size() == 12, "Missing toys")
	if toys.size() == 12:
		for toy in toys:
			check(not toy.is_physics_processing() and world._walls.has(toy.coat), "Unregistered or restless toy")
		check(fair.write_props(true).is_empty(), "Refresh sent untouched props")
		var ball := toys[1]
		var start := ball.position
		var hit := cast(ball.global_position + Vector3.BACK * 1.2, ball.global_position)
		check(hit.get("collider") == ball.coat, "Ball did not intercept the stream")
		if hit.get("collider") == ball.coat:
			for sauce in [Grid.KIND_MAYO, Grid.KIND_MUSTARD, Grid.KIND_KETCHUP]:
				world._record_splat(ball.coat, hit.position, hit.normal, world._local, true, sauce, -1., Vector3.FORWARD)
			check(ball.coat.painted_cell_count() > 0 and world._pending_splats.size() >= 12, "No replicated paint")
			var before := ball.coat.global_basis
			var md5 := ball.coat.cells_md5()
			for i in 15:
				ball._physics_process(1./60.)
			check(ball.position.z < start.z - .5 and not before.is_equal_approx(ball.coat.global_basis)
				and md5 == ball.coat.cells_md5(), "Ball did not roll with the stain")
			var moving: PackedFloat32Array = fair.write_props(false)
			check(moving.size() == Toy.STATE_WIDTH, "Stationary toys sent every update")
			var pose := ball.position
			ball.position += Vector3.LEFT * 3.
			fair.read_props(moving)
			check(ball.position.is_equal_approx(pose), "Guest did not receive moving ball")
		var cups: Array[Toy] = fair.loose_props.filter(func(prop): return prop.kind == Toy.Kind.CUP)
		var cartons: Array[Toy] = fair.loose_props.filter(func(prop): return prop.kind == Toy.Kind.CARTON)
		check(cartons.size() == 11, "Missing paper cartons")
		check(cups.size() == 16, "Missing loose soda cups")
		if cups.size() == 16 and cartons.size() == 11:
			var cup := cups[0]
			for item in cups:
				if item.position.distance_to(Vector3(-3.4, .2, 222.9)) < .2:
					cup = item
			var carton := cartons[0]
			var carton_start := carton.position
			var initial := cup.global_position
			var axis := -cup.pivot.basis.x
			var contact := cast(initial + Vector3.UP * .68, initial)
			check(contact.get("collider") == cup.coat, "Soda landed on a static receiver")
			if contact.get("collider") == cup.coat:
				var old := cup.pivot.quaternion
				world._record_splat(cup.coat, contact.position, contact.normal, world._local, true,
					Grid.KIND_KETCHUP, -1., axis)
				for i in 24:
					cup._physics_process(1./60.)
				print("Cup rolled from ", initial, " to ", cup.global_position)
				check(cup.coat.painted_cell_count() > 0 and cup.global_position.distance_to(initial) > .4
					and old.angle_to(cup.pivot.quaternion) > .25, "Painted cup did not roll")
				# The rigid cup and the child paint body have to reach the
				# physics server before querying the next shot.
				await physics_frame
				var next := cup.global_position
				var behind := cast(initial + Vector3.UP * .68, initial)
				check(behind.is_empty(), "A ghost cup still blocks spray: %s" % behind)
				var follow := cast(next + Vector3.UP * .68, next)
				check(follow.get("collider") == cup.coat, "Next shot missed the moving cup: %s" % follow)
				cup.push(next, -axis, world._floor)
				cup.push(next, -axis, world._floor)
				for i in 48:
					if cup.is_physics_processing():
						cup._physics_process(1./60.)
					if carton.is_physics_processing():
						carton._physics_process(1./60.)
				check(carton.position.distance_to(carton_start) > .075, "Cup passed through the popcorn carton")
				await physics_frame
				var rim := cast(carton.global_position + Vector3.UP, carton.global_position)
				check(rim.get("collider") == carton.coat, "Moving popcorn carton lost its spray surface")
				if rim.get("collider") == carton.coat:
					world._record_splat(carton.coat, rim.position, rim.normal, world._local, true,
						Grid.KIND_MUSTARD, -1., Vector3.LEFT)
					check(carton.coat.painted_cell_count() > 0 and carton.is_physics_processing(), "Carton stayed clean and fixed")
		var ring := toys[4]
		var point := ring.global_position
		check(cast(point + Vector3.UP * 1.4, point - Vector3.UP * .25).get("collider") != ring.coat, "Ring hole filled in")
		point += Vector3.RIGHT * .68
		check(cast(point + Vector3.UP * 1.4, point - Vector3.UP * .25).get("collider") == ring.coat, "Ring rim invisible")
		var duck := toys.back() as Toy
		for toy: Toy in [duck, ring]:
			var from := toy.position
			world._record_splat(toy.coat, from + Vector3.UP * .12, Vector3.UP, world._local, true, Grid.KIND_MAYO, -1., Vector3.RIGHT)
			for i in 12:
				toy._physics_process(1./60.)
			check(toy.position.distance_to(from) > .05 and toy.coat.painted_cell_count() > 0, "Float stayed fixed or clean")
		var pool_ball := toys[2]
		pool_ball.position = Vector3(-75., pool_ball._float_y, 138.1)
		for i in 120:
			if i < 29 and i % 5 == 0:
				pool_ball.push(pool_ball.global_position + Vector3.FORWARD * pool_ball.radius, Vector3(0., -.18, 1.), world._floor)
			if pool_ball.is_physics_processing():
				pool_ball._physics_process(1./60.)
		print("Roll out of pool ", pool_ball.position, " radius ", pool_ball.radius)
		check(pool_ball.position.z > Toy.Works.EAST_POOL.end.y + 1.0, "Cannot roll onto the dry deck")
		var dry := slide(ball, -1)
		var thin_mayo := slide(ball, Grid.KIND_MAYO, 1)
		var slippery := slide(ball, Grid.KIND_MAYO)
		var thin_mustard := slide(ball, Grid.KIND_MUSTARD, 1)
		var sticky := slide(ball, Grid.KIND_MUSTARD)
		print("Travel in metres dry=%.2f mayo=%.2f/%.2f mustard=%.2f/%.2f" % [dry, thin_mayo, slippery, thin_mustard, sticky])
		check(dry < thin_mayo and thin_mayo < slippery and dry > thin_mustard and thin_mustard > sticky,
			"Single coats should change rolling resistance")
		check(slippery > dry * 1.12 and sticky < dry * .55, "Sauce did not affect traction")
		check(not ball.is_physics_processing(), "Ball never went back to sleep")
		# A dormant hull must stop a player's first step and move away on
		# contact. The spray-only paint receiver cannot do either by itself.
		var player: MayoPlayer = world._local.player
		var bump := toys[3]
		bump.position = Vector3(-97., bump.radius + .002, 129.)
		var home := bump.position
		# The physics broad phase publishes teleports on the next step.
		player.set_physics_process(false)
		await physics_frame
		player.global_position = home - Vector3.RIGHT * (bump.radius + MayoPlayer.CAPSULE_RADIUS + .03)
		player.global_position.y = MayoPlayer.CAPSULE_HEIGHT * .5 + .001
		var contact := KinematicCollision3D.new()
		var stopped := player.test_move(player.global_transform, Vector3.RIGHT * .6, contact)
		check(stopped and contact.get_collider() == bump, "Player cast missed the ball")
		for step in 4:
			player.velocity = Vector3(7., -.2, 0.)
			player.move_and_slide()
			if player.is_on_wall():
				break
		check(player.is_on_wall() and player.global_position.x < home.x - bump.radius - .5,
			"Player passed through floating prop")
		Toy.bump_from(player, world._floor)
		for i in 10:
			bump._physics_process(1./60.)
		check(bump.position.x - home.x > .2, "Bumped ball did not move away")
	world.queue_free()
	await process_frame
	for problem in problems:
		push_error(problem)
	if problems.is_empty():
		print("TEXAS_POOL_TOYS_OK")
	quit(int(not problems.is_empty()))


func cast(from: Vector3, to: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, world.GAMEPLAY_RAY_MASK))


func slide(ball: Toy, kind: int, layers := 5) -> float:
	var start := Vector3(-97., ball.radius + .002, 131.)
	ball.position = start
	ball.velocity = Vector3.ZERO
	if kind >= 0:
		var foot := Vector3(start.x, 0., start.z)
		world._floor.fill_rect(foot - Vector3(1., 0., 1.), foot + Vector3(9., 0., 1.), layers, kind)
	ball.push(start - Vector3.RIGHT * ball.radius, Vector3.RIGHT, world._floor)
	for i in 90:
		if not ball.is_physics_processing():
			break
		ball._physics_process(1./60.)
	return ball.position.x - start.x
