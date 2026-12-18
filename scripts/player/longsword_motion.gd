class_name LongswordMotion
extends RefCounted
## Pose clips in character space. Interpolate the hilt before solving both
## arms so contact stays exact even when interrupted by a hit or parry.
## +Z faces the opponent. Each key holds seconds, right grip, blade yaw and
## elevation (degrees), shoulder yaw, knee compression and forward weight shift.

const READY := [0.0, Vector3(-0.055, 1.24, 0.41), 5, 47, 10, 0.0, 0.0]
const GUARD := [0.0, Vector3(-0.045, 1.34, 0.46), -62, 52, -5, 0.04, -0.02]
const CLIPS := {
	# Load over the rear shoulder. Lead with the hips, sink through contact,
	# release the bit with a short backswing and return to the carry.
	&"chop": [READY,
		[.19, Vector3(.20,1.51,.27), 92, 48, 41, .04, -.055],
		[.275, Vector3(.22,1.54,.28), 108, 39, 36, .075, -.045],
		[.335, Vector3(.19,1.34,.40), 73, 15, 20, .09, .028],
		[.395, Vector3(.035,1.13,.53), 17, -10, -5, .15, .12],
		[.43, Vector3(-.055,1.08,.51), -6, -15, -16, .17, .13],
		[.52, Vector3(-.08,1.07,.49), -10, -16, -18, .16, .105],
		[.67, Vector3(.06,1.15,.36), 23, 5, 6, .09, -.02],
		[.86, READY[1], 5, 47, 10, 0, 0]],
	&"guard": [GUARD],
	&"block": [GUARD,
		[0.065, Vector3(-0.045, 1.39, 0.37), -72, 43, -9, 0.095, -0.065],
		[0.20, GUARD[1], -62, 52, -5, 0.04, -0.02]],
	&"cut_left": [READY,
		[0.24, Vector3(0.23, 1.50, 0.28), 108, 30, 43, 0.06, -0.06],
		[0.30, Vector3(0.18, 1.42, 0.42), 66, 12, 32, 0.05, 0.01],
		[0.38, Vector3(0, 1.29, 0.54), 0, 1, 5, 0.04, 0.09],
		[0.46, Vector3(-0.19, 1.18, 0.43), -67, -11, -25, 0.07, 0.08],
		[0.55, Vector3(-0.24, 1.11, 0.32), -102, -25, -36, 0.08, 0.045],
		[0.80, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"thrust": [READY,
		[0.26, Vector3(-0.16, 1.15, 0.31), -6, 8, -23, 0.09, -0.05],
		[0.36, Vector3(-0.10, 1.21, 0.41), 8, 6, 0, 0.07, 0.025],
		[0.46, Vector3(0.0, 1.32, 0.68), 0, 1, 27, 0.09, 0.14],
		[0.55, Vector3(0.0, 1.29, 0.61), 2, 0, 23, 0.07, 0.11],
		[0.94, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"parry": [GUARD,
		[0.08, Vector3(-0.045, 1.30, 0.45), -62, 48, -5, 0.055, -0.025],
		[0.22, Vector3(0.12, 1.46, 0.46), -17, 66, 19, 0.01, 0.055],
		[0.62, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"recoil": [READY,
		[0.14, Vector3(-0.24, 1.54, 0.31), -85, 67, -26, 0.035, -0.09],
		[0.42, Vector3(-0.19, 1.21, 0.33), -68, 10, -14, 0.10, -0.07],
		[0.65, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"guard_break": [GUARD,
		[0.18, Vector3(-0.19, 1.52, 0.34), -91, 62, -22, 0.08, -0.09],
		[0.48, Vector3(-0.13, 1.0, 0.37), -57, -22, -10, 0.16, -0.025],
		[0.70, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"hit": [READY,
		[0.10, Vector3(-0.16, 1.16, 0.31), -39, 20, -20, 0.075, -0.10],
		[0.30, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"dodge": [READY,
		[0.09, Vector3(-0.21, 1.08, 0.35), -23, 32, -19, 0.15, 0.04],
		[0.28, Vector3(-0.18, 1.15, 0.37), -51, 15, -22, 0.065, 0.07],
		[0.45, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"death": [READY,
		[0.26, Vector3(-0.14, 1.02, 0.36), -56, -10, -15, 0.21, -0.09],
		[0.68, Vector3(-0.06, 1.19, 0.31), -81, -12, -9, 0.01, 0.0]],
}

var grip: Vector3
var yaw: float
var elevation: float
var twist: float
var dip: float
var shift: float


func sample(action: StringName, seconds: float) -> void:
	var mirror := action == &"cut_right"
	var clip: Array = CLIPS.get(&"cut_left" if mirror else action, [READY])
	var t := seconds
	if mirror:
		t = seconds * 0.30 / 0.28 if seconds < 0.28 else minf(0.80, seconds + 0.02)
	var a: Array = clip[0]
	var b: Array = a
	for i in range(1, clip.size()):
		a = clip[i-1]
		b = clip[i]
		if t <= b[0]:
			break
	var f := 0.0 if a == b else clampf(inverse_lerp(a[0], b[0], t), 0.0, 1.0)
	# Keep velocity through contact, ease in and out at the extent of the swing.
	var releasing := action == &"chop" and t >= .275 and t < .43
	if not releasing and (action not in [&"cut_left", &"cut_right"] or t < 0.24 or t >= 0.55):
		f = smoothstep(0.0, 1.0, f)
	grip = a[1].lerp(b[1], f)
	yaw = lerpf(a[2], b[2], f)
	elevation = lerpf(a[3], b[3], f)
	twist = lerpf(a[4], b[4], f)
	dip = lerpf(a[5], b[5], f)
	shift = lerpf(a[6], b[6], f)
	if mirror:
		var reflect := 1.0 - 2.0 * smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.55, 0.80, t))
		grip.x *= reflect
		yaw *= reflect
		twist *= reflect


func blend_from(previous: LongswordMotion, weight: float) -> void:
	grip = previous.grip.lerp(grip, weight)
	yaw = lerpf(previous.yaw, yaw, weight)
	elevation = lerpf(previous.elevation, elevation, weight)
	twist = lerpf(previous.twist, twist, weight)
	dip = lerpf(previous.dip, dip, weight)
	shift = lerpf(previous.shift, shift, weight)
