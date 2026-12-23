shader_type spatial;
// Small wildflowers: vertex-coloured petals and stems (no textures), wind
// sway increasing with height, translucent petals, and a per-vertex distance
// fade that shrinks flowers into the grass instead of popping.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/foliage_light.gdshaderinc"

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform float fade_start = 80.0;
uniform float fade_end = 130.0;
uniform float translucency : hint_range(0.0, 2.0) = 0.35;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float range_m = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float fade = 1.0 - smoothstep(fade_start, fade_end, range_m);
	if (fade <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		// A shared stem phase keeps the head attached. Distant flowers
		// retain the broad sway and skip subpixel branch motion.
		float detail = 1.0 - smoothstep(12.0, 27.0, range_m);
		vec4 wind_data = vec4(UV2.y, 0.0, UV.x, 1.0);
		VERTEX = wind_position(VERTEX, NORMAL, wind_data, UV2, MODEL_MATRIX, TIME, detail) * fade;
		// Stem and basal leaf colours are significantly greener than the
		// petals. Preserve the pollen and petal colours of each species.
		float green = smoothstep(0.0, 0.04, COLOR.g - max(COLOR.r, COLOR.b));
		vec3 tint = mix(vec3(0.94, 0.97, 1.03), vec3(1.08, 1.01, 0.86), UV.x);
		COLOR.rgb *= tint * mix(1.0, 0.68 + UV2.y * 0.34, green);
		UV.y = green;
	}
}

void fragment() {
	float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(vec3(luma), COLOR.rgb, 0.91);
	ROUGHNESS = mix(0.78, 0.63, UV.y);
	SPECULAR = mix(0.12, 0.23, UV.y) * smoothstep(0.0, 0.45, dot(NORMAL, VIEW));
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.3;
	leaf_scatter = mix(vec3(2.8, 2.7, 2.6), vec3(1.72, 2.08, 1.18), UV.y)
		* translucency * COLOR.a;
	leaf_response = vec2(0.28, mix(0.12, 0.23, UV.y));
}
