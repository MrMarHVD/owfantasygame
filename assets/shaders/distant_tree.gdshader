shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;

void vertex() {
	// Each tile mixes forest and meadow chunks. Match each root's mesh band.
	vec2 band = INSTANCE_CUSTOM.w > 0.0 ? INSTANCE_CUSTOM.zw : lod_fade_range.xy;
	float d = distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	lod_fade_in = smoothstep(band.x, band.y, d);
	lod_fade_out = smoothstep(lod_fade_range.z, lod_fade_range.w, d);
	// Avoid rasterising large transparent quads inside the detailed canopy.
	if (lod_fade_in == 0.0 || lod_fade_out == 1.0) {
		VERTEX = vec3(0.0);
	}
	UV = (UV + INSTANCE_CUSTOM.xy) / vec2(4.0, 2.0);
	// Rotate about the trunk base and preserve the original tree scale.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	float scale = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * scale, 0.0),
		vec4(up * scale, 0.0), vec4(cross(right, up) * scale, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	lod_fade_fragment(FRAGCOORD.xy);
	vec4 tree = texture(atlas, UV);
	ALBEDO = tree.rgb;
	ALPHA = tree.a;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
}
