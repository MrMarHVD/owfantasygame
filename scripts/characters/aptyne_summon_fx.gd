class_name AptyneSummonFX
extends MultiMeshInstance3D
## A tilted ground seal and upright helix share one draw and one local light.
## The caster drives the gathering phase. The seal owns its fading afterglow.

const SHADER := preload("res://assets/shaders/magic/aptyne_summon.gdshader")
const AFTERGLOW := 1.28

static var _batch: MultiMesh
var _effect := ShaderMaterial.new()
var _lamp := OmniLight3D.new()
var _age := 0.0


func _ready() -> void:
	if not _batch:
		_batch = MultiMesh.new()
		_batch.transform_format = MultiMesh.TRANSFORM_3D
		_batch.mesh = QuadMesh.new()
		_batch.instance_count = 121
		for i in _batch.instance_count:
			_batch.set_instance_transform(i, Transform3D.IDENTITY)
		_batch.custom_aabb = AABB(Vector3(-1.6, -1.2, -1.6), Vector3(3.2, 4.3, 3.2))
	top_level = true
	multimesh = _batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_effect.shader = SHADER
	material_override = _effect
	_lamp.light_color = Color("7954ff")
	_lamp.omni_range = 3.6
	_lamp.light_energy = 0.0
	add_child(_lamp)
	set_process(false)


func place(point: Vector3, normal: Vector3) -> void:
	global_position = point + Vector3.UP * 0.045
	_effect.set_shader_parameter(&"slope", -Vector2(normal.x, normal.z) / normal.y)


func charge(amount: float) -> void:
	_effect.set_shader_parameter(&"charge", amount)
	_lamp.position.y = 0.45
	_lamp.light_energy = 1.55 * amount * amount


func release() -> void:
	SpellAudio.impact(self, &"rally", global_position)
	set_process(true)


func _process(delta: float) -> void:
	_age += delta
	var t := minf(_age / AFTERGLOW, 1.0)
	_effect.set_shader_parameter(&"rise", t)
	_lamp.position.y = 0.45 + 0.95 * smoothstep(0.0, 0.5, t)
	_lamp.light_energy = (1.55 + 2.7 * sin(PI * minf(t * 2.0, 1.0))) * (1.0 - t)
	if t >= 1.0:
		queue_free()
