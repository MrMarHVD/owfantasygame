shader_type spatial;
// Tree bark: PBR textures on generator UVs (u around the stem, v along it),
// a darker damp band at the root flare, and the same wind sway as the leaves
// so branches and leaf cards stay attached.
//
// Birch mode (`birch_markings` = 1): white bark with dark horizontal
// lenticels and blotches, a black fissured base and dark red-brown twigs,
// all procedural at true scale. CUSTOM0 (from TreeGenerator) carries the
// texture repeats around the stem and metres per UV unit, so markings wrap
// around the stem without a seam.
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/foliage_wind.gdshaderinc"
#include "res://assets/shaders/vegetation_lod_fade.gdshaderinc"

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_strength : hint_range(0.0, 3.0) = 1.3;
uniform vec3 moss_color : source_color = vec3(0.23, 0.29, 0.10);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.35;
uniform float birch_markings : hint_range(0.0, 1.0) = 0.0;
uniform vec3 birch_white : source_color = vec3(0.8, 0.78, 0.73);
uniform vec3 birch_dark : source_color = vec3(0.14, 0.12, 0.11);
uniform vec3 birch_twig : source_color = vec3(0.3, 0.2, 0.15);

varying float height_above_ground;
varying vec3 world_normal;
varying vec2 bark_scale;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Value noise that repeats every `period` cells in x (around the stem).
float periodic_noise(vec2 p, float period) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float x0 = mod(cell.x, period);
	float x1 = mod(cell.x + 1.0, period);
	float a = hash12(vec2(x0, cell.y));
	float b = hash12(vec2(x1, cell.y));
	float c = hash12(vec2(x0, cell.y + 1.0));
	float d = hash12(vec2(x1, cell.y + 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Birch surface for a point `around` (0..1 round the stem) and `along`
// (metres up the branch) on a stem of `circumference` metres.
// Returns albedo in rgb and how rough/bumpy the bark is in a.
vec4 birch_bark(float around, float along, float circumference, float height, float bark_luma, float pixel_metres) {
	// Lenticels: short dark horizontal dashes in staggered rows.
	float columns = max(1.0, round(circumference / 0.07));
	float row_height = 0.03;
	float row = floor(along / row_height);
	float column_coord = around * columns + hash12(vec2(row, 7.0)) * columns;
	float column = mod(floor(column_coord), columns);
	vec2 in_cell = vec2(fract(column_coord), fract(along / row_height));
	float dash_length = mix(0.3, 0.95, hash12(vec2(column + 13.0, row)));
	float dash_thickness = mix(0.1, 0.28, hash12(vec2(column, row + 29.0)));
	float in_x = 1.0 - smoothstep(dash_length * 0.5 - 0.08, dash_length * 0.5, abs(in_cell.x - 0.5));
	float in_y = 1.0 - smoothstep(dash_thickness * 0.5 - 0.06, dash_thickness * 0.5, abs(in_cell.y - 0.5));
	float lenticel = in_x * in_y * step(0.4, hash12(vec2(column, row)));
	// Too small to resolve at a distance: fade to their average darkening.
	float resolve = 1.0 - smoothstep(0.003, 0.01, pixel_metres);
	lenticel = mix(0.07, lenticel, resolve);

	// Dark blotches stretched around the stem (bark tears horizontally),
	// more of them low on the trunk.
	float blotch_period = max(1.0, round(circumference / 0.16));
	float blotch_noise = periodic_noise(vec2(around * blotch_period, along / 0.07), blotch_period) * 0.7
		+ periodic_noise(vec2(around * blotch_period * 3.0, along / 0.025), blotch_period * 3.0) * 0.3;
	float blotch_threshold = mix(0.62, 0.74, smoothstep(1.0, 5.0, height));
	float blotch = smoothstep(blotch_threshold, blotch_threshold + 0.06, blotch_noise);

	// Fissured black base; its top edge is ragged, with dark cracks running
	// up into the white bark.
	float base_top = mix(0.4, 1.5, periodic_noise(vec2(around * 6.0, along / 0.8), 6.0));
	float crack_period = max(1.0, round(circumference / 0.05));
	float cracks = smoothstep(0.7, 0.85, periodic_noise(vec2(around * crack_period, along / 0.5), crack_period));
	base_top += cracks * 0.9;
	float base = 1.0 - smoothstep(base_top - 0.12, base_top + 0.05, height);
	vec3 fissured = mix(birch_dark * 0.6, vec3(0.38, 0.36, 0.33), smoothstep(0.35, 0.65, bark_luma));

	// Thin twigs are dark red-brown, not white.
	float twig = 1.0 - smoothstep(0.1, 0.3, circumference);

	float variation = 0.9 + 0.16 * periodic_noise(vec2(around * 4.0, along / 0.6), 4.0);
	vec3 color = birch_white * variation * mix(0.94, 1.04, bark_luma);
	color = mix(color, birch_dark, max(lenticel, blotch * 0.9));
	color = mix(color, fissured, base);
	color = mix(color, birch_twig, twig);
	return vec4(color, max(base, twig * 0.5));
}

void vertex() {
	height_above_ground = VERTEX.y;
	VERTEX = apply_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME);
	vec2 lod_fade = lod_fade_amounts(MODEL_MATRIX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	lod_fade_in = lod_fade.x;
	lod_fade_out = lod_fade.y;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	bark_scale = CUSTOM0.xy;
}

void fragment() {
	lod_fade_fragment(FRAGCOORD.xy);
	vec3 texture_albedo = texture(bark_albedo, UV).rgb;
	vec3 albedo = texture_albedo * tint;
	float bumpiness = 1.0;
	if (birch_markings > 0.0) {
		float repeats = max(bark_scale.x, 1.0);
		float metres_per_uv = bark_scale.y > 0.0 ? bark_scale.y : 0.45;
		float along = UV.y * metres_per_uv;
		float bark_luma = dot(texture_albedo, vec3(0.299, 0.587, 0.114));
		vec4 birch = birch_bark(UV.x / repeats, along, repeats * metres_per_uv, height_above_ground, bark_luma, fwidth(along));
		albedo = mix(albedo, birch.rgb, birch_markings);
		// Smooth papery bark except at the fissured base.
		bumpiness = mix(1.0, mix(0.25, 1.5, birch.a), birch_markings);
	}
	// Moss on upward-facing bark and near the ground on the trunk.
	float moss_up = smoothstep(0.35, 0.9, world_normal.y);
	float moss_base = 1.0 - smoothstep(0.0, 1.2, height_above_ground);
	float moss_noise = texture(bark_albedo, UV * 0.23).g;
	float moss = clamp((moss_up * 0.8 + moss_base * 0.6) * moss_amount * 1.6 * smoothstep(0.25, 0.6, moss_noise), 0.0, 1.0);
	albedo = mix(albedo, moss_color * (0.7 + moss_noise * 0.6), moss);
	// Damp, darker bark where the trunk meets the soil.
	albedo *= mix(0.65, 1.0, smoothstep(0.0, 0.5, height_above_ground));

	ALBEDO = albedo;
	NORMAL_MAP = texture(bark_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength * bumpiness;
	ROUGHNESS = clamp(texture(bark_roughness, UV).r * 0.3 + 0.7, 0.0, 1.0);
	SPECULAR = 0.3;
	AO = mix(1.0, COLOR.a, 0.7);
}
