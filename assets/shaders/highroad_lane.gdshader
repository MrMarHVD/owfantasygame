// The UVs hold signed distance from the axle path and distance along the road.
// All mineral grains use world metres so they keep their size around bends.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D verge : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D verge_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float mottling = texture(grain, p / 39.0).r;
	float crumbling = texture(grain, p / 6.1).r;
	float grit = texture(grain, p / 1.02).r;
	float breakup = (mottling - 0.5) * 0.52 + (crumbling - 0.5) * 0.88 + (grit - 0.5) * 0.31;
	float side = abs(UV.x) + breakup;
	float thinning = smoothstep(300., 335., UV.y);
	if (side > 2.93 - thinning * 3.8 || abs(UV.x) > 3.34) {
		discard;
	}

	// Turn the secondary scan and its tangent map together to hide repetition.
	const mat2 turn = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	vec2 a = p * 0.244;
	vec2 grass_uv = turn * p * 0.316;
	vec2 b = grass_uv + 0.42;
	vec3 gravel_a = texture(soil, a).rgb;
	vec3 gravel_b = texture(soil, b).rgb;
	float blend = smoothstep(0.24, 0.71, mottling + (gravel_b.g - gravel_a.g) * 1.45);
	vec3 gravel = mix(gravel_a, gravel_b, blend);
	vec2 rock_a = (texture(soil_normal, a).rg - 0.5) * vec2(2., -2.);
	vec2 rock_b = (texture(soil_normal, b).rg - 0.5) * vec2(2., -2.);
	vec2 relief = mix(rock_a, rock_b * turn, blend);
	vec3 grass = texture(verge, grass_uv).rgb;
	vec2 blades = ((texture(verge_normal, grass_uv).rg - 0.5) * vec2(2., -2.)) * turn;

	float old = smoothstep(53., 79., UV.y);
	float axle = UV.x - 0.13 * sin(UV.y * 0.42) - 0.06 * sin(UV.y * 1.1);
	float wheel = abs(abs(axle) - 0.96);
	float trail = wheel + (grit - 0.5) * 0.075;
	float rut = (1.0 - smoothstep(0.036, 0.21, trail)) * old;
	float hardpan = (1.0 - smoothstep(0.16, 0.72, wheel + breakup * 0.38)) * old;
	float dividing_strip = (1.0 - smoothstep(0.03, 0.48, abs(axle) + breakup)) * old;
	float patina = smoothstep(0.50, 0.82, mottling + grass.g * 0.65 + breakup * 0.18);
	float green = smoothstep(1.63, 2.8, side + grass.g * 0.93 + thinning * 1.95);
	green = max(green, dividing_strip * patina * 0.78);

	// Pale crushed shale sits on firm wheel tracks. The cutbanks retain
	// damp leaf mould and occasional turf between the wheels.
	float light = 0.86 + mottling * 0.27 + crumbling * 0.18;
	vec3 clay = gravel * vec3(1.35, 1.24, 1.09) * light;
	clay = mix(clay, vec3(0.115, 0.088, 0.059) + clay * 0.68, hardpan * 0.74);
	clay *= 1.0 - rut * 0.30;
	clay *= mix(0.64, 1.0, old);
	vec3 moss = grass * mix(vec3(0.81, 0.66, 0.41), vec3(0.66, 0.95, 0.59), patina);
	vec3 albedo = mix(clay, moss, green);
	relief = mix(relief * (1.0 - hardpan * 0.42), blades, green);

	// Rejoin the terrain's grass and duff in the same texture coordinates.
	float edge = smoothstep(2.12, 2.91, side + thinning * 3.8);
	float duff = smoothstep(0.34, 0.79, COLOR.g * 0.51 + 0.61 * (1.0 - crumbling));
	vec3 bank = mix(grass * vec3(0.52, 0.82, 0.37), gravel * vec3(0.65, 0.57, 0.44), duff);
	albedo = mix(albedo, bank, edge);

	// The vertex red channel measures drainage and canopy. Saturated dark
	// mud extends beyond the sharply reflective boundary of each puddle.
	float basin = COLOR.r * (0.94 - trail * 1.63 + crumbling * 0.39 + mottling * 0.23 - grit * 0.26);
	float wet = smoothstep(0.30, 0.87, basin) * old;
	float puddle = smoothstep(0.87, 0.93, basin) * old;
	float fresnel = pow(1.0 - max(0.0, dot(VIEW, NORMAL)), 4.0);
	albedo *= 1.0 - 0.54 * wet;
	ALBEDO = mix(albedo, albedo * 0.58 + vec3(0.047, 0.070, 0.093) * fresnel, puddle);
	ROUGHNESS = mix(0.94 - hardpan * 0.10 - wet * 0.31, 0.107, puddle);
	SPECULAR = mix(0.24, 0.47, wet);
	AO = 1.0 - rut * 0.13 - green * 0.11;
	vec3 up = mat3(INV_VIEW_MATRIX) * NORMAL;
	up = normalize(up + vec3(relief.x, 0.0, relief.y) * 0.84);
	vec3 film = normalize(vec3(blades.x * 0.024, 1., blades.y * 0.024));
	NORMAL = mat3(VIEW_MATRIX) * normalize(mix(up, film, puddle));
}
