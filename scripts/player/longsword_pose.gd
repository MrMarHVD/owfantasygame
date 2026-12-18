class_name LongswordPose
extends RefCounted
## Analytic two-link IK for the armed character. Model-space solving keeps
## the hilt, damage segment and both wrists on the same physics sample.

const SWORD_SCENE := preload("res://scenes/weapons/longsword.tscn")
const CLOSED_HANDS := preload("res://assets/models/weapons/grip_hands.res")
const STRIKES := {
	&"cut_left": Combatant.MOVES[0], &"cut_right": Combatant.MOVES[1], &"thrust": Combatant.MOVES[2],
	&"spin": Combatant.SPIN, &"heavy": Combatant.HEAVY,
	&"running_cut": Combatant.RUNNING_CUT, &"plunge": Combatant.PLUNGE,
}
var first_person := false
var _rig: Skeleton3D
var _weapon: Node3D
var _axe: FellingAxe
var _using_axe := false
var chop_stop := 0.0
var _crosscut := false
var _crosscut_reach := 0.0
var _chop_recovery := LongswordMotion.new()
var _open_hands: Mesh
var _blade_base: Vector3
var _blade_tip: Vector3
var _left_grip: Vector3
var _sword := Transform3D.IDENTITY
var _pose := LongswordMotion.new()
var _previous := LongswordMotion.new()
var _from_ready := false
var _action: StringName
var _last_elapsed := 0.0
var _transition := 1.0
var _incline := 0.0
var _advance := 0.0
var _turn := 0.0
var _interrupted_turn := 0.0
var _step_direction := Vector3.ZERO
var _impact := Vector3.ZERO
var _link := LongswordMotion.new()
var _link_time := 0.0
var _rising_cut := false
var _phase := 0.0
var _speed := 0.0
var _travel := Vector3.ZERO
var _air := 0.0
var _strike_drop := 0.0
var _time := 0.0
var _carry_velocity := Vector3.ZERO
var _momentum := Vector3.ZERO
var _last_yaw := 0.0
var _turn_lag := 0.0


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
	var nearest := 3.35 if _action == &"running_cut" else 2.85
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


## Inertia is the difference between two low-pass responses. It changes
## sign on braking and disappears at constant velocity. Track facing
## separately because turning in place has no translational velocity.
func _carry(flat: Vector3, grounded: bool, delta: float, weight: float) -> void:
	var facing := _rig.global_basis.z
	var yaw := atan2(facing.x, facing.z)
	var turn := angle_difference(_last_yaw, yaw) / delta if delta > 0 else 0.0
	_last_yaw = yaw
	_turn_lag = lerpf(_turn_lag, clampf(turn / 4.0, -1, 1), 1.0 - exp(-delta * 11.0))
	var target := flat.limit_length(6.5) if grounded and _action == &"ready" else Vector3.ZERO
	_carry_velocity = _carry_velocity.lerp(target, 1.0 - exp(-delta * 15.0))
	_momentum = _momentum.lerp(_carry_velocity, 1.0 - exp(-delta * 6.0))
	if weight <= 0.0:
		return
	var inertia := ((_momentum - _carry_velocity) / 3.2).limit_length(1.0)
	var speed := _carry_velocity.length()
	var walk := smoothstep(0.0, 1.5, speed)
	var run := smoothstep(1.4, 3.8, speed)
	var sprint := smoothstep(3.8, 6.5, speed)
	var side := clampf(_carry_velocity.x / 3.8, -1, 1)
	var back := smoothstep(0.0, 3.0, -_carry_velocity.z)
	var breath := sin(_time * 2.45)
	var cycle := TAU * _phase
	var swing := sin(cycle - 0.38) * walk
	var rise := sin(2.0 * cycle - 0.72) * walk
	var trail := inertia.x - _turn_lag
	# Lower and shorten the carry as the stride opens. Keep the point
	# clear of the legs while the hands counterbalance the lead foot.
	var x := 0.01 * breath - 0.027 * run - 0.024 * sprint + 0.031 * swing + 0.038 * trail
	var y := 0.009 * breath - 0.048 * walk - 0.084 * run - 0.055 * sprint + 0.018 * rise
	var z := -0.035 * run - 0.03 * sprint + 0.044 * inertia.z + 0.013 * rise
	# Keep the steel to the right of the sight line in the eye camera.
	# Offset the actual two-handed grip, fading before contact.
	if first_person:
		x -= .074
		y += .135
		z += .078
		_pose.elevation -= weight * (14.0 - 12.0 * run)
		_pose.yaw -= weight * (14.0 - 10.0 * run)
	_pose.grip += Vector3(x, y, z) * weight
	_pose.yaw += weight * (2.3 * breath - 8 * walk - 16 * run - 17 * sprint
			+ 10 * side + 15 * trail + (3 + 3 * run) * swing)
	_pose.elevation += weight * (1.7 * cos(_time * 2.45) - 6 * walk - 14 * run
			- 9 * sprint + 8 * back - 8 * inertia.z + (2 + 2 * run) * rise)
	_pose.twist += weight * (5 * swing + 7 * side - 10 * run - 7 * sprint - 6 * _turn_lag)
	_pose.dip += weight * (0.014 * walk + 0.026 * run + 0.016 * sprint)
	_pose.shift += weight * (0.02 * run + 0.024 * sprint - 0.032 * inertia.z)


func _over_log() -> bool:
	# Choose the stroke once. Only actual contact can split a section.
	for dist in [1.02, .87, 1.17, .72, 1.32]:
		var start := _rig.to_global(Vector3(0,2.0,dist))
		var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN*2.7, 2)
		var hit := _rig.get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.collider.is_in_group("logs"):
			var body: CollisionObject3D = hit.collider
			var shape := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape3D
			var axis := shape.global_basis.y
			var offset := shape.global_position - _rig.global_position
			var forward := _rig.global_basis.z
			var across := forward.slide(axis)
			var reach := offset.dot(across) / maxf(.01, across.length_squared())
			_crosscut_reach = clampf(reach - 1.05, -.27, .19)
			return true
	return false


## Follow the incoming edge in defender space. The shoulders turn first,
## then the hands trail and the knees absorb the weight before recovery.
func _flinch(t: float) -> Vector3:
	_pose.sample(&"ready", 0.0)
	var release := 1.0 - smoothstep(.105, Combatant.DURATION[&"hit"], t)
	var shock := smoothstep(.0, .051, t) * (1.0 - smoothstep(.063, .265, t))
	var settle := smoothstep(.016, .106, t) * release
	var down := maxf(-_impact.y, 0)
	_pose.twist += 39.0 * _impact.x * shock
	_pose.dip += (.055 + .158 * down) * settle
	_pose.shift += (.13 * _impact.z - .036) * settle
	_pose.grip += Vector3(.162 * _impact.x, -.043 - .17 * down, .09 * _impact.z) * settle
	_pose.yaw += 54.0 * _impact.x * settle
	_pose.elevation -= (18.0 + 29.0 * down) * settle
	return _impact * shock


## Wind the pelvis ahead of the shoulders, then brake before the arms.
func _hip_lead(action: StringName, t: float) -> float:
	if action == &"running_cut":
		return 17 * smoothstep(.14, .25, t) * (1 - smoothstep(.25, .40, t))
	if action == &"spin":
		return -19 * smoothstep(.08, .24, t) * (1 - smoothstep(.45, .64, t))
	if action == &"heavy":
		return 13 * smoothstep(.32, .51, t) * (1 - smoothstep(.51, .76, t))
	if action == &"plunge":
		return -15 * smoothstep(.15, .31, t) * (1 - smoothstep(.31, .49, t))
	if action == &"thrust":
		return 14 * smoothstep(0.25, 0.35, t) * (1 - smoothstep(0.35, 0.49, t))
	if action == &"cut_left" or action == &"cut_right":
		var side := 1.0 if action == &"cut_left" else -1.0
		t += 0.02 if side < 0 else 0.0
		var load := 8 * smoothstep(0, 0.10, t) * (1 - smoothstep(0.10, 0.205, t))
		var drive := 16 * smoothstep(0.176, 0.304, t) * (1 - smoothstep(0.304, 0.455, t))
		return side * (load - drive)
	return 0.0


func update(action: StringName, elapsed: float, velocity: Vector3, grounded: bool, delta: float,
		follow_up: StringName = &"", opponent: Node3D = null) -> void:
	var attack: MoveDef = STRIKES.get(action)
	if action != _action or elapsed < _last_elapsed:
		_interrupted_turn = wrapf(_turn, -PI, PI)
		_previous = _pose
		_pose = LongswordMotion.new()
		_transition = 1.0 if _action == &"" else 0.0
		_from_ready = _action == &"ready"
		_rising_cut = not first_person and _action == &"cut_left" and action == &"cut_right" and _link_time > 0
		_action = action
		_crosscut = action == &"chop" and _over_log()
		if action == &"chop":
			_chop_recovery.sample(&"crosscut" if _crosscut else &"chop", .67)
		# Overhead blows already cut through the full target height.
		var low_target := attack and attack != Combatant.HEAVY and attack != Combatant.PLUNGE
		_strike_drop = _wildlife_drop() if low_target and (not opponent or opponent is HerdAnimal) else 0.0
		_link_time = 0.0
		_advance = 0.0
		_incline = 0.0
		_step_direction = Vector3.ZERO
		_impact = Vector3.ZERO
		if action == &"hit" and not first_person and not _using_axe:
			var fighter := _rig.get_node_or_null("../../Combatant") as Combatant
			if fighter and not (opponent and opponent.is_in_group("player") and opponent.first_person):
				_impact = _rig.global_basis.inverse() * fighter.hit_sweep
	_last_elapsed = elapsed
	# Rotate the entire skeleton, IK poles and weapon under the controller's
	# fixed facing. A blow during the turn must unwind rather than snap.
	_turn = _interrupted_turn * (1.0 - smoothstep(0, .20, elapsed))
	if action == &"spin":
		_turn -= TAU * smoothstep(.17, .64, elapsed)
	var fast := action in [&"parry", &"hit", &"block"]
	_transition = minf(1.0, _transition + delta / (0.055 if fast else 0.085))
	# Arrest the head where it struck. Draw the bit out along the entry
	# path before recovering, instead of passing through the trunk.
	if action != &"chop" or elapsed < chop_stop:
		chop_stop = 0.0
	var flinch := Vector3.ZERO
	var clip := &"crosscut" if _crosscut else action
	if _rising_cut:
		clip = &"rising_cut"
	if chop_stop > 0.0 and elapsed < .67:
		var pull := smoothstep(chop_stop + .055, .67, elapsed)
		_pose.sample(clip, chop_stop - .025 * pull)
		_pose.grip.z -= .085 * sin(PI * pull)
		_pose.blend_from(_chop_recovery, 1.0 - pull)
	elif not _impact.is_zero_approx():
		flinch = _flinch(elapsed)
	else:
		_pose.sample(clip, elapsed)
	if _crosscut:
		var t := minf(elapsed, chop_stop) if chop_stop > 0 else elapsed
		var carry_out := 1.0 - smoothstep(.51,.67,elapsed)
		_pose.grip.z += _crosscut_reach * smoothstep(.22,.35,t) * carry_out
		_pose.grip.z += (-.17*smoothstep(.285,.35,t) + .36*smoothstep(.39,.455,t))*carry_out
	_time += delta
	var flat := Vector3(velocity.x, 0, velocity.z)
	var carry := 1.0 if action == &"ready" else 0.0
	if _from_ready and (attack or action == &"dodge"):
		carry = 1.0 - smoothstep(0.0, 0.13, elapsed)
	_carry(flat, grounded, delta, carry)
	var aim := 0.0
	if attack:
		var end := attack.wind_up + attack.active
		aim = smoothstep(.05, attack.wind_up, elapsed) * (1.0 - smoothstep(end, attack.duration(), elapsed))
	if _strike_drop > 0.0:
		var low := _strike_drop * aim
		if attack == Combatant.RUNNING_CUT or _rising_cut:
			# Lower the rising cut as it crosses the animal. Avoid
			# sweeping through the ground during the low chamber.
			low *= smoothstep(attack.wind_up - .02, attack.wind_up + .07, elapsed)
		_pose.elevation -= 42.0 * low
		_pose.grip.y -= 0.50 * low
		_pose.dip += 0.30 * low
	# Attacks start from READY already. A second ease here hid input
	# during the first few frames and delayed visible anticipation.
	if _transition < 1 and not ((attack or action == &"dodge") and _from_ready):
		_pose.blend_from(_previous, smoothstep(0, 1, _transition))
	# Redirect the recovery into the next chamber without advancing
	# contact or snapping the hilt back to neutral between cuts.
	if follow_up != &"":
		_link_time += delta
		var rising := not first_person and action == &"cut_left" and follow_up == &"cut_right"
		_link.sample(&"rising_cut" if rising else follow_up, Combatant.LINK)
		_pose.blend_from(_link, 1.0 - smoothstep(0.0, 0.15, _link_time))
	var dodge := 0.0
	if attack:
		# Aim across slopes during preparation only. Freeze before impact
		# so a jump or sidestep still evades the visible weapon.
		if opponent and not opponent is HerdAnimal and grounded and elapsed < attack.wind_up and (not opponent is CharacterBody3D or opponent.is_on_floor()):
			var offset := _rig.to_local(opponent.global_position)
			var range_m := Vector2(offset.x, offset.z).length()
			if offset.z > 0.6 * range_m and range_m < 2.8:
				_incline = clampf(atan2(offset.y, range_m), -0.46, 0.40)
		if action == &"plunge" or action == &"heavy":
			# The descending blade covers the full target height. Preserve
			# its high chamber and leave room for the elbows at the bottom.
			var drive := smoothstep(attack.wind_up, attack.wind_up + .08, elapsed)
			aim *= drive * (1.0 - smoothstep(attack.wind_up + .10, attack.wind_up + .17, elapsed))
		_pose.elevation += rad_to_deg(_incline) * aim
		_pose.grip.y += 0.42 * _incline * aim
		_pose.dip += maxf(-_incline, 0) * 0.23 * aim
		_advance = minf(attack.lunge, _advance + maxf(flat.z, 0) * delta)
	elif action == &"dodge":
		if _step_direction.is_zero_approx() and flat.length() > 0.01:
			_step_direction = flat.normalized()
		dodge = sin(PI * clampf(elapsed / 0.45, 0, 1))
		_pose.grip += _step_direction * dodge * 0.07
		_pose.twist += _step_direction.x * dodge * 17.0
	var walk := grounded and (action in [&"ready", &"guard", &"block"] or (action == &"running_cut" and elapsed < .17))
	var amount := 1.0 - exp(-delta * 17.0)
	_air = lerpf(_air, 0.0 if grounded else 1.0, amount)
	_speed = lerpf(_speed, flat.length() if walk else 0.0, amount)
	if walk and flat.length() > 0.01:
		_travel = _travel.lerp(flat.normalized(), amount)
	var stride := clampf(_speed * 0.65, 0.95, 3.65)
	# During the braking stride, match the stance foot's travel to the
	# actual distance covered by the body before the last plant.
	var rate := _speed / stride
	if action == &"running_cut":
		rate = maxf(flat.z, 0.0) / minf(stride, 1.65)
	_phase = fmod(_phase + delta * rate, 1.0)
	var running := clampf(_speed / 3.8, 0.0, 1.0)
	var bob := sin(_time * 2.5) * 0.005 - cos(_phase * TAU * 2.0) * running * 0.038
	var fall := smoothstep(0.17, 0.84, elapsed) if action == &"death" else 0.0
	bob *= 1.0 - fall
	var collapse := Basis(Vector3.UP, _turn) * Basis(Vector3.RIGHT, -fall * PI * 0.5)
	var pivot := Vector3(0, 0.92, 0)
	var displacement := Vector3(0, -0.777 * fall * fall, -0.52 * fall)
	var root := Transform3D(collapse, pivot + displacement - collapse * pivot)
	var hips := Vector3(0, 0.926 - _pose.dip + bob, _pose.shift)
	hips += _step_direction * dodge * 0.065
	var twist := deg_to_rad(_pose.twist)
	var lean := 0.09 + running * 0.16 + _pose.shift * 0.7 + dodge * _step_direction.z * 0.22
	if action == &"heavy" or action == &"plunge":
		var drive := smoothstep(attack.wind_up, attack.wind_up + .16, elapsed)
		lean += .24 * drive * (1.0 - smoothstep(attack.wind_up + .19, attack.duration(), elapsed))
	if _crosscut:
		lean += .30*smoothstep(.40,.46,elapsed)*(1.0-smoothstep(.49,.67,elapsed))
	hips.x += .048 * flinch.x
	lean += .14 * flinch.z - .21 * flinch.y
	var hip_yaw := twist * 0.32 + deg_to_rad(_hip_lead(action, elapsed))
	_set_global("Hips", root * Transform3D(Basis(Vector3.UP, hip_yaw) * PlayerRig.rest_global("Hips").basis, hips))
	for name in ["Spine", "Chest", "UpperChest", "Neck", "Head"]:
		var weight: float = {"Spine":0.55, "Chest":0.80, "UpperChest":1.0, "Neck":0.5, "Head":0.10}[name]
		var basis := Basis(Vector3.UP, twist * weight) * Basis(Vector3.RIGHT, lean * weight)
		basis = Basis(Vector3.BACK, -(dodge * _step_direction.x * .21 + flinch.x * .20) * weight) * basis
		_orient(name, collapse * basis * PlayerRig.rest_global(name).basis)

	var rotation := Basis(Vector3.UP, deg_to_rad(_pose.yaw)) * Basis(Vector3.RIGHT, deg_to_rad(90.0 - _pose.elevation))
	if _crosscut:
		var roll := smoothstep(.0,.21, elapsed) * (1.0-smoothstep(.55,.83,elapsed))
		rotation = rotation * Basis(Vector3.UP, PI*.5*roll)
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
		var spread := .72
		if _rising_cut or attack == Combatant.SPIN or attack == Combatant.RUNNING_CUT or attack == Combatant.HEAVY:
			spread += .55 * smoothstep(.05, .2, elapsed) * (1 - smoothstep(attack.duration() - .2, attack.duration(), elapsed))
		_solve(side + "UpperArm", side + "LowerArm", wrist.origin, collapse * Vector3(sign_x * spread, -1, -0.38))
		_set_global(side + "Hand", wrist)
		var foot := Vector3(sign_x * 0.195, 0.075, 0.014 + sign_x * 0.13)
		var gait := fmod(_phase + (0.0 if left else 0.5), 1.0)
		var moving := smoothstep(0.0, 0.85, _speed)
		var sweep := 0.25 - gait if gait < 0.5 else smoothstep(0.5, 1.0, gait) * 0.5 - 0.25
		foot += _travel * sweep * minf(stride, 1.65) * moving
		foot.y += maxf(0, -sin(gait * TAU)) * moving * (0.09 + 0.23 * running)
		foot += Vector3(0, 0.18 + sign_x * 0.09, -0.16) * _air
		if attack == Combatant.RUNNING_CUT:
			# Carry the stride into a long braking step.
			var step := smoothstep(.11, .26, elapsed) if left else smoothstep(.16, .49, elapsed)
			var target := Vector3(sign_x * .195, .075 + .17 * sin(PI * step), .014 + sign_x * .13)
			var reach := .46 * (1.0 - smoothstep(.26, .46, elapsed))
			target.z += minf(reach, attack.lunge - _advance) * step - .31 * (1.0 - step)
			foot = foot.lerp(target, smoothstep(.12, .23, elapsed))
		elif attack == Combatant.PLUNGE:
			# Land in a wide split stance and push up off the front leg.
			var land := smoothstep(.08, .27, elapsed)
			var recover := smoothstep(.52, .78, elapsed) if left else smoothstep(.44, .68, elapsed)
			foot.z += sign_x * .21 * land * (1.0 - recover)
			foot.x += sign_x * .055 * land * (1.0 - recover)
			foot.y += .079 * sin(PI * recover)
		elif attack == Combatant.SPIN:
			foot = _pivot_step(foot, left, elapsed)
		elif attack and attack.lunge > 0:
			# Lead foot lands at contact, rear foot catches up in recovery.
			# Subtract actual travel to keep the planted foot still in world space.
			var start := attack.wind_up * .5
			var end := attack.wind_up + attack.active
			var step := smoothstep(start, end, elapsed) if left else smoothstep(end - .115, end + .17, elapsed)
			if action == &"heavy":
				step = smoothstep(.24, .56, elapsed) if left else smoothstep(.44, .77, elapsed)
				var reach := .22 * (1.0 - smoothstep(.56, .78, elapsed))
				foot.z += minf(attack.lunge * step, _advance + reach) - _advance
			else:
				foot.z += minf(attack.lunge * step, _advance) - _advance
			foot.y += sin(PI * step) * (.071 if left else .086)
		if action == &"dodge":
			var toward := _step_direction.x if absf(_step_direction.x) > absf(_step_direction.z) else _step_direction.z
			var lead := sign_x * signf(toward)
			foot += _step_direction * dodge * lead * 0.23
			foot.y += dodge * (0.11 + 0.06 * lead)
		foot = root * foot
		_solve(side + "UpperLeg", side + "LowerLeg", foot, collapse * Vector3(sign_x * 0.25, 0, 1))
		_orient(side + "Foot", collapse * PlayerRig.rest_global(side + "Foot").basis)


## Alternate pivots under the spin. Keep each support ankle planted in
## world space, lifting the free leg to step through the turn.
func _pivot_step(foot: Vector3, left: bool, t: float) -> Vector3:
	var plant := smoothstep(.11, .22, t) if left else smoothstep(.25, .37, t)
	var release := smoothstep(.31, .56, t) if left else smoothstep(.52, .78, t)
	var pivot := Vector3(.10, .075, .23) if left else Vector3(-.04, .075, .60)
	pivot.z = clampf(pivot.z - _advance, -.26, .24)
	foot.y += .16 * (sin(PI * plant) + sin(PI * release))
	if left:
		foot.z += .14 * sin(PI * release)
		var land := smoothstep(.44, .57, t)
		var reach := .14 * (1.0 - smoothstep(.57, .72, t))
		var final := Vector3(.195, .075, .144 + minf(reach, Combatant.SPIN.lunge - _advance))
		var goal := Basis(Vector3.UP, -_turn) * final
		foot.x = lerpf(foot.x, goal.x, land)
		foot.z = lerpf(foot.z, goal.z, land)
	else:
		var start := Vector3(-.195, .075, -.116 - minf(.12, _advance))
		var goal := Basis(Vector3.UP, -_turn) * start
		foot.x = lerpf(goal.x, foot.x, plant)
		foot.z = lerpf(goal.z, foot.z, plant)
	var planted := plant * (1.0 - release)
	var local := Basis(Vector3.UP, -_turn) * pivot
	foot.x = lerpf(foot.x, local.x, planted)
	foot.z = lerpf(foot.z, local.z, planted)
	return foot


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
