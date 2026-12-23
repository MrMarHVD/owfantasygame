shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// UV.x follows the footway. UV.y is signed basin depth in the bed grid.
uniform sampler2D trail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D footprints : filter_linear_mipmap, repeat_disable;
uniform float rain;

varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

vec2 slope(vec2 texel) {
	return (texel - 0.5) * vec2(2., -2.);
}

// Water dripping off leaves. The wave expires before reaching the cell edge.
vec2 raindrop(vec2 p) {
	vec2 cell = floor(p);
	float hash = fract(sin(dot(cell, vec2(35.1, 17.89))) * 16138.18);
	float age = fract(hash * 8.4 + TIME * (0.13 + 0.26 * hash)) * 3.8;
	vec2 v = fract(p) - 0.5 + (fract(vec2(9.1, 13.8) * hash) - 0.5) * 0.19;
	float r = length(v);
	float wave = r - age * 0.31;
	float decay = smoothstep(0., 0.07, age) * (1. - smoothstep(0.2, 1., age));
	return v / max(r, 0.01) * sin(wave * 137.) * exp(-350. * wave * wave)
		* decay * (1. - smoothstep(0.23, 0.39, r));
}

void fragment() {
	vec3 n = normalize(face);
	vec2 p = world.xz;
	const mat2 turn = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	float broad = texture(macro_noise, p * 0.008).r;
	float damp = texture(macro_noise, p * 0.032 + 0.316).r;
	float chips = texture(macro_noise, p * 0.27).r;
	float grit = texture(macro_noise, p * 1.14).r;
	vec3 imprint = texture(footprints, p / 192. + 0.5).rgb;
	imprint *= 1.0 - smoothstep(91., 96., max(abs(p.x), abs(p.y)));
	float scatter = (chips - 0.5) * 0.84 + (grit - 0.5) * 0.3;
	float side = abs(UV.x) + scatter + (damp - 0.5) * 0.59;
	float edge = smoothstep(0.83, 1.76, side);
	float exposed = smoothstep(.005, .14, UV2.x * (.56 + grit + chips));
	float groove = abs(UV.x - 0.11 * sin(p.y * 0.73)) - 0.46;
	float wear = 1. - smoothstep(0.0, 0.35, abs(groove) + 0.06 * scatter);

	vec2 a = p * 0.245;
	vec2 b = (turn * p) * 0.327 + 0.29;
	vec2 track = p * 0.56;
	vec3 bed = texture(trail, track).rgb;
	vec2 arm = texture(trail_arm, track).rg;
	vec3 leaf = texture(dirt_albedo, a).rgb;
	vec3 needle = texture(dirt_albedo, b).rgb;
	// Keep the derivatives outside the weight branches so a masked-out
	// neighbour cannot affect the texture mip used at the blend edge.
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec2 bx = turn * dx * 0.327;
	vec2 by = turn * dy * 0.327;
	vec3 herbs = vec3(0.);
	if (edge > 0.) {
		herbs = textureGrad(grass_albedo, b, bx, by).rgb;
	}
	vec2 rock_uv = (p + world.y * vec2(0.61, -0.44)) * 0.32;
	vec2 rx = dFdx(rock_uv);
	vec2 ry = dFdy(rock_uv);
	float mix_soil = smoothstep(0.29, 0.68, broad + 0.23 * scatter + needle.g - leaf.g);
	float stone = smoothstep(0.16, 0.45, 1.0 - n.y + 0.18 * scatter + 0.27 * imprint.b);
	vec3 slab = vec3(0.);
	if (stone > 0.) {
		slab = textureGrad(rock_albedo, rock_uv, rx, ry).rgb;
	}
	float mat = edge * smoothstep(0.45, 0.78, 0.42 * broad + 0.47 * damp + 0.35 * chips
		+ herbs.g * 0.63 - imprint.g * 0.16);
	float compact = (1.0 - edge) * smoothstep(0.24, 0.74, 0.25 + 0.33 * wear + 0.49 * chips
		+ bed.g - needle.g + 0.26 * scatter);
	vec3 mould = mix(leaf, needle, mix_soil) * mix(vec3(1.11, 0.85, 0.62), vec3(0.97, 0.89, 0.82), rain);
	vec3 earth = mix(mould, bed * vec3(0.95, 0.91, 0.86), compact);
	vec3 moss = herbs * mix(vec3(0.65, 0.88, 0.45), vec3(0.32, 0.68, 0.34), damp);
	mat *= 1.0 - exposed;
	earth = mix(mix(earth, moss, mat), slab, stone);
	earth = mix(earth, mix(mould, bed, .22) * vec3(.44, .33, .28), exposed);
	float fringe = smoothstep(-0.9, 0.1, UV.y);
	float wet = clamp(0.58 * rain + damp * 0.75 + 0.29 * wear + fringe * 0.42 - 0.47, 0., 1.);
	// Exposed gravel breaks the very thin water film near the pool rim.
	float head = UV.y + 0.51 * scatter - 0.81 * (bed.g - 0.15) - 0.25 * (grit - 0.5);
	float film = smoothstep(-0.13, 0.04, head) * smoothstep(-0.29, -0.07, UV.y);
	film *= 1.0 - exposed;
	float occlusion = mix(1., arm.r, compact) * (1. - 0.57 * imprint.r);
	earth *= (0.73 + 0.48 * broad + 0.14 * chips) * (1. - wet * 0.42) * (1. - 0.21 * wear);
	earth *= (1. - 0.19 * imprint.g) * mix(0.5, 1., occlusion);

	vec2 relief = vec2(0.);
	vec2 rings = vec2(0.);
	float close = 1. - smoothstep(18., 58., distance(world, CAMERA_POSITION_WORLD));
	if (close > 0.) {
		vec2 soil_a = vec2(0.);
		if (mix_soil < 1.) {
			soil_a = slope(textureGrad(dirt_normal, a, dx * 0.245, dy * 0.245).rg);
		}
		vec2 soil_b = vec2(0.);
		if (mix_soil > 0.) {
			soil_b = slope(textureGrad(dirt_normal, b, bx, by).rg) * turn;
		}
		vec2 gravel = vec2(0.);
		if (compact > 0.) {
			gravel = slope(textureGrad(trail_normal, track, dx * 0.56, dy * 0.56).rg);
		}
		vec2 stems = vec2(0.);
		if (mat > 0.) {
			stems = slope(textureGrad(grass_normal, b, bx, by).rg) * turn;
		}
		vec2 rock = vec2(0.);
		if (stone > 0.) {
			rock = slope(textureGrad(rock_normal, rock_uv, dx * 0.32, dy * 0.32).rg);
		}
		relief = mix(mix(soil_a, soil_b, mix_soil), gravel, compact) * (1. - wear * 0.38);
		relief = mix(mix(relief, stems, mat), rock, stone);
		if (film > 0.) {
			rings = raindrop(turn * p * 1.51) * (0.03 + 0.048 * rain);
			rings *= 1. - smoothstep(0.009, 0.026, max(length(dx), length(dy)));
		}
	}
	n = normalize(n + vec3(relief.x, 0., relief.y) * close);
	NORMAL = mat3(VIEW_MATRIX) * normalize(mix(n, vec3(rings.x, 1., rings.y), film));
	ALBEDO = earth * (1. - 0.48 * film);
	AO = occlusion * (1. - 0.11 * wear);
	float rough = mix(texture(dirt_roughness, a).r, arm.g, compact);
	ROUGHNESS = mix(max(0.32, 0.12 + rough * 0.85 - 0.28 * wet), 0.075, film);
	SPECULAR = mix(0.28, 0.46, wet);
}
