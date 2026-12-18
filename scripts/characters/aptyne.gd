class_name Aptyne
extends CharacterBody3D
## Shared appearance and casting gestures. Set the seed before spawning.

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

var _clock := 0.0
var _hold := 0.0
var _left: Node3D
var _right: Node3D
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
	capsule.height = 2.07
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
		part.extra_cull_margin = 0.025
		for index in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(index) as StandardMaterial3D
			if not _surfaces.has(source):
				_surfaces[source] = _surface(source)
			part.set_surface_override_material(index, _surfaces[source])
		part.set_instance_shader_parameter(&"contour", shape)
		part.set_instance_shader_parameter(&"pigment", skin)
		part.set_instance_shader_parameter(&"strand_tint", hair)
		part.set_instance_shader_parameter(&"breath", breath)
	_parts.assign(model.find_children("*", "MeshInstance3D", true, false))
	_left = _arm("L", 1.0)
	_right = _arm("R", -1.0)


## Only the shoulder rotates. Imported sleeve, wrist and nail vertices are
## authored in matching body space so a single pivot keeps seams registered.
func _arm(side: String, sign_x: float) -> Node3D:
	var arm := Node3D.new()
	arm.name = "Arm_" + side
	arm.position = Vector3(0.251 * sign_x, 1.55, 0.012)
	model.add_child(arm)
	for prefix in ["Hand_", "Nails_", "Sleeve_"]:
		for part in model.find_children(prefix + side + "*", "Node3D", true, false):
			if not arm.is_ancestor_of(part):
				part.reparent(arm)
	var palm := Node3D.new()
	palm.name = "Palm"
	palm.position = Vector3(0.078 * sign_x, -0.603, 0.118)
	arm.add_child(palm)
	return arm


func _process(delta: float) -> void:
	_clock += delta
	var fall := smoothstep(0.0, 1.0, death_progress)
	var alive := 1.0 - fall
	# Start recovery at the exact charged pose. Reach full extension
	# in the first quarter, then ease the hands back down.
	var handoff := smoothstep(0.74, 1.0, cast_release)
	var release := smoothstep(0.0, 0.74, cast_release) * (1.0 - handoff) * alive
	var windup := maxf(handoff, smoothstep(0.0, 0.92, cast_charge))
	_hold = move_toward(_hold, windup, delta * (16.0 if cast_release > 0 else 6.0))
	var charge := minf(1.0 - release, _hold) * alive
	var hover := sin(_clock * 1.4)
	model.position.y = (0.048 + hover * 0.014) * alive + charge * 0.068 - fall * 0.91
	var drift := global_basis.inverse() * velocity
	model.rotation.x = -0.037 * charge + 0.062 * release + fall * 0.36 + drift.z * 0.015 * alive
	model.rotation.z = (sin(_clock * 0.81) * 0.006 - drift.x * 0.015) * alive
	# Gather the hands to the chest, then extend both palms forward.
	var lift := 0.018 * hover - 0.93 * charge - 1.065 * release
	var spread := 0.05 + 0.15 * charge + 0.045 * release + 0.24 * fall
	var inward := 0.49 * charge + 0.29 * release
	_left.rotation = Vector3(lift, -inward, spread)
	_right.rotation = Vector3(lift, inward, -spread)
	if death_progress > 0.0:
		for part in _parts:
			part.transparency = smoothstep(0.07, 0.94, death_progress)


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
