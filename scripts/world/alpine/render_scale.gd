extends "res://scripts/world/render_scale.gd"
## Alpine has long views and dense cutouts. On Metal, reconstruct the scene
## temporally while leaving the canvas, HUD and map at display resolution.

const PIXELS := 1152 * 648
var _metal := false
var _taa := false
var _lod := 1.0
var _sun: DirectionalLight3D
var _environment: Environment
var _ground: ShaderMaterial


func _ready() -> void:
	var window := get_tree().root
	_taa = window.use_taa
	_lod = window.mesh_lod_threshold
	_metal = RenderingServer.get_current_rendering_driver_name() == "metal" \
			and window.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and is_equal_approx(window.scaling_3d_scale, 1.0)
	super._ready()


func configure(ground: ShaderMaterial) -> void:
	if not _metal:
		return
	_sun = get_node("../Daylight/Afternoon")
	_environment = _sun.get_world_3d().environment
	_ground = ground
	_lighting(_native)


static func scale_for(size: Vector2i) -> float:
	return clampf(sqrt(float(PIXELS) / maxi(1, size.x * size.y)), .5, 1.0)


func _apply() -> void:
	if not _metal:
		super._apply()
		return
	var window := get_tree().root
	var scale := 1.0 if _native else scale_for(window.size)
	if scale < 1.0:
		window.use_taa = false
		window.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
		window.scaling_3d_scale = scale
	else:
		window.scaling_3d_scale = 1.0
		window.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		window.use_taa = _taa


func _lighting(native: bool) -> void:
	super._lighting(native)
	if not _metal or not is_instance_valid(_sun) or not is_inside_tree():
		return
	var window := get_tree().root
	_shadows(native)
	window.mesh_lod_threshold = _lod if native else 1.8
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if native else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 265.0 if native else 155.0
	_sun.directional_shadow_split_1 = .034 if native else .085
	_sun.shadow_contact_shadows_allow = native
	var fade := Vector2(210, 262) if native else Vector2(124, 154)
	_ground.set_shader_parameter("terrain_shadow_fade", fade)
	get_parent().stream.set_shadow_fade(fade)
	# Water already computes reflections from the bank, sky and local probes.
	_environment.ssr_enabled = native
	if not native:
		RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, .5, 1, 35, 85)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)


func _shadows(restore: bool) -> void:
	var path := "rendering/lights_and_shadows/directional_shadow/"
	var size: int = ProjectSettings.get_setting_with_override(path + "size")
	var compact: bool = ProjectSettings.get_setting_with_override(path + "16_bits")
	RenderingServer.directional_shadow_atlas_set_size(size if restore else mini(size, 2048), compact)


func _exit_tree() -> void:
	_sun = null
	super._exit_tree()
	if _metal:
		var window := get_tree().root
		window.use_taa = _taa
		window.mesh_lod_threshold = _lod
		_shadows(true)
		super._lighting(false)
