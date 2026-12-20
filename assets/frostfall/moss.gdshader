shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float fade_end = 24.0;
varying vec3 world;

void vertex() {
	float range_m = distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	VERTEX *= 1.0 - smoothstep(fade_end * 0.68, fade_end, range_m);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Centimetre-scale changes in moisture cross the seams between cushions.
	vec2 p = world.xz + world.y * vec2(0.31, -0.19);
	vec3 leaf = texture(leaf_litter, p * 2.1).rgb;
	vec2 grain = texture(relief, p * 1.6).rg - 0.5;
	vec2 fibre = texture(relief, p.yx * 4.4).gr - 0.5;
	float fleck = smoothstep(0.024, 0.26, leaf.g * 0.82 + leaf.r * 0.18);
	float dry = smoothstep(0.045, 0.21, texture(leaf_litter, p * 0.39).r);
	vec3 tint = mix(vec3(0.74, 0.89, 0.83), vec3(1.24, 1.04, 0.78), dry);
	ALBEDO = COLOR.rgb * tint * (0.43 + 1.35 * fleck);
	vec2 bump = (grain * 1.55 + fibre * 0.94) * (1.0 - UV.x * 0.65);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(bump.x, 0.0, -bump.y));
	ROUGHNESS = 0.96;
	SPECULAR = 0.08;
	AO = COLOR.a * (0.62 + 0.38 * fleck);
	AO_LIGHT_AFFECT = 0.45;
}
