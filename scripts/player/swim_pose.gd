class_name SwimPose
extends HumanoidPose
## Head-up breaststroke. The arms pull first, then the bent knees recover
## and the legs whip out and close together as the hands shoot forward.
## At low speed the hands scull and the legs tread in alternating circles.

const BLEND_TIME := .30

# Wrist arc on the left side (model space, Y relative to the shoulder).
# Reach, catch, outsweep, pull, gather below chin, recover and glide.
const STROKE := [
	Vector3(.14, -.12, .56), Vector3(.32, -.14, .53),
	Vector3(.56, -.19, .31), Vector3(.48, -.26, .14),
	Vector3(.20, -.29, .24), Vector3(.16, -.20, .40),
	Vector3(.145, -.12, .55), Vector3(.14, -.115, .56),
]

var _phase := 0.0
var _velocity := Vector3.ZERO
var _eyes := 0.0
var _prone := 0.0
var _start: Array[Transform3D] = []
var _blend := 0.0
var _leaving := false


func _init(rig: Skeleton3D) -> void:
	super(rig)
	_capture()


func _capture() -> void:
	_start.clear()
	for bone in PlayerRig.BONE_ORDER:
		_start.append(_rig.get_bone_pose(_rig.find_bone(bone)))
	_blend = 0.0


func _transition() -> void:
	var weight := smoothstep(0, 1, _blend)
	for i in _start.size():
		var index := _rig.find_bone(PlayerRig.BONE_ORDER[i])
		_rig.set_bone_pose(index, _start[i].interpolate_with(_rig.get_bone_pose(index), weight))


## Start the swim-to-walk blend from the last applied swimming pose.
func find_footing(delta: float) -> void:
	if not _leaving:
		_capture()
		_leaving = true
	_blend = minf(1, _blend + delta / BLEND_TIME)


func apply_exit() -> bool:
	_transition()
	return _blend >= 1.0


func update(delta: float, velocity: Vector3, eyes: bool) -> void:
	if _leaving:
		_capture()
		_leaving = false
	var weight := 1.0 - exp(-delta * 6.0)
	_eyes = lerpf(_eyes, float(eyes), weight)
	_velocity = _velocity.lerp(Vector3(velocity.x, 0, velocity.z), weight)
	var speed := _velocity.length()
	# Redirecting from a full glide to sideways treading should not whip
	# the ankles through the water even if the camera turns abruptly.
	var target := smoothstep(.2, 2.1, velocity.z)
	_prone = move_toward(_prone, lerpf(_prone, target, weight), 2.15 * delta)
	var forward := _prone
	var lateral := clampf(_velocity.x / 2.3, -1, 1)
	_phase = fmod(_phase + delta * (.59 + minf(speed, 3.45) * .175), 1)
	var cycle := TAU * _phase
	var pull := .5 - .5 * cos(cycle - .35)

	# Keep the eyes level as the shoulders rise to breathe on the insweep.
	# The controller supplies the bob of the entire body with the waves.
	var pitch := .16 + forward * (.96 - .20 * pull)
	var roll := .052 * sin(cycle) * (1 - forward) - lateral * .21
	var yaw := .084 * cos(cycle) * (1 - forward)
	var tilt := Basis(Vector3.BACK, roll) * Basis(Vector3.UP, yaw)
	var pelvis := tilt * Basis(Vector3.RIGHT, pitch + forward * .14)
	_set_global("Hips", Transform3D(pelvis * PlayerRig.rest_global("Hips").basis, Vector3.ZERO))
	for bone in ["Spine", "Chest", "UpperChest", "Neck", "Head"]:
		var lean := pitch
		var rotation := tilt
		match bone:
			"Spine": lean += .08 * forward
			"UpperChest": lean -= .22 * forward
			"Neck":
				lean *= .45
				rotation = Basis.IDENTITY
			"Head":
				lean = .04 + forward * (.11 - .10 * pull)
				rotation = Basis.IDENTITY
		_orient(bone, rotation * Basis(Vector3.RIGHT, lean) * PlayerRig.rest_global(bone).basis)
	var head := Vector3(-.045 * lateral, 1.56 + .018 * sin(2 * cycle) + forward * (.07 * pull - .046),
			.065 + forward * (.108 - .054 * pull - .048 * _eyes))
	_rig.set_bone_pose_position(_rig.find_bone("Hips"), head - _global("Head").origin)

	for side in ["Left", "Right"]:
		var sign_side := 1.0 if side == "Left" else -1.0
		_rig.reset_bone_pose(_rig.find_bone(side + "Shoulder"))
		_rig.reset_bone_pose(_rig.find_bone(side + "Toes"))
		_arm(side, sign_side, forward, cycle, lateral)
		_leg(side, sign_side, forward, cycle, lateral)
	if _blend < 1.0:
		_blend = minf(1, _blend + delta / BLEND_TIME)
		_transition()


func _arm(side: String, s: float, forward: float, cycle: float, lateral: float) -> void:
	var upper := side + "UpperArm"
	var lower := side + "LowerArm"
	var shoulder := _global(upper).origin
	var reach := _phase * STROKE.size()
	var i := floori(reach)
	var stroke: Vector3 = STROKE[i].cubic_interpolate(STROKE[(i + 1) % STROKE.size()],
			STROKE[i - 1], STROKE[(i + 2) % STROKE.size()], reach - i)
	var scull := cycle + .21 * s
	var tread := Vector3(.43 + .17 * cos(scull), -.21 + .055 * sin(2 * scull),
			.26 - .068 * cos(scull) + .085 * sin(scull))
	tread.z += .05 * clampf(-_velocity.z / 2.3, 0, 1) * cos(scull)
	# Scull farther forward in the eye camera to keep each insweep visible.
	tread += Vector3(-.085, .075, .165) * _eyes
	var target := tread.lerp(stroke, forward)
	target.x = s * target.x - .074 * lateral
	target.y += shoulder.y
	target.z += _eyes * .025 * forward
	var reach_vector := target - shoulder
	# Soft reach limit avoids an elbow snap when both arms extend fully.
	var length := reach_vector.length()
	if length > .46:
		target = shoulder + reach_vector.normalized() * (.46 + .068 * (1.0 - exp((.46 - length) / .068)))
	_solve(upper, lower, target, Vector3(s * .82, -.42, -1.0))
	# Let the fingers trail the forearm, palms dipping on the catch.
	var fingers := _global(lower).basis.y
	var normal := Vector3(-s * (.34 + .34 * sin(cycle)), -1, -.35 * sin(cycle))
	var x := normal.slide(fingers).normalized() * s
	var rest := Basis(Vector3(-.848, -.53 * s, 0), Vector3(.53 * s, -.848, 0), Vector3.BACK)
	var palm := Basis(x, fingers, x.cross(fingers)) * rest.orthonormalized().transposed()
	_orient(side + "Hand", palm * PlayerRig.rest_global(side + "Hand").basis)


func _leg(side: String, s: float, forward: float, cycle: float, lateral: float) -> void:
	var beat := cycle + (PI if s < 0 else 0.0)
	var recovery := smoothstep(.16, .54, _phase) * (1.0 - smoothstep(.54, .77, _phase))
	var kick := smoothstep(.45, .69, _phase) * (1.0 - smoothstep(.69, .93, _phase))
	var thigh := lerpf(-.48 + .28 * sin(beat), 1.31 - .70 * recovery, forward)
	var flex := lerpf(.97 + .44 * cos(beat), .12 + 1.43 * recovery, forward)
	var spread := lerpf(.24 + .12 * cos(beat), .24 * recovery, forward)
	var out := lerpf(.22 + .19 * sin(beat), .05 * recovery, forward)
	var tilt := Basis(Vector3.BACK, spread * s + .22 * lateral)
	# As the heels tuck, the shins open wider than the knees. Turn
	# the feet out to catch water, then point the toes for the glide.
	var sweep := (.44 * recovery + .31 * kick - .07) * forward
	var lower := Basis(Vector3.UP, -s * sweep) * Basis(Vector3.BACK, out * s) * tilt
	tilt = Basis(Vector3.UP, -s * sweep * .42) * tilt
	var toe := lerpf(.45, .94 - .72 * recovery, forward)
	_orient(side + "UpperLeg", tilt * Basis(Vector3.RIGHT, thigh) * PlayerRig.rest_global(side + "UpperLeg").basis)
	_orient(side + "LowerLeg", lower * Basis(Vector3.RIGHT, thigh + flex) * PlayerRig.rest_global(side + "LowerLeg").basis)
	_orient(side + "Foot", lower * Basis(Vector3.RIGHT, thigh + flex + toe) * PlayerRig.rest_global(side + "Foot").basis)
