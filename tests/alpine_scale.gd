extends SceneTree
## Check F8 on the actual Alpine viewport and restore all shared options.
## godot --headless --path . -s res://tests/alpine_scale.gd

const Scale := preload("res://scripts/world/alpine/render_scale.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _toggle() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F8
	key.pressed = true
	root.push_input(key)
	key.pressed = false
	root.push_input(key)


func _run() -> void:
	_check(Scale.scale_for(Vector2i(960, 540)) == 1.0, "Unnecessary upscaling")
	_check(is_equal_approx(Scale.scale_for(Vector2i(1920, 1080)), .60), "1080p budget")
	_check(Scale.scale_for(Vector2i(3840, 2160)) == .5, "4K quality floor")
	root.size = Vector2i(1920, 1080)
	var taa := root.use_taa
	var lod := root.mesh_lod_threshold
	var scene := preload("res://scenes/dev/alpine.tscn").instantiate()
	root.add_child(scene)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var sun := scene.get_node("Daylight/Afternoon") as DirectionalLight3D
	var env := sun.get_world_3d().environment
	var metal := RenderingServer.get_current_rendering_driver_name() == "metal"
	var native := OS.get_cmdline_user_args().has("--native")
	for i in 3:
		for frame in 4:
			await process_frame
		var balanced := metal and not native
		var scale := 1.0 if native else (.6 if metal else .85)
		_check(is_equal_approx(root.scaling_3d_scale, scale), "Incorrect scale")
		_check(root.size == Vector2i(1920, 1080), "Resized canvas")
		_check(root.use_taa == (taa and not balanced), "Temporal filtering conflict")
		_check(env.ssr_enabled != balanced and env.ssao_enabled and env.ssil_enabled, "Unexpected lighting")
		_check(sun.shadow_enabled and sun.directional_shadow_max_distance == (155.0 if balanced else 265.0), "Shadow range")
		_check(is_equal_approx(root.mesh_lod_threshold, 1.8 if balanced else lod), "LOD threshold")
		if metal:
			var fade := Vector2(124, 154) if balanced else Vector2(210, 262)
			_check(scene.stream._soil.get_shader_parameter("terrain_shadow_fade") == fade, "Stream shadow fade")
			var ground: ShaderMaterial = scene.get_node("Ground").get_child(0).mesh.surface_get_material(0)
			_check(ground.get_shader_parameter("terrain_shadow_fade") == fade, "Home shadow fade")
		if i < 2:
			_toggle()
			native = not native
	scene.free()
	_check(root.use_taa == taa and root.mesh_lod_threshold == lod, "Viewport state leaked")
	_check(root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and root.scaling_3d_scale == 1.0, "Upscaler leaked")
	if not failed:
		print("Alpine scaling and F8 passed on ", RenderingServer.get_current_rendering_driver_name())
	quit(1 if failed else 0)
