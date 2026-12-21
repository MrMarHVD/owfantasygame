class_name TiamatPose
extends DragonPose
## Independent necks and physical strikes layered on the common wingbeat.
## All targeting happens in rig space, including during turns and dives.

const HEADS := [&"red", &"black", &"blue", &"green", &"white"]
const QUEEN_MODEL := "res://assets/models/characters/tiamat.glb"

static var _queen_scene: PackedScene
var _heads: Dictionary[StringName, Skull] = {}
var _strike_rotations: Dictionary[int, Quaternion] = {}
var _recovery := 0.0
var _recording := false
var _mantle: Dictionary[int, Quaternion] = {}
var _paws: Dictionary[StringName, PackedInt32Array] = {}


class Skull:
	var neck := PackedInt32Array()
	var cranium: int
	var jaw: int
	var tongue: int
	var ember: int
	var muzzle: int
	var aim: int
	var left_eye: int
	var right_eye: int
	var frills := PackedInt32Array()
	var lag: float
	var look := Quaternion.IDENTITY

	func _init(rig: Skeleton3D, prefix: String, offset: float) -> void:
		lag = offset
		for i in range(1, 10):
			neck.append(rig.find_bone(prefix + "Neck%02d" % i))
		cranium = rig.find_bone(prefix + "Head")
		jaw = rig.find_bone(prefix + "Jaw")
		tongue = rig.find_bone(prefix + "Tongue")
		ember = rig.find_bone(prefix + "Ember")
		muzzle = rig.find_bone(prefix + "Muzzle")
		aim = rig.find_bone(prefix + "MuzzleAim")
		left_eye = rig.find_bone(prefix + "EyeL")
		right_eye = rig.find_bone(prefix + "EyeR")
		for side in ["L", "R"]:
			frills.append(rig.find_bone(prefix + "Frill" + side))


func _model_scene() -> PackedScene:
	if not _queen_scene:
		_queen_scene = load(QUEEN_MODEL)
	return _queen_scene


func attach(actor: CharacterBody3D) -> void:
	super.attach(actor)
	for color: StringName in HEADS:
		var prefix := "" if color == &"red" else String(color).capitalize()
		_heads[color] = Skull.new(skeleton, prefix, _heads.size() * 2.39)
	for side in ["L", "R"]:
		var arm := PackedInt32Array()
		for joint in ["Arm", "Elbow", "Hand", "Toe1Claw"]:
			arm.append(skeleton.find_bone("Fore" + side + joint))
		_paws[&"claw_left" if side == "L" else &"claw_right"] = arm
	# Borrow only the opening fan of the takeoff clip. The feet stay
	# planted while the shoulders rise in the display before a roar.
	var launch := player.get_animation(&"takeoff")
	for track in launch.get_track_count():
		if launch.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := launch.track_get_path(track)
		if path.get_subname_count() and String(path.get_subname(0)).begins_with("Wing"):
			var bone := skeleton.find_bone(path.get_subname(0))
			if bone >= 0:
				_mantle[bone] = launch.rotation_track_interpolate(track, .64)
	_tail.append(skeleton.find_bone("Tail18"))
	_trail.resize(_tail.size())


func _point(bone: int) -> Vector3:
	return skeleton.get_bone_global_pose(bone).origin


func jaw_point(head: StringName) -> Vector3:
	return skeleton.to_global(_point(_heads[head].muzzle))


func jaw_direction(head: StringName) -> Vector3:
	var skull := _heads[head]
	return skeleton.global_basis * _point(skull.muzzle).direction_to(_point(skull.aim))


## Call once after advance(). The combat controller samples contacts and
## emits breath from the updated locators on this same physics tick.
func perform(delta: float, action: StringName, phase: float, head: StringName, focus: Vector3) -> void:
	_recording = action not in [&"idle", &"death"]
	if _recording:
		_strike_rotations.clear()
		_recovery = .24 if phase < .98 else 0.0
	var target := skeleton.to_local(focus) if focus.is_finite() else Vector3.INF
	if action in [&"presence", &"word"] and _clip == &"idle":
		var spread := _window(phase, .0, .38, .58, 1.0)
		for bone in _mantle:
			var folded := skeleton.get_bone_pose_rotation(bone)
			var raised := folded.slerp(_mantle[bone], spread)
			skeleton.set_bone_pose_rotation(bone, raised)
			_strike_rotations[bone] = raised
	if _paws.has(action):
		_rake(_paws[action], phase, target, -1.0 if action == &"claw_left" else 1.0)
	elif action == &"tail":
		_lash(phase, target)
	for color: StringName in HEADS:
		var skull := _heads[color]
		# The middle head inherits the authored, gait-specific neck pose.
		# Its four neighbours have unkeyed bones and share only the chest.
		if color != &"red":
			for bone in skull.neck:
				skeleton.reset_bone_pose(bone)
			skeleton.reset_bone_pose(skull.cranium)
		var active := head == color
		var cast := active and action == &"breath"
		var bite := active and action == &"bite"
		var roar := action in [&"presence", &"word"]
		var release := _window(phase, .08, .24, .76, .96) if cast else 0.0
		var call := _window(phase, .1, .42, .56, .94) if roar else 0.0
		var fall := smoothstep(.01, .72 + .12 * sin(skull.lag), phase) if action == &"death" else 0.0
		var draw := 0.0
		if cast:
			draw = _window(phase, .0, .11, .12, .25)
		elif bite:
			draw = _window(phase, .0, .23, .25, .47)
		_sway(skull, draw, call, fall)
		# Make room for a high head lunging past the middle throat.
		if color == &"red" and action == &"bite" and head in [&"green", &"blue"]:
			var dodge := _window(phase, .04, .33, .74, 1.)
			var yaw := .049 if head == &"green" else -.049
			for i in 5:
				_rotate(skull.neck[i], Quaternion.from_euler(Vector3(-.026, yaw, 0) * dodge))
		if bite and target.is_finite():
			var chain := skull.neck.duplicate()
			chain.append(skull.cranium)
			chain.append(skull.muzzle)
			_reach(chain, target, _window(phase, .21, .51, .58, .96))
		_sight(skull, delta, target, release, bite or roar or action == &"death")
		var open := maxf(call, release)
		if bite:
			open = _window(phase, .13, .32, .46, .57)
		_snarl(skull, open + .32 * fall, release)
	if not _recording and _recovery > 0:
		_recovery = maxf(0.0, _recovery - delta)
		for bone in _strike_rotations:
			var sampled := skeleton.get_bone_pose_rotation(bone)
			var weight := smoothstep(0, .24, _recovery)
			skeleton.set_bone_pose_rotation(bone, sampled.slerp(_strike_rotations[bone], weight))
	_recording = false
	mouth = jaw_point(&"red")
	direction = jaw_direction(&"red")


## A parry, silence or death may interrupt the extension. Blend out the
## last sampled rotations instead of snapping back to a planted stance.
func _rotate(bone: int, turn: Quaternion) -> void:
	super._rotate(bone, turn)
	if _recording:
		_strike_rotations[bone] = skeleton.get_bone_pose_rotation(bone)


static func _window(t: float, start: float, peak: float, hold: float, end: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(hold, end, t))


func _sway(skull: Skull, draw: float, call: float, fall: float) -> void:
	var t := _clock * (1.11 + .014 * skull.lag) + skull.lag
	var sag := clampf((_point(skull.muzzle).y - 1.0) / 67.0, .0, .116)
	for i in skull.neck.size():
		var wave := t - .23 * i
		var pitch := .009 * sin(1.47 * wave) + sag * fall
		# Arch the base of the neck, counter-rotate at the poll.
		pitch += (-.055 if i < 5 else .043) * draw - .023 * call
		var yaw := .012 * sin(wave) + .016 * fall * cos(skull.lag)
		_rotate(skull.neck[i], Quaternion.from_euler(Vector3(pitch, yaw, 0)))
	_rotate(skull.cranium, Quaternion.from_euler(Vector3(
		.048 * sin(t) - .23 * call, .06 * sin(.81 * t), .09 * sin(t + .7) + .45 * fall)))


## Solve the offset from skull pivot to muzzle, so the breath stays on
## the sightline while the jaw opens below it. Spread the broad part of
## the turn along the neck before making the final correction at the poll.
func _sight(skull: Skull, delta: float, target: Vector3, release: float, quiet: bool) -> void:
	var goal := Quaternion.IDENTITY
	if not quiet and target.is_finite():
		var axis := _point(skull.muzzle).direction_to(_point(skull.aim))
		var ray := _point(skull.cranium).direction_to(target)
		if axis.dot(ray) > -.7 and not ray.is_zero_approx():
			var turn := Quaternion(axis, ray)
			var weight := lerpf(.23 * smoothstep(-.3, .4, axis.dot(ray)), .62, release)
			goal = goal.slerp(turn, minf(weight, .83 / maxf(.001, turn.get_angle())))
	skull.look = skull.look.slerp(goal, 1.0 - exp(-delta * lerpf(6, 19, release))).normalized()
	var link := Quaternion.IDENTITY.slerp(skull.look, .2)
	for i in range(4, 9):
		_rotate(skull.neck[i], link)
	if release <= 0 or not target.is_finite():
		return
	var pivot := _point(skull.cranium)
	var muzzle := _point(skull.muzzle)
	var axis := muzzle.direction_to(_point(skull.aim))
	var offset := (muzzle - pivot).slide(axis)
	var radius_sq := pivot.distance_squared_to(target) - offset.length_squared()
	if radius_sq > 0.0:
		var sight := offset + axis * sqrt(radius_sq)
		var trim := Quaternion(sight.normalized(), pivot.direction_to(target))
		var limit := minf(1.0, .98 / maxf(trim.get_angle(), .001))
		_rotate(skull.cranium, Quaternion.IDENTITY.slerp(trim, release * limit))


func _snarl(skull: Skull, open: float, heat: float) -> void:
	var t := _clock * 2.5 + skull.lag
	# Bind jaws are fully open. The line joining the orbits follows
	# the hinge even after the head has rolled into the bank.
	var hinge := _point(skull.left_eye).direction_to(_point(skull.right_eye))
	skeleton.reset_bone_pose(skull.jaw)
	skeleton.reset_bone_pose(skull.tongue)
	_rotate(skull.jaw, Quaternion(hinge, lerpf(-.625 + .019 * sin(t), .042, open)))
	_rotate(skull.tongue, Quaternion(hinge, .48 + .39 * open + .048 * sin(t * 3)))
	skeleton.set_bone_pose_scale(skull.ember, Vector3.ONE * lerpf(.001, 1 + .05 * sin(7 * t), heat))
	for i in skull.frills.size():
		var bone := skull.frills[i]
		skeleton.reset_bone_pose(bone)
		_rotate(bone, Quaternion(Vector3.UP, (i * 2 - 1) * (.024 * sin(t) - .22 * open)))
	var blink := smoothstep(.0, .12, absf(fposmod(_clock + skull.lag, 5.1) - 3.9))
	for eye in [skull.left_eye, skull.right_eye]:
		skeleton.set_bone_pose_scale(eye, Vector3(1.0, maxf(.04, blink), 1.0))


## Fit an articulated chain without scaling a single bone. Solve in
## positions first, then apply the shortest arc at each joint in order.
func _reach(chain: PackedInt32Array, target: Vector3, weight: float) -> void:
	if weight <= 0.0:
		return
	var points := PackedVector3Array()
	var lengths := PackedFloat32Array()
	for bone in chain:
		if not points.is_empty():
			lengths.append(points[-1].distance_to(_point(bone)))
		points.append(_point(bone))
	var start := points[0]
	var end := points[-1].lerp(target, weight)
	for step in 7:
		points[-1] = end
		for i in range(lengths.size() - 1, -1, -1):
			points[i] = points[i + 1] + points[i + 1].direction_to(points[i]) * lengths[i]
		points[0] = start
		for i in lengths.size():
			points[i + 1] = points[i] + points[i].direction_to(points[i + 1]) * lengths[i]
		if points[-1].distance_squared_to(end) < .0001:
			break
	for i in lengths.size():
		var current := _point(chain[i]).direction_to(_point(chain[i + 1]))
		var desired := points[i].direction_to(points[i + 1])
		if not desired.is_zero_approx():
			_rotate(chain[i], Quaternion(current, desired))


func _rake(paw: PackedInt32Array, phase: float, focus: Vector3, side: float) -> void:
	var contact := focus if focus.is_finite() else Vector3(0, 1, 3)
	var windup := _window(phase, 0, .31, .32, .55)
	var follow := _window(phase, .55, .68, .69, .99)
	var goal := contact.lerp(Vector3(side * 3.9, 3.65, 2.3), windup)
	goal += Vector3(-side * 1.55, -.6, -.65) * follow
	goal.y = maxf(.38, goal.y)
	_reach(paw, goal, _window(phase, .0, .29, .68, 1.0))


## For the final strike of a frontal combination the tail must curl
## around the hind legs, then cross the footprint of the last rake.
## Build a guide in the horizontal plane and sample by arc length.
func _wrap(base: Vector3, target: Vector3, side: float) -> Curve3D:
	var guide := Curve3D.new()
	guide.add_point(base, Vector3.ZERO, Vector3(side * 3.5, 0, -10))
	guide.add_point(target, Vector3(side * 21.0, 0, 0))
	return guide


func _lash(phase: float, focus: Vector3) -> void:
	var base := _point(_tail[0])
	var offset := focus - base if focus.is_finite() else Vector3(0, -2.5, -13)
	var distance := offset.slide(Vector3.UP).length()
	var grade := clampf(offset.y / maxf(6, distance), -.4, .13)
	var heading := atan2(-offset.x, maxf(.05, -offset.z))
	var side := 1.0 if focus.x >= -.2 else -1.0
	var guide: Curve3D
	if offset.z > 0.0:
		guide = _wrap(base, focus, side)
		distance = guide.get_baked_length()
	# Blend each segment's absolute bearing. A wrapped stroke exceeds
	# 180 degrees, where a shortest-arc blend would snap back across the body.
	var rest := PackedVector3Array()
	for bone in _tail:
		rest.append(_point(bone))
	var blend := _window(phase, 0, .44, .62, 1)
	var along := 0.0
	var last := base
	var previous_yaw := 0.0
	for i in range(1, _tail.size()):
		var bone := _tail[i - 1]
		var origin := _point(bone)
		var segment := _point(_tail[i]) - origin
		var baseline := rest[i] - rest[i - 1]
		along += segment.length()
		var t := phase - (along - distance) * .003
		var windup := _window(t, 0, .27, .29, .55)
		var through := _window(t, .55, .7, .72, .96)
		var yaw := heading + side * (.65 * windup - .46 * through)
		var level := maxf(.85, base.y + grade * along)
		if guide:
			var point := guide.sample_baked(along)
			point.x -= side * maxf(0, along - distance)
			point.z += 3.2 * (windup - through) * smoothstep(8, 20, along)
			var tangent := point - last
			yaw = previous_yaw + angle_difference(previous_yaw, atan2(-tangent.x, -tangent.z))
			previous_yaw = yaw
			last = point
			level = maxf(.85, point.y)
		level += windup * minf(2.3, along * .26)
		level = lerpf(rest[i].y, level, blend)
		yaw = lerpf(atan2(-baseline.x, -baseline.z), yaw, blend)
		var rise := clampf((level - origin.y) / segment.length(), -.65, .65)
		var desired := Vector3.FORWARD.rotated(Vector3.UP, yaw) * sqrt(1.0 - rise * rise)
		desired.y = rise
		_rotate(bone, Quaternion(segment.normalized(), desired))
