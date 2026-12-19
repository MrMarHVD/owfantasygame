shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://assets/shaders/foliage_wind.gdshaderinc"

// Each triangle represents a narrow bundle. Its normal rolls around the
// shoot, independent of the facing of the individual strands.
void vertex() {
	VERTEX = apply_tree_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME,
			MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float tip = UV.y;
	float freshness = UV.x;
	vec3 old = mix(vec3(0.012, 0.026, 0.009), vec3(0.079, 0.122, 0.036), tip);
	vec3 spring = mix(vec3(0.046, 0.065, 0.012), vec3(0.32, 0.34, 0.065), tip);
	vec3 needle = mix(old, spring, freshness) * (0.65 + 0.59 * UV2.y);
	ALBEDO = needle;
	BACKLIGHT = needle * vec3(0.9, 0.76, 0.4);
	ROUGHNESS = 0.62;
	SPECULAR = 0.19;
	AO = 0.4 + 0.6 * tip;
	AO_LIGHT_AFFECT = 0.5;
}
