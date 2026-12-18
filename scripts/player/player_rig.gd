class_name PlayerRig
extends RefCounted
## Humanoid skeleton definition for the player model (and any character that
## shares its proportions). Bone names follow Godot's SkeletonProfileHumanoid so
## animations can be retargeted later.
##
## Positions are in model space: metres, Y up, the character faces +Z, its left
## side is +X, feet on y = 0. They are derived from the joint centres that
## tools/sculta/player/gen_player.py writes next to the model
## (assets/models/player/player_joints.json, MakeHuman joint helpers after
## morphing, re-posing and scaling), so the skeleton always matches the mesh.
##
## Every bone's rest basis has +Y pointing along the bone (towards its tail) and
## +Z as close to the character's forward (or up, for bones that point forward)
## as possible. Used by tools/player/bake_player.gd and bake_animations.gd.

const JOINTS_PATH := "res://assets/models/player/player_joints.json"

## Hip joint centres: MakeHuman puts them at the pelvis bone height; the femoral
## heads sit lower (about 5 cm above the crotch) and closer together, which is
## where the thighs actually pivot.
const HIP_JOINT_HEIGHT := 0.955
const HIP_JOINT_HALF_WIDTH := 0.095

## name -> [parent name, head position, tail position]; built from the joints file.
static var _bones := {}


static func _joint(joints: Dictionary, joint_name: String) -> Vector3:
	var values: Array = joints[joint_name]
	return Vector3(values[0], values[1], values[2])


static func _ensure_bones() -> void:
	if not _bones.is_empty():
		return
	var joints: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(JOINTS_PATH))
	var j := func(joint_name: String) -> Vector3: return _joint(joints, joint_name)
	_bones["Hips"] = ["", j.call("pelvis"), j.call("spine-4")]
	_bones["Spine"] = ["Hips", j.call("spine-4"), j.call("spine-2")]
	_bones["Chest"] = ["Spine", j.call("spine-2"), j.call("spine-1")]
	_bones["UpperChest"] = ["Chest", j.call("spine-1"), j.call("neck")]
	_bones["Neck"] = ["UpperChest", j.call("neck"), j.call("head")]
	_bones["Head"] = ["Neck", j.call("head"), j.call("head-2")]
	for side in ["Left", "Right"]:
		var s := "l-" if side == "Left" else "r-"
		var sign := 1.0 if side == "Left" else -1.0
		var pivot: Vector3 = j.call(s + "eye-pivot")
		var gaze: Vector3 = j.call(s + "eye-target") - j.call(s + "eye")
		_bones[side + "Eye"] = ["Head", pivot, pivot + gaze.normalized() * 0.0122]
		var upper_leg: Vector3 = j.call(s + "upper-leg")
		var hip := Vector3(sign * HIP_JOINT_HALF_WIDTH, HIP_JOINT_HEIGHT, upper_leg.z)
		_bones[side + "Shoulder"] = ["UpperChest", j.call(s + "clavicle"), j.call(s + "shoulder")]
		_bones[side + "UpperArm"] = [side + "Shoulder", j.call(s + "shoulder"), j.call(s + "elbow")]
		_bones[side + "LowerArm"] = [side + "UpperArm", j.call(s + "elbow"), j.call(s + "hand")]
		_bones[side + "Hand"] = [side + "LowerArm", j.call(s + "hand"), j.call(s + "finger-3-4")]
		_bones[side + "UpperLeg"] = ["Hips", hip, j.call(s + "knee")]
		_bones[side + "LowerLeg"] = [side + "UpperLeg", j.call(s + "knee"), j.call(s + "ankle")]
		_bones[side + "Foot"] = [side + "LowerLeg", j.call(s + "ankle"), j.call(s + "foot-1")]
		_bones[side + "Toes"] = [side + "Foot", j.call(s + "foot-1"), j.call(s + "foot-2")]


## Order bones are added to the Skeleton3D (parents before children).
const BONE_ORDER: Array[String] = [
	"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
	"LeftEye", "RightEye",
]


static func bone_head(bone_name: String) -> Vector3:
	_ensure_bones()
	return _bones[bone_name][1]


static func bone_tail(bone_name: String) -> Vector3:
	_ensure_bones()
	return _bones[bone_name][2]


static func bone_parent(bone_name: String) -> String:
	_ensure_bones()
	return _bones[bone_name][0]


## Angle of the rest-pose upper arm below horizontal, in degrees.
static func arm_angle_deg() -> float:
	var direction := bone_tail("LeftUpperArm") - bone_head("LeftUpperArm")
	return rad_to_deg(atan2(-direction.y, direction.x))


## Global (model-space) rest transform of a bone: origin at its head, +Y along the bone.
static func rest_global(bone_name: String) -> Transform3D:
	var head := bone_head(bone_name)
	var y_axis := (bone_tail(bone_name) - head).normalized()
	var reference := Vector3.BACK  # +Z, the character's forward
	if absf(y_axis.dot(reference)) > 0.8:
		reference = Vector3.UP
	var x_axis := y_axis.cross(reference).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Transform3D(Basis(x_axis, y_axis, z_axis), head)


## Rest transform relative to the parent bone (what Skeleton3D stores as bone rest).
static func rest_local(bone_name: String) -> Transform3D:
	var parent := bone_parent(bone_name)
	if parent.is_empty():
		return rest_global(bone_name)
	return rest_global(parent).affine_inverse() * rest_global(bone_name)


static func build_skeleton() -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	for bone_name in BONE_ORDER:
		var index := skeleton.add_bone(bone_name)
		var parent := bone_parent(bone_name)
		if not parent.is_empty():
			skeleton.set_bone_parent(index, skeleton.find_bone(parent))
		var rest := rest_local(bone_name)
		skeleton.set_bone_rest(index, rest)
		skeleton.set_bone_pose(index, rest)
	return skeleton
