class_name AnimalGroom
extends RefCounted
## One additional skinned draw near the camera. No per-frame script work.
const SHORT_LOCKS := preload("res://assets/shaders/short_locks.png")
const LOCKS := preload("res://assets/shaders/coat_locks.png")


static func configure(rig: Skeleton3D, shader: Shader, coat: ShaderMaterial, short_coat := false) -> void:
	var hair: MeshInstance3D = rig.get_node("Groom")
	var material := hair.material_override as ShaderMaterial
	if not material:
		material = ShaderMaterial.new()
		material.shader = shader
		material.render_priority = -8
		material.set_shader_parameter("locks", SHORT_LOCKS if short_coat else LOCKS)
		hair.material_override = material
		hair.visibility_range_end = 18.0 if short_coat else 14.0
		hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for parameter in coat.shader.get_shader_uniform_list():
		material.set_shader_parameter(parameter.name, coat.get_shader_parameter(parameter.name))
