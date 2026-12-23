extends "res://scripts/world/biome_render_scale.gd"
## Match the transition to baked mountain shadows to the active sun range.

var _ground: ShaderMaterial


func configure(ground: ShaderMaterial) -> void:
	_ground = ground
	configure_sun(get_node("../Daylight/Afternoon"), 155.0)


func _lighting(native: bool) -> void:
	super._lighting(native)
	if not _metal or not is_instance_valid(_sun):
		return
	var fade := Vector2(210, 262) if native else Vector2(124, 154)
	_ground.set_shader_parameter("terrain_shadow_fade", fade)
	get_parent().stream.set_shadow_fade(fade)
