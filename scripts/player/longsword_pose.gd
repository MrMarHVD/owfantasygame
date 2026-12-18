class_name LongswordPose
extends RefCounted
## Analytic two-link IK for the armed character. Model-space solving keeps
## the hilt, damage segment and both wrists on the same physics sample.

const SWORD_SCENE := preload("res://scenes/weapons/longsword.tscn")
const CLOSED_HANDS := preload("res://assets/models/weapons/grip_hands.res")
var _rig: Skeleton3D
var _weapon: Node3D
var _axe: FellingAxe
var _using_axe := false
var chop_stop := 0.0
var _chop_recovery := LongswordMotion.new()
var _open_hands: Mesh
var _blade_base: Vector3
var _blade_tip: Vector3
var _left_grip: Vector3
var _sword := Transform3D.IDENTITY
var _pose := LongswordMotion.new()
var _previous := LongswordMotion.new()
var _action: StringName
var _transition := 1.0
var _phase := 0.0
var _speed := 0.0
var _travel := Vector3.ZERO
var _air := 0.0
var _strike_drop := 0.0
var _time := 0.0


func _init(rig: Skeleton3D) -> void:
	_rig = rig
	_chop_recovery.sample(&"chop", .67)
	var hands := rig.get_node("Hands") as MeshInstance3D
	_open_hands = hands.mesh
	hands.mesh = CLOSED_HANDS
	var attachment := BoneAttachment3D.new()
	attachment.name = "SwordHand"
	attachment.bone_name = "RightHand"
	rig.add_child(attachment)
	_weapon = SWORD_SCENE.instantiate()
	attachment.add_child(_weapon)
	_left_grip = _weapon.get_node("LeftGrip").position
	_blade_base = _weapon.get_node("BladeBase").position
	_blade_tip = _weapon.get_node("BladeTip").position
	_weapon.transform = wrist_in_sword(false).affine_inverse()
	update(&"ready", 0, Vector3.ZERO, true, 0)


func set_drawn(drawn: bool) -> void:
	_weapon.visible = drawn
	_rig.get_node("Hands").mesh = CLOSED_HANDS if drawn else _open_hands
	if not drawn:
		_rig.reset_bone_poses()


func select_axe(enabled: bool) -> void:
	_using_axe = enabled
	if enabled and not _axe:
		_axe = FellingAxe.new()
		_weapon.add_child(_axe)
	if _axe:
		_axe.visible = enabled
	_weapon.get_node("Steel").visible = not enabled


func stain_blade() -> void:
	if _using_axe:
		_axe.stain()
	else:
		_weapon.stain()


## Closed fingers curl around the palm axis with an oblique wrist angle.
func wrist_in_sword(left: bool) -> Transform3D:
	var side := 1.0 if left else -1.0
	var along := Vector3(side * 0.53, -0.848, 0).normalized()
	var out := Vector3(side * 0.848, 0.53, 0).normalized()
	var palm := Basis(out * side, Vector3.BACK, along)
	var bone := PlayerRig.rest_global("LeftHand" if left else "RightHand")
	var grip := _left_grip if left else Vector3.ZERO
	return Transform3D(palm.inverse() * bone.basis, grip - Vector3(-side * 0.040, 0.054, 0.063))


func blade_segment() -> PackedVector3Array:
	var world := _rig.global_transform * _sword
	if _using_axe:
		return PackedVector3Array([world * FellingAxe.HEEL, world * FellingAxe.TOE])
	return PackedVector3Array([world * _blade_base, world * _blade_tip])


## Choose height once at commitment so an animal moving away can still evade.
## The physical blade and the visible sword always follow the same trajectory.
func _wildlife_drop() -> float:
	var nearest := 2.85
	var drop := 0.0
	var forward := _rig.global_basis.z
	for animal: HerdAnimal in _rig.get_tree().get_nodes_in_group("wildlife"):
		if animal.state == &"death":
			continue
		var offset := animal.global_position - _rig.global_position
		var ahead := forward.dot(offset)
		if ahead > 0.0 and ahead < nearest and absf(_rig.global_basis.x.dot(offset)) < 0.85:
			nearest = ahead
			drop = clampf(1.25 - offset.y - animal.strike_height, 0.0, 1.15)
	return drop


func update(action: StringName, elapsed: float, velocity: Vector3, grounded: bool, delta: float) -> void:
	if action != _action:
		_previous = _pose
		_pose = LongswordMotion.new()
		_transition = 1.0 if _action == &"" else 0.0
		_action = action
		_strike_drop = _wildlife_drop() if action in [&"cut_left", &"cut_right", &"thrust"] else 0.0
	_transition = minf(1.0, _transition + delta / 0.085)
	# Arrest the head where it struck. Draw the bit out along the entry
	# path before recovering, instead of passing through the trunk.
	if action != &"chop" or elapsed < chop_stop:
		chop_stop = 0.0
	if chop_stop > 0.0 and elapsed < .67:
		var pull := smoothstep(chop_stop + .055, .67, elapsed)
		_pose.sample(action, chop_stop - .025 * pull)
		_pose.grip.z -= .085 * sin(PI * pull)
		_pose.blend_from(_chop_recovery, pull)
	else:
		_pose.sample(action, elapsed)
	if _strike_drop > 0.0:
		var low := _strike_drop * smoothstep(0.10, 0.32, elapsed) * (1.0 - smoothstep(0.48, 0.72, elapsed))
		_pose.elevation -= 42.0 * low
		_pose.grip.y -= 0.50 * low
		_pose.dip += 0.30 * low
	if _transition < 1:
		_pose.blend_from(_previous, smoothstep(0, 1, _transition))
	_time += delta
	var flat := Vector3(velocity.x, 0, velocity.z)
	var walk := grounded and action in [&"ready", &"guard", &"block"]
	var amount := 1.0 - exp(-delta * 17.0)
	_air = lerpf(_air, 0.0 if grounded else 1.0, amount)
	_speed = lerpf(_speed, flat.length() if walk else 0.0, amount)
	if walk and flat.length() > 0.01:
		_travel = _travel.lerp(flat.normalized(), amount)
	var stride := clampf(_speed * 0.65, 0.95, 3.65)
	_phase = fmod(_phase + delta * _speed / stride, 1.0)
	var running := clampf(_speed / 3.8, 0.0, 1.0)
	var bob := sin(_time * 2.5) * 0.005 - cos(_phase * TAU * 2.0) * running * 0.038
	var fall := smoothstep(0.17, 0.84, elapsed) if action == &"death" else 0.0
	bob *= 1.0 - fall
	var collapse := Basis(Vector3.RIGHT, -fall * PI * 0.5)
	var pivot := Vector3(0, 0.92, 0)
	var displacement := Vector3(0, -0.777 * fall * fall, -0.52 * fall)
	var root := Transform3D(collapse, pivot + displacement - collapse * pivot)
	var hips := Vector3(0, 0.926 - _pose.dip + bob, _pose.shift)
	var twist := deg_to_rad(_pose.twist)
	var lean := 0.09 + running * 0.16 + _pose.shift * 0.7
	_set_global("Hips", root * Transform3D(Basis(Vector3.UP, twist * 0.32) * PlayerRig.rest_global("Hips").basis, hips))
	for name in ["Spine", "Chest", "UpperChest", "Neck", "Head"]:
		var weight: float = {"Spine":0.55, "Chest":0.80, "UpperChest":1.0, "Neck":0.5, "Head":0.10}[name]
		var basis := Basis(Vector3.UP, twist * weight) * Basis(Vector3.RIGHT, lean * weight)
		_orient(name, collapse * basis * PlayerRig.rest_global(name).basis)

	var rotation := Basis(Vector3.UP, deg_to_rad(_pose.yaw)) * Basis(Vector3.RIGHT, deg_to_rad(90.0 - _pose.elevation))
	_sword = root * Transform3D(rotation, _pose.grip + Vector3(0, bob, 0))
	# Project a single hilt back into both arm reach spheres, preserving grip spacing.
	for iteration in 3:
		for left in [false, true]:
			var arm := "LeftUpperArm" if left else "RightUpperArm"
			var offset := (_sword * wrist_in_sword(left)).origin - _global(arm).origin
			_sword.origin += offset.limit_length(0.534) - offset
	for side in ["Left", "Right"]:
		var left: bool = side == "Left"
		var sign_x := 1.0 if left else -1.0
		var wrist := _sword * wrist_in_sword(left)
		_solve(side + "UpperArm", side + "LowerArm", wrist.origin, collapse * Vector3(sign_x * 0.72, -1, -0.38))
		_set_global(side + "Hand", wrist)
		var foot := Vector3(sign_x * 0.195, 0.075, 0.014 + sign_x * 0.13)
		var gait := fmod(_phase + (0.0 if left else 0.5), 1.0)
		var moving := smoothstep(0.0, 0.85, _speed)
		var sweep := 0.25 - gait if gait < 0.5 else smoothstep(0.5, 1.0, gait) * 0.5 - 0.25
		foot += _travel * sweep * minf(stride, 1.65) * moving
		foot.y += maxf(0, -sin(gait * TAU)) * moving * (0.09 + 0.23 * running)
		foot += Vector3(0, 0.18 + sign_x * 0.09, -0.16) * _air
		if action == &"dodge":
			var step := sin(PI * clampf(elapsed / 0.45, 0, 1))
			var lead := sign_x if absf(flat.x) >= absf(flat.z) else 1.0
			foot += flat.normalized() * step * lead * 0.22
			foot.y += step * (0.14 + 0.065 * lead)
		foot = root * foot
		_solve(side + "UpperLeg", side + "LowerLeg", foot, collapse * Vector3(sign_x * 0.25, 0, 1))
		_orient(side + "Foot", collapse * PlayerRig.rest_global(side + "Foot").basis)


func _global(bone: String) -> Transform3D:
	return _rig.get_bone_global_pose(_rig.find_bone(bone))


func _set_global(bone: String, pose: Transform3D) -> void:
	_rig.set_bone_global_pose(_rig.find_bone(bone), pose)


func _orient(bone: String, basis: Basis) -> void:
	_set_global(bone, Transform3D(basis, _global(bone).origin))


func _point(bone: String, direction: Vector3) -> void:
	var rest := PlayerRig.rest_global(bone).basis
	_orient(bone, Basis(Quaternion(rest.y, direction.normalized())) * rest)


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
