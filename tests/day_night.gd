extends SceneTree
## Exercise the actual world sky, shadow light, overnight AI window and
## adaptation while entering and leaving a cave, without rendering a frame.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var scene := preload("res://scenes/world/world.tscn")
	var world := scene.instantiate()
	var day := world.get_node("DayNight")
	var sun := world.get_node("Sun") as DirectionalLight3D
	var noon := sun.basis.z
	var env: Environment = world.get_node("WorldEnvironment").environment
	var sky := env.sky.sky_material as ShaderMaterial
	var ground := world.get_node("Terrain").material as ShaderMaterial
	root.add_child(world)
	_check(env.ssil_enabled and env.ssr_enabled, "Missing indirect lighting or reflections")
	var outdoor_radius := env.ssil_radius
	var outdoor_bounce := env.ssil_intensity
	_check(ground.shader.get_shader_uniform_list().any(func(u: Dictionary): return u.name == "bed_light"),
			"Terrain missing underwater lighting")
	_check(ground.get_shader_parameter("caustics") is Texture2D, "Missing wave map on lake bed")
	var bed: Vector3 = ground.get_shader_parameter("bed_light")
	_check(bed.z > 0.9 and bed.x * noon.x + bed.y * noon.z > 0.0, "Incorrect noon refraction")
	_check(day.hour == 12.0 and day.day_seconds == 1200.0, "Default exploration clock changed")
	_check(sun.basis.z.is_equal_approx(noon) and is_equal_approx(sun.light_energy, 1.95), "Noon light changed")
	_check(sky.shader.get_shader_uniform_list().any(func(u: Dictionary): return u.name == "solar_cycle"),
			"World sky missing solar uniforms")
	day.hour = 18.99
	_check(not day.is_night(), "AI night starts before 19:00")
	day._process(1.0)
	_check(day.is_night(), "AI missed sundown")
	day.hour = 24.0
	_check(day.is_night() and day.hour == 0.0, "Clock wrap")
	_check(sun.light_energy > 0.0 and sun.light_energy < 0.4 and sun.light_color.b > sun.light_color.r,
			"No cool moonlight at midnight")
	_check(sun.basis.z.is_equal_approx(noon), "Moon should culminate at midnight")
	_check(env.fog_light_energy < 0.65, "Daylight in night fog")
	_check(ground.get_shader_parameter("bed_light").z == 0.0, "Sun caustics at midnight")
	day.hour = 5.0
	_check(not day.is_night(), "AI missed dawn")
	day.day_seconds = 120.0
	day._process(240.0)
	_check(is_equal_approx(day.hour, 5.0), "Elapsed time drift")
	day.hour = -1.0
	_check(is_equal_approx(day.hour, 23.0), "Rewinding did not wrap")
	day.day_seconds = 0.0
	day.hour = 12.0
	day.set_underground(2.0)
	day._process(0.05)
	_check(sun.light_energy > 0 and sun.light_energy < 1.95, "Cave should fade in")
	day._process(1.0)
	_check(day.hour == 12.0 and not sun.visible, "Direct light in cave")
	_check(ground.get_shader_parameter("bed_light").z == 0.0, "Sun caustics underground")
	_check(env.ambient_light_sky_contribution == 0.0 and env.ambient_light_energy > 0, "Cave ambient")
	_check(env.fog_aerial_perspective == 0.0 and env.fog_density > 0.01, "Sky in cave mist")
	_check(env.ssil_radius < outdoor_radius and env.ssil_intensity > outdoor_bounce, "Cave bounce light")
	day.hour = 0.0
	_check(not sun.visible, "Moon inside cave")
	var data: Vector4 = sky.get_shader_parameter("solar_cycle")
	_check(data.y < 0.0 and data.w == 1.0, "Sky did not follow clock and underground depth")
	var another := scene.instantiate()
	_check(another.get_node("Terrain").material != ground, "World instances share underwater lighting")
	var other_env: Environment = another.get_node("WorldEnvironment").environment
	_check(other_env != env and other_env.sky.sky_material != sky, "World instances share a clock material")
	another.free()
	day.set_underground(0.0)
	day._process(1.0)
	_check(sun.visible and env.ambient_light_sky_contribution == 1.0, "Stuck underground")
	var previous := sun.light_energy
	for minute in 1440:
		day.hour = minute / 60.0
		_check(absf(sun.light_energy - previous) < 0.04, "Abrupt light change at minute %d" % minute)
		previous = sun.light_energy
	world.free()
	print("Day/night clock, sky and cave checks ", "failed" if _failed else "passed")
	quit(int(_failed))
