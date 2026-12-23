shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert_wrap, specular_disabled;

#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

varying float seed;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;

// Each 24 m atlas cell has two metres of room beneath the trunk. Use just
// the two spruce cells, cutting away excess transparent area around them.
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 fade = lod_fade_amounts(MODEL_MATRIX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	lod_fade_in = fade.x;
	lod_fade_out = fade.y;
	float cell = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.w * 63.0;
	vec2 margin = mix(vec2(0.274, 0.20), vec2(0.21, 0.088), cell);
	vec2 uv = mix(margin, vec2(1.0 - margin.x, 1.0), UV);
	vec2 stem = (uv - vec2(0.5, 22.0 / 24.0)) * vec2(24.0, -24.0);
	uv.x = mix(uv.x, 1.0 - uv.x, INSTANCE_CUSTOM.y);
	UV = (uv + vec2(2.0 + cell, 1.0)) / vec2(4.0, 2.0);

	// Face the active view (including the shadow camera). Keep the foot
	// anchored and a small crown footprint even when seen from overhead.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 facing = cross(right, up);
	vec3 crown = mix(up, INV_VIEW_MATRIX[1].xyz, pow(abs(INV_VIEW_MATRIX[2].y), 4.0) * 0.27);
	vec3 p = right * stem.x * length(MODEL_MATRIX[0].xyz) + crown * stem.y * length(MODEL_MATRIX[1].xyz);
	VERTEX = (VIEW_MATRIX * vec4(root + p * step(0.00001, fade.x), 1.0)).xyz;

	// Interpolate bent normals through the crown. A sunlit edge and a cool,
	// occluded foot let the same spruce turn with the valley's light.
	float h = clamp(stem.y / mix(16.5, 19.3, cell), 0.0, 1.0);
	vec3 n = right * stem.x * 0.45 + facing * 0.62 + up * (0.15 + h * 0.74);
	NORMAL = mat3(VIEW_MATRIX) * n;
	vec3 hue = mix(vec3(0.61, 0.88, 1.46), vec3(1.08, 1.04, 0.88), INSTANCE_CUSTOM.z);
	vec3 tips = mix(vec3(0.44, 0.54, 0.70), vec3(1.35, 1.24, 1.12), h);
	COLOR.rgb = hue * tips * INSTANCE_CUSTOM.w;
}

void fragment() {
	// Vary the reach of individual whorls without displacing the leader.
	vec2 uv = UV;
	float axis = fract(uv.x * 4.0) - 0.5;
	float tier = sin(uv.y * 186.0 + seed) + 0.52 * sin(uv.y * 396.0 - seed);
	uv.x += axis * tier * 0.018;
	uv.y += abs(axis) * sin(uv.y * 151.0 + seed) * 0.019;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	lod_fade_fragment(FRAGCOORD.xy);
	vec4 tree = textureGrad(atlas, uv, dx * 0.77, dy * 0.77);
	if (tree.a < 0.32) {
		discard;
	}
	float stem = smoothstep(0.0, 0.028, tree.r - tree.g);
	vec3 grain = mix(tree.rgb, vec3(dot(tree.rgb, vec3(0.24, 0.49, 0.27))), stem * 0.78);
	ALBEDO = grain * COLOR.rgb * (0.90 + 0.09 * tier);
	ROUGHNESS = 0.95;
}
