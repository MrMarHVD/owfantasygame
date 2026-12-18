shader_type spatial;

// Rest coordinates keep peat stains and small mineral pits fixed to the
// articulated mesh. COLOR stores cavity exposure, enamel and the eye lights.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
instance uniform float ember_strength = 1.0;
instance uniform bool violet_eyes = false;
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
	// Local mineral pitting catches light on the lip of a cavity. Derive
	// low-amplitude relief from the same pore sample as the stains.
	float relief = -(0.00024 * pits + 0.00012 * pore) * (1.0 - enamel) * (1.0 - spark);
	vec3 u = cross(dFdy(VERTEX), NORMAL);
	vec3 v = cross(NORMAL, dFdx(VERTEX));
	float area = dot(dFdx(VERTEX), u);
	vec3 gradient = sign(area) * (u * dFdx(relief) + v * dFdy(relief));
	NORMAL = normalize(max(abs(area), 1e-10) * NORMAL - gradient);
	AO = exposure * (1.0 - 0.19 * pits);
	SPECULAR = (.26 + .19 * enamel) * exposure;
	ROUGHNESS = .67 + .12 * pits + .13 * dirt - .25 * enamel;
	float core = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 light = vec3(2.6, .37, .04) * spark * (.34 + core * core);
	if (violet_eyes) {
		// Pin the soft pool of light to each sculpted socket in bind space.
		// The bright core sits on the eye mesh and disappears behind the brow.
		vec3 offset = vec3(abs(rest.x), rest.yz) - vec3(.032, 1.687, .108);
		float halo = exp(-dot(offset, offset) / .00014);
		vec3 violet = vec3(.42, .035, 1.5);
		light = violet * halo * (1.0 - spark);
		light += spark * mix(violet, vec3(3.4, .55, 9.0), core * core);
	}
	EMISSION = light * ember_strength;
}
