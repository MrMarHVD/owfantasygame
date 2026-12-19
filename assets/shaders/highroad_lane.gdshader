// UV.x holds signed distance across the road, UV.y the station on the pass.
// The drainage, canopy and basin fields are baked into RGB on the bed.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/highroad_contact.gdshaderinc"

uniform sampler2D trail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D verge : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D verge_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Drips from the canopy. The entire wave dies out within the originating
// cell so the ends of the rings never pop at tile boundaries.
vec2 drip(vec2 p, float time) {
	vec2 id = floor(p);
	float hash = fract(sin(dot(id, vec2(21.45, 71.37))) * 1783.62);
	float t = fract(time * (0.19 + hash * 0.17) + hash * 13.7) * 4.2;
	vec2 v = fract(p) - 0.5 - (fract(hash * vec2(17.07, 9.21)) - 0.5) * 0.24;
	float d = length(v);
	float ray = d - t * 0.32;
	float ripple = sin(ray * 105.0) * exp(-190.0 * ray * ray);
	return ripple * (v / max(0.01, d)) * smoothstep(0.0, 0.1, t)
		* (1.0 - smoothstep(0.18, 1.0, t)) * (1.0 - smoothstep(0.25, 0.36, d));
}

vec2 slope(vec2 xy) {
	return (xy - 0.5) * vec2(2.0, -2.0);
}

void fragment() {
	vec2 p = world.xz;
	vec2 oblique = p + world.y * vec2(0.71, -0.42);
	float mottling = texture(grain, oblique * 0.0074).r;
	float stain = texture(grain, oblique * 0.0453 + 0.51).r;
	float crumbling = texture(grain, oblique * 0.31).r;
	float grit = texture(grain, p * 1.58).r;
	float breakup = (mottling - 0.5) * 0.52 + (crumbling - 0.5) * 0.88 + (grit - 0.5) * 0.31;
	float side = abs(UV.x) + breakup;
	float thinning = smoothstep(300., 335., UV.y);
	if (side > 2.93 - thinning * 3.8 || abs(UV.x) > 3.34) {
		discard;
	}

	vec4 imprint = highroad_contact(p);
	float old = smoothstep(53., 79., UV.y);
	float axle = UV.x - 0.13 * sin(UV.y * 0.42) - 0.06 * sin(UV.y * 1.1);
	float wheel = abs(axle) - 0.96;
	float tract = abs(wheel) + (grit - 0.5) * 0.071;
	float rut = (1.0 - smoothstep(0.036, 0.21, tract)) * old;
	// Old grooves are partly filled by fresh silt and fallen leaves.
	rut *= mix(0.26, 1.0, smoothstep(0.23, 0.69, crumbling + 0.37 * (stain - 0.5)));
	float hardpan = (1.0 - smoothstep(0.16, 0.72, tract + breakup * 0.38)) * old;
	float strip = (1.0 - smoothstep(0.03, 0.48, abs(axle) + breakup)) * old;
	float edge = smoothstep(1.72, 2.9, side + thinning * 3.8);
	float near = 1.0 - smoothstep(16.0, 52.0, distance(world, CAMERA_POSITION_WORLD));

	// Match the forest's leaf litter and grass projections on the verge.
	// A third scan of compacted gravel comes through in the wheel tracks.
	const mat2 turn = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	vec2 a = p * 0.244;
	vec2 grass_uv = turn * p * 0.316;
	vec2 b = grass_uv + 0.42;
	vec2 course = p * 0.5;
	vec3 gravel = texture(trail, course).rgb;
	vec2 arm = texture(trail_arm, course).rg;
	vec3 dirt_a = texture(soil, a).rgb;
	vec3 dirt_b = texture(soil, b).rgb;
	float blend = smoothstep(0.38, 0.64, mottling + 0.24 * (crumbling - 0.5)
		+ dot(dirt_b - dirt_a, vec3(0.25, 0.65, 0.1)));
	vec3 soil_color = mix(dirt_a, dirt_b, blend);
	vec3 grass = texture(verge, grass_uv).rgb;

	float patina = smoothstep(0.49, 0.83, mottling + grass.g * 0.65 + breakup * 0.18 + 0.16 * imprint.a);
	// Match the ground's damp banks at the irregular cut edge.
	float earth = max(imprint.g, imprint.b);
	float bank_wet = clamp(0.19 * COLOR.g + 0.80 * imprint.a + 0.67 * (stain - 0.5)
		+ 0.32 * (crumbling - 0.5), 0.0, 1.0);
	float duff = smoothstep(0.40, 0.76, 0.48 * COLOR.g + 0.61 * (1.0 - stain)
		+ 0.32 * (mottling - crumbling) + dot(soil_color - grass, vec3(0.25, 0.65, 0.1)) + 0.42 * earth);
	float mossy = smoothstep(0.50, 0.78, bank_wet * 0.56 + earth * 0.41 + crumbling * 0.32 + stain * 0.18);
	duff *= 1.0 - mossy * 0.86;
	float green = smoothstep(1.55, 2.64, side + grass.g * 0.93 + thinning * 1.95);
	green = max(green, strip * patina * 0.79);
	green = mix(green, 1.0 - duff, edge);
	float compact = (1.0 - edge) * smoothstep(0.19, 0.74, 0.30 + 0.48 * hardpan
		+ 0.51 * crumbling + gravel.g - soil_color.g - 0.55 * imprint.g);

	float light = 0.77 + 0.48 * mottling + 0.23 * (crumbling - 0.5);
	vec3 clay = mix(soil_color * vec3(1.14, 1.03, 0.9), gravel * vec3(0.95, 1.08, 1.14), compact);
	clay *= mix(0.48, 1.0, old) * (1.0 - 0.13 * rut);
	vec3 bank = soil_color * mix(vec3(0.94, 0.80, 0.66), vec3(0.64, 0.53, 0.43), imprint.g);
	bank *= mix(vec3(1.0), vec3(1.14, 1.22, 1.33), imprint.b);
	clay = mix(clay, bank, edge);
	vec3 turf = grass * mix(vec3(0.62, 0.89, 0.45), vec3(0.32, 0.73, 0.29), mix(patina, bank_wet, edge));
	turf *= mix(vec3(1.0), vec3(0.72, 0.91, 0.53), mossy * edge);
	vec3 albedo = mix(clay, turf, green) * light;

	// Saturation follows both the shared catchment and the cart grooves.
	// The gravel tips protrude through shallow water along ragged banks.
	float water = imprint.a + 0.34 * COLOR.r + 0.24 * rut + 0.19 * breakup + 0.56 * COLOR.b;
	float wet = mix(smoothstep(0.40, 1.13, water), bank_wet * 0.58, edge);
	float head = COLOR.b + 0.43 * (imprint.a - 0.5) + 0.16 * rut
		+ 0.56 * (crumbling - 0.5) + 0.24 * (grit - 0.5) - 0.63 * (gravel.g - 0.16);
	float pool = smoothstep(0.54, 0.635, head) * smoothstep(0.04, 0.26, COLOR.b);
	float film = max(pool, 0.25 * smoothstep(1.02, 1.38, water));
	albedo *= (1.0 - wet * 0.5) * (1.0 - 0.16 * imprint.g * (1.0 - edge));

	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec2 relief = vec2(0.0);
	vec2 wave = vec2(0.0);
	if (near > 0.0) {
		vec2 rock_a = slope(textureGrad(soil_normal, a, dx * 0.244, dy * 0.244).rg);
		vec2 rock_b = slope(textureGrad(soil_normal, b, turn * dx * 0.316, turn * dy * 0.316).rg);
		vec2 trail_face = slope(textureGrad(trail_normal, course, dx * 0.5, dy * 0.5).rg);
		vec2 blades = slope(textureGrad(verge_normal, grass_uv, turn * dx * 0.316, turn * dy * 0.316).rg);
		relief = mix(rock_a, rock_b * turn, blend);
		relief = mix(relief, trail_face * 1.11, compact) * (1.0 - rut * 0.44);
		relief = mix(relief, blades * turn, green);
		// Opposite banks of a rut catch sunlight from opposite directions.
		relief.x -= sign(axle * wheel) * 0.13 * old * (4.0 * rut * (1.0 - rut));
		if (pool > 0.0) {
			wave = drip(turn * p * 1.71, TIME) * (0.021 + 0.058 * COLOR.g);
			wave *= 1.0 - smoothstep(0.004, 0.018, max(length(dx), length(dy)));
			wave += 0.014 * blades;
		}
	}

	vec3 up = mat3(INV_VIEW_MATRIX) * NORMAL;
	up = normalize(up + vec3(relief.x, 0.0, relief.y) * near);
	vec3 surface = normalize(vec3(wave.x, 1., wave.y));
	NORMAL = mat3(VIEW_MATRIX) * normalize(mix(up, surface, film));
	float occlusion = mix(1.0, arm.r, compact * (1.0 - green)) * (1.0 - imprint.r * 0.55);
	ALBEDO = albedo * mix(1.0, 0.58, film) * mix(1.0, occlusion, 0.59);
	ROUGHNESS = mix(0.92, arm.g * 0.85 + 0.10, compact * (1.0 - green));
	ROUGHNESS = mix(max(0.31, ROUGHNESS - wet * 0.34 - rut * 0.12), 0.092, film);
	// Only reflected light carries the colour of the sky.
	SPECULAR = mix(0.26, 0.47, wet);
	AO = occlusion * (1.0 - rut * 0.14 - green * 0.09);
}
