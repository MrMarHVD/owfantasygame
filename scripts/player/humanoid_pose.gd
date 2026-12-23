class_name HumanoidPose
extends RefCounted
## Model-space skeleton controls shared by procedural combat poses.
var _rig: Skeleton3D


func _init(rig: Skeleton3D) -> void:
	_rig = rig


func _global(bone: String) -> Transform3D:
	return _rig.get_bone_global_pose(_rig.find_bone(bone))


func _set_global(bone: String, pose: Transform3D) -> void:
	_rig.set_bone_global_pose(_rig.find_bone(bone), pose)


func _orient(bone: String, basis: Basis) -> void:
	_set_global(bone, Transform3D(basis, _global(bone).origin))


func _point(bone: String, direction: Vector3) -> void:
	var rest := PlayerRig.rest_global(bone).basis
	_orient(bone, Basis(Quaternion(rest.y, direction.normalized())) * rest)


## Place a two-bone chain within reach, bending towards the pole.
func _solve(upper: String, lower: String, target: Vector3, pole: Vector3) -> void:
	var a := PlayerRig.bone_head(upper).distance_to(PlayerRig.bone_tail(upper))
	var b := PlayerRig.bone_head(lower).distance_to(PlayerRig.bone_tail(lower))
	var origin := _global(upper).origin
	var axis := origin.direction_to(target)
	var d := clampf(origin.distance_to(target), absf(a - b) + 0.001, a + b - 0.0001)
	var projection := (a*a - b*b + d*d) / (2.0*d)
	var bend := pole.slide(axis).normalized()
	var joint := origin + axis * projection + bend * sqrt(maxf(0.0, a*a - projection*projection))
	_point(upper, joint - origin)
	_point(lower, origin + axis*d - joint)
