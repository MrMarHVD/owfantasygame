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
var _charging := false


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
	_charging = false
	_action = &""
	_velocity = Vector3.ZERO
	_air = 0.0
	_rig.reset_bone_poses()


func update(delta: float, velocity: Vector3, grounded: bool, left_id: StringName,
		right_id: StringName, cast_left: bool, phase: float, action: StringName,
		elapsed: float, first_person: bool, other_phase := -1.0) -> void:
	# Losing health can stop Mend without a separate hit reaction. Ease out
	# of a broken charge using the same blend as a change of equipment.
	var interrupted := _charging and phase < 0
	_charging = phase >= 0 and phase < 1
	if interrupted or _action != action or left_id != _left or right_id != _right or _eyes != first_person:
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

	var cast := left_id if cast_left else right_id
	var side := 1.0 if cast_left else -1.0
	var timing := _timing(cast, phase)
	var other := right_id if cast_left else left_id
	var off_timing := _timing(other, other_phase) if other_phase >= 0 else Vector3.ZERO
	var dodge := sin(PI * clampf(elapsed / .45, 0, 1)) if action == &"dodge" else 0.0
	var evade := flat.normalized() * dodge
	var hit := sin(PI * clampf(elapsed / .30, 0, 1)) if action == &"hit" else 0.0
	var fall := smoothstep(.17, .84, elapsed) if action == &"death" else 0.0
	var collapse := Basis(Vector3.RIGHT, -fall * PI * .5)
	var pivot := Vector3(0, .92, 0)
	var drop := Vector3(0, -.77 * fall * fall, -.52 * fall)
	var root := Transform3D(collapse, pivot + drop - collapse * pivot)

	# Load the back leg, bring the casting shoulder through before the wrist.
	var balance := _balance(cast, timing, breath)
	# Opposing shoulders share the load. Both wrists retain their own timing.
	var reach := Vector2(timing.x, timing.y)
	var shift := timing.y
	if other_phase >= 0.0:
		var off := _balance(other, off_timing, breath)
		balance.x -= off.x
		balance.y = clampf(balance.y + off.y, -.2, .26)
		balance.z = maxf(balance.z, off.z)
		balance.w -= off.w
		reach = reach.max(Vector2(off_timing.x, off_timing.y))
		shift -= off_timing.y
	var twist := clampf(balance.x, -.72, .72)
	var lean := balance.y
	var dip := balance.z
	var roll := balance.w
	twist *= side
	twist += .11 * run * cos(_stride_phase * TAU) - .36 * hit + .22 * evade.x
	lean += .06 + .13 * run - .20 * hit + .18 * evade.z
	dip += .16 * dodge + .085 * hit
	var hips := Vector3(-side * .035 * shift, .925 + bob - dip - run * .055, .074 * reach.y - .05 * reach.x - .08 * hit)
	hips += evade * .08
	var pelvis := Basis(Vector3.UP, twist * .34) * PlayerRig.rest_global("Hips").basis
	_set_global("Hips", root * Transform3D(pelvis, hips))
	for bone: String in SPINE_WEIGHTS:
		var w: float = SPINE_WEIGHTS[bone]
		var basis := Basis(Vector3.UP, twist * w) * Basis(Vector3.RIGHT, lean * w)
		basis = Basis(Vector3.BACK, (roll * side - .24 * evade.x) * w) * basis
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
		var gesture_phase := phase if left == cast_left else other_phase
		var weights := timing if left == cast_left or other_phase < 0.0 else off_timing
		var gesture := _gesture(id, s, gesture_phase, run, bob, weights.x, weights.y, weights.z)
		_arm(name, s, root, gesture, dodge + hit, fall)

	if _blend < 1:
		_blend = minf(1, _blend + delta / (.065 if action == &"hit" else .13))
		for i in PlayerRig.BONE_ORDER.size():
			var index := _rig.find_bone(PlayerRig.BONE_ORDER[i])
			var target := _rig.get_bone_pose(index)
			_rig.set_bone_pose(index, _start[i].interpolate_with(target, smoothstep(0, 1, _blend)))
	_place_socket("Left", true)
	_place_socket("Right", false)


## Gather, drive and recoil for a single wrist.
func _timing(cast: StringName, phase: float) -> Vector3:
	var gather := smoothstep(.0, .55, phase) * (1.0 - smoothstep(.56, .96, phase))
	var drive := smoothstep(.55, .97, phase) * (1.0 - smoothstep(1.13, 1.94, phase))
	var recoil := smoothstep(1.0, 1.24, phase) * (1.0 - smoothstep(1.24, 1.8, phase))
	# The 140 ms parry has no backswing. The healer breathes through a
	# long channel instead of holding the throwing stance.
	match cast:
		&"brace":
			gather = 0.0
			drive = smoothstep(0, .96, phase) * (1.0 - smoothstep(1.34, 2, phase))
		&"mend":
			gather = smoothstep(0, .3, phase) * (1.0 - smoothstep(.72, 1, phase))
			drive = smoothstep(.68, 1, phase) * (1.0 - smoothstep(1.1, 2, phase))
	return Vector3(gather, drive, recoil)


## Torso twist, lean, dip and roll before mirroring the casting side.
func _balance(cast: StringName, timing: Vector3, breath: float) -> Vector4:
	var gather := timing.x
	var drive := timing.y
	var recoil := timing.z
	var twist := (.22 if _eyes or cast == &"ice_storm" else .56) * gather - .48 * drive + .11 * recoil
	var lean := .17 * drive - .14 * gather
	var dip := .075 * gather + .05 * drive
	var roll := .09 * gather
	match cast:
		&"ice_storm":
			dip = .02 * gather + .13 * drive
		&"brace":
			twist = -.28 * drive
			dip = .095 * drive
		&"mend":
			twist = -.15 * gather
			lean = .14 * gather - .12 * drive
			roll = .025 * gather
		&"spark_lance":
			twist = .32 * gather - .65 * drive + .13 * recoil
			lean = -.055 * gather + .26 * drive
			dip = .085 * gather + .105 * drive
		&"lightning_bolt":
			twist = .2 * gather - .47 * drive
			lean = .14 * drive + .013 * breath
			dip = .065 * drive + .032 * gather
		&"rally":
			twist = -.27 * gather + .26 * drive
			dip = .12 * gather - .015 * drive
			lean = .23 * gather - .2 * drive
			roll = .14 * drive
		&"hush":
			twist = -.31 * gather + .29 * drive
			lean *= .35
		&"second_sight":
			twist = .16 * gather - .29 * drive
			dip *= .22
			lean = -.075 * drive
	return Vector4(twist, lean, dip, roll)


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
	elif phase >= 0 and id != &"":
		return _channel(id, s, phase, wrist, palm, gather, drive, recoil)
	elif id == &"":
		wrist += Vector3(-.03, .04, .15) * gather + Vector3(.12, -.04, -.11) * drive
	else:
		wrist += Vector3(-.08, .09, .11) * gather + Vector3(.115, -.13, -.25) * drive * (.4 if _eyes else 1.0)
	return Transform3D(palm, wrist)


## Targets use the same coordinates on either side. _arm mirrors the wrist
## and _palm mirrors the palm normal and direction of the fingers.
func _channel(id: StringName, s: float, phase: float, wrist: Vector3, palm: Basis,
		gather: float, drive: float, recoil: float) -> Transform3D:
	match id:
		&"brace":
			# Catch the blow on a high guard, sinking through the knees.
			var block := Vector3(.15, 1.35, .53) + Vector3(.03, -.05, -.055) * recoil
			wrist = wrist.lerp(block, drive)
			palm = palm.slerp(_palm(s, Vector3(-.95, .15, .69), Vector3(-.07, .85, .65)), drive)
		&"mend":
			# Stir a widening spiral before drawing the light into the chest.
			var angle := phase * TAU * 1.6
			var stir := Vector3(.23, 1.22, .42) + Vector3(.125 * cos(angle), .09 * sin(angle), .05 * sin(angle))
			var head := _global("Head").origin
			var heart := Vector3(.12, head.y - .145, .39 if _eyes else head.z + .23)
			wrist = wrist.lerp(stir, gather).lerp(heart, drive)
			palm = palm.slerp(_palm(s, Vector3(-.4, 1, 0), Vector3(-.6, 0, 1)), gather)
			palm = palm.slerp(_palm(s, Vector3(-.5, .55, -.8), Vector3(-.84, .64, .1)), drive)
		&"spark_lance":
			# Cock the elbow low and spear forward along the fingers.
			var load := Vector3(.35, 1.26, .34 if _eyes else .12)
			var jab := smoothstep(.62, 1.0, phase) * (1.0 - smoothstep(1.14, 1.94, phase))
			var point := Vector3(.18, 1.37, .86) + Vector3(.055, .075, -.17) * recoil
			wrist = wrist.lerp(load, gather).lerp(point, jab)
			palm = palm.slerp(_palm(s, Vector3(-1, -.18, 0), Vector3(0, 0, 1)), jab)
		&"lightning_bolt":
			# Brace an open palm and let the shoulder yield under the current.
			var tremor := .009 * sin(_time * 24.7) + .005 * sin(_time * 39.1)
			var hold := Vector3(.23 + .016 * sin(_time * 3.1), 1.39 + .012 * sin(_time * 2.4) + tremor, .73 - absf(tremor))
			wrist = wrist.lerp(Vector3(.33, 1.39, .35), gather).lerp(hold, drive)
			palm = palm.slerp(_palm(s, Vector3(-.18, .09, 1), Vector3(.23, 1, .1)), drive)
		&"rally":
			# Scoop from the breastbone, rise and open the arm like a banner.
			var lift := smoothstep(.48, 1.02, phase) * (1.0 - smoothstep(1.12, 2, phase))
			var beacon := Vector3(.35, 1.7, .49) if _eyes else Vector3(.45, 1.96, .15)
			wrist = wrist.lerp(Vector3(.09, 1.14, .42), gather)
			wrist = wrist.lerp(beacon, lift)
			var turn := smoothstep(.33, .92, phase) * (1.0 - smoothstep(1.2, 2, phase))
			palm = palm.slerp(_palm(s, Vector3(-.9, .06, .18), Vector3(.08, 1, .3)), turn)
		&"hush":
			# Seal the lips and slice outwards at throat height.
			var seal := Vector3(.115, 1.415, .415 if _eyes else .28)
			var sweep := Vector3(.45, 1.41, .48) if _eyes else Vector3(.625, 1.405, .46)
			wrist = wrist.lerp(seal, gather).lerp(sweep, drive)
			palm = palm.slerp(_palm(s, Vector3(-1, .04, .2), Vector3(-.13, 1, .6)), gather)
			palm = palm.slerp(_palm(s, Vector3(-.4, -.78, .11), Vector3(.16, .15, 1)), drive)
		&"second_sight":
			# Frame the temple and draw a slow arc in front of the eyes.
			var brow := Vector3(.34, 1.55, .43) if _eyes else Vector3(.263, 1.62, .205)
			var reveal := Vector3(.21, 1.54, .55) if _eyes else Vector3(.127, 1.7, .475)
			var lift := smoothstep(0, .51, phase)
			var sweep := smoothstep(.49, 1, phase)
			var settle := smoothstep(1.05, 2, phase)
			wrist = wrist.lerp(brow, lift).lerp(reveal, sweep).lerp(wrist, settle)
			var frame := _palm(s, Vector3(-1, 0, -.14), Vector3(0, 1, .6))
			var arc := _palm(s, Vector3(-.95, -.22, .44), Vector3(-.4, .5, 1))
			palm = palm.slerp(frame, lift).slerp(arc, sweep).slerp(palm, settle)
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
