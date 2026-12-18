shader_type spatial;
// One depth-only surface for both wood and leaves. Bark has no flutter
// (COLOR.g == 0). Leaf vertices have a flutter weight of at least 0.25.
render_mode cull_disabled, unshaded;

#include "res://assets/shaders/foliage_wind.gdshaderinc"
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.45;

void vertex() {
	vec3 camera = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec2 fade = lod_fade_amounts(MODEL_MATRIX, camera);
	lod_fade_in = fade.x;
	lod_fade_out = fade.y;
	if (fade.y >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX = apply_tree_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME, camera);
	}
}

void fragment() {
	// Match the coverage correction of the colour cards in distant cascades.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	lod_fade_fragment(FRAGCOORD.xy);
	if (COLOR.g > 0.1) {
		float alpha = textureGrad(leaf_texture, UV, dx, dy).a;
		vec2 footprint = abs(dx) + abs(dy);
		float coverage = smoothstep(0.018, 0.13, min(footprint.x, footprint.y));
		if (alpha < alpha_cutoff * mix(1.0, 0.55, coverage)) {
			discard;
		}
	}
}
