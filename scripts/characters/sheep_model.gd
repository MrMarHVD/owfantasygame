extends Node3D
## Short-striding ewe. Coordinates are in metres, with +Z toward the muzzle.

const GROOM := preload("res://assets/shaders/sheep_groom.gdshader")
const FLEECE := preload("res://assets/shaders/sheep_fleece.gdshader")
const COATS := [
	Vector3.ONE, Vector3(0.82, 0.62, 0.40), Vector3(0.135, 0.09, 0.075),
	Vector3(0.54, 0.56, 0.62), Vector3(0.95, 0.89, 0.85),
]
const LIMBS := [["ArmL", "KneeL"], ["HipR", "HockR"], ["ArmR", "KneeR"], ["HipL", "HockL"]]
const STRIDE := 0.72

var coat_index := 0
var _seed := 0
var _time := 0.0
var _elapsed := 0.0
var _last_state: StringName
var _phase := 0.0
var _walk := 0.0
var _graze := 0.0
var _bones := {}
var _rig: Skeleton3D
var _wool: ShaderMaterial


func _ready() -> void:
	_rig = $Anatomy/EweRig/Skeleton3D
	var skin: MeshInstance3D = $Anatomy/EweRig/Skeleton3D/Sheep
	for i in _rig.get_bone_count():
		_bones[_rig.get_bone_name(i)] = i
	_wool = ShaderMaterial.new()
	_wool.shader = FLEECE
	skin.set_surface_override_material(skin.mesh.surface_find_by_name("Fleece"), _wool)
	set_coat(_seed)


func set_coat(seed_value: int) -> void:
	_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	coat_index = rng.randi_range(0, COATS.size() - 1)
	_time = rng.randf_range(0, TAU)
	if _wool:
		_wool.set_shader_parameter("tint", COATS[coat_index])
		_wool.set_shader_parameter("marking", 1.0 if coat_index == 4 else 0.0)
		_wool.set_shader_parameter("seed_offset", rng.randf_range(0, 100))
		AnimalGroom.configure(_rig, GROOM, _wool)


func head_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, -0.035, 0.065)


func update_pose(state: StringName, delta: float, speed: float) -> void:
	if _last_state != state:
		_last_state = state
		_elapsed = 0.0
	_elapsed += delta
	_time += delta
	_phase = fposmod(_phase + speed * delta / STRIDE, 1.0)
	_walk = move_toward(_walk, float(state == &"walk"), delta * 6.0)
	_graze = move_toward(_graze, float(state == &"graze"), delta * 1.45)
	var graze := smoothstep(0.0, 1.0, _graze)
	var fall := smoothstep(0.0, 0.80, _elapsed) if state == &"death" else 0.0
	var recoil := sin(PI * minf(1.0, _elapsed / 0.30)) if state == &"hit" else 0.0
	var bob := 0.009 * _walk * sin(TAU * _phase * 2.0)
	var nod := ((0.023 - 0.015 * graze) * sin(1.75 * _time) + 0.05 * _walk * sin(TAU * _phase * 2.0)) * (1.0 - fall)
	_rig.set_bone_pose_position(_bones.Body, Vector3(0, 0.55 + bob - 0.30 * fall, -0.055 * recoil))
	_rig.set_bone_pose_rotation(_bones.Body, Quaternion(Vector3.BACK, fall * PI * 0.5))
	_rig.set_bone_pose_rotation(_bones.Neck, Quaternion(Vector3.RIGHT, 1.53 * graze + nod - 0.24 * recoil))
	var nibble := graze * 0.024 * sin(11.0 * _time)
	_rig.set_bone_pose_rotation(_bones.Head, Quaternion(Vector3.RIGHT, -graze + nibble)
		* Quaternion(Vector3.UP, sin(_time * 1.35) * 0.12 * (1.0 - fall)))
	var twitch := pow(maxf(0, sin(_time * 3.2)), 18) * (1.0 - fall)
	_rig.set_bone_pose_rotation(_bones.EarL, Quaternion(Vector3.BACK, 0.26 * twitch))
	_rig.set_bone_pose_rotation(_bones.EarR, Quaternion(Vector3.UP, 0.15 * twitch))
	_rig.set_bone_pose_rotation(_bones.Tail, Quaternion(Vector3.BACK, 0.15 * sin(_time * 4) * (1.0 - fall)))
	for i in 4:
		_step(i, fposmod(_phase + i * 0.25, 1.0), bob, graze, fall)


func _step(i: int, phase: float, bob: float, graze: float, fall: float) -> void:
	var front := i % 2 == 0
	var leg: int = _bones[LIMBS[i][0]]
	var rest := _rig.get_bone_rest(leg).origin
	var length := 0.479 if front else 0.472
	var swing := clampf((phase - 0.6) / 0.4, 0.0, 1.0)
	var flex := sin(PI * swing) * _walk
	var bend := (0.92 if front else -0.73) * (flex + 0.73 * fall)
	var reach := STRIDE * (0.30 - phase + smoothstep(0, 1, swing)) * _walk
	if front:
		reach += (0.051 if i == 0 else -0.051) * graze
	var angle := -asin(reach / length) - bend * 0.50
	# Keep the middle of the split hoof planted throughout stance.
	var joint := _rig.get_bone_rest(_bones[LIMBS[i][1]]).origin
	var hoof := Vector3(0, -length, 0.019) - joint
	var local_y := joint.rotated(Vector3.RIGHT, angle).y + hoof.rotated(Vector3.RIGHT, angle + bend).y
	rest.y += (0.055 * flex - length - local_y - bob) * (1.0 - fall)
	_rig.set_bone_pose_position(leg, rest)
	_rig.set_bone_pose_rotation(leg, Quaternion(Vector3.RIGHT, angle))
	_rig.set_bone_pose_rotation(_bones[LIMBS[i][1]], Quaternion(Vector3.RIGHT, bend))
