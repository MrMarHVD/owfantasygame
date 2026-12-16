class_name PlayerRig
extends RefCounted
## Humanoid skeleton definition for the player model (and any character that
## shares its proportions). Bone names follow Godot's SkeletonProfileHumanoid so
## animations can be retargeted later.
##
## Positions are in model space: metres, Y up, the character faces +Z, its left
## side is +X, feet on y = 0. They match the Sculta model in
## tools/sculta/player/gen_player.py (Sculta (x, y, z) -> Godot (x, z, -y)).
##
## Every bone's rest basis has +Y pointing along the bone (towards its tail) and
## +Z as close to the character's forward (or up, for bones that point forward)
## as possible. Used by tools/player/bake_player.gd and bake_animations.gd.

const ARM_ANGLE_DEG := 45.0

## name -> [parent name, head position, tail position]
const BONES := {
	"Hips": ["", Vector3(0.0, 0.965, -0.01), Vector3(0.0, 1.065, -0.02)],
	"Spine": ["Hips", Vector3(0.0, 1.065, -0.02), Vector3(0.0, 1.19, -0.02)],
	"Chest": ["Spine", Vector3(0.0, 1.19, -0.02), Vector3(0.0, 1.31, -0.02)],
	"UpperChest": ["Chest", Vector3(0.0, 1.31, -0.02), Vector3(0.0, 1.475, -0.025)],
	"Neck": ["UpperChest", Vector3(0.0, 1.475, -0.025), Vector3(0.0, 1.585, -0.01)],
	"Head": ["Neck", Vector3(0.0, 1.585, -0.01), Vector3(0.0, 1.80, -0.01)],
	"LeftShoulder": ["UpperChest", Vector3(0.025, 1.42, -0.02), Vector3(0.18, 1.425, -0.02)],
	"LeftUpperArm": ["LeftShoulder", Vector3(0.18, 1.425, -0.02), Vector3(0.38506, 1.21994, -0.02)],
	"LeftLowerArm": ["LeftUpperArm", Vector3(0.38506, 1.21994, -0.02), Vector3(0.56537, 1.03963, -0.02)],
	"LeftHand": ["LeftLowerArm", Vector3(0.56537, 1.03963, -0.02), Vector3(0.69972, 0.90528, -0.02)],
	"RightShoulder": ["UpperChest", Vector3(-0.025, 1.42, -0.02), Vector3(-0.18, 1.425, -0.02)],
	"RightUpperArm": ["RightShoulder", Vector3(-0.18, 1.425, -0.02), Vector3(-0.38506, 1.21994, -0.02)],
	"RightLowerArm": ["RightUpperArm", Vector3(-0.38506, 1.21994, -0.02), Vector3(-0.56537, 1.03963, -0.02)],
	"RightHand": ["RightLowerArm", Vector3(-0.56537, 1.03963, -0.02), Vector3(-0.69972, 0.90528, -0.02)],
	"LeftUpperLeg": ["Hips", Vector3(0.088, 0.925, -0.008), Vector3(0.100, 0.505, 0.006)],
	"LeftLowerLeg": ["LeftUpperLeg", Vector3(0.100, 0.505, 0.006), Vector3(0.105, 0.085, -0.025)],
	"LeftFoot": ["LeftLowerLeg", Vector3(0.105, 0.085, -0.025), Vector3(0.110, 0.025, 0.11)],
	"LeftToes": ["LeftFoot", Vector3(0.110, 0.025, 0.11), Vector3(0.112, 0.02, 0.195)],
	"RightUpperLeg": ["Hips", Vector3(-0.088, 0.925, -0.008), Vector3(-0.100, 0.505, 0.006)],
	"RightLowerLeg": ["RightUpperLeg", Vector3(-0.100, 0.505, 0.006), Vector3(-0.105, 0.085, -0.025)],
	"RightFoot": ["RightLowerLeg", Vector3(-0.105, 0.085, -0.025), Vector3(-0.110, 0.025, 0.11)],
	"RightToes": ["RightFoot", Vector3(-0.110, 0.025, 0.11), Vector3(-0.112, 0.02, 0.195)],
}

## Order bones are added to the Skeleton3D (parents before children).
const BONE_ORDER: Array[String] = [
	"Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
]


static func bone_head(bone_name: String) -> Vector3:
	return BONES[bone_name][1]


static func bone_tail(bone_name: String) -> Vector3:
	return BONES[bone_name][2]


static func bone_parent(bone_name: String) -> String:
	return BONES[bone_name][0]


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
