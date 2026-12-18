extends Node3D
## Shared horse anatomy with a seed-stable coat and a four-beat walking gait.

const GROOM := preload("res://assets/shaders/horse_groom.gdshader")
const COAT := preload("res://assets/shaders/horse_coat.gdshader")
# Linear multipliers on the painted bay base. White socks and blaze are preserved.
const TINTS := [
	Vector3.ONE, Vector3(1.7, 2.3, 2.0), Vector3(0.14, 0.46, 1.0),
	Vector3(2.5, 6.7, 9.0), Vector3(2.2, 9.5, 27.0), Vector3(0.50, 0.66, 0.76)
]
const LIMBS := [["FrontL","KneeL"], ["HindR","HockR"], ["FrontR","KneeR"], ["HindL","HockL"]]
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
var _rig: Skeleton3D
var _coat: ShaderMaterial


func _ready() -> void:
	_rig = $Anatomy/HorseRig/Skeleton3D
	var skin: MeshInstance3D = $Anatomy/HorseRig/Skeleton3D/Horse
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
	_time = rng.randf_range(0, TAU)
	if _coat:
		_coat.set_shader_parameter("coat_tint", TINTS[coat_index])
		_coat.set_shader_parameter("patch_seed", rng.randf_range(0, 100))
		_coat.set_shader_parameter("paint_amount", 1.0 if rng.randf() < 0.28 else 0.0)
		AnimalGroom.configure(_rig, GROOM, _coat, true)


func head_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, -0.16, 0.142)


func update_pose(state: StringName, delta: float, speed: float) -> void:
	if _state != state:
		_state = state
		_elapsed = 0
	_elapsed += delta
	_time += delta
	_phase = fposmod(_phase + speed * delta / 1.52, 1.0)
	_grazing = move_toward(_grazing, float(state == &"graze"), delta * 1.2)
	_walking = move_toward(_walking, float(state == &"walk"), delta * 5.0)
	_fall = smoothstep(0.0, 0.92, _elapsed) if state == &"death" else 0.0
	var recoil := sin(PI * clampf(_elapsed / 0.38, 0, 1)) if state == &"hit" else 0.0
	var graze := smoothstep(0.0, 1.0, _grazing)
	var motion := 1.0 - _fall
	var nod := ((0.024 - 0.016*graze) * sin(_time*2.1) + _walking * 0.057 * sin(_phase * TAU*2)) * motion
	_rig.set_bone_pose_rotation(_bones.Neck, Quaternion(Vector3.RIGHT, graze*1.585 + nod - recoil*0.25))
	_rig.set_bone_pose_rotation(_bones.Head, Quaternion(Vector3.RIGHT, -graze*0.85 + nod))
	_rig.set_bone_pose_rotation(_bones.Tail, Quaternion(Vector3.FORWARD, motion*0.19*sin(_time*2.7)))
	_rig.set_bone_pose_rotation(_bones.Body, Quaternion(Vector3.BACK, _fall*PI*0.5))
	var bob := _walking * 0.015 * sin(_phase * TAU * 2)
	_rig.set_bone_pose_position(_bones.Body, Vector3(0, 1.15 + bob - 0.815*_fall, -0.075*recoil))
	for i in 4:
		_step(i, fposmod(_phase + i*0.25, 1.0), graze)


func _step(i: int, phase: float, graze: float) -> void:
	# Stance travels backwards at world speed. Fold fore knees back and hocks forward.
	var swing := clampf((phase - 0.6) / 0.4, 0, 1)
	var travel := 0.456 - 1.52*phase + 1.52*smoothstep(0, 1, swing)
	var flex := sin(PI*swing) * _walking
	var bend := (0.78 if i%2 == 0 else -0.64)*flex
	var stagger := (0.14 if i == 0 else -0.14) * graze if i%2 == 0 else 0.0
	var front := i%2 == 0
	var length := 1.085 if front else 1.0
	var angle := -asin(travel*_walking/length) - bend*0.5 + stagger
	var upper: int = _bones[LIMBS[i][0]]
	# Compensate for the shortened vertical reach as the planted leg swings.
	# In swing, let flexion lift the hoof. Hind fetlocks sit behind their hip.
	var rest := _rig.get_bone_rest(upper).origin
	var toe_offset := 0.021 if front else -0.064
	var lift := length*(1.0-cos(angle)) - toe_offset*sin(angle)
	var bob := _rig.get_bone_pose_position(_bones.Body).y - 1.15
	rest.y -= (lift+bob) * (1.0-flex) * (1.0-_fall)
	_rig.set_bone_pose_position(upper,rest)
	_rig.set_bone_pose_rotation(upper, Quaternion(Vector3.RIGHT, angle))
	_rig.set_bone_pose_rotation(_bones[LIMBS[i][1]], Quaternion(Vector3.RIGHT, bend))
