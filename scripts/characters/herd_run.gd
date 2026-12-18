class_name HerdRun
extends RefCounted
## A distance-driven gallop layered over the ordinary grazing and walking rig.
## Hind pair pushes first, then the forelegs catch the weight before suspension.

enum Species { HORSE, CATTLE, SHEEP }

# Stride length at speed, fraction spent planted, touchdown times for hind L/R
# and front L/R, height of folded hoof, front/hind toe offsets from each pivot.
const GAITS := [
	{ "stride": 3.52, "stance": 0.25, "beats": Vector4(0.0, 0.15, 0.34, 0.49),
		"lift": 0.26, "toe": Vector2(0.021, -0.064), "pace": 7.0, "tail": 0.77 },
	{ "stride": 2.54, "stance": 0.31, "beats": Vector4(0.0, 0.16, 0.35, 0.51),
		"lift": 0.18, "toe": Vector2(0.08, -0.025), "pace": 5.0, "tail": 0.49 },
	{ "stride": 1.72, "stance": 0.23, "beats": Vector4(0.0, 0.06, 0.33, 0.40),
		"lift": 0.13, "toe": Vector2(0.019, 0.019), "pace": 5.0, "tail": 0.39 },
]

var _gait: Dictionary
var _phase := 0.0
var _weight := 0.0
var _alert := 0.0


func _init(species: Species) -> void:
	_gait = GAITS[species]


func apply(model: AnimalModel, fleeing: bool, delta: float, speed: float) -> void:
	if not fleeing and _alert == 0.0 and _weight == 0.0:
		return
	var rig := model._rig
	var bones := model._bones
	var pace := clampf(speed / _gait.pace, 0.0, 1.0)
	_alert = move_toward(_alert, float(fleeing), delta * 5.0)
	_weight = move_toward(_weight, smoothstep(0.16, 0.53, pace) if fleeing else 0.0, delta * 7.0)
	var stride: float = _gait.stride * lerpf(0.54, 1.0, pace)
	_phase = fposmod(_phase + speed * delta / stride, 1.0)
	var cycle := _phase * TAU
	# Lift the head when startled, even while turning to escape.
	var neck := Quaternion(Vector3.RIGHT, -0.19 * _alert + 0.12 * _weight * sin(cycle - 0.3))
	var head := Quaternion(Vector3.RIGHT, -0.08 * _alert - 0.08 * _weight * sin(cycle - 0.65))
	rig.set_bone_pose_rotation(bones.Neck, neck * rig.get_bone_pose_rotation(bones.Neck))
	rig.set_bone_pose_rotation(bones.Head, head * rig.get_bone_pose_rotation(bones.Head))
	var tail := Quaternion(Vector3.RIGHT, _weight * (_gait.tail + 0.14 * sin(cycle - 1.2)))
	rig.set_bone_pose_rotation(bones.Tail, tail * rig.get_bone_pose_rotation(bones.Tail))
	var pitch := 0.09 * cos(cycle - 3.55)
	rig.set_bone_pose_rotation(bones.Body, Quaternion(Vector3.RIGHT, pitch * _weight))
	if _weight == 0.0:
		return
	var torso := rig.get_bone_rest(bones.Body).origin
	torso.y += _gait.lift * (0.30 * cos(cycle + 0.93) - 0.075)
	rig.set_bone_pose_position(bones.Body, rig.get_bone_pose_position(bones.Body).lerp(torso, _weight))
	var lead := model._seed & 1
	var knees := [bones.HockL, bones.HockR, bones.KneeL, bones.KneeR]
	for i in 4:
		var phase := fposmod(_phase - _gait.beats[i ^ lead], 1.0)
		_leg(rig, knees[i], i >= 2, phase, stride, pitch, torso.y)


## Solve in the ground frame, then remove the torso pitch from the upper
## joint. Shoulder glide takes up extension without stretching the shins.
func _leg(rig: Skeleton3D, knee: int, front: bool, phase: float, stride: float,
		pitch: float, height: float) -> void:
	var hip := rig.get_bone_parent(knee)
	var rest := rig.get_bone_rest(hip).origin
	var joint := rig.get_bone_rest(knee).origin
	var toe: float = _gait.toe.x if front else _gait.toe.y
	var hoof := Vector3(0, -rig.get_bone_global_rest(hip).origin.y, toe) - joint
	var swing := clampf((phase - _gait.stance) / (1.0 - _gait.stance), 0, 1)
	var travel: float = stride * (0.5 * _gait.stance - phase + smoothstep(0, 1, swing))
	var lift: float = _gait.lift * sin(PI * swing) ** 2
	var root := rest.rotated(Vector3.RIGHT, pitch)
	root.z += travel * 0.21
	var forward := rest.z + toe + travel - root.z
	var depth := height + root.y - lift
	var reach := joint.length() + hoof.length() - 0.002
	var limit := sqrt(maxf(0.0, reach * reach - forward * forward))
	root.y -= maxf(0.0, depth - limit)
	depth = minf(depth, limit)
	var distance := Vector2(forward, depth).length()
	var axis := atan2(forward, depth)
	var sign_x := -1.0 if front else 1.0
	var a := acos(clampf((distance ** 2 + joint.length_squared() - hoof.length_squared()) / (2.0 * distance * joint.length()), -1.0, 1.0))
	var b := acos(clampf((distance ** 2 + hoof.length_squared() - joint.length_squared()) / (2.0 * distance * hoof.length()), -1.0, 1.0))
	var upper := atan2(joint.z, -joint.y) - axis + sign_x * a
	var lower := atan2(hoof.z, -hoof.y) - axis - sign_x * b
	var pivot := root.rotated(Vector3.RIGHT, -pitch)
	var thigh := Quaternion(Vector3.RIGHT, upper - pitch)
	var shin := Quaternion(Vector3.RIGHT, lower - upper)
	if _weight < 1.0:
		# A straight intermediate leg can reach below both keyed targets.
		# Correct only the excess, keeping the pivot attached during liftoff.
		thigh = rig.get_bone_pose_rotation(hip).slerp(thigh, _weight)
		shin = rig.get_bone_pose_rotation(knee).slerp(shin, _weight)
		pivot = rig.get_bone_pose_position(hip).lerp(pivot, _weight)
		var body := rig.get_bone_global_pose(rig.get_bone_parent(hip))
		var planted := body * (pivot + thigh * (joint + shin * hoof))
		pivot += body.basis.transposed().y * maxf(-planted.y, 0.0)
	rig.set_bone_pose_position(hip, pivot)
	rig.set_bone_pose_rotation(hip, thigh)
	rig.set_bone_pose_rotation(knee, shin)
