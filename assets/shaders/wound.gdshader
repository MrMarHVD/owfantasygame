shader_type spatial;
render_mode depth_draw_never, cull_back, diffuse_burley;

// UV is measured along/across the strike in metres, UV2.x into the surface.
void vertex() {
	VERTEX += NORMAL * 0.0009;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
		mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}

void fragment() {
	vec2 size = mix(vec2(.127, .016), vec2(.035, .022), UV2.y);
	vec2 p = UV / size;
	float grain = noise2d(UV * 290.);
	float edge = noise2d(UV * 74.);
	p.y += .14 * sin(5. * p.x) + .28 * (edge - .5);
	float slit = abs(p.y) + pow(abs(p.x), 2.) + .18 * (grain - .5);
	float blot = length(p * vec2(.83, .32)) + .44 * edge + .22 * grain;
	float soak = 1. - smoothstep(.64, 1.38, blot);
	float cut = 1. - smoothstep(.68, 1.04, slit);
	float depth = 1. - smoothstep(.035, .075, abs(UV2.x));
	float alpha = max(.81 * soak, cut) * depth;
	if (alpha < .025) { discard; }
	vec3 wet = mix(vec3(.045,.0007,.001), vec3(.43,.012,.007), smoothstep(.11,.64,slit));
	ALBEDO = mix(vec3(.145,.003,.001), wet, cut) * (.8 + .4 * grain);
	ROUGHNESS = mix(.62, .23, cut);
	SPECULAR = .42;
	ALPHA = alpha;
}
