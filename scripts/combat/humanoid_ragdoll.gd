class_name HumanoidRagdoll
extends Node3D
## Build a Jolt puppet only on death. Bodies start in the last animated pose,
## with joints centred on the live skeleton. The skin, garments and wounds
## stay on the original bones while held equipment falls independently.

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
	_drop_weapons()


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


func _drop_weapons() -> void:
	for path in [^"SwordHand/Longsword", ^"SwordHand/Shortsword", ^"SwordHand/Battleaxe",
			^"ShieldHand/Shield", ^"Bow"]:
		var item := _rig.get_node_or_null(path) as Node3D
		if not item or not item.is_visible_in_tree():
			continue
		# Attachments can lag behind a pose written in this physics tick.
		var attachment := item.get_parent() as BoneAttachment3D
		var pose := _pose(attachment.bone_name) * item.transform if attachment else item.global_transform
		var body := RigidBody3D.new()
		body.transform = pose
		if item.name == &"Bow":
			item.set_draw(Vector3(0, 0, -0.16))
			var arrow := _rig.get_node_or_null("Arrow") as Node3D
			if arrow:
				arrow.hide()
		_shape_weapon(body, item)
		var left := item.name in [&"Shield", &"Bow"]
		var outward := 1.0 if left else -1.0
		body.angular_damp = 2.0
		body.collision_layer = 0
		body.collision_mask = WORLD_MASK
		body.continuous_cd = true
		body.linear_velocity = _velocity + _rig.global_basis * Vector3(outward * 1.1, 0, 0.2)
		body.angular_velocity = _rig.global_basis * Vector3(1.0, 0, -outward * 2.8)
		add_child(body)
		item.reparent(body, false)
		item.transform = Transform3D.IDENTITY


## Compound shapes in grip space let Jolt derive the centre of mass.
func _shape_weapon(body: RigidBody3D, item: Node3D) -> void:
	match item.name:
		&"Bow":
			body.mass = 0.85
			_box(body, Vector3.ZERO, Vector3(0.04, 0.62, 0.04))
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0, side * 0.54, -0.09), Vector3(0.035, 0.49, 0.032), -side * 0.37)
		&"Shield":
			# Broad curved rim, raised boss and rear grip.
			body.mass = 3.4
			_box(body, Vector3(0, -0.04, 0.074), Vector3(0.58, 0.76, 0.043))
			_box(body, Vector3(0, 0, 0.12), Vector3(0.17, 0.17, 0.074))
			_box(body, Vector3(0, 0, 0.024), Vector3(0.035, 0.21, 0.08))
		&"Battleaxe":
			# Separate head and haft put the balance towards the cutting end.
			body.mass = 2.35
			_box(body, Vector3(0, 0.24, 0), Vector3(0.046, 1.28, 0.042))
			_box(body, Vector3(-0.044, 0.762, 0), Vector3(0.34, 0.30, 0.064))
		_:
			if not item.get_node("Steel").visible: # Felling axe on the longsword grip.
				body.mass = 1.8
				_box(body, Vector3(0, 0.27, 0), Vector3(0.05, 1.02, 0.04))
				_box(body, Vector3(-0.045, 0.70, 0), Vector3(0.26, 0.196, 0.07))
			else:
				var tip: float = item.get_node("BladeTip").position.y
				var pommel := -0.12 if item.name == &"Shortsword" else -0.18
				body.mass = 0.92 if item.name == &"Shortsword" else 1.5
				_box(body, Vector3.UP * (tip + pommel) * 0.5, Vector3(0.065, tip - pommel, 0.038))


func _box(body: RigidBody3D, center: Vector3, size: Vector3, tilt := 0.0) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = center
	collider.rotation.x = tilt
	body.add_child(collider)


func _physics_process(delta: float) -> void:
	var still := true
	var local := _rig.global_basis.inverse()
	# Relax the grip as the blade drops.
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
