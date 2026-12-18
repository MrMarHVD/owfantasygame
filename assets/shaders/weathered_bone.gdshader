shader_type spatial;

// Rest coordinates keep peat stains and small mineral pits fixed to the
// articulated mesh. COLOR stores cavity exposure, enamel and the eye lights.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
instance uniform float ember_strength = 1.0;
varying vec3 rest;
varying vec3 axis;

void vertex() {
	rest = CUSTOM0.xyz;
	axis = abs(CUSTOM1.xyz);
}

float flecks(vec3 p, vec3 weights) {
	return dot(weights, vec3(texture(grain, p.zy).r, texture(grain, p.xz).r, texture(grain, p.xy).r));
}

void fragment() {
	vec3 w = axis * axis;
	w /= max(dot(w, vec3(1.0)), 0.001);
	float exposure = COLOR.r;
	float enamel = COLOR.g;
	float spark = COLOR.b;
	float dirt = smoothstep(.37, .76, flecks(rest * 3.6, w) + .35 * (.8 - exposure));
	float pore = flecks(rest * 35.0, w);
	float pits = smoothstep(.58, .78, pore);
	vec3 ivory = mix(vec3(.66, .54, .35), vec3(.22, .14, .067), dirt);
	ivory = mix(ivory, vec3(.83, .72, .5), enamel * .75);
	ALBEDO = ivory * (.05 + .95 * exposure * exposure) * (1.08 - .17 * pore - .23 * pits) * (1.0 - spark);
	AO = exposure;
	SPECULAR = (.26 + .19 * enamel) * exposure;
	ROUGHNESS = .72 + .13 * pits - .25 * enamel;
	float core = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = vec3(2.6, .37, .04) * spark * ember_strength * (.34 + core * core);
}
