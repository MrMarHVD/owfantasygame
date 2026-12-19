shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// CityPaint.COLORS indices travel with the mesh, so a district block needs
// one opaque surface alongside the leaf cutouts.
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_roughness : filter_linear_mipmap_anisotropic, repeat_enable;

// Shared batches are in district coordinates. Align floor grain with the
// actual plank layout even on houses turned to follow a bend in the street.
instance uniform vec2 board_axis = vec2(1.0, 0.0);

const int TRIM = 3;
const int MARBLE = 4;
const int MORTAR = 5;
const int SLATE = 6;
const int SLATE_LIGHT = 8;
const int CEDAR = 9;
const int BLUE = 13;
const int NAVY = 14;
const int GOLD = 15;
const int IRON = 16;
const int GLASS = 17;
const int LINEN = 19;
const int TERRACOTTA = 20;
const int LEAF = 21;
const int LAVENDER = 27;
const int WATER = 28;
const int COBBLE = 29;
const int CURB = 32;
const int GRASS = 33;
const int HILL = 35;
const int MOUNTAIN = 36;
const int BARK = 37;
#include "res://assets/shaders/city_pottery.gdshaderinc"

varying vec3 position_m;
varying vec3 face;

void vertex() {
	// Work in baked mesh coordinates so doors keep their grain as they swing.
	position_m = VERTEX;
	face = NORMAL;
}

vec3 linear_color(vec3 swatch) {
	return mix(swatch / 12.92, pow((swatch + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), swatch));
}

void fragment() {
	int id = int(round(255.0 * COLOR.a));
	vec3 color = linear_color(COLOR.rgb);
	vec3 n = normalize(face);

	// On vertical faces, measure metres along the wall rather than the
	// nearest world axis. Chamfers retain the same grain scale as the face.
	bool top = abs(n.y) > 0.7071;
	vec3 u = top ? vec3(board_axis.x, 0, board_axis.y) : normalize(vec3(n.z, 0, -n.x));
	vec3 v = top ? vec3(-board_axis.y, 0, board_axis.x) : vec3(0, 1, 0);
	// Keep adjacent facets of a trunk on the same projection.
	if (!top && id == BARK) {
		u = abs(n.x) > abs(n.z) ? vec3(0, 0, 1) : vec3(1, 0, 0);
	}
	vec2 p = vec2(dot(position_m, u), dot(position_m, v));
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float footprint = max(length(dx), length(dy));
	float roughness = 0.79;
	float metal = 0.0;
	vec2 relief = vec2(0.0);
	bool slate = id >= SLATE && id <= SLATE_LIGHT;
	bool paving = id >= COBBLE && id <= CURB;
	if (id >= BISQUE && id <= INK) {
		pottery(id, position_m, n, stone, 0.18, color, roughness, relief);
	} else if (id == GRASS || id == HILL) {
		// Reuse the surrounding biome's turf between buildings. Broad
		// variation survives the distance at which individual leaves fade.
		vec3 turf = textureGrad(meadow, p * 0.30, dx * 0.30, dy * 0.30).rgb;
		float dry = textureGrad(stone, p * 0.023, dx * 0.023, dy * 0.023).g;
		color = mix(turf * vec3(0.67, 1.1, 0.43), color, smoothstep(0.035, 0.25, footprint));
		color *= vec3(0.74, 0.89, 0.72) + vec3(1.45, 0.61, 0.75) * dry;
		roughness = 0.94;
	} else if (id <= SLATE_LIGHT || paving || id == TERRACOTTA || (id > GRASS && id <= MOUNTAIN)) {
		// Reuse the terrain scan. Its mineral channels drive the colour
		// and surface response independently, at two scales.
		float freq = paving ? 0.91 : 0.59;
		if (id == MOUNTAIN) {
			freq = 0.031;
		}
		vec2 uv = p * freq + float(id) * vec2(0.317, 0.579);
		vec3 mineral = textureGrad(stone, uv, dx * freq, dy * freq).rgb;
		float fleck = mineral.g - 0.18;
		vec2 slope = textureGrad(grain, uv, dx * freq, dy * freq).rg * 2.0 - 1.0;
		mat2 warp = mat2(vec2(0.17, 0.095), vec2(-0.018, 0.055));
		vec3 stain = textureGrad(stone, warp * p, warp * dx, warp * dy).rgb;
		float patina = 1.0 - smoothstep(0.025, 0.19, stain.g);
		float lichen = smoothstep(0.012, 0.11, stain.g - stain.b + 0.3 * (mineral.g - mineral.b));
		color *= 1.0 + 0.92 * fleck + (stain.g - 0.18) * 0.46;
		roughness = clamp(0.78 + 0.16 * patina - fleck * 0.52, 0.45, 0.95);
		relief = slope * (paving ? 0.77 : 0.42);
		if (slate) {
			// Age the flattened, sky-facing courses in patches. Cut edges
			// are darker than weathered stone and retain the slate sheen.
			float growth = smoothstep(0.58, 0.99, lichen + 0.45 * patina + fleck) * max(0.0, n.y);
			color *= mix(0.62, 1.04, abs(n.y));
			color = mix(color, vec3(0.116, 0.128, 0.035), growth * 0.86);
			roughness = mix(roughness - 0.27, 0.91, growth);
			relief *= vec2(0.56, 1.14);
		} else if (paving) {
			// Gutter bottoms retain rain and organic deposits. Crown faces
			// and the raised curb stay brighter and carry a worn polish.
			float crown = smoothstep(0.78, 0.995, abs(n.y));
			float low = 1.0 - smoothstep(-0.021, 0.008, position_m.y + fleck * 0.014);
			float damp = low * (0.28 + patina * 0.72);
			color *= mix(0.69, 1.0, crown) * (1.0 - 0.20 * patina);
			color *= mix(vec3(1.0), vec3(0.46, 0.55, 0.56), damp);
			color = mix(color, vec3(0.072, 0.086, 0.024), low * lichen * (1.0 - crown) * 0.56);
			roughness = mix(roughness - crown * 0.16, 0.27, damp);
			relief *= 1.0 - 0.31 * crown - 0.36 * damp;
		} else if (id == TERRACOTTA) {
			// Fine throwing ridges fade before they alias. Flat woven rugs
			// share this colour, so restrict the glaze to upright surfaces.
			float wheel = sin(position_m.y * 510.0 + fleck) * (1.0 - smoothstep(0.002, 0.008, footprint));
			float clay = 1.0 - abs(n.y);
			color *= 0.93 + 0.07 * wheel * clay;
			roughness = mix(0.85, 0.38 + patina * 0.29, clay);
			relief = 0.34 * relief + vec2(0.0, 0.055 * wheel * clay);
		} else if (id <= MORTAR) {
			float damp = 1.0 - smoothstep(-0.12, 0.67, position_m.y + fleck + (stain.g - 0.18));
			color *= mix(vec3(1.0), vec3(0.67, 0.56, 0.45), patina * 0.56);
			color *= mix(vec3(1.0), vec3(0.51, 0.52, 0.44), damp);
			color *= 1.0 - vec3(0.27, 0.14, 0.36) * lichen * damp;
			roughness -= 0.17 * damp;
			if (id == TRIM || id == MARBLE) {
				roughness -= id == MARBLE ? 0.31 : 0.20;
				relief *= 0.50;
			} else if (id == MORTAR) {
				roughness = 0.94;
				color *= 0.84;
			}
		}
	} else if (id == BARK) {
		// Scale the oak fissures in metres and darken the root flare.
		vec2 scale = vec2(1.75, -1.3);
		vec2 uv = p * scale;
		vec3 wood = textureGrad(bark, uv, dx * scale, dy * scale).rgb;
		color = wood * vec3(0.79, 0.63, 0.47) * mix(0.60, 1.0, smoothstep(0.0, 0.7, position_m.y));
		relief = (textureGrad(bark_normal, uv, dx * scale, dy * scale).rg * 2.0 - 1.0) * vec2(0.81, -0.81);
		roughness = textureGrad(bark_roughness, uv, dx * scale, dy * scale).r;
	} else if (id >= CEDAR && id <= BLUE) {
		// A broad, mip-filtered field bends the growth rings and fine
		// fibres together. Keep the grain attached to each timber course.
		vec2 timber = p + float(id) * vec2(0.31, 0.79);
		float bend = textureLod(stone, timber * vec2(0.49, 0.16), 6.0).g - 0.18;
		timber.x += 0.13 * bend;
		vec2 scale = vec2(1.73, 0.092);
		float fibre = textureGrad(stone, timber * scale, dx * scale, dy * scale).g;
		vec2 pores = textureGrad(grain, timber * scale, dx * scale, dy * scale).rg * 2.0 - 1.0;
		float near_grain = 1.0 - smoothstep(0.003, 0.016, footprint);
		float latewood = smoothstep(0.14, 0.94, sin(timber.x * 234.0)) * near_grain;
		relief = pores * vec2(0.34, 0.064);
		relief.x += 0.042 * latewood;
		if (id == BLUE) {
			float chip = smoothstep(0.29, 0.46, fibre + bend);
			color = mix(color, vec3(0.29, 0.18, 0.09), chip);
		}
		color *= clamp(0.79 + 1.65 * fibre - 0.24 * latewood + bend, 0.46, 1.65);
		roughness = clamp(0.71 - fibre * 0.78 + 0.09 * latewood - (top ? 0.1 : 0.0), 0.35, 0.82);
	} else if (id == GOLD || id == IRON || id == GLASS) {
		vec3 marks = textureGrad(stone, p, dx, dy).rgb;
		relief = textureGrad(grain, p, dx, dy).rg * 2.0 - 1.0;
		if (id == GLASS) {
			// Cool sky and amber street bounce change with viewing angle.
			float sky = smoothstep(-0.15, 0.32, (mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL)).y + relief.y * 0.07);
			color *= mix(vec3(0.68, 0.47, 0.31), vec3(1.02, 1.22, 1.46), sky);
			roughness = 0.12 + marks.g * 0.34;
			relief *= 0.065;
			SPECULAR = 0.85;
		} else {
			float tarnish = 1.0 - smoothstep(0.012, 0.112, marks.g);
			float worn = id == GOLD ? 0.27 : 0.41;
			roughness = mix(worn + marks.g * 0.18, 0.71, tarnish);
			vec3 oxide = id == GOLD ? vec3(0.095, 0.103, 0.049) : vec3(0.151, 0.049, 0.016);
			color = mix(color * (0.79 + marks.g), oxide, tarnish * 0.6);
			metal = 0.91 - 0.54 * tarnish;
			relief *= 0.21;
		}
	} else if (id == NAVY || id == LINEN) {
		float weave_visibility = 1.0 - smoothstep(0.001, 0.004, footprint);
		vec2 weave = sin(p * 1220.0);
		color *= 1.0 + 0.16 * weave.x * weave.y * weave_visibility;
		roughness = 0.91;
	} else if (id >= LEAF && id <= LAVENDER) {
		float dappling = textureGrad(stone, p, dx, dy).g;
		color *= 0.75 + 1.5 * dappling;
		BACKLIGHT = color * 0.36;
		roughness = 0.62;
	} else if (id == WATER) {
		vec2 wave = p * 0.61 + TIME * vec2(0.017, 0.041);
		vec2 cross_wave = p * 0.81 - TIME * vec2(0.06, 0.014);
		relief = textureGrad(grain, wave, dx * 0.61, dy * 0.61).rg
			+ textureGrad(grain, cross_wave, dx * 0.81, dy * 0.81).rg - 1.0;
		relief *= 0.44;
		roughness = 0.14;
	}

	vec3 bump = relief.x * u - relief.y * v;
	n = normalize(n + bump - n * dot(n, bump));
	NORMAL = mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * (FRONT_FACING ? n : -n));
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = metal;
}
