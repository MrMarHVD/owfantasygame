shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// CityPaint.COLORS indices travel with the mesh, so a district block needs
// one opaque surface alongside the leaf cutouts.
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_roughness : filter_linear_mipmap_anisotropic, repeat_enable;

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

varying vec3 position_m;

void vertex() {
	position_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 linear_color(vec3 swatch) {
	return mix(swatch / 12.92, pow((swatch + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), swatch));
}

void fragment() {
	int id = int(round(255.0 * COLOR.a));
	vec3 color = linear_color(COLOR.rgb);
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}

	// Project along each flat face's dominant axis. Vertical surfaces share
	// the same height coordinate for runoff, damp courses and timber grain.
	vec3 axis = abs(n);
	bool top = axis.y > max(axis.x, axis.z);
	vec3 u = !top && axis.x > axis.z ? vec3(0, 0, 1) : vec3(1, 0, 0);
	vec3 v = top ? vec3(0, 0, 1) : vec3(0, 1, 0);
	vec2 p = vec2(dot(position_m, u), dot(position_m, v));
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float weave_visibility = 1.0 - smoothstep(0.001, 0.009, length(dx) + length(dy));
	float roughness = 0.79;
	float metal = 0.0;
	vec2 relief = vec2(0.0);
	bool slate = id >= SLATE && id <= SLATE_LIGHT;
	bool paving = id >= COBBLE && id <= CURB;
	if (id <= SLATE_LIGHT || paving || id == TERRACOTTA || (id >= GRASS && id <= MOUNTAIN)) {
		// Reuse the terrain rock's mineral detail without its colour cast.
		// A much larger oblique sample breaks repetition across blocks.
		float freq = paving ? 0.91 : 0.59;
		if (id == HILL || id == MOUNTAIN) {
			freq = 0.031;
		}
		vec2 uv = p * freq + float(id) * vec2(0.317, 0.579);
		float fleck = textureGrad(stone, uv, dx * freq, dy * freq).g - 0.18;
		vec2 slope = textureGrad(grain, uv, dx * freq, dy * freq).rg * 2.0 - 1.0;
		mat2 warp = mat2(vec2(0.17, 0.095), vec2(-0.018, 0.055));
		float stain = textureGrad(stone, warp * p, warp * dx, warp * dy).g;
		float patina = 1.0 - smoothstep(0.025, 0.19, stain);
		color *= 1.0 + 0.92 * fleck + (stain - 0.18) * 0.46;
		roughness = clamp(0.78 + 0.16 * patina - fleck * 0.52, 0.45, 0.95);
		relief = slope * (paving ? 0.77 : 0.42);
		if (slate) {
			float moss = smoothstep(0.46, 0.72, patina + fleck) * max(0.0, n.y);
			color = mix(color, vec3(0.28, 0.22, 0.046), moss * 0.77);
			roughness -= 0.19;
		} else if (id <= MORTAR || id == TERRACOTTA) {
			float damp = 1.0 - smoothstep(-0.12, 0.62, position_m.y + fleck);
			color *= mix(vec3(1.0), vec3(0.67, 0.56, 0.45), patina * 0.56);
			color *= mix(vec3(1.0), vec3(0.54, 0.55, 0.4), damp);
			if (id == TRIM || id == MARBLE || id == TERRACOTTA) {
				// Honed trim, marble and fired pottery.
				roughness -= 0.21;
				relief *= 0.52;
			}
		} else if (paving) {
			color *= 1.0 - 0.27 * patina;
			roughness -= 0.15;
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
		// Stretched detail follows upright planks. The shutter paint
		// wears through to bare wood in isolated patches.
		vec2 scale = vec2(1.13, 0.075);
		float fibre = textureGrad(stone, p * scale, dx * scale, dy * scale).g;
		relief = textureGrad(grain, p * scale, dx * scale, dy * scale).rg * 2.0 - 1.0;
		relief *= vec2(0.44, 0.07);
		if (id == BLUE) {
			color = mix(color, vec3(0.29, 0.18, 0.09), smoothstep(0.35, 0.52, fibre));
		}
		color *= 0.71 + 1.59 * fibre;
		roughness = clamp(0.77 - fibre * 0.81, 0.41, 0.81);
	} else if (id == GOLD || id == IRON || id == GLASS) {
		float speck = textureGrad(stone, p, dx, dy).g;
		relief = textureGrad(grain, p, dx, dy).rg * 2.0 - 1.0;
		if (id == GLASS) {
			// Old blown glass reflects a slightly uneven image of the sky.
			roughness = 0.14 + speck * 0.23;
			relief *= 0.08;
			SPECULAR = 0.85;
		} else {
			roughness = (id == GOLD ? 0.26 : 0.46) + speck * 0.34;
			color *= 0.77 + speck * 1.1;
			metal = 0.83;
			relief *= 0.21;
		}
	} else if (id == NAVY || id == LINEN) {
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
	NORMAL = mat3(VIEW_MATRIX) * n;
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = metal;
}
