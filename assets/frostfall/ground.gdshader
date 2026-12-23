shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Bank distance and freeboard are interpolated over the same triangles
// the player stands on. Neither is inferred from the water screen buffer.
uniform sampler2D trail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

vec2 slope(vec2 n) {
	return (n - 0.5) * vec2(2., -2.);
}

void fragment() {
	vec3 n = normalize(face);
	vec2 p = world.xz;
	const mat2 turn = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	float drift = texture(macro_noise, p * vec2(0.017, 0.009)).r;
	float bars = texture(macro_noise, p * vec2(0.072, 0.026) + 0.31).r;
	float cracks = texture(macro_noise, p * 0.29).r;
	float grit = texture(macro_noise, p * 1.7).r;

	// Coarse cobbles settle on the exposed ridges. Dark, fine sediment
	// collects in the hollows, leaving thin reflective pools at the banks.
	vec2 a = p * 0.24;
	vec2 b = turn * p * .83;
	vec2 c = (p + world.y * vec2(0.51, -0.32)) * 0.29;
	vec3 coarse = texture(trail, a).rgb;
	vec3 fine = texture(trail, b).rgb;
	vec3 slab = texture(rock_albedo, c).rgb;
	float grade = smoothstep(0.31, 0.70, bars + 0.42 * (cracks - 0.5) + coarse.g - fine.g);
	vec2 arm = mix(texture(trail_arm, b).rg, texture(trail_arm, a).rg, grade);
	vec3 gravel = mix(fine * 0.76, coarse, grade);
	float rock = smoothstep(0.41, 0.69, 1. - n.y + drift * 0.49 + cracks * 0.25);
	vec3 mineral = mix(gravel, slab, rock);
	float grey = dot(mineral, vec3(0.31, 0.58, 0.11));
	vec3 earth = mix(vec3(grey), mineral, 0.13);
	earth *= mix(vec3(0.39, 0.52, 0.68), vec3(0.88, 0.80, 0.71), drift);
	float rim = UV.y + 0.25 * (grit - 0.5) + 0.37 * (cracks - 0.5) + 0.31 * (grey - 0.16);
	float wet = 1. - smoothstep(0.07, 0.52, rim);
	float film = (1. - smoothstep(0.01, 0.13, rim)) * smoothstep(-0.08, 0.04, UV.y);
	earth *= (1. - wet * 0.43) * (1. - film * 0.22) * (0.37 + 0.61 * arm.r);

	// Wind packs a broken crust on high bars. Gravel peaks protrude through
	// the thinner snow and steep faces shed the mantle.
	float shelter = smoothstep(4., 48., abs(p.x)) + 0.22 * smoothstep(0., 28., -p.y);
	float pack = 0.50 * drift + 0.32 * bars + 0.18 * cracks + 0.10 * (grit - 0.5);
	float snow = smoothstep(0.599, 0.725, pack + 0.43 * shelter - 0.24 * grey);
	snow *= smoothstep(0.23, 2.3, UV.x) * smoothstep(0.53, 0.94, n.y);
	float exposed = smoothstep(.005, .16, UV2.x * (.4 + grit + cracks));
	snow *= 1. - exposed;
	earth = mix(earth, mineral * vec3(.27, .26, .24) * (.4 + .6 * arm.r), exposed);
	vec3 frost = vec3(0.70, 0.82, 0.91) * (0.84 + 0.16 * cracks + 0.09 * grit);

	vec2 big = slope(texture(trail_normal, a).rg);
	vec2 small = slope(texture(trail_normal, b).rg) * turn;
	vec2 stone = slope(texture(rock_normal, c).rg);
	vec2 relief = mix(mix(small, big, grade), stone, rock);
	relief = mix(relief, small * 0.15 + stone * 0.09, snow);
	n = normalize(n + vec3(relief.x, 0., relief.y) * (1.1 - 0.85 * film));
	NORMAL = mat3(VIEW_MATRIX) * n;
	ALBEDO = mix(earth, frost, snow);
	ROUGHNESS = mix(mix(clamp(0.25 + 0.63 * arm.g - 0.29 * wet, 0.29, 0.9), 0.12, film), 0.74, snow);
	SPECULAR = mix(0.27, 0.48, wet);
	AO = mix(arm.r, 1., max(rock, snow));
}
