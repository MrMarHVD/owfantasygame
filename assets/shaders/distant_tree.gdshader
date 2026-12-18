shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;

uniform vec4 cell_bounds[8];
varying vec3 tree_tint;

void vertex() {
	// Each tile mixes forest and meadow chunks. Match each root's mesh band.
	vec2 band = INSTANCE_CUSTOM.w > 0.0 ? INSTANCE_CUSTOM.zw : lod_fade_range.xy;
	float d = distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	lod_fade_in = smoothstep(band.x, band.y, d);
	lod_fade_out = smoothstep(lod_fade_range.z, lod_fade_range.w, d);
	// Trim the transparent border before rasterisation. Move the vertices
	// and UVs together to keep the crown scale and root position exact.
	int index = int(INSTANCE_CUSTOM.x) + 4 * int(INSTANCE_CUSTOM.y);
	vec4 bounds = cell_bounds[index];
	vec2 trimmed = mix(bounds.xy, bounds.zw, UV);
	VERTEX.xy += (trimmed - UV) * vec2(24.0, -24.0);
	if (lod_fade_in == 0.0 || lod_fade_out == 1.0) {
		VERTEX = vec3(0.0);
	}
	UV = (trimmed + INSTANCE_CUSTOM.xy) / vec2(4.0, 2.0);
	// Continue the subtle cool/warm variation of individual mesh crowns.
	float hue = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(41.31, 17.77))) * 24634.6345);
	tree_tint = mix(vec3(0.92, 0.98, 1.04), vec3(1.06, 1.02, 0.89), hue);
	tree_tint *= mix(vec3(1.07, 1.04, 0.94), vec3(0.88, 0.93, 1.01), trimmed.y);
	// Rotate about the trunk base and preserve the original tree scale.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	float scale = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * scale, 0.0),
		vec4(up * scale, 0.0), vec4(cross(right, up) * scale, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	// Discarded pixels must not disturb mip selection at the fade boundary.
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	lod_fade_fragment(FRAGCOORD.xy);
	vec4 tree = textureGrad(atlas, UV, dx, dy);
	ALBEDO = tree.rgb * tree_tint;
	ALPHA = tree.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
}
