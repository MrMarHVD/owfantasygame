shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

// Swatches in linear light. UV follows the folds in millimetres. UV2 stores
// coordinates on the flat stole pattern or distance from a ragged edge.
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D star_chart : filter_linear_mipmap_anisotropic, repeat_disable;
const vec3 PIGMENT[8] = {
	vec3(0.020, 0.020, 0.022), vec3(0.032, 0.032, 0.035), vec3(0.24, 0.164, 0.098),
	vec3(0.022, 0.017, 0.014), vec3(0.009, 0.008, 0.009), vec3(0.47, 0.362, 0.239),
	vec3(0.024, 0.023, 0.024), vec3(0.014, 0.014, 0.017)
};

void vertex() {
	// The weighted tails hang down even when the arm turns palm-up.
	VERTEX.y -= COLOR.b * 0.5;
}

void fragment() {
	int kind = clamp(int(round(COLOR.r * 10.0)), 0, 7);
	float broad = texture(detail_noise, UV * 0.0027).r;
	float grit = texture(detail_noise, UV * 0.026).r;
	float fibre = texture(detail_noise, UV * 0.091).r;
	float span = length(fwidth(UV));
	float weave = sin(UV.x * 4.7) * sin(UV.y * 4.5) * (1.0 - smoothstep(0.3, 1.6, span));
	float raised = 0.0;
	float metal = (kind == 2 || kind == 5) ? 1.0 : 0.0;
	if (kind == 6) {
		// Glints of surviving gilt between patches of dull, exposed backing.
		vec2 chart = UV2 / vec2(128.0, 768.0) + vec2(0.5, 0.0);
		float tarnish = smoothstep(0.50, 0.74, grit * 0.55 + fibre * 0.45);
		raised = texture(star_chart, chart).r * (0.94 - 0.62 * tarnish);
	}
	float fray = (1.0 - smoothstep(0.0, 25.0, UV2.y)) * (1.0 - metal);
	float dust = smoothstep(0.48, 0.72, 0.57 * grit + 0.43 * broad);
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	float sheen = rim * rim * rim;
	vec3 base = PIGMENT[kind] * (0.41 + broad * 0.38 + grit * 0.26 + fibre * 0.23);
	base *= 1.0 + (sheen * 0.66 + weave * 0.16) * (1.0 - metal);
	base += vec3(0.032, 0.029, 0.026) * (dust + fray * fibre * 1.8);
	base = mix(base, PIGMENT[5], raised);
	metal = max(metal, raised);
	float relief = raised * 0.65 + (0.061 * weave + 0.27 * fibre) * (1.0 - metal)
			+ broad * 0.39 + grit * 0.31;
	METALLIC = metal * 0.66;
	ROUGHNESS = mix(kind == 3 ? 0.64 : 0.85, 0.43 + dust * 0.18, metal);
	AO = COLOR.g;
	ALBEDO = base * COLOR.g * (FRONT_FACING ? 1.0 : 0.44);
	NORMAL = equipment_normal(VERTEX, NORMAL, relief);
}
