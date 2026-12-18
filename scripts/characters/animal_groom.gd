class_name AnimalGroom
extends RefCounted
## One additional skinned draw near the camera. No per-frame script work.
const LOCKS := preload("res://assets/shaders/coat_locks.png")


static func configure(rig: Skeleton3D, shader: Shader, coat: ShaderMaterial) -> void:
	var hair: MeshInstance3D = rig.get_node("Groom")
	var material := hair.material_override as ShaderMaterial
	if not material:
		material = ShaderMaterial.new()
		material.shader = shader
		material.render_priority = -8
		material.set_shader_parameter("locks", LOCKS)
		hair.material_override = material
		hair.visibility_range_end = 14.0
		hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for parameter in coat.shader.get_shader_uniform_list():
		material.set_shader_parameter(parameter.name, coat.get_shader_parameter(parameter.name))
