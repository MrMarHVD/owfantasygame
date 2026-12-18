class_name SpellPose
extends HumanoidPose
## Model-space hand casting. The gesture leads with the torso, then opens the
## palm. The glow and launch origin follow the solved wrist, including blends.

const SPINE_WEIGHTS := {"Spine": .45, "Chest": .76, "UpperChest": 1.0, "Neck": .52, "Head": .12}

var _sockets: Array[Node3D] = []
var _start: Array[Transform3D] = []
var _blend := 0.0
var _time := 0.0
var _stride_phase := 0.0
var _velocity := Vector3.ZERO
var _air := 0.0
var _left: StringName
var _right: StringName
var _action: StringName
var _eyes := false


func _init(rig: Skeleton3D) -> void:
	super(rig)
	for side in ["Left", "Right"]:
		var anchor := Node3D.new()
		anchor.name = side + "Spell"
		rig.add_child(anchor)
		_sockets.append(anchor)
		_place_socket(side, side == "Left")


func socket(left: bool) -> Node3D:
	return _sockets[0 if left else 1]


func reset() -> void:
	_action = &""
	_velocity = Vector3.ZERO
	_air = 0.0
	_rig.reset_bone_poses()


func update(delta: float, velocity: Vector3, grounded: bool, left_id: StringName,
		right_id: StringName, cast_left: bool, phase: float, action: StringName,
		elapsed: float, first_person: bool) -> void:
	if _action != action or left_id != _left or right_id != _right or _eyes != first_person:
		_blend = 0.0
		_start.clear()
		for bone in PlayerRig.BONE_ORDER:
			_start.append(_rig.get_bone_pose(_rig.find_bone(bone)))
		_action = action
		_eyes = first_person
		_left = left_id
		_right = right_id

	_time += delta
	var flat := velocity * Vector3(1, 0, 1)
	var weight := 1.0 - exp(-delta * 16)
	_velocity = _velocity.lerp(flat if grounded and action == &"ready" else Vector3.ZERO, weight)
	_air = lerpf(_air, 0.0 if grounded else 1.0, weight)
	var speed := _velocity.length()
	var stride := clampf(speed * (.67 - .22 * absf(_velocity.normalized().x)), 1.1, 3.6)
	_stride_phase = fmod(_stride_phase + delta * speed / stride, 1.0)
	var run := smoothstep(.5, 4.0, speed)
	var breath := sin(_time * 2.4)
	var bob := .007 * breath - .035 * run * cos(_stride_phase * TAU * 2.0)

	var ice := (left_id if cast_left else right_id) == &"ice_storm"
	var side := 1.0 if cast_left else -1.0
	var gather := smoothstep(.0, .55, phase) * (1.0 - smoothstep(.56, .96, phase))
	var drive := smoothstep(.55, .97, phase) * (1.0 - smoothstep(1.13, 1.94, phase))
	var recoil := smoothstep(1.0, 1.24, phase) * (1.0 - smoothstep(1.24, 1.8, phase))
	var dodge := sin(PI * clampf(elapsed / .45, 0, 1)) if action == &"dodge" else 0.0
	var evade := flat.normalized() * dodge
	var hit := sin(PI * clampf(elapsed / .30, 0, 1)) if action == &"hit" else 0.0
	var fall := smoothstep(.17, .84, elapsed) if action == &"death" else 0.0
	var collapse := Basis(Vector3.RIGHT, -fall * PI * .5)
	var pivot := Vector3(0, .92, 0)
	var drop := Vector3(0, -.77 * fall * fall, -.52 * fall)
	var root := Transform3D(collapse, pivot + drop - collapse * pivot)

	# Load the back leg, bring the casting shoulder through before the wrist.
	var twist := side * ((.22 if ice or first_person else .56) * gather - .48 * drive + .11 * recoil)
	twist += .11 * run * cos(_stride_phase * TAU) - .36 * hit + .22 * evade.x
	var lean := .06 + .13 * run + .17 * drive - .14 * gather - .20 * hit + .18 * evade.z
	var dip := (.02 if ice else .075) * gather + (.13 if ice else .05) * drive + .16 * dodge + .085 * hit
	var hips := Vector3(-side * .035 * drive, .925 + bob - dip - run * .055, .074 * drive - .05 * gather - .08 * hit)
	hips += evade * .08
	var pelvis := Basis(Vector3.UP, twist * .34) * PlayerRig.rest_global("Hips").basis
	_set_global("Hips", root * Transform3D(pelvis, hips))
	for bone: String in SPINE_WEIGHTS:
		var w: float = SPINE_WEIGHTS[bone]
		var basis := Basis(Vector3.UP, twist * w) * Basis(Vector3.RIGHT, lean * w)
		basis = Basis(Vector3.BACK, (.09 * side * gather - .24 * evade.x) * w) * basis
		_orient(bone, collapse * basis * PlayerRig.rest_global(bone).basis)

	for left in [true, false]:
		var name := "Left" if left else "Right"
		var s := 1.0 if left else -1.0
		var id := left_id if left else right_id
		# Release any clavicle or toe roll left by the last locomotion clip.
		if _blend < 1:
			_rig.reset_bone_pose(_rig.find_bone(name + "Shoulder"))
			_rig.reset_bone_pose(_rig.find_bone(name + "Toes"))
		_leg(name, s, root, stride, evade)
		var gesture := _gesture(id, s, phase if left == cast_left else -1, run, bob, gather, drive, recoil)
		_arm(name, s, root, gesture, dodge + hit, fall)

	if _blend < 1:
		_blend = minf(1, _blend + delta / (.065 if action == &"hit" else .13))
		for i in PlayerRig.BONE_ORDER.size():
			var index := _rig.find_bone(PlayerRig.BONE_ORDER[i])
			var target := _rig.get_bone_pose(index)
			_rig.set_bone_pose(index, _start[i].interpolate_with(target, smoothstep(0, 1, _blend)))
	_place_socket("Left", true)
	_place_socket("Right", false)


## The eye camera uses a shorter backswing to keep the gesture visible.
func _gesture(id: StringName, s: float, phase: float, run: float, bob: float,
		gather: float, drive: float, recoil: float) -> Transform3D:
	var pulse := .012 * sin(_time * 3.0 + s) + bob
	var wrist := Vector3(.35, 1.15 + pulse, .36)
	if _eyes:
		wrist = Vector3(.30, 1.25 + pulse, .435)
	var palm := _palm(s, Vector3(-.44, .85, .26), Vector3(-.1, -.28, 1))
	if id == &"":
		wrist = Vector3(.34, .98 + pulse, .13)
		palm = _palm(s, Vector3(-1, .0, .1), Vector3(.05, -.9, .43))
	elif id == &"ice_storm":
		wrist.y += .035
	var swing := sin(_stride_phase * TAU - .65) * run * s
	wrist += Vector3(.035 * run, -.044 * run, .065 * swing)
	if phase >= 0 and id == &"ice_storm":
		# Sweep out and up, then draw the storm down with a turned palm.
		var sweep := sin(PI * smoothstep(.0, .68, phase))
		var lift := smoothstep(.18, .66, phase) * (1.0 - smoothstep(.68, 1.08, phase))
		var strike := smoothstep(.66, 1.07, phase) * (1.0 - smoothstep(1.23, 2.0, phase))
		wrist += (Vector3(.04, .035, .01) if _eyes else Vector3(.26, .08, -.14)) * sweep
		var raised := Vector3(.31, 1.65, .465) if _eyes else Vector3(.34, 1.91, .26)
		wrist = wrist.lerp(raised, lift)
		wrist = wrist.lerp(Vector3(.24, 1.16 if _eyes else 1.03, .61), strike)
		palm = palm.slerp(_palm(s, Vector3(-.65, .25, .6), Vector3(.2, 1, .1)), lift)
		palm = palm.slerp(_palm(s, Vector3(-.15, -.88, .43), Vector3(-.13, .43, .9)), strike)
	elif phase >= 0 and id == &"fireball":
		# Wind the ember past the shoulder. Throw from the hip with
		# an open palm and let the elbow absorb the recoil.
		var wind := smoothstep(.04, .63, phase)
		var throw := smoothstep(.59, 1.04, phase)
		var settle := smoothstep(1.16, 2.0, phase)
		var loaded := Vector3(.3, 1.44, .36) if _eyes else Vector3(.44, 1.49, .14)
		var extend := Vector3(.18, 1.39, .758) + Vector3(.08, .08, -.08) * recoil
		wrist = wrist.lerp(loaded, wind).lerp(extend, throw).lerp(wrist, settle)
		palm = palm.slerp(_palm(s, Vector3(-.15, .12, 1), Vector3(.32, 1, .1)), throw * (1.0 - settle))
	elif id == &"":
		wrist += Vector3(-.03, .04, .15) * gather + Vector3(.12, -.04, -.11) * drive
	else:
		wrist += Vector3(-.08, .09, .11) * gather + Vector3(.115, -.13, -.25) * drive * (.4 if _eyes else 1.0)
	return Transform3D(palm, wrist)


func _arm(name: String, s: float, root: Transform3D, gesture: Transform3D, flinch: float, fall: float) -> void:
	var wrist := gesture.origin
	wrist += Vector3(.04, -.12, -.065) * flinch
	wrist = wrist.lerp(Vector3(.52, 1.08, .04), fall)
	wrist.x *= s
	# Ease into full extension instead of snapping the elbow straight
	# when the high ice arc brushes the edge of the reach sphere.
	var shoulder := _global(name + "UpperArm").origin
	var reach := root * wrist - shoulder
	if reach.length() > .44:
		reach = reach.normalized() * (.44 + .084 * (1.0 - exp((.44 - reach.length()) / .084)))
	_solve(name + "UpperArm", name + "LowerArm", shoulder + reach, root.basis * Vector3(s * .88, -1, -.54))
	_orient(name + "Hand", root.basis * gesture.basis * PlayerRig.rest_global(name + "Hand").basis)


func _leg(name: String, s: float, root: Transform3D, stride: float, evade: Vector3) -> void:
	var gait := fmod(_stride_phase + (0.0 if s > 0 else .5), 1.0)
	var moving := smoothstep(.0, .9, _velocity.length())
	# The foot retreats by exactly the travel distance during stance. Shorten
	# contact as pace increases and leave clearance on lateral steps.
	var direction := _velocity.normalized()
	var foot := Vector3(s * .185, .075, .014 + .095 * s * (1.0 - moving))
	var step := lerpf(.58, .26, absf(direction.x))
	var stance := minf(.5, step / stride)
	var swing := clampf((gait - stance) / (1.0 - stance), 0.0, 1.0)
	var offset := .5 * stance - gait if gait < stance else stance * (smoothstep(0, 1, swing) - .5)
	foot += direction * moving * stride * offset
	foot.y += sin(PI * swing) * moving * (.045 + .06 * stride)
	foot += Vector3(0, .18 + .09 * s, -.15) * _air
	var lead := signf(evade.x if absf(evade.x) > absf(evade.z) else evade.z) * s
	foot += evade * lead * .21
	foot.y += evade.length() * (.11 + .06 * lead)
	_solve(name + "UpperLeg", name + "LowerLeg", root * foot, root.basis * Vector3(s * .26, 0, 1))
	_orient(name + "Foot", root.basis * PlayerRig.rest_global(name + "Foot").basis)


## The rig has relaxed fingers, with the thumb towards +Z in the bind pose.
## Map that frame to a palm normal and finger direction on either side.
func _palm(s: float, normal: Vector3, fingers: Vector3) -> Basis:
	normal.x *= s
	fingers.x *= s
	var x := normal.normalized() * s
	var y := fingers.slide(x).normalized()
	var rest := Basis(Vector3(-.848, -.53 * s, 0), Vector3(.53 * s, -.848, 0), Vector3.BACK)
	return Basis(x, y, x.cross(y)) * rest.orthonormalized().transposed()


func _place_socket(name: String, left: bool) -> void:
	var bone := name + "Hand"
	var wrist := _global(bone)
	var rotation := wrist.basis * PlayerRig.rest_global(bone).basis.transposed()
	# Float the source just above the centre of the cupped hand.
	var offset := Vector3(-.052 if left else .052, -.12, 0)
	socket(left).position = wrist.origin + rotation * offset
