extends Node
## Scale the 3D buffer only. The HUD and mouse coordinates stay at window resolution.
## F8 switches to native for comparison. Keep the choice when reloading a preview.

const HD_PIXELS := 1920 * 1080
static var _native := OS.get_cmdline_user_args().has("--native")


func _ready() -> void:
	var window := get_tree().root
	# Leave explicit capture or project overrides alone.
	if window.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR or not is_equal_approx(window.scaling_3d_scale, 1.0):
		set_process_unhandled_key_input(false)
		return
	window.size_changed.connect(_apply)
	if _native:
		_lighting(true)
	_apply()


func _exit_tree() -> void:
	var window := get_tree().root
	if window.size_changed.is_connected(_apply):
		window.size_changed.disconnect(_apply)
		if _native:
			_lighting(false)
		window.scaling_3d_scale = 1.0
		window.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_render_scale", false, true):
		_native = not _native
		_lighting(_native)
		_apply()
		var window := get_tree().root
		print("Render mode ", "native" if _native else "balanced",
			" 3D=", Vector2i(window.size * window.scaling_3d_scale), " output=", window.size)
		window.set_input_as_handled()


# These settings affect all viewports. Restore the project's filters on exit,
# and avoid rebuilding the screen-space buffers on every window resize.
func _lighting(native: bool) -> void:
	var shadows := "rendering/lights_and_shadows/"
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			if native else ProjectSettings.get_setting_with_override(shadows + "directional_shadow/soft_shadow_filter_quality"))
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			if native else ProjectSettings.get_setting_with_override(shadows + "positional_shadow/soft_shadow_filter_quality"))
	_screen_filter("ssao", RenderingServer.environment_set_ssao_quality, RenderingServer.ENV_SSAO_QUALITY_HIGH, native)
	_screen_filter("ssil", RenderingServer.environment_set_ssil_quality, RenderingServer.ENV_SSIL_QUALITY_HIGH, native)


func _screen_filter(effect: String, apply: Callable, quality: int, native: bool) -> void:
	var key := "rendering/environment/" + effect + "/"
	apply.call(quality if native else ProjectSettings.get_setting_with_override(key + "quality"),
			false if native else ProjectSettings.get_setting_with_override(key + "half_size"),
			ProjectSettings.get_setting_with_override(key + "adaptive_target"),
			ProjectSettings.get_setting_with_override(key + "blur_passes"),
			ProjectSettings.get_setting_with_override(key + "fadeout_from"),
			ProjectSettings.get_setting_with_override(key + "fadeout_to"))


func _apply() -> void:
	var window := get_tree().root
	var pixels := window.size.x * window.size.y
	var scale := 1.0
	if not _native and pixels >= HD_PIXELS:
		# Aim for at most 1080p of shading, with a quality floor on large Retina displays.
		scale = clampf(sqrt(float(HD_PIXELS) / pixels), 0.6, 0.85)
	# Keep the existing TAA on animated cutouts. Spatial FSR runs after TAA
	# and is bypassed by Godot at 1:1.
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	window.scaling_3d_scale = scale
