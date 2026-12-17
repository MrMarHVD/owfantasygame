shader_type spatial;
// Cornea / tear film over the eyeball: additive, reflection-only shell. ALBEDO is black,
// so only the specular highlights and environment reflections are added on top of the
// eye (the wet glint that makes eyes look alive). Vertex colour does not apply.
render_mode blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform float roughness : hint_range(0.0, 1.0) = 0.04;
uniform float strength : hint_range(0.0, 4.0) = 1.0;

void fragment() {
	ALBEDO = vec3(0.0);
	ROUGHNESS = roughness;
	SPECULAR = 0.5 * strength;
	METALLIC = 0.0;
}
