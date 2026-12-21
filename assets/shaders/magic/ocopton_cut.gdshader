shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec2 size;
uniform float charge;

void fragment() {
	// Distance to the committed segment, or to one point for Bind.
	vec2 across = vec2(UV.x, UV.y - clamp(UV.y, 0., size.y));
	float d = length(across);
	float inside = size.x - d;
	float aa = clamp(fwidth(d), .004, .055);
	float mask = smoothstep(0., aa, inside);

	// The outer line is visible immediately. A second line advances
	// outwards with the attack clock and joins it at the first strike.
	float radius = size.x - .035;
	float front = d - radius * charge;
	float rim = 1. - smoothstep(.017, .017 + aa, abs(inside - .035));
	float wave = 1. - smoothstep(.011, .011 + aa, abs(front));
	float filled = 1. - smoothstep(-aa, aa, front);
	float flare = smoothstep(.76, 1., charge);

	// Interlaced embers run around both end caps and along the long sides.
	float arc = atan(across.y, max(abs(across.x), .0001)) * size.x;
	float phase = (arc + UV.y) * 17. - charge * 8.;
	float braid = abs(inside - .13) - .034 * abs(sin(phase));
	float thread = 1. - smoothstep(.004, .004 + aa, abs(braid));
	float halo = exp(-13. * abs(inside - .04)) + exp(-17. * abs(front));
	vec3 coals = vec3(.31, .005, .009) + vec3(.56, .034, .004) * (filled + flare);
	vec3 fire = vec3(3.9, .73, .075) * rim * (1. + .6 * flare)
			+ vec3(2.8, .32, .025) * (wave + .48 * thread)
			+ vec3(.72, .06, .008) * halo;
	ALBEDO = coals + fire;
	ALPHA = mask * min(.98, .52 + .17 * filled + .16 * flare + rim + wave + .35 * thread);
}
