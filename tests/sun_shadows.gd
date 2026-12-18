extends SceneTree
## Keep dappled shade through the woodland caster range, with a bounded
## shadow map and enough resolution for shadows on the player.

var _failed := false


func _initialize() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	var sun := world.get_node("Sun") as DirectionalLight3D
	var atlas: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size")
	var filter: int = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
	_check(sun.shadow_enabled and sun.light_angular_distance == 0.0, "Expected filtered sunlight without PCSS")
	_check(filter in [1, 2] and sun.shadow_blur > 0.0, "Sun shadow filter cost or softness changed")
	_check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "Expected four cascades")
	_check(atlas <= 4096, "Directional atlas exceeds 4096 pixels per side")
	var distance := sun.directional_shadow_max_distance
	_check(distance <= 100 and distance * sun.directional_shadow_fade_start >= 64, "Forest shadow range")
	# Compare cascade end distances per texel at fixed field of view.
	# A four-way split has half the atlas width per cascade.
	var ends := Vector4(sun.directional_shadow_split_1, sun.directional_shadow_split_2,
			sun.directional_shadow_split_3, 1.0) * distance
	var previous := Vector4(0.06, 0.18, 0.45, 1.0) * 180.0
	for i in 4:
		var relative := (ends[i] / atlas) / (previous[i] / 8192.0)
		_check(relative >= 0.9 and relative <= 1.1, "Cascade %d coverage or density changed" % i)
	var environment: Environment = world.get_node("WorldEnvironment").environment
	var sky := environment.sky.sky_material as ShaderMaterial
	var diameter: Variant = sky.get_shader_parameter("sun_disk_degrees")
	_check(sky.shader.get_shader_uniform_list().any(func(u: Dictionary): return u.name == "sun_disk_degrees"),
			"Solar disk missing from sky shader")
	_check(diameter is float and is_equal_approx(diameter, 0.5), "Keep the half-degree solar disk when PCSS is off")
	print("Sun atlas ", atlas, " px, cascade ends (m) ", ends, ", disk (degrees) ", diameter)
	world.free()
	quit(1 if _failed else 0)


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true
