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
#include "res://assets/shaders/bark_relief.gdshaderinc"

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weathering : source_color, filter_linear_mipmap, repeat_enable;
uniform float weather_contrast = 0.32;
uniform vec3 tint : source_color = vec3(1.0);
uniform float normal_strength : hint_range(0.0, 3.0) = 1.3;
uniform vec3 moss_color : source_color = vec3(0.23, 0.29, 0.10);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.35;
uniform float birch_markings : hint_range(0.0, 1.0) = 0.0;
uniform vec3 birch_white : source_color = vec3(0.8, 0.78, 0.73);
uniform vec3 birch_dark : source_color = vec3(0.14, 0.12, 0.11);
uniform vec3 birch_twig : source_color = vec3(0.3, 0.2, 0.15);

varying float height_above_ground;
varying float moss_up;
varying vec3 birch_coords;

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

// coords are turns around the stem, distance up it, and circumference.
vec4 birch_bark(vec3 coords, float height, float luma, float weather) {
	float around = coords.x;
	float along = coords.y;
	float circumference = coords.z;
	// Resolve individual tapered lenticels only near the camera.
	float resolve = 1.0 - smoothstep(0.003, 0.01, fwidth(along));
	float lenticel = 0.07;
	if (resolve > 0.0) {
		float columns = max(1.0, round(circumference / 0.07));
		float line = along / 0.03;
		float row = floor(line);
		float x = (around + hash12(vec2(row, 7.0))) * columns;
		vec2 cell = vec2(mod(floor(x), columns), row);
		vec2 size = vec2(mix(0.16, 0.48, hash12(cell)), mix(0.05, 0.16, hash12(cell.yx)));
		vec2 center = vec2(0.5, 0.25 + 0.5 * hash12(cell + vec2(51.0, -9.0)));
		vec2 delta = (fract(vec2(x, line)) - center) / size;
		float mark = 1.0 - smoothstep(0.55, 1.1, dot(delta, delta));
		lenticel = mix(lenticel, mark * step(0.4, hash12(cell + 29.0)), resolve);
	}

	// The photographed grain breaks up the torn edges and varies the pale
	// paper between them. Reuse the wide bark sample for the fissured foot.
	float period = max(1.0, round(circumference / 0.16));
	float noise = periodic_noise(vec2(around * period, along / 0.07), period);
	float threshold = mix(0.63, 0.78, smoothstep(1.0, 5.0, height));
	float tear = smoothstep(threshold, threshold + 0.1, noise + 0.43 * (0.34 - luma));
	float base = 1.0 - smoothstep(0.25, 0.85, height + 1.23 * weather - 0.68 + 0.42 * (luma - 0.34));
	float twig = 1.0 - smoothstep(0.1, 0.3, circumference);
	vec3 paper = birch_white * clamp(0.73 + 0.65 * luma, 0.64, 1.3);
	vec3 fissured = mix(birch_dark * 0.6, vec3(0.38, 0.36, 0.33), smoothstep(0.02, 0.4, mix(weather, luma, 0.2)));
	vec3 color = mix(paper, birch_dark, max(lenticel, tear * 0.9));
	color = mix(color, fissured, base);
	color = mix(color, birch_twig, twig);
	return vec4(color, max(base, twig * 0.5));
}

void vertex() {
	vec2 lod_fade = lod_fade_amounts(MODEL_MATRIX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	lod_fade_in = lod_fade.x;
	lod_fade_out = lod_fade.y;

	if (lod_fade.x <= 0.0 || lod_fade.y >= 1.0) {
		// Match the leaves in the CPU movement margin. The entire instance
		// shares this fade, so no triangle can contribute at either endpoint.
		VERTEX = vec3(0.0);
	} else {
		// A mature tree can be 1.6 times the generated size. Add whole repeats
		// around the stem, keeping the UV seam closed and scan detail at scale.
		float scale = length(MODEL_MATRIX[1].xyz);
		float repeats = max(CUSTOM0.x, 1.0);
		float around = UV.x / repeats;
		float density = max(1.0, scale);
		// Scale and branch phase survive LOD changes, chopping and hinge motion.
		// Using the world position here would slide the grain on a falling log.
		vec2 offset = fract(vec2(5.7, 11.3) * scale + COLOR.b);
		birch_coords = vec3(around + offset.x, UV.y * CUSTOM0.y * scale + offset.y, repeats * CUSTOM0.y * scale);
		UV = vec2(around * round(repeats * density), UV.y * density) + offset;
		height_above_ground = VERTEX.y * scale;
		// A sheltered flank stays damp farther up the tree. Object space keeps
		// patches fixed to the bark when a tree rotates during felling.
		float shelter = smoothstep(0.12, 0.9, NORMAL.z) * (1.0 - smoothstep(0.45, 2.35, height_above_ground));
		moss_up = smoothstep(0.35, 0.9, NORMAL.y) + 1.16 * shelter;
		VERTEX = apply_tree_wind(VERTEX, NORMAL, COLOR, UV2, MODEL_MATRIX, TIME, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
		// Wind has consumed UV2. Reuse it for a coarser layer of fissures.
		float wide_repeats = max(1.0, round(repeats * density * 0.4));
		UV2 = vec2(around * wide_repeats, UV.y * 0.23) + offset.yx;
	}
}

void fragment() {
	lod_fade_fragment(FRAGCOORD.xy);
	float mature = smoothstep(0.18, 0.72, birch_coords.z);
	// The white paper above a birch's fissured foot has very little depth.
	float detail = bark_detail(VERTEX) * mature
			* (1.0 - 0.86 * birch_markings * smoothstep(0.22, 0.94, height_above_ground));
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 grain_uv = UV;
	vec2 ray = bark_ray(VIEW, NORMAL, TANGENT, BINORMAL);
	vec3 relief = bark_surface(grain_uv, dx, dy, ray, detail);
	vec3 texture_albedo = textureGrad(bark_albedo, grain_uv, dx, dy).rgb;
	float weather = texture(weathering, UV2).g;
	vec3 albedo = texture_albedo * tint;
	float bumpiness = 1.0;
	if (birch_markings > 0.0) {
		float luma = dot(texture_albedo, vec3(0.299, 0.587, 0.114));
		vec4 birch = birch_bark(birch_coords, height_above_ground, luma, weather);
		albedo = mix(albedo, birch.rgb, birch_markings);
		bumpiness = mix(1.0, mix(0.34, 1.5, birch.a), birch_markings);
	}
	// Couple the coarse weathering scan to the fine grain. Lichen likes
	// exposed ridges on older stems, moss fills damp root creases.
	float ridge = weather + 0.28 * texture_albedo.g;
	float lichen = mature * smoothstep(0.42, 0.56, ridge) * (1.0 - 0.7 * birch_markings);
	albedo *= 1.0 + weather_contrast * (smoothstep(0.0, 0.38, weather) - 0.66);
	albedo = mix(albedo, vec3(0.32, 0.35, 0.24), 0.43 * lichen);
	float damp = 1.0 - smoothstep(0.0, 1.3, height_above_ground + 0.65 * (weather - 0.25));
	// Reuse the weathering scan for irregular cushions on the roots.
	float cushion = 1.0 - smoothstep(0.125, 0.31 + 0.095 * damp, ridge);
	float moss = min(1.0, moss_amount * mature * (moss_up + 2.12 * damp) * cushion);
	albedo = mix(albedo, moss_color * (0.6 + 2.0 * ridge), moss);
	albedo *= 1.0 - 0.35 * damp;

	ALBEDO = albedo;
	vec3 fine = textureGrad(bark_normal, grain_uv, dx, dy).rgb;
	NORMAL_MAP = vec3(clamp(fine.rg + relief.xy, vec2(0.0), vec2(1.0)), fine.b);
	NORMAL_MAP_DEPTH = normal_strength * bumpiness * (1.0 - 0.32 * moss);
	ROUGHNESS = clamp(textureGrad(bark_roughness, grain_uv, dx, dy).r * 0.3 + 0.7 - 0.14 * damp + 0.2 * moss, 0.0, 1.0);
	SPECULAR = 0.3;
	AO = mix(1.0, COLOR.a, 0.7) * mix(relief.z, 1.0, moss);
	AO_LIGHT_AFFECT = 0.48 * detail;
}
