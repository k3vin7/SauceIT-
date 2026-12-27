extends RefCounted
## One visual clock for the runner, fingers and both copies of the tube.
## No input sampling, stream simulation, ammo or hit detection here.
const Motion := preload("res://scripts/cast_motion.gd")
const BOTTLE := preload("res://assets/motion/SauceTube_Bottle.res")
const FILL := preload("res://assets/motion/SauceFill.res")
const END := 48.
var frame := END
var pressure := 0.
var _firing := false
var _hand := 1.
var _mix := 0.
var _hold := 0.
var _tempo: float
var _effort := 0.
var _motion: Motion
var _shot: Animation
var _body := {}
var _face := {}
var _shells: Array[MeshInstance3D] = []


func _init(bank: Motion, rig: Skeleton3D, variant: int) -> void:
	_motion = bank
	_shot = bank.get_animation(Motion.ACTION)
	_hand = -1. if variant % 2 == 0 else 1.
	_tempo = [1.18, .94, 1.04, 1.31][variant]
	var torso := rig.get_bone_parent(rig.find_bone("mixamorig_Head"))
	var channels := Motion.channels(rig,_shot)
	for j: int in channels:
		var name := String(rig.get_bone_name(j))
		if name in ["SauceTubeSocket", "SauceTubeMuzzle"] or name.begins_with("FX."):
			continue
		if j == torso or name.ends_with("Leg") or name.ends_with("Foot") or name.ends_with("Cuff"):
			_body[j] = channels[j]
		elif name == "mixamorig_Head" or not name.begins_with("mixamorig_") and name != "Root":
			_face[j] = channels[j]
	# The squeeze pose holds at frame 17. Its baked drops would freeze there
	# on top of the simulated stream, then play again on trigger release.
	var baked_drops := rig.get_node_or_null(bank.actor + "_accent") as MeshInstance3D
	if baked_drops:
		baked_drops.hide()


func fit_tube(tube: Node3D) -> void:
	for part: MeshInstance3D in tube.find_children("*","MeshInstance3D",true,false):
		if part.name not in [&"SauceFill",&"SauceTube_Bottle"]:
			continue
		var shape := (FILL if part.name == &"SauceFill" else BOTTLE) as ArrayMesh
		if part.mesh != shape:
			for surface in shape.get_surface_count():
				if not shape.surface_get_material(surface):
					shape.surface_set_material(surface,part.mesh.surface_get_material(surface))
			part.mesh = shape
		part.set_blend_shape_value(0,0.)
		_shells.append(part)


func advance(dt: float, equipped: bool, spraying: bool) -> void:
	var active := spraying and equipped
	# Start at the last squeeze before emission. Never delay a player's shot
	# waiting for the preparatory frames of the studio performance.
	if not equipped:
		frame = END
		_mix = 0.
		_effort = 0.
	elif active:
		if not _firing:
			frame = 10.
			_hold = 0.
			_effort = 0.
		frame = minf(17., frame + dt*(48. if frame<13. else 24.))
		_mix = minf(1.,_mix+dt*18.)
		# Extend the strain around the peak of the recorded take. Only the
		# actor samples adjacent frames. Grip pressure and aim stay steady.
		if frame >= 17.:
			_hold += dt * _tempo
			_effort = smoothstep(0.,.14,_hold) * (1.12*sin(_hold*TAU) + .42*sin(_hold*10.7))
	elif frame < END:
		# Allow the snap and follow-through even on a single tap.
		_effort = move_toward(_effort, 0., dt*10.)
		frame = minf(END,frame + dt*24.)
		_mix = minf(1.,_mix+dt*18.) * (1.-smoothstep(40.,48.,frame))
	_firing = active
	var next := _motion.squeeze(frame)
	if next != pressure:
		pressure = next
		for part in _shells:
			part.set_blend_shape_value(0,pressure)


func act(rig: Skeleton3D, grounded: bool) -> void:
	if _mix <= .001:
		return
	var at := (frame + _effort) / 24.
	if grounded:
		Motion.layer(rig,_shot,_body,at,_mix)
	Motion.layer(rig,_shot,_face,at,_mix)


## Both viewmodel hands and the bottle turn about the nozzle, so the tip
## remains at the aim transform. Never rotate the camera or the logical ray.
func rebound(visual: Transform3D, length: float, strength: float) -> Transform3D:
	if frame >= 26. or strength <= 0.:
		return visual
	var bounce := smoothstep(12.,15.,frame)*(1.-smoothstep(15.,19.,frame))
	bounce -= .47*smoothstep(18.,21.,frame)*(1.-smoothstep(21.,26.,frame))
	var angles := Vector3(1.91*pressure,.7*bounce,_hand*2.2*bounce)*strength*(PI/180.)
	var pivot := Vector3.FORWARD*length
	var tip := visual * pivot
	visual.basis *= Basis.from_euler(angles)
	visual.origin = tip - visual.basis*pivot
	return visual
