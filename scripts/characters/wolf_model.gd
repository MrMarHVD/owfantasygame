extends Node3D
## Shared wolf presentation. Only the dedicated pack scene requests attacks.

const GROOM := preload("res://assets/shaders/wolf_groom.gdshader")
const COAT := preload("res://assets/shaders/wolf_coat.gdshader")
const TINTS := [
	Vector3.ONE, Vector3(.21, .235, .26), Vector3(1.34, .94, .64),
	Vector3(.91, 1.05, 1.26), Vector3(1.25, 1.32, 1.5), Vector3(.58, .48, .43)
]
const LEGS := [
	["FrontL", "ElbowL", "WristL"], ["HindR", "StifleR", "HockR"],
	["FrontR", "ElbowR", "WristR"], ["HindL", "StifleL", "HockL"]
]
const STRIDE := .94

var coat_index := 0
var _seed := 0
var _time := 0.0
var _phase := 0.0
var _sniff := 0.0
var _walking := 0.0
var _state: StringName
var _elapsed := 0.0
var _bones := {}
var _rig: Skeleton3D
var _coat: ShaderMaterial


func _ready() -> void:
	_rig = $Anatomy/WolfRig/Skeleton3D
	var skin: MeshInstance3D = $Anatomy/WolfRig/Skeleton3D/Wolf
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
		_coat.set_shader_parameter("tint", TINTS[coat_index])
		_coat.set_shader_parameter("lightness", .63 if coat_index == 4 else 0.0)
		_coat.set_shader_parameter("seed_offset", rng.randf_range(0, 100))
		AnimalGroom.configure(_rig, GROOM, _coat)


func head_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, .009, .055)


func muzzle_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, -.019, .286)


func _pitch(bone: int, angle: float, yaw := 0.0) -> void:
	_rig.set_bone_pose_rotation(bone, Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, angle))


func update_pose(state: StringName, delta: float, speed: float) -> void:
	if _state != state:
		_state = state
		_elapsed = 0.0
	_elapsed += delta
	_time += delta
	_phase = fposmod(_phase + speed * delta / STRIDE, 1.0)
	_sniff = move_toward(_sniff, float(state == &"sniff"), delta * 1.65)
	_walking = move_toward(_walking, float(state == &"walk"), delta * 6.0)
	var sniff := smoothstep(0, 1, _sniff)
	var fall := smoothstep(0, .79, _elapsed) if state == &"death" else 0.0
	var recoil := sin(PI * clampf(_elapsed / .34, 0, 1)) if state == &"hit" else 0.0
	var bite := state == &"lunge" or state == &"bite"
	var snap := state == &"snap"
	var t := _elapsed / (.86 if bite else .48)
	var gather := sin(PI * clampf(t / .34, 0, 1)) if bite else 0.0
	var thrust := smoothstep(.19, .47, t) - smoothstep(.56, 1, t) if bite or snap else 0.0
	var jaw := smoothstep(.07, .35, t) - smoothstep(.39, .51, t) if bite or snap else 0.0
	var live := 1.0 - fall
	var beat := sin(_phase * TAU * 2)
	var bob := (_walking * .013 * beat + .004 * sin(_time * 2.8)) * live
	var shift := thrust * (.29 if bite else .037) - .087 * gather - .052 * recoil
	var drop := .064 * gather + .038 * sniff + .045 * thrust
	var look := (.106 * sin(_time * 1.37) + sniff * .085 * sin(_time * 6)) * live
	var nod := (.022 * sin(_time * 2.2) + _walking * .033 * beat + sniff * .031 * sin(_time * 11)) * live
	_rig.set_bone_pose_position(_bones.Body, Vector3(0, .598 + bob - drop - .429 * fall, shift))
	_rig.set_bone_pose_rotation(_bones.Body, Quaternion(Vector3.BACK, fall * PI * .5))
	_pitch(_bones.Neck, 1.73 * sniff + nod + .40 * thrust - .21 * recoil, look * .4)
	_pitch(_bones.Head, -.94 * sniff + nod - .29 * thrust - .24 * jaw, look - .37 * recoil + (.27 * jaw if snap else 0.0))
	_pitch(_bones.Jaw, .63 * jaw)
	var flick := pow(maxf(0, sin(_time * 2.63)), 16) * live
	_pitch(_bones.EarL, -.88 * jaw - .21 * flick, .27 * flick)
	_pitch(_bones.EarR, -.88 * jaw, -.33 * flick)
	_pitch(_bones.Tail, .23 * thrust - .19 * recoil, live * .17 * sin(_time * 2.3))
	_pitch(_bones.Tip, live * .105 * sin(_time * 2), live * .21 * sin(_time * 2.3 - .8))
	for i in 4:
		_step(i, fposmod(_phase + i * .25, 1.0), bob - drop, fall, thrust if bite else 0.0)


## Two-link sagittal IK keeps each paw planted through stance. Front elbows bend
## backward, hind stifles forward. Shoulder glide extends reach into each stride.
func _step(i: int, phase: float, bob: float, fall: float, leap: float) -> void:
	var upper: int = _bones[LEGS[i][0]]
	var middle: int = _bones[LEGS[i][1]]
	var lower: int = _bones[LEGS[i][2]]
	var fore := i % 2 == 0
	var direction := 1.0 if fore else -1.0
	var swing := clampf((phase - .6) / .4, 0, 1)
	var travel := STRIDE * (.3 - phase + smoothstep(0, 1, swing)) * _walking
	var flex := sin(PI * swing) * _walking
	var rest := _rig.get_bone_rest(upper).origin
	var a := _rig.get_bone_rest(middle).origin
	var b := _rig.get_bone_rest(lower).origin
	var reach := travel * .72 + direction * .11 * leap
	var forward := a.z + b.z + reach
	var depth := -a.y - b.y + bob - .09 * flex - .07 * leap
	var available := sqrt(maxf(0, pow(a.length() + b.length() - .003, 2) - forward * forward))
	rest.y -= maxf(0, depth - available)
	rest.z += travel * .28
	_rig.set_bone_pose_position(upper, rest)
	depth = minf(depth, available)
	var distance := Vector2(forward, depth).length()
	var axis := atan2(forward, depth)
	var angle_a := acos(clampf((distance * distance + a.length_squared() - b.length_squared()) / (2 * distance * a.length()), -1, 1))
	var angle_b := acos(clampf((distance * distance + b.length_squared() - a.length_squared()) / (2 * distance * b.length()), -1, 1))
	var pitch_a := atan2(a.z, -a.y) - axis + direction * angle_a
	var pitch_b := atan2(b.z, -b.y) - axis - direction * angle_b
	_pitch(upper, pitch_a + direction * .33 * fall)
	_pitch(middle, pitch_b - pitch_a - direction * .6 * fall)
	_pitch(lower, -pitch_b + .51 * flex + .36 * fall)
