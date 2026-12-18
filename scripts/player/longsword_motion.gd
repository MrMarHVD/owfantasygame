class_name LongswordMotion
extends RefCounted
## Pose clips in character space. Interpolate the hilt before solving both
## arms so contact stays exact even when interrupted by a hit or parry.
## +Z faces the opponent. Each key holds seconds, right grip, blade yaw and
## elevation (degrees), shoulder yaw, knee compression, forward weight shift
## and an optional edge roll (degrees about the local grip axis).

const READY := [0.0, Vector3(-0.055, 1.24, 0.41), 5, 47, 10, 0.0, 0.0]
const GUARD := [0.0, Vector3(-0.045, 1.34, 0.46), -62, 52, -5, 0.04, -0.02]
const CLIPS := {
	# Load over the rear shoulder. Lead with the hips, sink through contact,
	# release the bit with a short backswing and return to the carry.
	&"crosscut": [READY,
		[.20, Vector3(.10,1.66,.25), 6, 94, 8, .03, -.06],
		[.28, Vector3(.06,1.74,.29), 3, 104, 3, .04, -.04],
		[.335, Vector3(.025,1.46,.49), 0, 47, 0, .11, .03],
		[.39, Vector3(.0,1.07,.59), 0, -6, -2, .22, .09],
		[.455, Vector3(.0,.68,.44), 0, -50, -3, .39, .12],
		[.52, Vector3(.0,.70,.42), 0, -51, -4, .38, .11],
		[.67, Vector3(.01,1.13,.37), 9, 6, 2, .09, .01],
		[.86, READY[1], 5, 47, 10, 0, 0]],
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
		[0.075, Vector3(0.055, 1.36, 0.37), 44, 54, 31, 0.047, -0.035],
		# The shoulders load first. Let the point settle behind the hands
		# while the pelvis starts to unwind and the front knee takes weight.
		[0.174, Vector3(0.205, 1.49, 0.29), 105, 35, 49, 0.086, -0.08],
		[0.218, Vector3(0.216, 1.50, 0.286), 110, 32, 47, 0.097, -0.078],
		[0.258, Vector3(0.214, 1.49, 0.306), 109, 30, 40, 0.093, -0.044],
		[0.30, Vector3(0.184, 1.44, 0.424), 83, 18, 27, 0.062, 0.011],
		[0.35, Vector3(0.087, 1.355, 0.525), 36, 8, 8, 0.039, 0.079],
		[0.38, Vector3(0, 1.29, 0.54), 0, 1, -6, 0.044, 0.105],
		[0.414, Vector3(-0.109, 1.21, 0.502), -41, -8, -24, 0.067, 0.108],
		[0.46, Vector3(-0.198, 1.155, 0.399), -79, -16, -35, 0.091, 0.08],
		[0.504, Vector3(-0.225, 1.13, 0.35), -91, -21, -32, 0.083, 0.045],
		[0.566, Vector3(-0.15, 1.17, 0.39), -43, 13, -9, 0.028, 0.014],
		[0.63, READY[1], 5, 47, 10, 0.0, 0.0]],
	# Link from the low finish of the left cut. Sink onto the rear leg,
	# draw the point down, then drive through to the opposite shoulder.
	&"rising_cut": [READY,
		[.08, Vector3(-.21,1.09,.34), -94, -24, -36, .12, .005],
		[.16, Vector3(-.23,1.01,.31), -108, -33, -47, .158, -.062],
		[.22, Vector3(-.22,.96,.32), -104, -38, -40, .18, -.049],
		[.28, Vector3(-.18,1.02,.41), -77, -33, -26, .15, .02],
		[.33, Vector3(-.08,1.15,.52), -34, -15, -7, .103, .077],
		[.36, Vector3(.0,1.27,.55), 0, 0, 6, .072, .105],
		[.40, Vector3(.11,1.42,.49), 43, 21, 25, .043, .096],
		[.44, Vector3(.18,1.53,.39), 74, 37, 39, .037, .058],
		[.48, Vector3(.19,1.54,.34), 84, 48, 41, .05, .025],
		[.54, Vector3(.11,1.41,.36), 50, 56, 28, .032, -.012],
		[.62, READY[1], 5, 47, 10, 0, 0]],
	# Raise above the brow, pause under the weight, then let the hips
	# fall forward ahead of the vertical blow. Drag the point back low.
	&"heavy": [READY,
		[.10, Vector3(-.12,1.43,.36), -27, 66, -13, .073, -.06],
		[.26, Vector3(-.14,1.73,.32), -38, 101, -24, .047, -.086],
		[.39, Vector3(-.10,1.82,.31), -18, 123, -21, .023, -.079],
		[.47, Vector3(-.07,1.81,.34), -11, 126, -12, .067, -.026],
		[.52, Vector3(-.05,1.73,.41), -7, 94, -4, .095, .032],
		[.57, Vector3(-.03,1.54,.56), -3, 43, 3, .11, .093],
		[.61, Vector3(.00,1.19,.67), 0, 0, 8, .164, .145],
		[.66, Vector3(.04,.91,.57), 6, -34, 11, .232, .17],
		[.71, Vector3(.06,.81,.54), 13, -43, 14, .26, .165],
		[.77, Vector3(.07,.82,.52), 21, -41, 12, .25, .143],
		[.91, Vector3(.08,1.06,.42), 35, -7, 18, .089, .012],
		[1.08, READY[1], 5, 47, 10, 0, 0]],
	# The body turns underneath the coiled arms. Extend as the second
	# foot plants, then cut across and carry on past the far shoulder.
	&"spin": [READY,
		[.10, Vector3(.11,1.28,.32), 54, 48, 36, .12, -.046],
		[.20, Vector3(.20,1.22,.27), 94, 31, 44, .145, -.018],
		[.31, Vector3(.17,1.18,.34), 83, 16, 29, .095, .02],
		[.38, Vector3(.17,1.15,.42), 66, 6, 22, .128, .048],
		[.46, Vector3(.14,1.14,.55), 30, 2, 3, .146, .07],
		[.54, Vector3(-.09,1.16,.60), -25, -2, -15, .12, .106],
		[.62, Vector3(-.22,1.23,.43), -81, 3, -37, .093, .089],
		[.70, Vector3(-.25,1.34,.31), -112, 11, -48, .118, .032],
		[.76, Vector3(-.23,1.38,.29), -113, 15, -45, .128, -.012],
		[.89, Vector3(-.13,1.25,.36), -57, 34, -22, .062, -.046],
		[1.05, READY[1], 5, 47, 10, 0, 0]],
	# Draw the point low on the running side and lift it out across
	# the opposite shoulder as the front leg brakes the rush.
	&"running_cut": [READY,
		[.09, Vector3(-.18,1.07,.34), -61, 8, -24, .096, -.027],
		[.175, Vector3(-.23,.99,.31), -94, -24, -45, .147, -.012],
		[.24, Vector3(-.20,.97,.40), -76, -25, -31, .178, .042],
		[.285, Vector3(-.12,1.04,.55), -42, -15, -13, .144, .106],
		[.325, Vector3(.0,1.18,.63), 0, -2, 7, .093, .15],
		[.375, Vector3(.13,1.34,.49), 52, 16, 26, .076, .114],
		[.41, Vector3(.18,1.43,.39), 78, 28, 36, .087, .069],
		[.47, Vector3(.19,1.51,.33), 94, 39, 38, .11, .04],
		[.55, Vector3(.13,1.38,.31), 66, 50, 26, .07, -.006],
		[.68, READY[1], 5, 47, 10, 0, 0]],
	# Hold the high chamber in flight. The character sinks into the
	# landing before the hands drive the blade down on a diagonal.
	&"plunge": [READY,
		[.10, Vector3(.16,1.48,.33), 69, 57, 34, .05, -.042],
		[.20, Vector3(.23,1.62,.26), 121, 55, 53, .073, -.074],
		[.28, Vector3(.20,1.54,.35), 90, 45, 37, .168, .02],
		[.34, Vector3(.11,1.29,.53), 39, 20, 9, .234, .101],
		[.38, Vector3(.0,1.03,.66), 0, -6, -12, .28, .147],
		[.43, Vector3(-.15,.88,.53), -45, -27, -31, .322, .159],
		[.48, Vector3(-.23,.82,.39), -79, -33, -42, .34, .137],
		[.55, Vector3(-.24,.85,.35), -87, -32, -40, .298, .088],
		[.70, Vector3(-.17,1.10,.34), -61, 8, -23, .108, .011],
		[.84, READY[1], 5, 47, 10, 0, 0]],
	&"thrust": [READY,
		[0.082, Vector3(-0.13, 1.19, 0.36), -9, 24, -10, 0.055, -0.03],
		[0.208, Vector3(-0.175, 1.14, 0.295), -4, 9, -28, 0.105, -0.075],
		[0.318, Vector3(-0.171, 1.15, 0.29), -2, 8, -21, 0.115, -0.043],
		[0.36, Vector3(-0.126, 1.19, 0.345), 3, 5, -1, 0.091, 0.023],
		[0.39, Vector3(-0.086, 1.235, 0.407), 3, 4, 15, 0.078, 0.084],
		[0.444, Vector3(-0.01, 1.31, 0.66), 0, 1, 30, 0.087, 0.151],
		[0.46, Vector3(0, 1.32, 0.68), 0, 1, 31, 0.098, 0.156],
		[0.525, Vector3(0.0, 1.29, 0.61), 2, 0, 23, 0.07, 0.11],
		[0.613, Vector3(-0.085, 1.19, 0.38), 9, 17, -4, 0.033, 0.012],
		[0.71, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"parry": [GUARD,
		[0.08, Vector3(-0.045, 1.30, 0.45), -62, 48, -5, 0.055, -0.025],
		[0.22, Vector3(0.12, 1.46, 0.46), -17, 66, 19, 0.01, 0.055],
		[0.62, READY[1], 5, 47, 10, 0.0, 0.0]],
	&"deflected": [READY,
		[0.105, Vector3(-0.04, 1.43, 0.42), 16, 54, 6, 0.067, -0.015],
		[0.21, Vector3(-0.09, 1.34, 0.34), 25, 62, 18, 0.032, -0.035],
		[0.40, READY[1], 5, 47, 10, 0.0, 0.0]],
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

var _values := PackedFloat64Array([0, 0, 0, 0, 0, 0])
var grip: Vector3
var yaw: float
var elevation: float
var twist: float
var dip: float
var shift: float
var roll: float
var shield := Transform3D.IDENTITY


# Shape-preserving Hermite interpolation. Through-keys carry velocity,
# extrema stop and reverse, and unevenly spaced keys cannot overshoot.
static func _tangent(a: Array, b: Array, c: Array, axis: int) -> float:
	var before: float = (b[axis] - a[axis]) / (b[0] - a[0])
	var after: float = (c[axis] - b[axis]) / (c[0] - b[0])
	return 2.0 * before * after / (before + after) if before * after > 0 else 0.0


func sample(action: StringName, seconds: float) -> void:
	var mirror := action == &"cut_right"
	var clip: Array = CLIPS.get(&"cut_left" if mirror else action, [READY])
	var t := seconds
	if mirror:
		# Right cut has a shorter wind-up and 10 ms more recovery.
		if seconds < 0.28:
			t = seconds * 0.30 / 0.28
		elif seconds <= 0.44:
			t = seconds + 0.02
		else:
			t = 0.46 + (seconds - 0.44) * 0.17 / 0.18
	sample_keys(clip, t)
	if mirror:
		# Reflect around a moving baseline so the neutral grip is shared.
		var ready := 1.0 - smoothstep(0.0, 0.216, t) + smoothstep(0.504, 0.63, t)
		grip.x = 2.0 * READY[1].x * ready - grip.x
		yaw = 2.0 * READY[2] * ready - yaw
		twist = 2.0 * READY[4] * ready - twist


func sample_keys(clip: Array, t: float) -> void:
	if clip.size() == 1:
		var rest: Array = clip[0]
		grip = rest[1]
		yaw = rest[2]
		elevation = rest[3]
		twist = rest[4]
		dip = rest[5]
		shift = rest[6]
		roll = rest[7] if rest.size() > 7 else 0.0
		return
	var i := 0
	while i + 2 < clip.size() and t > clip[i + 1][0]:
		i += 1
	var a: Array = clip[i]
	var b: Array = clip[i + 1]
	var span: float = b[0] - a[0]
	var f := clampf((t - a[0]) / span, 0, 1)
	var prev: Array = clip[maxi(i - 1, 0)]
	var next: Array = clip[mini(i + 2, clip.size() - 1)]
	grip = a[1].cubic_interpolate_in_time(b[1], prev[1], next[1], f, span,
			prev[0] - a[0], next[0] - a[0])
	for axis in range(2, a.size()):
		var start := _tangent(prev, a, b, axis) if i > 0 else 0.0
		var end := _tangent(a, b, next, axis) if i + 2 < clip.size() else 0.0
		var value := lerpf(a[axis], b[axis], smoothstep(0.0, 1.0, f))
		_values[axis - 2] = value + span * f * (1.0 - f) * lerpf(start, -end, f)
	yaw = _values[0]
	elevation = _values[1]
	twist = _values[2]
	dip = _values[3]
	shift = _values[4]
	roll = _values[5] if a.size() > 7 else 0.0


func blend_from(previous: LongswordMotion, weight: float) -> void:
	grip = previous.grip.lerp(grip, weight)
	yaw = lerpf(previous.yaw, yaw, weight)
	elevation = lerpf(previous.elevation, elevation, weight)
	twist = lerpf(previous.twist, twist, weight)
	dip = lerpf(previous.dip, dip, weight)
	shift = lerpf(previous.shift, shift, weight)
	roll = lerpf(previous.roll, roll, weight)
	shield = previous.shield.interpolate_with(shield, weight)
