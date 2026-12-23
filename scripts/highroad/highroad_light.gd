class_name HighroadLight
extends Node3D
## A late afternoon cross-light grazes the mountain's west face and throws
## shadows across the road from the southwest after a rain shower.

const SUN_DIRECTION := Vector3(0.425, -0.532, -0.732)
const SUN_COLOR := Color("ffe7c7")
const SUN_ENERGY := 3.28
const SUN_DIAMETER := 0.53 # Degrees, shared by the sky disk and penumbra.
const SKY := preload("res://assets/shaders/highroad_light_sky.gdshader")
const DRIFT := preload("res://assets/shaders/highroad_light_drift.gdshader")
const MIST := preload("res://assets/shaders/highroad_light_mist.gdshader")
const WEATHER := preload("res://assets/shaders/daylight_noise.tres")

var environment := Environment.new()
var sun := DirectionalLight3D.new()
var _depth := -1.0
var _air := Node3D.new()
var _materials: Array[ShaderMaterial] = []
var canopy_query: Callable = HighroadPlan.canopy
var height_query: Callable = HighroadPlan.height


func build(road_mist := true) -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	var sky := Sky.new()
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = SKY
	atmosphere.set_shader_parameter("weather", WEATHER)
	# The cave entrance fades the scene light, not the sky. Keep radiance
	# static instead of refiltering the cubemap on every step downstairs.
	atmosphere.set_shader_parameter("sun_direction", -SUN_DIRECTION.normalized())
	var radiance := SUN_COLOR.srgb_to_linear() * SUN_ENERGY
	atmosphere.set_shader_parameter("sun_radiance", Vector3(radiance.r, radiance.g, radiance.b))
	atmosphere.set_shader_parameter("sun_radius", sin(deg_to_rad(SUN_DIAMETER * 0.5)))
	sky.sky_material = atmosphere
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.04
	# Reserve AO for close contact. Let indirect light carry colour from
	# larger surfaces such as the sunlit banks and firelit stone.
	environment.ssao_enabled = true
	environment.ssao_radius = 0.72
	environment.ssao_intensity = 1.7
	environment.ssao_power = 1.4
	environment.ssao_detail = 0.88
	environment.ssao_light_affect = 0.1
	environment.ssil_enabled = true
	environment.ssil_sharpness = 0.96
	environment.ssil_normal_rejection = 1.0
	# Local reflections on opaque wet ruts and metal. The probes below
	# supply the canopy when it falls outside the screen.
	environment.ssr_enabled = true
	environment.ssr_max_steps = 80
	environment.ssr_depth_tolerance = 0.14
	environment.glow_enabled = true
	environment.glow_intensity = 0.27
	environment.glow_hdr_threshold = 1.32
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_sky_affect = 0.0
	environment.fog_density = 0.87
	# Integrate only the near canopy shafts. The cheaper analytic haze
	# continues from the grove to the far ridges and into the blue sky.
	environment.volumetric_fog_detail_spread = 1.27
	environment.volumetric_fog_density = 0.0
	environment.volumetric_fog_albedo = Color("ffefd9")
	environment.volumetric_fog_anisotropy = 0.52
	environment.volumetric_fog_gi_inject = 0.0
	environment.volumetric_fog_sky_affect = 0.75

	sun.name = "Sun"
	sun.basis = Basis.looking_at(SUN_DIRECTION.normalized())
	sun.light_color = SUN_COLOR
	sun.light_angular_distance = SUN_DIAMETER
	sun.light_volumetric_fog_energy = 1.53
	sun.shadow_enabled = true
	sun.shadow_bias = 0.029
	sun.shadow_normal_bias = 0.84
	# Keep the near cascades at 7, 19 and 46 metres. The far one must
	# still reach the summit from the road, where self-shadow defines
	# projecting buttresses against the gully walls.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.041
	sun.directional_shadow_split_2 = 0.11
	sun.directional_shadow_split_3 = 0.267
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 172.0
	shelter(0.0)
	add_child(world)
	add_child(sun)

	_air.name = "CanopyDrift"
	add_child(_air)
	_cloud("Leaves", 54, false)
	_cloud("Pollen", 220, true)

	if not road_mist:
		return
	var mist := ShaderMaterial.new()
	mist.shader = MIST
	mist.set_shader_parameter("weather", WEATHER)
	_hollow(229.0, -4.0, mist)
	_hollow(261.0, 3.0, mist)


func _hollow(z: float, bank: float, mist: Material) -> void:
	var x := HighroadPlan.road_x(z)
	var centre := Vector3(x, HighroadPlan.height(x, z), z)
	var vapour := FogVolume.new()
	vapour.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	vapour.size = Vector3(24, 3.1, 17)
	vapour.material = mist
	vapour.position = centre + Vector3(bank, 0.6, 0)
	add_child(vapour)

	# Low, static captures for reflections in the wheel ruts. Limit each
	# to the immediate wet patch and the surrounding tree crowns.
	var canopy := ReflectionProbe.new()
	canopy.update_mode = ReflectionProbe.UPDATE_ONCE
	canopy.position = centre + Vector3.UP * 0.72
	canopy.size = Vector3(19.0, 8.0, 24.0)
	canopy.blend_distance = 3.0
	canopy.max_distance = 23.0
	canopy.mesh_lod_threshold = 4.0
	canopy.enable_shadows = false
	canopy.intensity = 0.78
	add_child(canopy)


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


## Ease from daylight into soft cold fill. Keep the outside visible up
## the stair while extinguishing the sun and open-sky reflections below.
func shelter(depth: float) -> void:
	if _depth == depth:
		return
	_depth = depth
	sun.light_energy = SUN_ENERGY * (1.0 - depth)
	sun.visible = depth < 1.0
	# Gently adapt to firelight without exposing the deepest niches.
	environment.tonemap_exposure = lerpf(1.03, 1.18, depth)
	environment.tonemap_agx_contrast = lerpf(1.28, 1.22, depth)
	environment.ssil_radius = lerpf(2.1, 1.45, depth)
	environment.ssil_intensity = lerpf(.7, .85, depth)
	environment.ambient_light_energy = lerpf(.84, .185, depth)
	environment.ambient_light_sky_contribution = 1.0 - depth
	environment.ambient_light_color = Color("8399b3")
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if depth == 1.0 else Environment.REFLECTION_SOURCE_SKY
	environment.fog_light_color = Color("b0c6e5").lerp(Color("354154"), depth)
	environment.fog_depth_begin = lerpf(10, 2, depth)
	environment.fog_depth_end = lerpf(475, 48, depth)
	environment.fog_depth_curve = lerpf(1.45, 1.02, depth)
	environment.fog_aerial_perspective = .51 * (1.0 - depth)
	environment.fog_sun_scatter = .25 * (1.0 - depth)
	environment.volumetric_fog_length = lerpf(45., 19., depth)
	environment.volumetric_fog_ambient_inject = lerpf(.17, .08, depth)
	# Shorter history keeps moving shadows from trailing across the smoke.
	environment.volumetric_fog_temporal_reprojection_amount = lerpf(.84, .68, depth)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var eye := camera.global_position
	var canopy: float = canopy_query.call(eye.x, eye.z)
	var height: float = eye.y - height_query.call(eye.x, eye.z)
	var woodland := (1.0 - _depth) * canopy * (1.0 - smoothstep(13.0, 27.0, height))
	_air.visible = woodland > 0.01
	# Shorten the scattering volume below ground to resolve the shafts.
	var scatter := _air.visible or _depth > .01
	if environment.volumetric_fog_enabled != scatter:
		environment.volumetric_fog_enabled = scatter
	if scatter:
		environment.volumetric_fog_density = .0019 * woodland + .011 * _depth
	if _air.visible:
		_air.global_position = eye
		for material in _materials:
			material.set_shader_parameter("woodland", woodland)
