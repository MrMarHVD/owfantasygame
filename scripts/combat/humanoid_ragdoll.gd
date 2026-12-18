class_name HumanoidRagdoll
extends Node3D
## Build a Jolt puppet only on death. Bodies start in the last animated pose,
## with joints centred on the live skeleton. The skin, garments and wounds
## stay on the original bones and only the sword leaves its attachment.

const LIMB_LAYER := 1 << 4
const WORLD_MASK := 1 | 2

var _rig: Skeleton3D
var _bones: Dictionary[int, RigidBody3D] = {}
var _wrists: Array[int] = []
var _quiet := 0.0
var _velocity: Vector3


func start(rig: Skeleton3D, velocity: Vector3, impact: Vector3, point: Vector3) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_rig = rig
	_velocity = velocity.limit_length(6.5)
	var hips := _at("Hips")
	var waist := _at("Spine")
	var neck := _at("Neck")
	var head := _at("Head")
	var across := _at("RightUpperLeg").direction_to(_at("LeftUpperLeg"))
	var pelvis := _part("Hips", hips - across * 0.065, hips + across * 0.065, 0.135, 14)
	var chest := _part("Spine", waist.lerp(neck, 0.27), neck.lerp(waist, 0.21), 0.146, 24)
	var skull := _part("Neck", head, head + _pose("Head").basis.y * 0.067, 0.106, 5)
	_ball(pelvis, chest, waist, 27, 24)
	_ball(chest, skull, neck, 36, 36)

	for side in ["Left", "Right"]:
		var shoulder := _at(side + "UpperArm")
		var elbow := _at(side + "LowerArm")
		var hand := _at(side + "Hand")
		var arm := _part(side + "UpperArm", shoulder, elbow, 0.058, 2.5)
		var wrist := _part(side + "LowerArm", elbow, hand + elbow.direction_to(hand) * 0.106, 0.051, 1.8)
		_ball(chest, arm, shoulder, 96, 57)
		_hinge(arm, wrist, shoulder, elbow, hand, 136)
		_wrists.append(rig.find_bone(side + "Hand"))

		var hip := _at(side + "UpperLeg")
		var knee := _at(side + "LowerLeg")
		var ankle := _at(side + "Foot")
		var toe := _at(side + "Toes")
		var thigh := _part(side + "UpperLeg", hip.lerp(knee, 0.10), knee, 0.083, 8)
		var shin := _part(side + "LowerLeg", knee, ankle, 0.063, 4)
		var boot := _part(side + "Foot", ankle, toe + rig.global_basis.z * 0.04, 0.061, 1.4)
		# Let the heels slide out as body weight shifts onto the pelvis.
		boot.physics_material_override = PhysicsMaterial.new()
		boot.physics_material_override.friction = 0.28
		_ball(pelvis, thigh, hip, 49, 26)
		_hinge(thigh, shin, hip, knee, ankle, 126)
		_ball(shin, boot, ankle, 24, 16)

	# No weapon impulse on a delayed burn. The knees buckle under weight.
	if impact.is_zero_approx():
		chest.linear_velocity += rig.global_basis * Vector3(0.50, -0.5, 1.15)
	else:
		var offset := (point - chest.position).limit_length(0.08)
		chest.apply_impulse(impact, offset)
	_drop_sword()


func _pose(bone: String) -> Transform3D:
	return _rig.global_transform * _rig.get_bone_global_pose(_rig.find_bone(bone))


func _at(bone: String) -> Vector3:
	return _pose(bone).origin


func _part(bone: String, a: Vector3, b: Vector3, radius: float, mass_kg: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.basis = _pose(bone).basis.orthonormalized()
	body.position = a.lerp(b, 0.5)
	body.mass = mass_kg
	body.linear_velocity = _velocity
	body.angular_damp = 2.8
	body.collision_layer = LIMB_LAYER
	body.collision_mask = WORLD_MASK | LIMB_LAYER
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = a.distance_to(b) + 2.0 * radius
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.basis = body.basis.inverse() * Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	body.add_child(collider)
	add_child(body)
	_bones[_rig.find_bone(bone)] = body
	return body


func _joint(joint: Joint3D, parent: RigidBody3D, child: RigidBody3D, pivot: Vector3, axes: Basis) -> void:
	joint.transform = Transform3D(axes, pivot)
	joint.node_a = NodePath("../" + String(parent.name))
	joint.node_b = NodePath("../" + String(child.name))
	add_child(joint)


func _ball(parent: RigidBody3D, child: RigidBody3D, pivot: Vector3, swing: float, twist: float) -> void:
	var joint := ConeTwistJoint3D.new()
	joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(swing))
	joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(twist))
	var axis := pivot.direction_to(child.position)
	_joint(joint, parent, child, pivot, Basis(Quaternion(Vector3.RIGHT, axis)))


## The pole of the posed IK chain defines the hinge. Subtract the current
## flexion from both limits so a bent joint can straighten but never invert.
func _hinge(parent: RigidBody3D, child: RigidBody3D, a: Vector3, b: Vector3, c: Vector3, limit: float) -> void:
	var upper := a.direction_to(b)
	var lower := b.direction_to(c)
	var axis := lower.cross(upper)
	# Fully extended chains lose their bend plane. Bone X is perpendicular
	# to the long axis and provides the neutral hinge in that case.
	axis = parent.basis.x if axis.length_squared() < 0.000001 else axis.normalized()
	var bent := upper.angle_to(lower)
	var joint := HingeJoint3D.new()
	joint.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -bent)
	joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, maxf(deg_to_rad(limit) - bent, 0.0))
	_joint(joint, parent, child, b, Basis(Quaternion(Vector3.BACK, axis)))


func _drop_sword() -> void:
	var sword := _rig.get_node_or_null("SwordHand/Longsword") as Node3D
	if not sword:
		return
	var pose := _pose("RightHand") * sword.transform
	var start_point := pose * Vector3(0, -0.18, 0)
	var end_point: Vector3 = pose * sword.get_node("BladeTip").position
	# A flat blade can come to rest even on an incline.
	var body := RigidBody3D.new()
	body.transform = Transform3D(pose.basis, start_point.lerp(end_point, 0.5))
	var collider := CollisionShape3D.new()
	var blade := BoxShape3D.new()
	blade.size = Vector3(0.065, start_point.distance_to(end_point), 0.038)
	collider.shape = blade
	body.add_child(collider)
	body.mass = 1.5
	body.angular_damp = 2.0
	body.collision_layer = 0
	body.collision_mask = WORLD_MASK
	body.continuous_cd = true
	body.linear_velocity = _velocity + _rig.global_basis * Vector3(-1.1, 0, 0.2)
	body.angular_velocity = _rig.global_basis * Vector3(1.0, 0, 2.8)
	add_child(body)
	sword.reparent(body, false)
	sword.global_transform = pose


func _physics_process(delta: float) -> void:
	var still := true
	var local := _rig.global_basis.inverse()
	# Relax the two-handed grip as the blade drops.
	for wrist in _wrists:
		var rest := _rig.get_bone_rest(wrist).basis.get_rotation_quaternion()
		var angle := _rig.get_bone_pose_rotation(wrist).slerp(rest, 1.0 - exp(-13.0 * delta))
		_rig.set_bone_pose_rotation(wrist, angle)
	# Parents precede children. Keep bone lengths exact even under constraint
	# error at impact, when copying every body's position would stretch skin.
	for index in _bones:
		var body := _bones[index]
		if body.linear_velocity.length_squared() > 0.0025 or body.angular_velocity.length_squared() > 0.09:
			still = false
		var basis := local * body.global_basis
		var parent := _rig.get_bone_parent(index)
		if parent < 0:
			_rig.set_bone_pose_position(index, _rig.to_local(body.global_position))
		else:
			basis = _rig.get_bone_global_pose(parent).basis.inverse() * basis
		_rig.set_bone_pose_rotation(index, basis.get_rotation_quaternion())
	# A pile of limbs can otherwise keep its entire physics island awake.
	_quiet = _quiet + delta if still else 0.0
	if _quiet >= 0.3:
		for body in _bones.values():
			body.sleeping = true
		set_physics_process(false)
