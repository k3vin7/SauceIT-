extends SceneTree

const HUMANS := preload("res://scripts/human_models.gd")
const REFUGE := preload("res://scripts/texas_fair_refuge.gd")
const FAIR := preload("res://scripts/texas_fair.gd")

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func _run() -> void:
	for role in HUMANS.ROLES:
		for look in range(1, 4):
			var actor := HUMANS.make(role, look)
			_check(not actor.find_child("FireHelmet", true, false).visible, "Unexpected default helmet")
			var height := HUMANS.CHILD_SCALE if HUMANS.is_child(role) else 1.0
			_check(is_equal_approx(actor.scale.y, height), "Wrong height for " + role)
			var player := actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
			for clip in ["Idle", "Seated", "Talk", "SeatedTalk", "Panic", "Cheer", "Sip", "Throw"]:
				var anim := player.get_animation(clip) if player.has_animation(clip) else null
				_check(anim != null and anim.loop_mode == Animation.LOOP_LINEAR,
						"%s %d missing loop %s" % [role, look, clip])
			actor.free()

	var fair := FAIR.new()
	fair.staged_loading = true
	root.add_child(fair)
	var refuge := REFUGE.new()
	fair.add_child(refuge)
	refuge.build(fair)
	# The shelter now mounts its dialogue separately, after building the room.
	var dialogue := CanvasLayer.new()
	fair.add_child(dialogue)
	refuge.build_dialogue(dialogue)
	_check(refuge._performers.size() == REFUGE.PEOPLE.size(), "Incomplete shelter cast")
	for i in REFUGE.PEOPLE.size():
		var actor := refuge.get_node("ShelterSurvivor%d" % i) as Node3D
		var helmet := actor.find_child("FireHelmet", true, false) as Node3D
		var seated := i in REFUGE.SEATED
		_check(not actor.find_child("BeerMug", true, false).visible, "Floating mug %d" % i)
		var player := refuge._performers[i]
		_check(helmet.visible == (i in [0, 2, 10]), "Unexpected helmet %d" % i)
		_check(player.current_animation == ("Seated" if seated else "Idle"), "Rest pose %d" % i)
		var skeleton := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var ankle := skeleton.find_bone("Foot.L")
		var at := skeleton.to_global(skeleton.get_bone_global_pose(ankle).origin)
		var floor_y: float = 0. if seated else REFUGE.PEOPLE[i][3].y
		var swinging := seated and HUMANS.is_child(REFUGE.PEOPLE[i][1])
		if swinging:
			floor_y = .71 - actor.scale.y * .616
		_check(absf(at.y - (.233 * actor.scale.y + floor_y)) < .02,
				"Foot height %d at %s" % [i, at])
		refuge.talk(i)
		player.advance(.65)
		_check(player.current_animation == ("SeatedTalk" if seated else "Talk"), "Reply %d" % i)
		var now := skeleton.to_global(skeleton.get_bone_global_pose(ankle).origin)
		if swinging:
			for frame in 48:
				player.seek(frame/24.,true)
				var knee := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Shin.L")).origin)
				var toe := skeleton.to_global(skeleton.get_bone_global_pose(ankle).origin)
				_check(knee.y > .74 and absf(knee.x) < 21.33, "Knee inside bench")
				_check(toe.y > .39 and absf(toe.x) < 21.33, "Foot inside bench")
		else:
			_check(at.distance_to(now) < .002, "Ankle slipped %d" % i)
		refuge._process(8.1)
		_check(player.current_animation == ("Seated" if seated else "Idle"), "Return pose %d" % i)
	refuge.talk(12)
	_check(refuge._performers[12].current_animation == "SeatedTalk", "Seated gesture did not start")
	refuge.talk(1)
	_check(refuge._performers[12].current_animation == "Seated", "Interrupted speaker kept talking")
	refuge.dismiss()
	_check_serving(refuge)
	fair.free()
	if not failed:
		print("PASS 24 variants, 18 shelter animations, seated replies, serving and dialogue priority")
	quit(1 if failed else 0)


func _check_serving(refuge: REFUGE) -> void:
	var serving := refuge._serving
	var near := Vector3(-8.6, 1., REFUGE.SERVING_EDGE + 1.)
	refuge.update_listener(near,false)
	_check(not serving.is_processing(), "Disabled visit triggered cook")
	refuge.update_listener(near,true)
	_check(serving.is_processing() and serving._cook.current_animation == &"Serve" \
			and serving._child.current_animation == &"Serve", "Missing shared performance")
	for i in 46:
		for player in [serving._cook, serving._child]:
			player.seek(i/24.,true)
		serving._process(0.)
		if i == 10:
			_check(serving._looks[0].active and not serving._looks[1].active, "Child reacted too early")
		if i == 23:
			var tip := serving._rig.to_global(serving._rig.get_bone_global_pose(serving._spoon) * serving._local_tip)
			_check(serving._carrot.global_position.distance_to(tip) < .002, "Carrot missed spoon")
		if i == 30:
			_check(serving._carrot.position.y > serving._launch.y and serving._looks[1].active, "Missed flight")
		if i == 40:
			_check(serving._carrot.position.distance_to(serving._landing) < .002 \
					and not serving._carrot.visible, "Carrot missed soup")
		if i == 43:
			_check(serving._drops[0].visible, "Missing splash")
	refuge.talk(7)
	_check(not serving.visible and not serving.is_processing() and not serving._looks[1].active \
			and serving._child.current_animation == &"Talk" and serving._cook.current_animation == &"Idle",
			"Serving interrupted dialogue")
	refuge.dismiss()
	refuge.update_listener(near,true)
	_check(not serving.is_processing(), "Performance replayed without leaving")
	refuge.update_listener(near+Vector3(10,0,0), true)
	refuge.update_listener(near,true)
	_check(serving.is_processing(), "Serving did not rearm")
	refuge.leave_sector()
	_check(not serving.is_processing() and not serving._looks[0].active, "Stale serving pose")
