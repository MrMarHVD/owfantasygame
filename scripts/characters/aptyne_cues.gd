class_name AptyneCues
extends Node3D
## The brooch catches light from both hands before projecting the spell.
## Parent under Model. Charge follows combat time, even during hit stop.

const SHADER := preload("res://assets/shaders/magic/aptyne_cues.gdshader")
const COLORS := {
	&"fireball": Color("ff6626"),
	&"ice_storm": Color("70cdff"),
	&"spark_lance": Color("ffda56"),
	&"lightning_bolt": Color("778dff"),
}
const FLASH := 0.26
const ASH := 1.40
const FOCUS := Vector3(0, 1.53, 0.60)

static var _quads: MultiMesh
var _material := ShaderMaterial.new()
var _light := OmniLight3D.new()
var _duration := 0.0
var _elapsed := 0.0
var _spell: StringName
var _dead := false
var single_hand := false
@onready var _left := get_node_or_null("../Arm_L/Palm") as Node3D
@onready var _right := get_node_or_null("../Arm_R/Palm") as Node3D


func _ready() -> void:
	if not _quads:
		# All animations share one draw. The shader places each quad by ID.
		_quads = MultiMesh.new()
		_quads.transform_format = MultiMesh.TRANSFORM_3D
		_quads.mesh = QuadMesh.new()
		_quads.instance_count = 100
		for i in _quads.instance_count:
			_quads.set_instance_transform(i, Transform3D.IDENTITY)
		_quads.custom_aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3, 4.5, 3))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = _quads
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = SHADER
	_material.set_shader_parameter(&"focus", FOCUS)
	batch.material_override = _material
	add_child(batch)
	_light.shadow_enabled = false
	_light.omni_range = 2.25
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 16
	_light.distance_fade_length = 10
	add_child(_light)
	_stop()


func charge(spell_id: StringName, progress: float) -> void:
	if _dead:
		return
	if _spell != spell_id or _duration > 0.0:
		_spell = spell_id
		_color(COLORS.get(spell_id, Color("8a76ff")))
		_material.set_shader_parameter(&"frost", spell_id == &"ice_storm")
		_material.set_shader_parameter(&"lightning", spell_id in [&"spark_lance", &"lightning_bolt"])
		_material.set_shader_parameter(&"burst", 0.0)
		_duration = 0.0
		set_process(true)
		show()
	var amount := clampf(progress, 0.0, 1.0)
	_material.set_shader_parameter(&"charge", amount)
	_light.light_energy = 0.18 + 1.25 * amount * amount


func _palm(socket: Node3D, side: float) -> Vector3:
	if not socket:
		return Vector3(side * 0.329, 0.95, 0.19)
	return to_local(socket.to_global(Vector3.BACK * 0.045))


func lightning_origin() -> Vector3:
	return to_global(_palm(_right, -1.0))


func release() -> void:
	if _dead or _spell == &"" or _duration > 0.0:
		return
	_duration = FLASH
	_elapsed = 0.0
	_material.set_shader_parameter(&"charge", 1.0)
	set_process(true)


func cancel() -> void:
	# An interruption can extinguish a windup but cannot recall a fired spell.
	if not _dead and _duration == 0.0 and _spell != &"":
		_stop()


func die() -> void:
	if _dead:
		return
	_dead = true
	_duration = ASH
	_elapsed = 0.0
	# Let the figure fall out from under its afterimage.
	top_level = true
	_color(Color("756eff"))
	_material.set_shader_parameter(&"dying", true)
	_material.set_shader_parameter(&"burst", 0.0)
	show()
	set_process(true)


func _color(tint: Color) -> void:
	_light.light_color = tint
	_material.set_shader_parameter(&"tint", tint)


func _process(delta: float) -> void:
	# Sample after the parent poses the wrists, including during follow-through.
	if not _dead:
		var right := _palm(_right, -1.0)
		_material.set_shader_parameter(&"left", right if single_hand else _palm(_left, 1.0))
		_material.set_shader_parameter(&"right", right)
		_light.position = right if single_hand or _spell == &"lightning_bolt" else FOCUS
		_material.set_shader_parameter(&"focus", _light.position)
	if _duration <= 0.0:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		_stop()
		return
	var t := _elapsed / _duration
	_material.set_shader_parameter(&"burst", t)
	if _dead:
		_light.position = Vector3(0, 1.05 + t, 0.23)
	_light.light_energy = 1.6 * sin(t * PI) if _dead else 3.3 * (1.0 - t) ** 2


func _stop() -> void:
	_spell = &""
	_duration = 0.0
	hide()
	set_process(false)
