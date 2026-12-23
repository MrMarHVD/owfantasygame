extends HumanoidPose
## The warrior lies face up gripping a sword over the breastbone. Raise the
## head and torso first, pivot around the seat, plant both feet, then stand.
## Reversing the same poses puts the heels and skull back on the slab.

const HALF_PI := PI * .5
const BED := .48
const HIP := BED + .123
const SEAT := .435
const POST := .965

var _blade: LongswordPose
var _body: CollisionShape3D
var _upright: Array[Transform3D] = []


func _init(rig: Skeleton3D, blade: LongswordPose, body: CollisionShape3D) -> void:
	super(rig)
	_blade = blade
	_body = body
	# Avoid shrinking the shared sparring-partner shape.
	_body.shape = _body.shape.duplicate()


func pose(t: float, bed: Transform3D, actor: CharacterBody3D, model: Node3D) -> void:
	var sit := smoothstep(.08, .49, t)
	var swing := smoothstep(.32, .68, t)
	var stand := smoothstep(.66, .97, t)
	var step_out := smoothstep(.62, .94, t)
	var turn := HALF_PI * swing
	var yaw := bed.basis * Basis(Vector3.UP, turn)
	var slide := SEAT * swing + (POST - SEAT) * step_out
	actor.global_position = bed * Vector3(slide, .001, 0)
	model.global_basis = yaw
	var capsule := _body.shape as CapsuleShape3D
	capsule.radius = lerpf(.185, .30, stand)
	capsule.height = 1.8 - .83 * (sit - stand)
	_body.transform = Transform3D(yaw * Basis(Vector3.RIGHT, -HALF_PI * (1.0 - sit)),
			Vector3.UP * lerpf(HIP + .34 * sit, .90, stand))

	var blend := smoothstep(.78, 1., t)
	if blend > 0:
		_blade.update(&"ready", 0., Vector3.ZERO, true, 0.)
		_upright.clear()
		for b in _rig.get_bone_count():
			_upright.append(_rig.get_bone_pose(b))
	_rig.reset_bone_poses()
	var tilt := -HALF_PI * (1.0 - sit) + .39 * (swing - stand)
	var torso := Basis(Vector3.RIGHT, tilt)
	var hips := Vector3(0, lerpf(HIP, PlayerRig.bone_head("Hips").y, stand), 0)
	_set_global("Hips", Transform3D(torso * PlayerRig.rest_global("Hips").basis, hips))
	# Tuck the chin and round the upper back before lifting the ribcage.
	var curl := .16 * (smoothstep(.05, .25, t) - smoothstep(.28, .54, t))
	_orient("Spine", torso * Basis(Vector3.RIGHT, .5 * curl) * PlayerRig.rest_global("Spine").basis)
	_orient("Chest", torso * Basis(Vector3.RIGHT, curl) * PlayerRig.rest_global("Chest").basis)
	var nod := .33 * (smoothstep(.02, .18, t) - sit) - .21 * (swing - stand)
	_orient("Head", torso * Basis(Vector3.RIGHT, nod + curl) * PlayerRig.rest_global("Head").basis)

	# Keep the point above the knees, then slide it into the combat grip.
	var sword := Transform3D(Basis(Vector3.RIGHT, HALF_PI - stand * .50),
			hips + torso * Vector3(0, .222, .223 + sit * .122))
	for side: String in ["Left", "Right"]:
		var left := side == "Left"
		var wrist := sword * _blade.wrist_in_sword(left)
		var pole := torso * Vector3(1 if left else -1, -.62, -.91)
		_solve(side + "UpperArm", side + "LowerArm", wrist.origin, pole)
		_set_global(side + "Hand", wrist)
	if blend > 0:
		for b in _upright.size():
			_rig.set_bone_pose(b, _rig.get_bone_pose(b).interpolate_with(_upright[b], blend))
	# Solve legs after blending the torso so both feet hold their ground
	# while the hips move from the edge of the slab to the combat stance.
	for side: String in ["Left", "Right"]:
		var thigh := side + "UpperLeg"
		var shin := side + "LowerLeg"
		var ankle := side + "Foot"
		# The trailing heel has to clear the edge before it swings down.
		var drop := smoothstep(.44 if side == "Left" else .50, .69, t)
		var knee := -HALF_PI * (1. - stand) + .08 * (drop - stand) + .089 * (1. - sit)
		var calf := lerpf(-HALF_PI, 0., drop) + .32 * (step_out - stand) + .056 * (1. - sit)
		var upper := Basis(Vector3.RIGHT, knee) * PlayerRig.rest_global(thigh).basis
		var lower := Basis(Vector3.RIGHT, calf) * PlayerRig.rest_global(shin).basis
		var plant := smoothstep(.55, .69, t)
		if plant > 0.:
			var lead := 1. if side == "Left" else -1.
			var foot := Vector3(lead * .195, .075, .014 + lead * .13 + POST - slide)
			_solve(thigh, shin, foot, Vector3(lead * .25, 0., 1.))
			upper = upper.slerp(_global(thigh).basis, plant)
			lower = lower.slerp(_global(shin).basis, plant)
		_orient(thigh, upper)
		_orient(shin, lower)
		_orient(ankle, Basis(Vector3.RIGHT, calf * (1. - drop)) * PlayerRig.rest_global(ankle).basis)
