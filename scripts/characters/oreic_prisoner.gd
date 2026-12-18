class_name OreicPrisoner
extends CharacterBody3D
## Unarmed civilian. The den provides the channel clock, so the tether,
## victim's posture and final transfer to physics cannot drift apart.

const MODEL := preload("res://scenes/player/player_model.tscn")
const CLOTH := preload("res://assets/shaders/prison_rags.gdshader")
const NOISE := preload("res://assets/textures/player/detail_noise.tres")

static var _shorts_mesh: ArrayMesh

var appearance_seed := 0
var collapsed := false
var sheet := CharacterSheet.new()
var _rig: Skeleton3D
var _pose: CaptivePose
var _clock := 0.0
var _progress := 0.0
var _release := 0.0
var _skin: ShaderMaterial
var _complexion: Color
var _route: Array[Vector3]
var _animator: PlayerAnimator
var _start: Array[Transform3D]
var _escape_time := 0.0


## Use the base linen and wool meshes without equipping any adventurer gear.
class CaptiveAppearance extends PlayerAppearance:
	func _ready() -> void:
		$Skeleton3D/FeetCloth.hide()


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.30
	shape.height = 1.66
	collider.name = "Body"
	collider.shape = shape
	collider.position.y = shape.height * 0.5
	add_child(collider)
	sheet.name = "CharacterSheet"
	sheet.process_ticks = false
	add_child(sheet)

	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_clock = rng.randf_range(0.0, 30.0)
	var model := MODEL.instantiate() as PlayerAppearance
	model.set_script(CaptiveAppearance)
	model.name = "Model"
	add_child(model)
	_rig = model.skeleton
	var features := HumanFeatures.from_seed(appearance_seed)
	features.chest = rng.randf_range(-0.95, -0.4)
	features.waist = rng.randf_range(-1.0, -0.55)
	features.arms = rng.randf_range(-0.95, -0.4)
	features.legs = rng.randf_range(-0.9, -0.3)
	features.complexion *= Color(0.87, 0.89, 0.85)
	features.fit(model)
	_complexion = features.complexion
	_skin = _rig.get_node("Torso").get_surface_override_material(0)
	_dress(rng)
	_pose = CaptivePose.new(_rig)
	_pose.sample(_clock, 0.0)


func _dress(rng: RandomNumberGenerator) -> void:
	# Discard the belt and iron buckle. The body remains under the
	# cut-away portions of the sleeves and trouser legs.
	var shorts := _rig.get_node("LegsCloth") as MeshInstance3D
	if not _shorts_mesh:
		_shorts_mesh = ArrayMesh.new()
		_shorts_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shorts.mesh.surface_get_arrays(2))
	shorts.mesh = _shorts_mesh
	shorts.material_override = _rags(rng, true)
	_rig.get_node("ChestCloth").material_override = _rags(rng, false)


func _rags(rng: RandomNumberGenerator, shorts: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CLOTH
	mat.set_shader_parameter("shorts", shorts)
	mat.set_shader_parameter("pattern", rng.randf())
	mat.set_shader_parameter("detail_noise", NOISE)
	var shade := Color("524335").lerp(Color("938467"), rng.randf())
	mat.set_shader_parameter("dye", shade.darkened(0.23) if shorts else shade)
	return mat


func heart() -> Vector3:
	var chest := _rig.get_bone_global_pose(_rig.find_bone("UpperChest"))
	return _rig.to_global(chest * Vector3(0.034, 0.038, 0.14))


func _physics_process(delta: float) -> void:
	if _animator:
		_escape(delta)
		return
	_clock += delta
	if _release > 0.0:
		_release = move_toward(_release, 0.0, delta * 1.9)
		_pose.sample(_clock, _progress, smoothstep(0.0, 1.0, _release))
		if _release <= 0.0:
			_progress = 0.0
	else:
		_pose.sample(_clock, _progress)


func drain(progress: float) -> void:
	if collapsed or _animator:
		return
	_progress = clampf(progress, 0.0, 1.0)
	_release = 0.0
	var hp := minf(sheet.get_stat(&"hp"), sheet.get_stat(&"max_hp") * (1.0 - _progress))
	sheet.stats.set_base_value(&"hp", hp)
	var pallor := 1.0 - hp / sheet.get_stat(&"max_hp")
	_skin.set_shader_parameter("tint", _complexion.lerp(Color("898593"), pallor * 0.65))
	if _progress < 1.0:
		return
	collapsed = true
	collision_layer = 0
	collision_mask = 0
	$Body.set_deferred("disabled", true)
	set_physics_process(false)
	_pose.sample(_clock, 1.0)
	var fall := HumanoidRagdoll.new()
	fall.name = "Collapse"
	add_child(fall)
	fall.start(_rig, Vector3.DOWN * 0.46, Vector3.ZERO, heart())


func cancel_drain() -> void:
	if not collapsed and _progress > 0.0 and _release == 0.0:
		_release = 1.0


## The first stride starts after the sliding grille has begun to open.
## Route points are in world space, including on the exit ramp.
func free_from_cell(route: Array[Vector3]) -> void:
	if collapsed or _animator or route.is_empty():
		return
	_route = route.duplicate()
	floor_snap_length = 0.24
	for i in _rig.get_bone_count():
		_start.append(_rig.get_bone_pose(i))
	var library := AnimationPlayer.new()
	$Model.add_child(library)
	_animator = PlayerAnimator.new()
	_animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	$Model.add_child(_animator)
	_animator.setup(library)


func _escape(delta: float) -> void:
	_escape_time += delta
	var start_yaw := global_rotation.y
	var desired := Vector3.ZERO
	while not _route.is_empty():
		var offset := (_route[0] - global_position).slide(Vector3.UP)
		if offset.length() < (0.15 if _route.size() == 1 else 0.38):
			_route.pop_front()
			if _route.is_empty():
				_fade()
			continue
		var forward := offset.normalized()
		global_rotation.y = rotate_toward(start_yaw, atan2(forward.x, forward.z), delta * 6.0)
		var speed := 3.7 * smoothstep(0.35, 0.9, _escape_time)
		if _route.size() == 1:
			speed = minf(speed, offset.length() * 3.0)
		desired = forward * speed * maxf(0, forward.dot(global_basis.z))
		break
	velocity = velocity.slide(Vector3.UP).move_toward(desired, delta * 13.0) + Vector3.UP * velocity.y
	velocity += get_gravity() * delta
	move_and_slide()
	var turn := angle_difference(start_yaw, global_rotation.y) / delta
	_animator.update_state(delta, get_real_velocity().length(), false, false, turn)
	_animator.advance(delta)
	var blend := smoothstep(0.0, 0.54, _escape_time)
	for i in _start.size():
		_rig.set_bone_pose(i, _start[i].interpolate_with(_rig.get_bone_pose(i), blend))
	if blend == 1.0:
		_start.clear()


func _fade() -> void:
	var tween := create_tween().set_parallel()
	for part in _rig.get_children():
		if part is MeshInstance3D:
			tween.tween_property(part, "transparency", 1.0, 1.2).set_delay(0.5)
	tween.chain().tween_callback(queue_free)


class CaptivePose extends HumanoidPose:
	func sample(t: float, p: float, recovery := 1.0) -> void:
		# The initial pull opens the chest. The knees give way before
		# the forward fall, keeping both soles planted until release.
		var pull := smoothstep(0.0, 0.21, p) * (1.0 - smoothstep(0.64, 0.98, p)) * recovery
		var buckle := smoothstep(0.72, 1.0, p) * recovery
		var shiver := (0.65 * sin(t * 19.0) + 0.35 * sin(t * 27.4)) * pull
		var breath := sin(t * 2.1 + 0.5 * sin(t * 0.76))
		var sway := sin(t * 0.84)
		var hips := PlayerRig.rest_global("Hips")
		hips.origin += Vector3(0.023 * sway, -0.055 + 0.012 * breath, -0.04)
		hips.origin += Vector3(0.016 * shiver, 0.035 * pull - 0.26 * buckle, 0.08 * pull - 0.14 * buckle)
		_set_global("Hips", hips)
		var lean := 0.30 - 0.44 * pull + 0.21 * buckle + 0.025 * breath + 0.053 * shiver
		var turn := 0.13 * sway + 0.16 * pull * sin(t * 4.6)
		var torso := Basis.from_euler(Vector3(lean, turn, 0.056 * sin(t) + 0.04 * shiver))
		_orient("Spine", Basis.IDENTITY.slerp(torso, 0.45) * PlayerRig.rest_global("Spine").basis)
		_orient("Chest", torso * PlayerRig.rest_global("Chest").basis)
		_orient("UpperChest", torso * PlayerRig.rest_global("UpperChest").basis)
		var nod := 0.42 + 0.12 * sin(t * 1.21) - 1.0 * pull + 0.41 * buckle + 0.10 * shiver
		var gaze := Basis.from_euler(Vector3(nod, turn + 0.23 * sin(t * 0.73), -0.08 + shiver * 0.15))
		_orient("Neck", torso.slerp(gaze, 0.6) * PlayerRig.rest_global("Neck").basis)
		_orient("Head", gaze * PlayerRig.rest_global("Head").basis)
		for side in ["Left", "Right"]:
			var sign_x := 1.0 if side == "Left" else -1.0
			var ankle := Vector3(0.161 * sign_x, 0.075, 0.054 * sign_x)
			_solve(side + "UpperLeg", side + "LowerLeg", ankle, Vector3(0.27 * sign_x, 0, 1))
			_orient(side + "Foot", PlayerRig.rest_global(side + "Foot").basis)
		# Clutch the ribs on one side and reach towards the stream on the other.
		var chest := _global("UpperChest").origin
		var clutch := chest + Vector3(0.076, -0.26, 0.192)
		clutch += Vector3(0.015 * shiver, 0.25 * pull, 0.05 * pull)
		var reach := chest + Vector3(-0.18, -0.32, 0.16)
		reach += Vector3(-0.15 * pull, 0.42 * pull + 0.047 * shiver, 0.31 * pull)
		_solve("LeftUpperArm", "LeftLowerArm", clutch, Vector3(1, -1, -0.5))
		_solve("RightUpperArm", "RightLowerArm", reach, Vector3(-1, -1, -0.4))
		_point("LeftHand", Vector3(-1, 0.27, 0.04))
		_point("RightHand", Vector3(-0.23, -0.85 + 1.36 * pull, 0.39 + 0.43 * pull))
