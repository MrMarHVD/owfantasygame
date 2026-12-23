extends SceneTree
## godot --headless --path . -s res://tests/render_scale.gd [-- --native]

const World := preload("res://scenes/world/world.tscn")
var failed := false
var metal := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _check_scale(size: Vector2i, scale: float) -> void:
	root.size = size
	_check(root.get_visible_rect().size == Vector2(size), "HUD should stay at output resolution")
	_check(is_equal_approx(root.scaling_3d_scale, scale), "Unexpected scale at %s, got %s" % [size, root.scaling_3d_scale])
	_check(root.use_taa == (not metal or scale == 1.0), "Incorrect temporal filtering")
	if scale < 1.0:
		var mode := Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if metal else Viewport.SCALING_3D_MODE_FSR
		_check(root.scaling_3d_mode == mode, "Unexpected upscaler")


func _toggle() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F8
	key.pressed = true
	root.push_input(key)
	key.echo = true
	root.push_input(key)
	key.echo = false
	key.pressed = false
	root.push_input(key)


func _run() -> void:
	metal = RenderingServer.get_current_rendering_driver_name() == "metal"
	root.size = Vector2i(1920, 1080)
	var world := World.instantiate()
	root.add_child(world)
	if OS.get_cmdline_user_args().has("--native"):
		_check_scale(root.size, 1.0)
		_toggle()
	_check_scale(root.size, 0.6 if metal else 0.85)
	_check_scale(Vector2i(1280, 720), .9 if metal else 1.0)
	_check_scale(Vector2i(2560, 1440), .5 if metal else 0.75)
	_check_scale(Vector2i(3840, 2160), .5 if metal else 0.6)
	_toggle()
	_check_scale(root.size, 1.0)
	_check_scale(Vector2i(1920, 1080), 1.0)
	world.free()
	world = World.instantiate()
	root.add_child(world)
	_check_scale(root.size, 1.0)
	_toggle()
	_check_scale(root.size, 0.6 if metal else 0.85)
	world.free()
	_check(is_equal_approx(root.scaling_3d_scale, 1.0), "World leaked scaling into the next scene")

	root.scaling_3d_scale = 1.25
	world = World.instantiate()
	root.add_child(world)
	_toggle()
	world.free()
	_check(is_equal_approx(root.scaling_3d_scale, 1.25), "Overrode scripted capture scale")
	quit(1 if failed else 0)
