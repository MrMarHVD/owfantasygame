shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Reuse the live terrain scans. R is overhead canopy, G is concavity of the
// height field (0.5 on a plane). Both interpolate across patch boundaries.
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

varying vec3 point;
varying vec3 face;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

vec2 relief(vec3 texel) {
	// The material scans store tangent Y up while our V increases downwards.
	return (texel.rg - 0.5) * vec2(2.0, -2.0);
}

float value(vec3 pigment) {
	return dot(pigment, vec3(0.25, 0.65, 0.10));
}

// Match the slope with a triplanar projection so the same size of flake
// appears on the steep headwall as on paths across a talus fan.
vec3 granite(sampler2D map, vec3 p, vec3 w, vec3 dx, vec3 dy) {
	return textureGrad(map, p.zy, dx.zy, dy.zy).rgb * w.x
		+ textureGrad(map, p.xz, dx.xz, dy.xz).rgb * w.y
		+ textureGrad(map, p.xy, dx.xy, dy.xy).rgb * w.z;
}

void fragment() {
	vec3 n = normalize(face);
	vec2 uv = point.xz;
	vec2 oblique = uv + point.y * vec2(0.71, -0.42);
	float region = texture(macro_noise, oblique * 0.0074).r;
	float stain = texture(macro_noise, oblique * 0.0453 + 0.51).r;
	float grain = texture(macro_noise, oblique * 0.31).r;
	float far = distance(CAMERA_POSITION_WORLD, point);
	float detail = 1.0 - smoothstep(20.0, 78.0, far);
	float canopy = COLOR.r;
	float hollow = COLOR.g - 0.5;
	float wet = clamp(0.6 * canopy + 0.46 * hollow + stain - 0.36, 0.0, 1.0);
	float height = point.y + (region - 0.5) * 27.0 + (stain - 0.5) * 7.0;

	// Alternate rotated swatches at the edges of duff patches. Let bright
	// fallen leaves cross an edge before blending to bare grass.
	const mat2 twist = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	vec2 soil_uv = uv * 0.244;
	vec2 grass_uv = twist * uv * 0.316;
	vec3 turf = texture(grass_albedo, grass_uv).rgb;
	vec3 litter = texture(dirt_albedo, soil_uv).rgb;
	vec3 litter2 = texture(dirt_albedo, grass_uv + 0.42).rgb;
	float swatch = smoothstep(0.38, 0.64, region + 0.24 * (grain - 0.5) + value(litter2 - litter));
	litter = mix(litter, litter2, swatch);
	float duff = smoothstep(0.35, 0.73, 0.51 * canopy + 0.61 * (1.0 - stain)
			+ 0.32 * (region - grain) + value(litter - turf) + (1.0 - n.y) * 0.54);
	turf *= mix(vec3(0.63, 0.89, 0.42), vec3(0.33, 0.73, 0.29), wet);
	litter *= mix(vec3(0.83, 0.69, 0.51), vec3(0.59, 0.54, 0.41), wet);
	vec3 color = mix(turf, litter, duff);
	color *= 0.71 + 0.53 * region + 0.25 * (grain - 0.5);
	float roughness = 0.9;
	vec3 gradient = vec3(0.0);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec2 dx2 = twist * dx * 0.316;
	vec2 dy2 = twist * dy * 0.316;
	if (detail > 0.0) {
		vec2 a = relief(textureGrad(grass_normal, grass_uv, dx2, dy2).rgb) * twist;
		vec2 b = relief(textureGrad(dirt_normal, soil_uv, dx * 0.244, dy * 0.244).rgb);
		vec2 c = relief(textureGrad(dirt_normal, grass_uv + 0.42, dx2, dy2).rgb) * twist;
		gradient.xz = mix(a, mix(b, c, swatch), duff);
		float rough_grass = textureGrad(grass_roughness, grass_uv, dx2, dy2).r;
		float rough_soil = textureGrad(dirt_roughness, soil_uv, dx * 0.244, dy * 0.244).r;
		roughness = mix(roughness, mix(rough_grass, rough_soil, duff) - 0.11 * wet, detail);
	}

	float slope = 1.0 - n.y + (grain - 0.5) * 0.19 + (stain - 0.5) * 0.21;
	float rock = max(smoothstep(0.12, 0.31, slope), smoothstep(24.0, 44.0, height));
	float bed = point.y * 0.14 - point.x * 0.021 + point.z * 0.034
			+ 0.7 * (region - 0.5) + 0.18 * (stain - 0.5) + 0.047 * grain;
	float joint = abs(fract(bed + 0.5) - 0.5);
	float cleft = 1.0 - smoothstep(0.0, 0.03 + fwidth(bed), joint);
	cleft *= 1.0 - smoothstep(0.07, 0.26, fwidth(bed));
	vec3 p = point * 0.213;
	vec3 dp = dFdx(p);
	vec3 dq = dFdy(p);
	if (rock > 0.0) {
		vec3 weights = pow(abs(n), vec3(5.0));
		weights /= dot(weights, vec3(1.0));
		vec3 stone = granite(rock_albedo, p, weights, dp, dq);
		float bare = smoothstep(13.0, 41.0, height);
		float mineral = value(stone) * (0.76 + 0.48 * stain);
		vec3 slate = mix(vec3(0.67, 0.78, 0.93), vec3(1.18, 1.04, 0.94), region);
		float oxide = smoothstep(0.55, 0.8, stain + sin(bed * 2.6) * 0.18);
		slate *= mix(vec3(1.0), vec3(1.14, 0.85, 0.67), oxide);
		stone = mix(stone, mineral * slate, 0.56 + 0.44 * bare);
		stone *= (1.0 - 0.4 * cleft) * (0.87 + 0.13 * cos(bed * 5.4));
		float moss = smoothstep(0.76, 1.17, n.y + wet * 0.27 + grain * 0.28 + stain - 0.56);
		stone = mix(stone, vec3(0.35, 0.55, 0.16) * (0.06 + mineral), moss * (1.0 - bare));
		float rough_stone = 0.82;
		if (detail > 0.0) {
			vec2 x = relief(textureGrad(rock_normal, p.zy, dp.zy, dq.zy).rgb);
			vec2 y = relief(textureGrad(rock_normal, p.xz, dp.xz, dq.xz).rgb);
			vec2 z = relief(textureGrad(rock_normal, p.xy, dp.xy, dq.xy).rgb);
			vec3 g = vec3(0.0, x.yx) * weights.x + vec3(y.x, 0.0, y.y) * weights.y + vec3(z, 0.0) * weights.z;
			gradient = mix(gradient, g, rock);
			rough_stone = mix(rough_stone, granite(rock_roughness, p, weights, dp, dq).r, detail);
		}
		// Snow survives lower on ledges and in shaded gullies. The exposed
		// steep ribs remain dark even at the crest of the summit.
		float snow = smoothstep(64.0, 102.0, height + 17.0 * hollow - 9.0 * n.z);
		snow *= smoothstep(0.43, 0.69, n.y + 0.15 * grain + 0.26 * hollow);
		stone = mix(stone, vec3(0.71, 0.79, 0.86) * (0.88 + 0.17 * grain), snow);
		color = mix(color, stone, rock);
		roughness = mix(roughness, mix(rough_stone, 0.77, snow), rock);
	}

	float occlusion = clamp(1.0 - 0.53 * max(hollow, 0.0) - 0.12 * wet, 0.6, 1.0);
	ALBEDO = color * occlusion;
	ROUGHNESS = clamp(roughness, 0.4, 1.0);
	SPECULAR = 0.32;
	vec3 mapped = normalize(n + detail * (gradient - n * dot(n, gradient)));
	NORMAL = normalize((VIEW_MATRIX * vec4(mapped, 0.0)).xyz);
}
