extends HighroadLight
## The canopy breaks the low western sun into small pools of direct light.
## Use Highroad's sky, shadow cascades, leaf drift and contact illumination.

var magic: bool


func illuminate(is_magic: bool) -> void:
	magic = is_magic
	build()
	var rays := Vector3(0.39, -0.29, 0.89) if magic else Vector3(0.51, -0.66, 0.9)
	sun.basis = Basis.looking_at(rays.normalized())
	sun.light_color = Color("ffd59a") if magic else Color("ffe6bf")
	sun.light_energy = 4.2 if magic else 4.0
	sun.light_volumetric_fog_energy = 1.65
	var atmosphere := environment.sky.sky_material as ShaderMaterial
	atmosphere.set_shader_parameter("sun_direction", -rays.normalized())
	var light := sun.light_color.srgb_to_linear() * sun.light_energy
	atmosphere.set_shader_parameter("sun_radiance", Vector3(light.r, light.g, light.b))
	environment.fog_density = .82
	environment.fog_depth_begin = 6.0
	environment.fog_depth_end = 136.0 if magic else 186.0
	environment.fog_depth_curve = 1.24
	environment.fog_light_color = Color("899ba1")
	environment.fog_aerial_perspective = .21
	environment.ambient_light_energy = .50 if magic else .56
	environment.ambient_light_sky_contribution = .82
	environment.ambient_light_color = Color("87a3b6")
	environment.adjustment_contrast = 1.09
	environment.adjustment_saturation = 1.12
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = .002 if magic else .0032
	environment.volumetric_fog_length = 75.0
	environment.volumetric_fog_ambient_inject = .15
	environment.volumetric_fog_anisotropy = .55
	for material in _materials:
		material.set_shader_parameter("woodland", .81)


## Replace Highroad's distant road hollows with two local mist banks.
func _hollow(_z: float, bank: float, mist: Material) -> void:
	var vapour := FogVolume.new()
	vapour.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	vapour.material = mist
	vapour.position = Vector3(bank, 0, -25) if bank < 0 else Vector3(18, 10, -36)
	vapour.size = Vector3(36, 5, 24) if bank < 0 else Vector3(84, 7, 42)
	if not magic:
		vapour.position.y += 26.0
		vapour.size *= 2.0
	add_child(vapour)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		_air.global_position = camera.global_position
