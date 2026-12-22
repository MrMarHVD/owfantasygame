shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled;

// The same capsule describes a circular seal (zero span), a cleave or a thrust.
// Sample terrain already in the depth buffer, including the treads of stairs.
uniform sampler2D floor_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform vec3 bounds; // Radius, half length of the segment, vertical reach.

void vertex() {
	VERTEX *= 2. * vec3(bounds.x + .15, bounds.z, bounds.x + bounds.y + .15);
}

void fragment() {
	float depth = textureLod(floor_depth, SCREEN_UV, 0.).r;
	vec4 eye = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., depth, 1.);
	vec3 offset = mat3(INV_VIEW_MATRIX) * (eye.xyz / max(eye.w, .00001))
			+ (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	vec3 local = transpose(mat3(MODEL_MATRIX)) * offset;
	vec3 surface = cross(dFdx(local), dFdy(local));
	float up = abs(surface.y) / max(length(surface), .0000001);
	float mask = smoothstep(.41, .72, up) * (1. - smoothstep(bounds.z * .68, bounds.z, abs(local.y)));
	vec2 p = local.xz;
	vec2 radial = p - vec2(0., clamp(p.y, -bounds.y, bounds.y));
	float d = length(radial);
	float edge = bounds.x - d;
	float aa = clamp(fwidth(d), .004, .064);
	if (mask < .001 || edge < -.15) {
		discard;
	}

	// A stationary ice-white cutting edge and two interwoven violet threads.
	// Use arc length to keep the ornament continuous around the curved ends.
	float arc = atan(radial.y, max(.0001, abs(radial.x))) * bounds.x + p.y - radial.y;
	float pitch = PI * bounds.x + 2. * bounds.y;
	float wave = arc * (TAU * ceil(pitch * 1.45) / pitch);
	float twist = .046 * abs(sin(wave));
	float braid = abs(abs(edge - .175) - twist);
	float glow = exp(-17. * abs(edge));
	float outline = 1. - smoothstep(.008, .018 + aa, abs(edge));
	float silk = 1. - smoothstep(.004, .009 + aa, braid);
	float pulse = .55 + .45 * cos(TIME * 2.9 - arc * 3.7);
	float fill = smoothstep(-aa, aa, edge);
	float inset = smoothstep(.15, .45, edge);
	float spoke = min(abs(p.x), abs(p.y));
	float notch = abs(spoke + abs(edge - .095) - .075);
	float gems = 1. - smoothstep(.007, .014 + aa, notch);
	vec3 violet = vec3(.17, .035, .54);
	vec3 cyan = vec3(.26, 1.65, 2.25);
	vec3 radiance = violet * fill * (.26 + .09 * inset + .48 * glow);
	radiance += cyan * (outline + .27 * glow + .66 * gems);
	radiance += mix(violet, cyan, .12 + .47 * pulse) * silk;
	ALBEDO = radiance * mask;
	ALPHA = mask * min(.97, fill * .37 + outline + .45 * silk + .31 * glow);
}
