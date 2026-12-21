class_name DragonPose
extends RefCounted
## Sample the authored pose on the movement tick so fire, teeth and shadows
## all use the same pose. The beam follows the jaw even during a bank.

const MODEL := "res://assets/models/characters/red_dragon.glb"
const LOOPS := [&"idle", &"walk", &"flight"]
const CLIPS := [&"idle", &"walk", &"flight", &"takeoff", &"landing", &"breath", &"air_breath"]

static var _scene: PackedScene
var model: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var mouth: Vector3
var direction: Vector3
var _socket: int
var _aim: int
var _neck: Array[int] = []
var _tail: Array[int] = []
var _trail := PackedVector2Array()
var _clock := 0.0
var _clip: StringName
var _wings: Array[FlightSide] = []
var _head: int
var _correction := Quaternion.IDENTITY


# Cache the rig once. All rotations below are relative to the pose sampled
# this tick, preserving the authored skin weights and two-second wingbeat.
class FlightSide:
	var sign: float
	var arm: int
	var wrist: int
	var fingers: Array[int] = []
	var fore: int
	var thigh: int
	var hock: int

	func _init(rig: Skeleton3D, side: String, handedness: float) -> void:
		sign = handedness
		arm = rig.find_bone("WingArm_" + side)
		wrist = rig.find_bone("WingWrist_" + side)
		for i in 4:
			fingers.append(rig.find_bone("WingRay%d0_" % i + side))
		fore = rig.find_bone("Fore" + side + "Arm")
		thigh = rig.find_bone("Hind" + side + "Thigh")
		hock = rig.find_bone("Hind" + side + "Hock")


func _model_scene() -> PackedScene:
	# Keep the high-detail dragon out of memory until it is actually summoned.
	if not _scene:
		_scene = load(MODEL)
	return _scene


func attach(actor: CharacterBody3D) -> void:
	model = _model_scene().instantiate()
	model.name = "Model"
	actor.add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		# A humanoid wound decal would reskin hundreds of thousands of vertices.
		mesh.add_to_group(&"ignore_wounds")
	player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if not player or not skeleton:
		push_error("The dragon GLB requires its armature and animation tracks. Reimport the model.")
		return
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_socket = skeleton.find_bone("Muzzle")
	_aim = skeleton.find_bone("MuzzleAim")
	_wings = [FlightSide.new(skeleton, "L", -1.0), FlightSide.new(skeleton, "R", 1.0)]
	for i in range(1, 10):
		_neck.append(skeleton.find_bone("Neck%02d" % i))
	for i in range(1, 18):
		_tail.append(skeleton.find_bone("Tail%02d" % i))
	_trail.resize(_tail.size())
	_head = skeleton.find_bone("Head")
	for clip in LOOPS:
		var animation := player.get_animation(clip)
		animation.loop_mode = Animation.LOOP_LINEAR


func play(clip: StringName, blend := 0.22) -> void:
	# AnimationPlayer clears current_animation on the last tick of a one-shot.
	# Keep the flight layer active through that sample to prevent a snap.
	_clip = clip
	if clip == &"takeoff":
		_clock = -player.get_animation(clip).length
		_trail.fill(Vector2.ZERO)
	player.play(clip, blend)
	player.advance(0.0)


func advance(delta: float, pitch: float, bank: float, focus := Vector3.INF, tracking := 0.0) -> void:
	model.rotation = Vector3(pitch, 0.0, bank)
	player.advance(delta)
	var air := 0.0
	match _clip:
		"takeoff": air = smoothstep(1.12, 2.56, player.current_animation_position)
		"landing": air = 1.0 - smoothstep(0.05, 1.57, player.current_animation_position)
		"flight", "air_breath": air = 1.0
	_clock += delta
	if air > 0.0:
		_steer(delta, air, pitch, bank)
	if tracking > 0.0 or not _correction.is_equal_approx(Quaternion.IDENTITY):
		_track(delta, focus, tracking)
	mouth = skeleton.to_global(skeleton.get_bone_global_pose(_socket).origin)
	direction = mouth.direction_to(skeleton.to_global(skeleton.get_bone_global_pose(_aim).origin))


## Rotate around each joint in rig space. Leave its translation and scale
## untouched so the long spars and vertebrae never stretch under a turn.
func _rotate(bone: int, turn: Quaternion) -> void:
	var frame := skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var local := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, (local * frame.inverse() * turn * frame).normalized())


func _steer(delta: float, air: float, pitch: float, bank: float) -> void:
	var beat := PI * _clock
	var drift := sin(1.14 * _clock)
	# A bank draws in the inner wing. The outer shoulder carries more load.
	# Spread the fingers under pressure, then sweep back on the recovery.
	for side in _wings:
		var s := side.sign
		var pull := sin(beat - 0.35 * s * bank)
		var fold := 0.5 - 0.5 * sin(beat - 0.68)
		var lift := 0.062 * drift + 0.065 * pull - 0.16 * pitch
		var roll := s * lift - 0.19 * bank
		var sweep := s * (0.068 * fold + 0.12 * pitch) - 0.16 * bank
		_rotate(side.arm, Quaternion(Vector3.BACK, air * roll))
		_rotate(side.wrist, Quaternion(Vector3.UP, air * sweep))
		for i in side.fingers.size():
			var flex := 0.087 * sin(beat - 1.1 - 0.17 * i) + 0.04 * drift
			var fan := (i - 1.5) * (0.062 * pull - 0.03 * s * bank)
			_rotate(side.fingers[i], Quaternion.from_euler(Vector3(0, s * fan, s * flex) * air))
		# Claws tuck in on the dive. Heavy hind feet follow the chest late.
		var tuck := 0.085 * sin(beat - 0.68) + 0.31 * pitch
		_rotate(side.fore, Quaternion(Vector3.RIGHT, air * (tuck + 0.078 * s * bank)))
		_rotate(side.thigh, Quaternion(Vector3.RIGHT, air * (0.08 + 0.095 * sin(beat - 1.3))))
		_rotate(side.hock, Quaternion(Vector3.RIGHT, air * (0.14 * sin(beat - 2.0) - 0.25 * pitch)))

	# Look into the bend and partly stabilise the eyes against body roll.
	for i in _neck.size():
		var yaw := 0.010 * sin(_clock * 1.13 + i * 0.24) - 0.044 * bank
		_rotate(_neck[i], Quaternion.from_euler(Vector3(-0.046 * pitch, yaw, -0.061 * bank) * air))

	# Propagate attitude down the tail instead of swinging the entire length
	# as a lever. The last vertebrae are still rounding the previous bend.
	var up := model.basis.inverse() * Vector3.UP
	var steering := Vector2(bank, -pitch)
	var follow := 1.0 - exp(-delta / 0.082)
	for i in _tail.size():
		steering = _trail[i].lerp(steering, follow)
		_trail[i] = steering
		var bend := steering.x * 0.087 + 0.016 * sin(_clock * 1.19 - i * 0.32)
		var flare := steering.y * 0.061 + 0.009 * sin(beat - i * 0.48)
		_rotate(_tail[i], Quaternion(up, air * bend) * Quaternion(Vector3.RIGHT, air * flare))


## Spread broad corrections over the neck, then fine-aim the skull. The
## mouth sits below its axis through the skull, which matters at long range.
func _track(delta: float, focus: Vector3, tracking: float) -> void:
	var goal := Quaternion.IDENTITY
	var target := skeleton.to_local(focus) if focus.is_finite() else Vector3.ZERO
	var weight := 0.0
	if tracking > 0.0 and focus.is_finite():
		var ray := skeleton.get_bone_global_pose(_head).origin.direction_to(target)
		var muzzle := skeleton.get_bone_global_pose(_socket).origin
		var axis := muzzle.direction_to(skeleton.get_bone_global_pose(_aim).origin)
		if not ray.is_zero_approx():
			weight = tracking * smoothstep(-0.42, 0.0, ray.dot(axis))
		if weight > 0.0:
			var turn := Quaternion(axis, ray)
			goal = goal.slerp(turn, weight * minf(1.0, deg_to_rad(55) / maxf(turn.get_angle(), 0.001)))
	_correction = _correction.slerp(goal, 1.0 - exp(-16.0 * delta)).normalized()
	var link := Quaternion.IDENTITY.slerp(_correction, 0.17)
	for i in range(5, 9):
		_rotate(_neck[i], link)
	_rotate(_head, Quaternion.IDENTITY.slerp(_correction, 0.32))
	if weight > 0.0:
		var pivot := skeleton.get_bone_global_pose(_head).origin
		var muzzle := skeleton.get_bone_global_pose(_socket).origin
		var axis := muzzle.direction_to(skeleton.get_bone_global_pose(_aim).origin)
		# Intersect the muzzle ray with a sphere about the skull pivot.
		# Rotating this point onto the target also lines up the displaced jaw.
		var offset := (muzzle - pivot).slide(axis)
		var distance_sq := pivot.distance_squared_to(target) - offset.length_squared()
		if distance_sq > 0.0:
			var sight := offset + axis * sqrt(distance_sq)
			var trim := Quaternion(sight.normalized(), pivot.direction_to(target))
			var limit := minf(1.0, 0.10 / maxf(trim.get_angle(), 0.001))
			_rotate(_head, Quaternion.IDENTITY.slerp(trim, weight * limit))
