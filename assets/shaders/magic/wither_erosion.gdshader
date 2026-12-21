shader_type spatial;
render_mode world_vertex_coords, cull_disabled;

uniform vec3 foot;
uniform float edge;
varying vec3 local_point;

// A single moving edge crosses armour seams, skin and hair in world space.
float grit(vec3 x) {
	vec3 n = fract(x * vec3(0.1031, 0.1030, 0.0973));
	n += dot(n, n.yzx + 33.33);
	return fract((n.x + n.y) * n.z);
}

float folds(vec3 x) {
	vec3 i = floor(x);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(x));
	vec4 cell = vec4(grit(i), grit(i + vec3(1,0,0)), grit(i + vec3(0,1,0)), grit(i + vec3(1,1,0)));
	vec4 next_cell = vec4(grit(i + vec3(0,0,1)), grit(i + vec3(1,0,1)), grit(i + vec3(0,1,1)), grit(i + vec3(1)));
	vec4 z = mix(cell, next_cell, f.z);
	return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

void vertex() {
	local_point = VERTEX - foot;
}

void fragment() {
	float grain = grit(floor(local_point * 185.0));
	float veins = folds(local_point * 14.0);
	float ripple = 0.23 * (folds(local_point * 5.0) - 0.5) + 0.12 * (veins - 0.5);
	float gap = local_point.y + ripple + (grain - 0.5) * 0.045 - edge;
	if (gap < 0.0) {
		discard;
	}
	float hot = 1.0 - smoothstep(0.0, 0.06, gap);
	float crack = exp(-abs(veins - 0.49) * 52.0) * (1.0 - smoothstep(0.08, 0.34, gap));
	ALBEDO = vec3(0.065, 0.048, 0.082) * (0.14 + veins + grain * 0.46);
	ROUGHNESS = 0.88;
	EMISSION = (hot * hot * 3.1 + crack) * vec3(0.69, 0.17, 1.44) + pow(hot, 8.0) * vec3(2.5);
}
