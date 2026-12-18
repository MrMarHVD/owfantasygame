extends Node3D
## Cattle motion in metres. The rig faces +Z, with the ground at Y = 0.

const GROOM := preload("res://assets/shaders/cattle_groom.gdshader")
const COAT := preload("res://assets/shaders/cattle_coat.gdshader")
# Linear multipliers on the chestnut hide, leaving the pale face and socks intact.
const TINTS := [
	Vector3.ONE, Vector3(0.095, 0.35, 0.86), Vector3(1.85, 3.65, 5.2),
	Vector3(0.44, 0.59, 0.71), Vector3(2.6, 8.5, 17.0), Vector3(1.05, 2.98, 6.96)
]
const STRIDE := 1.24
const LEGS := [["HindL","HockL"], ["FrontL","KneeL"], ["HindR","HockR"], ["FrontR","KneeR"]]
var coat_index := 0
var _seed := 0
var _time := 0.0
var _phase := 0.0
var _grazing := 0.0
var _walking := 0.0
var _fall := 0.0
var _state: StringName
var _elapsed := 0.0
var _bones := {}
var _coat: ShaderMaterial
@onready var _rig: Skeleton3D = $Anatomy/CattleRig/Skeleton3D


func _ready() -> void:
	var skin: MeshInstance3D = $Anatomy/CattleRig/Skeleton3D/Cow
	for i in _rig.get_bone_count():
		_bones[_rig.get_bone_name(i)] = i
	_coat = ShaderMaterial.new()
	_coat.shader = COAT
	skin.set_surface_override_material(skin.mesh.surface_find_by_name("Coat"), _coat)
	set_coat(_seed)


func set_coat(seed_value: int) -> void:
	_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	coat_index = rng.randi_range(0, TINTS.size() - 1)
	_time = rng.randf_range(0.0, TAU)
	if _coat:
		_coat.set_shader_parameter("hide_tint", TINTS[coat_index])
		_coat.set_shader_parameter("pattern_seed", rng.randf_range(0.0, 100.0))
		_coat.set_shader_parameter("patch_threshold", rng.randf_range(0.40, 0.68) if rng.randf() < 0.58 else 1.4)
		AnimalGroom.configure(_rig, GROOM, _coat, true)


func head_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, -0.08, 0.07)


func update_pose(state: StringName, delta: float, speed: float) -> void:
	if _state != state:
		_state = state
		_elapsed = 0.0
	_elapsed += delta
	_time += delta
	_phase = fposmod(_phase + speed * delta / STRIDE, 1.0)
	_grazing = move_toward(_grazing, float(state == &"graze"), delta * 0.92)
	_walking = move_toward(_walking, float(state == &"walk"), delta * 4.0)
	_fall = smoothstep(0.2, 1.18, _elapsed) if state == &"death" else 0.0
	var recoil := sin(PI * clampf(_elapsed / 0.3, 0, 1)) if state == &"hit" else 0.0
	var graze := smoothstep(0.0, 1.0, _grazing)
	var motion := 1.0 - _fall
	var cycle := TAU * _phase
	var nod := (0.017 * sin(_time * 1.74) + _walking * 0.043 * sin(cycle * 2)) * motion
	_rig.set_bone_pose_rotation(_bones.Neck, Quaternion(Vector3.RIGHT, graze * 1.33 + nod - recoil * 0.22))
	var chew := 0.042 * graze * sin(_time * 5.0)
	var scan := 0.09 * motion * sin(_time * 0.9)
	_rig.set_bone_pose_rotation(_bones.Head, Quaternion(Vector3.UP, scan) * Quaternion(Vector3.RIGHT, -graze * 0.70 + chew))
	var swat := pow(maxf(0, sin(_time * 1.08)), 6) * sin(_time * 7.0)
	_rig.set_bone_pose_rotation(_bones.Tail, Quaternion(Vector3.FORWARD, motion * (0.59 * swat + 0.07 * sin(_time * 2.6))))
	_rig.set_bone_pose_rotation(_bones.Body, Quaternion(Vector3.BACK, _fall * PI * 0.5))
	var bob := _walking * 0.012 * sin(cycle * 2) + 0.004 * motion * sin(_time * 2)
	_rig.set_bone_pose_position(_bones.Body, Vector3(0.028 * _walking * cos(cycle), 1.01 + bob - 0.62 * _fall, -0.06 * recoil))
	for i in 4:
		_step(i, fposmod(_phase - i * 0.25, 1.0), graze, bob)


func _step(i: int, phase: float, graze: float, bob: float) -> void:
	# Four-beat lateral walk, with the hoof on the ground for 63% of a stride.
	var front := i % 2 == 1
	var swing := clampf((phase - 0.63) / 0.37, 0, 1)
	var travel := STRIDE * (0.315 - phase + smoothstep(0, 1, swing))
	var flex := sin(PI * swing) * _walking
	var bend := (0.81 if front else -0.73) * flex
	var stagger := (0.15 if i == 1 else -0.15) * graze if front else 0.0
	var length := 0.91 if front else 0.914
	var angle := -asin(travel * _walking / length) - bend * 0.5 + stagger
	var upper: int = _bones[LEGS[i][0]]
	var rest := _rig.get_bone_rest(upper).origin
	var lift := length * (1.0 - cos(angle)) - (0.08 if front else -0.025) * sin(angle)
	rest.y -= (lift + bob) * (1.0 - flex) * (1.0 - _fall)
	_rig.set_bone_pose_position(upper, rest)
	_rig.set_bone_pose_rotation(upper, Quaternion(Vector3.RIGHT, angle))
	_rig.set_bone_pose_rotation(_bones[LEGS[i][1]], Quaternion(Vector3.RIGHT, bend))
