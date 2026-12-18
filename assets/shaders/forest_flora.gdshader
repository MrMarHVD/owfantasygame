shader_type spatial;
// Folded, vertex-tinted woodland leaves. UV2 contains branch phase and
// flexibility. The litter material skips wind and light transmission.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float fade_end = 47.0;
uniform bool fallen = false;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float distance_to_view = distance(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float fade = 1.0 - smoothstep(fade_end * 0.72, fade_end, distance_to_view);
	// Collapse each distant instance at the root before rasterization.
	if (fade <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		if (!fallen) {
			vec4 branch = vec4(UV2.y, 0.0, UV2.x, 1.0);
			vec2 bend = vec2(UV2.y * max(VERTEX.y, 0.0) * 0.16, 0.0);
			VERTEX = apply_wind(VERTEX, NORMAL, branch, bend, MODEL_MATRIX, TIME);
		}
		VERTEX *= fade;
		float hue = fract(sin(dot(origin.xz, vec2(41.31, 17.77))) * 24634.6345);
		COLOR.rgb *= mix(vec3(0.72, 0.91, 1.06), vec3(1.16, 1.02, 0.67), hue);
	}
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALBEDO = leaf.rgb * COLOR.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = fallen ? 0.94 : 0.73;
	SPECULAR = 0.19 * smoothstep(0.0, 0.45, dot(NORMAL, VIEW));
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.35;
	BACKLIGHT = ALBEDO * (fallen ? 0.0 : 0.45);
}
