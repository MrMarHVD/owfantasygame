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
var _neck: int
var _head: int
var _correction := Quaternion.IDENTITY


func attach(actor: CharacterBody3D) -> void:
	# Keep the high-detail dragon out of memory until it is actually summoned.
	if not _scene:
		_scene = load(MODEL)
	model = _scene.instantiate()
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
	_neck = skeleton.find_bone("Neck08")
	_head = skeleton.find_bone("Head")
	for clip in LOOPS:
		var animation := player.get_animation(clip)
		animation.loop_mode = Animation.LOOP_LINEAR


func play(clip: StringName, blend := 0.22) -> void:
	player.play(clip, blend)
	player.advance(0.0)


func advance(delta: float, pitch: float, bank: float, focus := Vector3.INF, tracking := 0.0) -> void:
	model.rotation = Vector3(pitch, 0.0, bank)
	player.advance(delta)
	if tracking > 0.0 or not _correction.is_equal_approx(Quaternion.IDENTITY):
		_track(delta, focus, tracking)
	mouth = skeleton.to_global(skeleton.get_bone_global_pose(_socket).origin)
	direction = mouth.direction_to(skeleton.to_global(skeleton.get_bone_global_pose(_aim).origin))


## Tilt the animated head and upper neck together. Use a point between the
## joints as the pivot so the jaw displacement is included in the sightline.
func _track(delta: float, focus: Vector3, tracking: float) -> void:
	var neck := skeleton.get_bone_global_pose(_neck)
	var head := skeleton.get_bone_global_pose(_head)
	var pivot := neck.origin.lerp(head.origin, 0.5)
	var goal := Quaternion.IDENTITY
	if tracking > 0.0:
		var ray := pivot.direction_to(skeleton.to_local(focus))
		var muzzle := skeleton.get_bone_global_pose(_socket).origin
		var axis := muzzle.direction_to(skeleton.get_bone_global_pose(_aim).origin)
		if ray.dot(axis) > 0.0:
			var turn := Quaternion(axis, ray)
			var angle := turn.get_angle()
			goal = goal.slerp(turn, tracking * minf(1.0, 0.61 / maxf(angle, 0.001)))
	_correction = _correction.slerp(goal, 1.0 - exp(-12.0 * delta)).normalized()
	var half := Basis(Quaternion.IDENTITY.slerp(_correction, 0.5))
	neck.basis = half * neck.basis
	skeleton.set_bone_global_pose(_neck, neck)
	head = skeleton.get_bone_global_pose(_head)
	head.basis = half * head.basis
	skeleton.set_bone_global_pose(_head, head)
