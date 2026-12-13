extends RefCounted
const PALM_AXIS := Vector3(0,-.155,.021)
## Shared by the world rig and camera rig. Coordinates in the bottle's +Z frame.
static func wrist(left:bool) -> Vector3:
	# Offset the two palms along the tube, with the thumb on the upper side.
	return Vector3(.305 if left else -.326,-.112,.31 if left else .048)

static func palm_frame(left:bool) -> Basis:
	var side := 1.0 if left else -1.0
	# Bring the palm forward along the tube, with the thumb above the grip.
	return Basis(Vector3.UP,-side*.55)*Basis(Vector3.RIGHT,-1.68)*Basis(Vector3.UP,side*.42)

## The open hand that wipes the face: fingers up and leaning in toward the middle of
## the face, palm back toward it, thumb out. In a +Z-forward frame, like `palm_frame`.
## The hand's own axes: fingers along -Y, a left palm facing -X, the thumb toward +Z.
static func wipe_palm(left:bool) -> Basis:
	var side := 1.0 if left else -1.0
	return Basis(Vector3.BACK,side*.26)*Basis(Vector3(0,0,side),Vector3(0,-1,0),Vector3(side,0,0))

## How far the fingers close while wiping: nearly open.
const WIPE_CURL := .15

static func curl(sk:Skeleton3D, side:String, amount:float, tube:=false) -> void:
	var s := 1.0 if side=="Left" else -1.0
	# Keep the four-finger pad attached to the palm throughout a reach.
	var mitten := sk.find_bone("mixamorig_"+side+"Mitten")
	var tip := sk.find_bone("mixamorig_"+side+"MittenTip")
	var bend := .17 if tube else .51
	var curl_tip := .14 if tube else .42
	sk.set_bone_pose_rotation(mitten,Quaternion(Vector3.BACK,-s*amount*bend))
	sk.set_bone_pose_rotation(tip,Quaternion(Vector3.BACK,-s*amount*curl_tip))
	var thumb := sk.find_bone("mixamorig_"+side+"Thumb")
	var pad := sk.find_bone("mixamorig_"+side+"ThumbPad")
	sk.set_bone_pose_position(thumb,sk.get_bone_rest(thumb).origin)
	sk.set_bone_pose_rotation(thumb,Quaternion(Vector3.BACK,-s*amount*.53))
	sk.set_bone_pose_rotation(pad,Quaternion(Vector3.BACK,s*amount*(.54 if tube else .22)))


## Each section's two deformation frames rotate together. Only their separation
## changes with reach, keeping the cross-section circular through elbow flexion.
static func fit(sk:Skeleton3D, side:String, shoulder:Vector3, elbow:Vector3, wrist_at:Vector3, palm:Basis) -> void:
	var prefix := "mixamorig_"+side
	var arm := sk.find_bone(prefix+"Arm")
	var fore := sk.find_bone(prefix+"ForeArm")
	var hand := sk.find_bone(prefix+"Hand")
	var a := sk.get_bone_global_rest(arm).origin
	var b := sk.get_bone_global_rest(fore).origin
	var c := sk.get_bone_global_rest(hand).origin
	var upper := Basis(Quaternion((b-a).normalized(),(elbow-shoulder).normalized()))
	var lower := Basis(Quaternion((c-b).normalized(),(wrist_at-elbow).normalized()))
	sk.set_bone_global_pose(arm,Transform3D(upper,shoulder))
	sk.set_bone_global_pose(sk.find_bone(prefix+"ElbowEnd"),Transform3D(upper,elbow))
	sk.set_bone_global_pose(fore,Transform3D(lower,elbow))
	sk.set_bone_global_pose(sk.find_bone(prefix+"WristEnd"),Transform3D(lower,wrist_at))
	sk.set_bone_global_pose(hand,Transform3D(palm,wrist_at))
	smooth_arm(sk,prefix)


static func _ring(sk:Skeleton3D, prefix:String, k:int) -> int:
	return sk.find_bone(prefix+("Carpal"+str(k-9) if k>=9 else "Bend"+str(k)))

## Carry the palm frame back along the centreline. Independent shortest-arc
## rotations from bind pose can flip halfway round the arm when aiming high.
static func smooth_arm(sk:Skeleton3D, prefix:String) -> void:
	var arm := sk.find_bone(prefix+"Arm")
	var fore := sk.find_bone(prefix+"ForeArm")
	var hand := sk.find_bone(prefix+"Hand")
	var shoulder := sk.get_bone_global_pose(arm).origin
	var elbow := sk.get_bone_global_pose(fore).origin
	var palm := sk.get_bone_global_pose(hand)
	var wrist_at := palm.origin
	var incoming := (elbow-shoulder).normalized()
	var outgoing := (wrist_at-elbow).normalized()
	var palm_axis := PALM_AXIS.normalized()
	var start := elbow-incoming*minf(.245,.43*shoulder.distance_to(elbow))
	var end := elbow+outgoing*minf(.248,.46*elbow.distance_to(wrist_at))
	var wrist_start := wrist_at-outgoing*minf(.155,.36*elbow.distance_to(wrist_at))
	var wrist_end := wrist_at+palm.basis*palm_axis*.101
	var previous := palm.basis*palm_axis
	var rotation := palm.basis
	var rest_axis := palm_axis
	var ring_poses:Array[Transform3D]=[]
	var axes:Array[Vector3]=[]
	for k in range(15,-1,-1):
		var carpal := k>=9
		var t := (k-9)/6.0 if carpal else k/8.0
		var p0 := wrist_start if carpal else start
		var p1 := wrist_at if carpal else elbow
		var p2 := wrist_end if carpal else end
		var bone := _ring(sk,prefix,k)
		var a := p0.lerp(p1,t)
		var b := p1.lerp(p2,t)
		var tangent := (b-a).normalized()
		if tangent.is_zero_approx():
			tangent=previous
		var bind := sk.get_bone_global_rest(bone).origin
		var next := sk.get_bone_global_rest(_ring(sk,prefix,k+1)).origin if k<15 else bind+palm_axis*.04
		var prev := sk.get_bone_global_rest(_ring(sk,prefix,k-1)).origin if k>0 else bind-(next-bind)
		var axis := (next-prev).normalized()
		rotation = Basis(Quaternion(previous,tangent))*rotation*Basis(Quaternion(axis,rest_axis))
		ring_poses.push_front(Transform3D(rotation.orthonormalized(),a.lerp(b,t)))
		axes.push_front(tangent)
		previous=tangent
		rest_axis=axis
	# Spread forearm roll over the full sleeve-to-palm span.
	var upper := sk.get_bone_global_pose(arm).basis
	var from := (rotation.z.slide(incoming)).normalized()
	var to := (upper.z.slide(incoming)).normalized()
	var roll := from.signed_angle_to(to,incoming)
	for k in 16:
		var pose := ring_poses[k]
		pose.basis=Basis(axes[k],roll*(1.0-k/15.0))*pose.basis
		sk.set_bone_global_pose(_ring(sk,prefix,k),pose)
