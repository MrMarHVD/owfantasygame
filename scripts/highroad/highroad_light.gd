class_name HighroadLight
extends Node3D
## A late afternoon cross-light grazes the mountain's west face and throws
## shadows across the road, with the sun behind the crowns to the left.

const SKY := preload("res://assets/shaders/highroad_light_sky.gdshader")
const DRIFT := preload("res://assets/shaders/highroad_light_drift.gdshader")
const WEATHER := preload("res://assets/shaders/daylight_noise.tres")

var environment := Environment.new()
var sun := DirectionalLight3D.new()
var _air := Node3D.new()
var _materials: Array[ShaderMaterial] = []


func build() -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	var sky := Sky.new()
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = SKY
	atmosphere.set_shader_parameter("weather", WEATHER)
	sky.sky_material = atmosphere
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.94
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.08
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.07
	environment.ssao_enabled = true
	environment.ssao_radius = 0.81
	environment.ssao_intensity = 1.68
	environment.ssao_power = 1.45
	environment.ssao_detail = 0.82
	environment.ssao_light_affect = 0.11
	environment.glow_enabled = true
	environment.glow_intensity = 0.27
	environment.glow_hdr_threshold = 1.32
	environment.fog_enabled = true
	environment.fog_light_color = Color("b0c6e5")
	environment.fog_sun_scatter = 0.25
	environment.fog_aerial_perspective = 0.73
	environment.fog_sky_affect = 0.0
	environment.fog_density = 0.00144
	# Integrate only the near canopy shafts. The cheaper analytic haze
	# continues from the grove to the far ridges and into the blue sky.
	environment.volumetric_fog_length = 45.0
	environment.volumetric_fog_detail_spread = 1.27
	environment.volumetric_fog_density = 0.0
	environment.volumetric_fog_albedo = Color("ffefd9")
	environment.volumetric_fog_anisotropy = 0.52
	environment.volumetric_fog_ambient_inject = 0.1
	environment.volumetric_fog_gi_inject = 0.0
	environment.volumetric_fog_temporal_reprojection_amount = 0.84
	environment.volumetric_fog_sky_affect = 0.75
	add_child(world)

	sun.name = "Sun"
	sun.basis = Basis.looking_at(Vector3(0.71, -0.59, 0.4).normalized())
	sun.light_color = Color("ffe7c4")
	sun.light_energy = 2.88
	sun.light_volumetric_fog_energy = 1.53
	sun.shadow_enabled = true
	sun.shadow_bias = 0.036
	sun.shadow_normal_bias = 0.96
	sun.shadow_blur = 1.31
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.066
	sun.directional_shadow_split_2 = 0.175
	sun.directional_shadow_split_3 = 0.43
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 103.0
	add_child(sun)

	_air.name = "CanopyDrift"
	add_child(_air)
	_cloud("Leaves", 54, false)
	_cloud("Pollen", 220, true)


func _cloud(label: String, count: int, pollen: bool) -> void:
	var quad := QuadMesh.new()
	var material := ShaderMaterial.new()
	material.shader = DRIFT
	material.set_shader_parameter("pollen", pollen)
	material.set_shader_parameter("leaves", ForestFlora.ATLAS)
	_materials.append(material)
	quad.material = material
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.use_custom_data = true
	cloud.mesh = quad
	cloud.instance_count = count
	cloud.custom_aabb = AABB(Vector3(-16, -9, -16), Vector3(32, 18, 32))
	var rng := RandomNumberGenerator.new()
	rng.seed = HighroadPlan.SEED + count
	for i in count:
		cloud.set_instance_transform(i, Transform3D.IDENTITY)
		cloud.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var drift := MultiMeshInstance3D.new()
	drift.name = label
	drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drift.multimesh = cloud
	_air.add_child(drift)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var eye := camera.global_position
	var canopy := HighroadPlan.canopy(eye.x, eye.z)
	var height := eye.y - HighroadPlan.height(eye.x, eye.z)
	var woodland := canopy * (1.0 - smoothstep(13.0, 27.0, height))
	_air.visible = woodland > 0.01
	# Disable the volumetric pass once outside the forest, in particular
	# for interiors, the open summit and the full market quarter.
	if environment.volumetric_fog_enabled != _air.visible:
		environment.volumetric_fog_enabled = _air.visible
	if _air.visible:
		environment.volumetric_fog_density = 0.0031 * woodland
		_air.global_position = eye
		for material in _materials:
			material.set_shader_parameter("woodland", woodland)
