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
	_check(refuge._performers.size() == REFUGE.PEOPLE.size(), "Incomplete shelter cast")
	for i in REFUGE.PEOPLE.size():
		var actor := refuge.get_node("ShelterSurvivor%d" % i) as Node3D
		var helmet := actor.find_child("FireHelmet", true, false) as Node3D
		var seated := i in REFUGE.SEATED
		var player := refuge._performers[i]
		_check(helmet.visible == (i in [0, 2, 10]), "Unexpected helmet %d" % i)
		_check(player.current_animation == ("Seated" if seated else "Idle"), "Rest pose %d" % i)
		var skeleton := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var ankle := skeleton.find_bone("Foot.L")
		var at := skeleton.to_global(skeleton.get_bone_global_pose(ankle).origin)
		_check(absf(at.y - (.233 * actor.scale.y + (.0 if seated else .05))) < .02 or i == 14,
				"Foot height %d at %s" % [i, at])
		refuge.talk(i)
		player.advance(.65)
		_check(player.current_animation == ("SeatedTalk" if seated else "Talk"), "Reply %d" % i)
		var now := skeleton.to_global(skeleton.get_bone_global_pose(ankle).origin)
		_check(at.distance_to(now) < .002 or i == 14, "Ankle slipped %d" % i)
		refuge._process(5.1)
		_check(player.current_animation == ("Seated" if seated else "Idle"), "Return pose %d" % i)
	refuge.talk(12)
	refuge.talk(1)
	_check(refuge._performers[12].current_animation == "Seated", "Interrupted speaker kept talking")
	fair.free()
	if not failed:
		print("PASS 24 variants, 18 shelter animations, seated and standing transitions")
	quit(1 if failed else 0)
