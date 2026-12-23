extends RefCounted
## Warm side light, blue air over the pass and pockets of mist in the folds.

const SUN_DIRECTION := Vector3(0.8, -0.56, -0.33)
const WEATHER := preload("res://assets/shaders/daylight_noise.tres")


func build(parent: Node3D, _land: RefCounted) -> void:
	_atmosphere(parent)
	for point: Vector3 in [Vector3(-92, 39, -132), Vector3(-32, 52, -263),
			Vector3(151, 72, -182), Vector3(-137, 83, -209), Vector3(65, 60, -296)]:
		_mist(parent, point, Vector3(155, 21, 69))


func _atmosphere(parent: Node3D) -> Environment:
	var sun := DirectionalLight3D.new()
	sun.name = "Afternoon"
	sun.basis = Basis.looking_at(SUN_DIRECTION.normalized())
	sun.light_color = Color("ffe6bf")
	sun.light_energy = 3.63
	sun.shadow_enabled = true
	sun.shadow_bias = 0.024
	sun.shadow_normal_bias = 0.8
	sun.directional_shadow_max_distance = 265.0
	sun.directional_shadow_split_1 = 0.034
	sun.directional_shadow_split_2 = 0.114
	sun.directional_shadow_split_3 = 0.35
	sun.directional_shadow_blend_splits = true
	parent.add_child(sun)
	var sky := Sky.new()
	var air := ShaderMaterial.new()
	air.shader = preload("res://scripts/world/alpine/sky.gdshader")
	air.set_shader_parameter("weather", WEATHER)
	sky.sky_material = air
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.67
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.07
	env.ssr_enabled = true
	env.ssr_max_steps = 80
	env.ssr_depth_tolerance = 0.14
	env.ssil_enabled = true
	env.ssil_radius = 2.8
	env.ssil_intensity = 0.72
	env.ssil_sharpness = 0.92
	env.ssil_normal_rejection = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.07
	env.ssao_intensity = 1.72
	env.ssao_power = 1.52
	env.ssao_detail = 0.95
	env.ssao_light_affect = 0.21
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.48
	env.glow_intensity = 0.22
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 10.0
	env.fog_depth_end = 985.0
	env.fog_depth_curve = 0.87
	env.fog_density = 0.52
	env.fog_light_color = Color("91b7ef")
	env.fog_sun_scatter = 0.18
	env.fog_aerial_perspective = 0.25
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.000105
	env.volumetric_fog_length = 440
	env.volumetric_fog_detail_spread = 1.5
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_gi_inject = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	parent.add_child(world)
	return env


static func pocket(parent: Node3D, land: RefCounted, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(key, land.seed + 724)
	if rng.randf() > .27:
		return
	var area := Rect2(land.bounds(key)).grow(-25)
	var at := area.position + area.size * Vector2(rng.randf(), rng.randf())
	var h: float = land.height(at.x, at.y)
	if h - land.datum(at.y) > 115:
		return
	var center := Vector3(at.x, h + rng.randf_range(12, 28), at.y)
	_mist(parent, center, Vector3(rng.randf_range(94, 164), rng.randf_range(14, 27), rng.randf_range(46, 86)))


static func _mist(parent: Node3D, point: Vector3, size: Vector3) -> void:
	var mist := ShaderMaterial.new()
	mist.shader = preload("res://assets/shaders/highroad_light_mist.gdshader")
	mist.set_shader_parameter("weather", WEATHER)
	var cloud := FogVolume.new()
	cloud.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	cloud.size = size
	cloud.position = point
	cloud.material = mist
	parent.add_child(cloud)
