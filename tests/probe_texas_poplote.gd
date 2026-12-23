extends SceneTree

const Encounters := preload("res://scripts/texas_fair_encounters.gd")
const Corn := Encounters.PopLote
const Field := Encounters.Popcorn
var errors := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, why: String) -> void:
	if not ok:
		push_error(why)
		errors += 1


func _run() -> void:
	var world = load("res://stage_3_texas_fair.tscn").instantiate()
	world.muted = true
	root.add_child(world)
	await physics_frame
	await physics_frame
	world.set_gameplay_input_enabled(false)
	var host := world._texas_encounters as Encounters
	var player: MayoPlayer = world._local.player
	player.set_physics_process(false)
	var per_district := [0, 0, 0, 0, 0]
	for enemy in world._enemies:
		if not (enemy is Corn):
			continue
		var district: int = enemy.get_meta(&"fair_sector")
		per_district[district] += 1
		if district == 0:
			continue
		for slot in 4:
			player.global_position = host.fair.to_global(host.fair.SECTORS.arrival(district, 0, slot))
			check(host.targets_for(enemy, [player]).is_empty(),
				"Buried ambush active at door %d for slot %d" % [district, slot])
	check(per_district == [4, 1, 1, 2, 2], "Unexpected corn placement %s" % [per_district])
	var cob: Corn
	for index in host.active_enemies:
		if world._enemies[index] is Corn:
			cob = world._enemies[index]
			break
	if cob == null:
		push_error("Missing entrance PopLote")
		quit(1)
		return
	var at := cob.home
	var id := cob.roster_index
	var begin := cob.global_position
	var feet := Vector3.UP * MayoPlayer.CAPSULE_HEIGHT * .5
	var start: Vector3 = world._texas_fair.spawn_position(0)
	var arch: float = world._texas_fair.art.get_node("FoodStreetArch").entrance_z
	check(absf(at.x - start.x) < .5 and absf(start.z - at.z - 14.) < .5 and absf(arch - at.z - 4.) < .5,
		"Walk through the centre of the entrance arch to reach the first PopLote")
	for slot in 4:
		player.global_position = world._texas_fair.spawn_position(slot)
		for index in host.active_enemies:
			var guard := world._enemies[index] as Encounters.Enemy
			if guard is Corn:
				check(host.targets_for(guard, [player]).is_empty(), "Buried ambush active at spawn")
			else:
				check(guard.global_position.distance_to(player.global_position) > guard.sight_range,
					"Standing guard aggro at spawn: %s" % guard.name)
	player.global_position = at + feet + Vector3.BACK * 3.05
	world._advance_enemies(.01)
	check(cob.elapsed < 0. and cob._body.disabled and begin == cob.global_position and host.popcorn.is_empty(),
		"Buried cob attacked from outside its scatter radius")
	check(cob._emergence.position.y < -2.4 and cob._emergence.position.y > -2.66,
		"Expected only the tip of the lime above the floor")
	cob.take_sauce_hit(Vector3.INF, 5.)
	check(cob.health == cob.max_health, "Buried cob took damage")
	player.global_position.z -= .1
	world._advance_enemies(.01)
	check(host.popcorn.size() == 1, "Expected one ambush when crossing the arch")
	if not host.popcorn.has(id):
		push_error("No eruption on crossing the 3 m trigger")
		quit(1)
		return
	var field := host.popcorn[id]
	field.set_physics_process(false)
	if not field._batch:
		field._make_batch()
	check(field._batch.instance_count == 36 and field.get_child(0).material_override is ShaderMaterial,
		"Missing batched popcorn or toon palette")
	check(field._batch.visible_instance_count == 0, "Popcorn visible before the shake")
	check(field._dust != null and is_equal_approx(field._dust.position.y, field._floor_lift),
		"Emergence dust missing at ground level")
	player.global_position = at + feet + Vector3.BACK * 8.
	cob.advance(.32, [])
	field.advance(.32)
	check(field._dust != null, "Dust ended before the rise")
	check(not cob._body.disabled and absf(cob._emergence.position.y) < .001 and cob.is_shaking(),
		"Emergence stopped when player backed off")
	check(Field.release_at(0) < .25 and Field.release_at(35) - Field.release_at(0) < 1.,
		"The 36 kernels should burst out in under one second")
	cob.advance(.47, [])
	field.advance(.47)
	check(is_equal_approx(cob._animator.current_animation_position, field.age * Corn.SHAKE_SPEED),
		"Shake pose drifted away from the popcorn")
	check(field._dust == null, "Dust persisted during popcorn release")
	check(field._batch.visible_instance_count == 12, "Wrong number of released kernels")
	var replay := Field.new()
	host.add_child(replay)
	replay.start(id, at, 0., field.age, field.sector)
	if not replay._batch:
		replay._make_batch()
	check(replay._dust == null, "Late join replayed an old dust burst")
	replay.restore(2, 0)
	replay.advance(.55)
	check(replay._batch.visible_instance_count == 2 and replay._moving,
		"Late join or interruption stopped a longer flight too early")
	replay.advance(.12)
	check(not replay._moving, "Interrupted field did not settle")
	replay.queue_free()
	field.advance(.30)
	check(not field.live(0) and field.live(1), "Airborne popcorn armed too early")
	field.advance(.02)
	check(field.live(0) and not field.live(35), "Release schedule is not staggered")
	field.advance(1.14 - field.age)
	check(field._batch.visible_instance_count == 36 and not field.live(35), "Slow final kernel")
	cob.advance(Corn.RISE + 1.64 - cob.elapsed, [player])
	field.advance(2.05 - field.age)
	check(field._batch.visible_instance_count == 36 and not field._moving, "Unsettled or hidden minefield")
	check(cob._animator.current_animation == &"Waddle" and not cob.is_shaking(), "Bare walk not playing")
	for i in Field.DROPS.size():
		check(field.live(i), "Missing mine %s" % i)
	var before := cob.global_position
	for i in 18:
		cob.advance(1./60., [player])
	check(cob.global_position.z > before.z and host.popcorn[id] == field and host.popcorn.size() == 1,
		"Cob did not chase or attacked twice")
	player.global_position = at + feet + Vector3.BACK * 2.9
	cob.advance(.01, [player])
	check(not cob.is_shaking() and host.popcorn[id] == field, "Re-entering range restarted the shake")
	cob.take_sauce_hit(Vector3.INF, cob.health)
	await physics_frame
	check(cob.vanished and host.popcorn.has(id) and field.live(35), "Defeat removed the minefield")
	player.health = 100.
	player.damage_grace = 0.
	player.global_position = field.landing(2) + feet + Vector3.UP * .005
	player.velocity = Vector3.DOWN * 5.
	player.move_and_slide()
	check(player.is_on_floor(), "Player has no foot contact at mine")
	field.advance(.01)
	field.advance(.01)
	check(player.health == 100. - world.POPCORN_DAMAGE and player._pending_enemy_impact.y > 0.
		and field.consumed == 1 << 2, "Expected one damaging launch on overlapping mines")
	player.global_position = at + feet + Vector3.BACK * 8.
	check(Field.fade_scale(26.99) == 1. and Field.fade_scale(27.29) < .25
		and Field.fade_scale(29.9) < .35 and Field.fade_scale(30.) == 0., "Invalid fade")
	field.advance(Field.release_at(0) + 29.999 - field.age)
	check(field.live(0), "First mine timed out before 30s")
	field.advance(.002)
	check(not field.live(0) and field.live(35), "Expiry not measured from individual spawn")
	field.advance(1.)
	check(host.popcorn.is_empty() and player.health == 100. - world.POPCORN_DAMAGE, "Expiry damage or leaked field")
	var extra := host.add_enemy(Encounters.FIRST_KIND + Encounters.R.POPLOTE, at, true) as Corn
	world._register_enemy(extra)
	player.state = MayoPlayer.State.NORMAL
	player.global_position = at + feet + Vector3.RIGHT * 2.8
	extra.advance(.01, [player])
	if not host.popcorn.has(extra.roster_index):
		push_error("Interrupted ambush never started")
		quit(1)
		return
	var partial := host.popcorn[extra.roster_index]
	partial.set_physics_process(false)
	partial.advance(Corn.RISE + .26)
	extra.advance(Corn.RISE + .26, [player])
	extra.take_sauce_hit(Vector3.INF, extra.health)
	await physics_frame
	player.global_position = at + feet + Vector3.BACK * 8.
	partial.advance(5.)
	check(partial.limit == 4 and partial.live(0) and not partial.live(4), "Defeat didn't stop future releases")
	host.reset()
	check(host.popcorn.is_empty(), "Reset kept old mines")
	print("Texas PopLote ambush, bare chase, damage, released mines, fade and expiry: ", "PASS" if not errors else "FAIL")
	world.queue_free()
	await process_frame
	quit(1 if errors else 0)
