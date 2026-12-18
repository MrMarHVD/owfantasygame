class_name Aptyne
extends CharacterBody3D
## Shared appearance and casting gestures. Set the seed before spawning.

const HEIGHT := 2.38
const BALANCE_POINT := Vector3(0, 1.13, 0)
const MODEL := "res://assets/models/characters/aptyne_game.glb"
const ROBE := "res://assets/models/characters/aptyne_robe.glb"
const SHADER := preload("res://assets/shaders/aptyne.gdshader")
# Linear multipliers for the dark roots and lighter silver strands.
const HAIR := [
	Vector3(0.59, 0.62, 0.73), Vector3(1.1, 0.98, 0.9),
	Vector3(2.3, 1.39, 0.82), Vector3(1.65, 1.88, 2.18),
	Vector3(3.85, 3.55, 3.23),
]

@export var appearance_seed := 0

var model: Node3D
var cast_charge := 0.0
var cast_release := 0.0
var death_progress := 0.0

var cast_spell: StringName
var aim_pitch := 0.0

var _clock := 0.0
var _arms := AptyneArms.new()
var _cloth := AptyneCloth.new()
var _head: Array[MeshInstance3D] = []
var _charge := 0.0
var _pitch := 0.0
var _previous_yaw := 0.0
var _turn := 0.0
var _glide := Vector3.ZERO
var _recoil := Vector3.ZERO
var _kick := Vector3.ZERO
var _parts: Array[MeshInstance3D] = []

static var _scene: PackedScene
static var _robe: PackedScene
static var _surfaces: Dictionary[StandardMaterial3D, ShaderMaterial] = {}


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2 | 4 | 8
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = HEIGHT
	floor_snap_length = 0.28
	collider.shape = capsule
	collider.position.y = capsule.height * 0.5
	add_child(collider)

	if not _scene:
		_scene = load(MODEL)
		_robe = load(ROBE)
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	var character := _scene.instantiate() as Node3D
	character.name = "Character"
	model.add_child(character)
	var robe := _robe.instantiate() as Node3D
	robe.name = "Robe"
	model.add_child(robe)
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	var shape := Vector4(rng.randf_range(-1, 1), rng.randf_range(-1, 1),
			rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	var skin := Vector2(rng.randf(), rng.randf_range(0.8, 1.32))
	var hair: Vector3 = HAIR[rng.randi_range(0, HAIR.size() - 1)] * rng.randf_range(0.83, 1.13)
	var breath := Vector2(rng.randf_range(1.21, 1.56), rng.randf() * TAU)
	_clock = breath.y
	for node in character.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.name.begins_with("Base_"):
			part.free()
			continue
		part.extra_cull_margin = 0.08
		if part.get_aabb().end.y > 1.7:
			_head.append(part)
		for index in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(index) as StandardMaterial3D
			if not _surfaces.has(source):
				_surfaces[source] = _surface(source)
			part.set_surface_override_material(index, _surfaces[source])
		part.set_instance_shader_parameter(&"contour", shape)
		part.set_instance_shader_parameter(&"pigment", skin)
		part.set_instance_shader_parameter(&"strand_tint", hair)
		part.set_instance_shader_parameter(&"breath", breath)
	_arms.setup(model)
	_cloth.setup(model)
	_parts.assign(model.find_children("*", "MeshInstance3D", true, false))
	_previous_yaw = rotation.y
	_process(0.0)


func recoil(direction: Vector3, damage: float) -> void:
	var local := global_basis.inverse() * direction.slide(Vector3.UP)
	_kick = (_kick + local.normalized() * clampf(damage / 180.0, 0.22, 1.0)).limit_length()


func _process(delta: float) -> void:
	_clock += delta
	var fall := smoothstep(0.0, 1.0, death_progress)
	var alive := 1.0 - fall
	# Integrate drift in world space. When the caster pivots, the hem and
	# shoulders retain their momentum instead of snapping through the turn.
	var response := 1.0 - exp(-7.5 * delta)
	_glide = _glide.lerp(velocity.slide(Vector3.UP), response)
	var motion := global_basis.inverse() * _glide
	var yaw_step := angle_difference(_previous_yaw, rotation.y)
	_previous_yaw = rotation.y
	_turn = clampf(lerpf(_turn, yaw_step / maxf(delta, 0.001), response), -5.0, 5.0)
	_pitch = lerpf(_pitch, aim_pitch, 1.0 - exp(-12.0 * delta))
	_recoil = _recoil.lerp(_kick, 1.0 - exp(-25.0 * delta))
	_kick *= exp(-9.0 * delta)
	# Follow combat time exactly up to release. Ease back after a cancelled
	# spell, or hold the final pose for the first frames of a successful cast.
	var reach := maxf(cast_charge, smoothstep(0.68, 0.96, cast_release))
	_charge = maxf(reach, _charge - delta * 6.5)
	if is_zero_approx(_charge) and cast_release <= 0.0:
		cast_spell = &""
	_pose_body(motion, fall)
	_arms.pose(_clock, motion, cast_spell, _charge * alive, cast_release * alive,
			fall, _recoil.length() * alive, _pitch + model.rotation.x)
	_cloth.pose(_clock, motion, _turn, _charge * alive, cast_release * alive, fall)
	if death_progress > 0.0:
		var fade := smoothstep(0.07, 0.94, death_progress)
		for part in _parts:
			part.transparency = fade


func _pose_body(motion: Vector3, fall: float) -> void:
	var alive := 1.0 - fall
	var wave := sin(_clock * 2.18 + 0.24 * sin(_clock * 0.89))
	var travel := smoothstep(0.0, 3.6, motion.length())
	var gather := smoothstep(0.0, 0.68, _charge) * (1.0 - smoothstep(0.68, 1.0, _charge))
	var thrust := smoothstep(0.70, 1.0, _charge) * 0.075
	var lift := 0.196 + 0.046 * wave + 0.013 * sin(_clock * 3.27)
	lift += travel * 0.058 + gather * 0.046 + _charge * 0.036 - _recoil.length() * 0.075
	var roll := 0.019 * sin(_clock * 1.26) - 0.031 * motion.x - 0.022 * _turn
	var lean := 0.014 * sin(_clock * 1.61) + 0.036 * motion.z - 0.062 * gather + thrust
	# Lean around the waist so that the feet trail behind and the head stays
	# near the collision capsule. The physics root always tracks terrain.
	model.rotation = Vector3(
			(lean + _recoil.z * 0.19) * alive + fall * 0.56,
			(0.025 * sin(_clock * 0.91) - _turn * 0.027) * alive + 0.28 * fall,
			(roll - _recoil.x * 0.17) * alive + 0.16 * fall)
	var sway := Vector3(0.024 * sin(_clock * 1.13), lift, 0.018 * cos(_clock * 1.52))
	model.position = BALANCE_POINT - model.basis * BALANCE_POINT + sway * alive
	model.position.y -= fall * 1.08
	# The ears and mouth share geometry with the boots. Apply a neck turn
	# only to their head vertices and use the same pivot for every eye layer.
	var yaw := (0.088 * sin(_clock * 0.82) * (1.0 - _charge) + 0.058 * _turn) * alive
	var nod := (-_pitch * 0.57 - lean * 0.64 + wave * 0.028) * alive + 0.16 * fall
	var gaze := Vector4(cos(yaw), sin(yaw), cos(nod), sin(nod))
	for part in _head:
		part.set_instance_shader_parameter(&"gaze", gaze)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()


## Reuse imported textures and radiance, including the patterned blue iris.
static func _surface(source: StandardMaterial3D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.resource_name = source.resource_name
	mat.shader = SHADER
	mat.set_shader_parameter(&"is_skin", source.resource_name in ["Skin", "Face"])
	mat.set_shader_parameter(&"is_hair", source.resource_name == "Hair")
	mat.set_shader_parameter(&"base_color", source.albedo_color)
	mat.set_shader_parameter(&"has_color", source.vertex_color_use_as_albedo)
	mat.set_shader_parameter(&"base_map", source.albedo_texture)
	mat.set_shader_parameter(&"grain_map", source.normal_texture)
	mat.set_shader_parameter(&"roughness_map", source.roughness_texture)
	mat.set_shader_parameter(&"roughness", source.roughness)
	mat.set_shader_parameter(&"metallic", source.metallic)
	mat.set_shader_parameter(&"specular", source.metallic_specular)
	var light := source.emission.srgb_to_linear() * source.emission_energy_multiplier
	mat.set_shader_parameter(&"radiance", Vector3(light.r, light.g, light.b))
	mat.set_shader_parameter(&"light_map", source.emission_texture)
	return mat
