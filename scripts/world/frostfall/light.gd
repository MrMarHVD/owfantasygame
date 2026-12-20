extends "res://scripts/world/alpine/daylight.gd"
## Cold reflected light, a brief break in the cloud and spindrift on the divide.

func build(parent: Node3D, _land: RefCounted) -> void:
	var env := _atmosphere(parent)
	var sun := parent.get_node("Afternoon") as DirectionalLight3D
	sun.basis = Basis.looking_at(Vector3(.82, -.52, -.24).normalized())
	sun.light_color = Color("ffe2c2")
	sun.light_energy = 2.2
	var clouds := env.sky.sky_material as ShaderMaterial
	clouds.shader = preload("res://assets/frostfall/clouds.gdshader")
	clouds.set_shader_parameter("weather", WEATHER)
	env.ambient_light_energy = .58
	env.fog_depth_end = 1320
	env.fog_light_color = Color("96aec8")
	env.fog_density = .55
	env.fog_depth_curve = 1.09
	env.adjustment_saturation = 1.02
	env.tonemap_exposure = .91
	env.adjustment_contrast = 1.11
	env.glow_intensity = .12
	for point in [Vector3(-84, 35, -104), Vector3(56, 65, -190), Vector3(-130, 103, -246)]:
		_mist(parent, point, Vector3(180, 21, 51))
