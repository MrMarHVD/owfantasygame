extends OmniLight3D
## The flame billows on the GPU. Each light follows its own slow draft
## with a smaller, faster flicker near the burning head.

static var _fire: QuadMesh
var _clock := 0.0
var _energy := 0.0


func install(at: Vector3, phase: float, hall: bool) -> void:
	name = "Firelight"
	position = at
	_clock = phase
	_energy = 3.6 if hall else 4.2
	light_color = Color("ffb975")
	light_energy = _energy
	light_size = 0.17
	omni_range = 7.8 if hall else 6.9
	omni_attenuation = 0.82
	distance_fade_enabled = true
	distance_fade_begin = 20.0
	distance_fade_length = 7.0
	if not _fire:
		_fire = QuadMesh.new()
		_fire.size = Vector2(0.95, 0.95)
		var fire := ShaderMaterial.new()
		fire.shader = preload("res://assets/shaders/oreic_fire.gdshader")
		_fire.material = fire
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	flame.mesh = _fire
	flame.set_instance_shader_parameter(&"phase", phase)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.extra_cull_margin = 0.5
	add_child(flame)
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func _sync_visibility() -> void:
	set_process(is_visible_in_tree())


func _process(delta: float) -> void:
	_clock += delta
	light_energy = _energy * (1.0 + 0.063 * sin(_clock * 6.3) + 0.035 * sin(_clock * 19.8)
			+ 0.025 * sin(_clock * 28.1))
