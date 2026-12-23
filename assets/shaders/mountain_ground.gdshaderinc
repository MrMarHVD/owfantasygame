#include "res://assets/shaders/highroad_contact.gdshaderinc"

// Reuse the live terrain scans. R is overhead canopy, G is concavity of the
// height field (0.5 on a plane), B baked cavity and A zero on exposed cliffs.
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fracture : filter_linear_mipmap, repeat_enable;
#ifdef ALPINE_BANKS
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 contact_region;
#else
uniform sampler2D horizon : filter_linear, repeat_disable;
uniform vec3 horizon_scale;
#endif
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

// A single projection convention keeps all scales of stone relief aligned.
vec3 granite(sampler2D map, vec3 p, vec3 w, vec3 dx, vec3 dy) {
	return textureGrad(map, p.zy, dx.zy, dy.zy).rgb * w.x
		+ textureGrad(map, p.xz, dx.xz, dy.xz).rgb * w.y
		+ textureGrad(map, p.xy, dx.xy, dy.xy).rgb * w.z;
}

vec3 projected(vec2 x, vec2 y, vec2 z, vec3 w) {
	return vec3(0.0, x.yx) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z, 0.0) * w.z;
}

void fragment() {
	vec3 n = normalize(face);
	vec2 uv = point.xz;
#ifdef ALPINE_BANKS
	vec2 coord = (uv + contact_region.xy) / contact_region.zw;
	vec2 rim = min(coord, 1.0 - coord) * contact_region.zw;
	vec4 imprint = texture(contact_map, coord) * smoothstep(0.0, 4.0, min(rim.x, rim.y));
	// UV.x is signed distance to the gravel line, UV.y is sunlight at long range.
	float bank = UV.x;
	imprint.a = 1.0 - smoothstep(0.0, 4.3, bank);
#else
	// The footprint map describes the ground below the projecting cliff faces.
	vec4 imprint = highroad_contact(uv) * COLOR.a * (1.0 - smoothstep(18.0, 32.0, point.y));
#endif
	vec2 oblique = uv + point.y * vec2(0.71, -0.42);
	float region = texture(macro_noise, oblique * 0.0074).r;
	float stain = texture(macro_noise, oblique * 0.0453 + 0.51).r;
	float grain = texture(macro_noise, oblique * 0.31).r;
	float range_m = distance(CAMERA_POSITION_WORLD, point);
	float detail = 1.0 - smoothstep(20.0, 78.0, range_m);
	float canopy = COLOR.r;
	float hollow = COLOR.g - 0.5;
	float height = point.y + (region - 0.5) * 27.0 + (stain - 0.5) * 7.0;
#ifdef ALPINE_BANKS
	// The alpine belt starts considerably higher than the village pastures.
	height = (height - UV2.x) * 0.49;
#endif
	float slope = 1.0 - n.y + (grain - 0.5) * 0.19 + (stain - 0.5) * 0.21;
	float rock = max(1.0 - COLOR.a, max(smoothstep(0.14, 0.36, slope), smoothstep(24.0, 44.0, height)));
	float wet = clamp(0.19 * canopy + 0.68 * hollow + 0.80 * imprint.a
			+ 0.67 * (stain - 0.5) + 0.32 * (grain - 0.5), 0.0, 1.0);
	float earth = max(imprint.g, imprint.b);
	float contact = clamp(imprint.r + (grain - 0.5) * earth * 0.36, 0.0, 1.0);
	float occlusion = clamp(1.0 - 0.48 * max(hollow, 0.0) - 0.62 * COLOR.b, 0.32, 1.0);
	occlusion *= 1.0 - 0.52 * contact;
	float bed = point.y * 0.14 - point.x * 0.021 + point.z * 0.034;
	float bed_width = fwidth(bed);
	vec3 dp = dFdx(point);
	vec3 dq = dFdy(point);
	vec3 gradient = vec3(0.0);
	float roughness = 0.89;
	vec3 color = vec3(0.0);
#ifdef ALPINE_BANKS
	// A fully covered bank replaces all soil channels. Rock can still
	// contribute to contact occlusion through the gravel.
	float bar = 1.0 - smoothstep(0.28, 2.12, bank + 2.0 * (stain - 0.5) + grain - 0.5);
#else
	const float bar = 0.0;
#endif
	if (rock < 1.0 && bar < 1.0) {
		// Patchwork of two differently oriented scans. Raised leaves and
		// small stones break through both the turf edge and the wet film.
		const mat2 twist = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
		vec2 soil_uv = uv * 0.244;
		vec2 grass_uv = twist * uv * 0.316;
		vec2 dx = dp.xz * 0.244;
		vec2 dy = dq.xz * 0.244;
		vec2 dx2 = twist * dp.xz * 0.316;
		vec2 dy2 = twist * dq.xz * 0.316;
		vec3 turf = textureGrad(grass_albedo, grass_uv, dx2, dy2).rgb;
		vec3 litter = textureGrad(dirt_albedo, soil_uv, dx, dy).rgb;
		vec3 litter2 = textureGrad(dirt_albedo, grass_uv + 0.42, dx2, dy2).rgb;
		float swatch = smoothstep(0.38, 0.64, region + 0.24 * (grain - 0.5) + value(litter2 - litter));
		litter = mix(litter, litter2, swatch);
		float duff = smoothstep(0.40, 0.76, 0.48 * canopy + 0.61 * (1.0 - stain)
				+ 0.32 * (region - grain) + value(litter - turf) + slope * 0.54 + 0.42 * earth);
		float moss = smoothstep(0.50, 0.78, wet * 0.56 + earth * 0.41 + grain * 0.32 + stain * 0.18);
#ifdef ALPINE_BANKS
		float cut = smoothstep(0.0, 0.09 + 0.13 * grain, UV2.y);
#else
		// B stores excavation depth on the pass and cavity on projecting cliffs.
		float cut = smoothstep(0.0, 0.09 + 0.13 * grain, COLOR.b * COLOR.a);
#endif
		duff = max(duff, cut);
		moss *= 1.0 - cut;
		litter *= mix(vec3(1.0), vec3(0.78, 0.58, 0.43) * (0.76 + 0.48 * stain), cut);
		turf *= mix(vec3(0.62, 0.89, 0.45), vec3(0.32, 0.73, 0.29), wet);
		litter *= mix(vec3(0.94, 0.80, 0.66), vec3(0.64, 0.53, 0.43), imprint.g);
		litter *= mix(vec3(1.0), vec3(1.14, 1.22, 1.33), imprint.b);
		color = mix(turf, litter, duff);
		color = mix(color, turf * vec3(0.72, 0.91, 0.53), moss * 0.86);
		color *= 0.77 + 0.48 * region + 0.23 * (grain - 0.5);
		float film = smoothstep(0.62, 0.91, wet + (0.12 - value(litter)) * 1.42);
		film *= smoothstep(0.74, 0.98, n.y) * duff * (1.0 - moss);
		color *= (1.0 - 0.29 * wet) * (1.0 - 0.34 * film);
		roughness -= 0.10 * wet;
		if (detail > 0.0) {
			// The colour scans determine the blend. Read relief and
			// roughness only from layers with a nonzero final weight.
			float soil = duff * (1.0 - moss * 0.86);
			vec2 a = vec2(0.0);
			vec2 b = vec2(0.0);
			vec2 c = vec2(0.0);
			float grass_r = 0.0;
			float litter_r = 0.0;
			float rotated_r = 0.0;
			if (soil < 1.0) {
				a = relief(textureGrad(grass_normal, grass_uv, dx2, dy2).rgb) * twist;
				grass_r = textureGrad(grass_roughness, grass_uv, dx2, dy2).r;
			}
			if (soil > 0.0 && swatch < 1.0) {
				b = relief(textureGrad(dirt_normal, soil_uv, dx, dy).rgb);
				litter_r = textureGrad(dirt_roughness, soil_uv, dx, dy).r;
			}
			if (soil > 0.0 && swatch > 0.0) {
				c = relief(textureGrad(dirt_normal, grass_uv + 0.42, dx2, dy2).rgb) * twist;
				rotated_r = textureGrad(dirt_roughness, grass_uv + 0.42, dx2, dy2).r;
			}
			float soil_r = mix(litter_r, rotated_r, swatch);
			gradient.xz = mix(a, mix(b, c, swatch), soil) * detail * (1.08 - 0.65 * film);
			roughness = mix(roughness, mix(grass_r, soil_r, soil) - 0.13 * wet, detail);
		}
		roughness = mix(roughness, 0.24, film);
	}

	if (rock > 0.0) {
		vec3 w = n * n;
		w *= w * abs(n);
		w /= dot(w, vec3(1.0));
		// Shear the fracture field to match the dip cut into the mesh.
		// Each 32 m tile holds seven interrupted sedimentary beds. World
		// space warping prevents seams lining up across successive tiles.
		const vec3 dip = vec3(-0.15, 1.0, 0.243);
		vec3 q = vec3(point.x, dot(point, dip), point.z);
		q += vec3(3.4, 1.5, -2.7) * (region - 0.5) + vec3(-0.49, 0.32, 0.72) * (stain - 0.5);
		q /= 32.0;
		vec3 sx = vec3(dp.x, dot(dp, dip), dp.z) / 32.0;
		vec3 sy = vec3(dq.x, dot(dq, dip), dq.z) / 32.0;
		vec4 x = textureGrad(fracture, q.zy, sx.zy, sy.zy);
		vec4 y = textureGrad(fracture, q.xz, sx.xz, sy.xz);
		vec4 z = textureGrad(fracture, q.xy, sx.xy, sy.xy);
		vec2 strata = x.ba * w.x + y.ba * w.y + z.ba * w.z;
		vec3 joint = projected(x.rg * 2.0 - 1.0, y.rg * 2.0 - 1.0, z.rg * 2.0 - 1.0, w);
		// Secondary faults run at an angle across strata. Only the most
		// exposed wall projection needs the longer-wavelength detail.
		bool east = w.x > w.z;
		vec2 plane = vec2(east ? -q.z : q.x, q.y);
		vec2 du = vec2(east ? -sx.z : sx.x, sx.y);
		vec2 dv = vec2(east ? -sy.z : sy.x, sy.y);
		const mat2 cross_dip = mat2(vec2(0.46, -0.26), vec2(0.26, 0.46));
		vec4 fault = textureGrad(fracture, cross_dip * plane, cross_dip * du, cross_dip * dv);
		vec2 fissure = (fault.rg * 2.0 - 1.0) * cross_dip;
		float wall = (1.0 - w.y) * smoothstep(0.0, 0.42, abs(w.x - w.z));
		joint += (east ? vec3(0.0, fissure.y, -fissure.x) : vec3(fissure, 0.0)) * wall;
		strata.x *= mix(1.0, fault.b, 0.72 * wall);
		strata.y += (fault.a - 0.5) * wall * 0.48;
		joint.xz += dip.xz * joint.y;
		vec3 p = point * 0.213 + vec3(0.51, 0.33, -0.43) * (region - 0.5);
		vec3 dx = dp * 0.213;
		vec3 dy = dq * 0.213;
		vec3 scan = granite(rock_albedo, p, w, dx, dy);
		float bare = smoothstep(10.0, 48.0, height);
		// Suppress the scan's repeating lichen patches above the tree line.
		float mineral = mix(value(scan), 0.146, 0.46 * bare);
		float cleft = abs(fract(bed + 0.5 + 0.15 * (stain - 0.5) + 0.062 * (grain - 0.5)) - 0.5);
		float seam = (1.0 - smoothstep(0.004, 0.055 + bed_width, cleft))
				* (1.0 - smoothstep(0.04, 0.22, bed_width)) * smoothstep(0.24, 0.72, region);
		// Let the same iron-rich bands run through several adjacent
		// formations. Exposed shoulders weather warmer than recesses.
		float band = sin(bed * 2.56 + region * 4.2);
		float exposure = smoothstep(0.15, 0.84, region + (strata.y - 0.5) * 0.44 + 0.13 * n.y + 0.09 * band);
		float rust = smoothstep(0.52, 0.88, stain * 0.45 + region * 0.44 + strata.y * 0.31 + 0.14 * band);
		vec3 slate = mix(vec3(0.67, 0.73, 0.84), vec3(1.41, 1.19, 1.06), exposure);
		slate *= mix(vec3(1.0), vec3(1.17, 0.80, 0.61), rust);
		vec3 stone = mix(scan, slate * mineral, 0.67 + 0.33 * bare);
		stone *= 0.55 + 0.77 * strata.y + 0.24 * stain;
		float seep = smoothstep(0.29, 0.89, wet + (1.0 - strata.x) * 0.58 + 0.24 * COLOR.b);
		stone *= mix(vec3(1.0), vec3(0.52, 0.61, 0.70), seep);
		float moss = smoothstep(0.65, 1.00, n.y + wet * 0.38 + grain * 0.39 + stain - 0.63);
		moss *= (1.0 - bare) * smoothstep(0.25, 0.83, strata.x);
		stone = mix(stone, vec3(0.38, 0.54, 0.17) * (0.048 + mineral), moss);
		float stone_r = 0.81 - seep * 0.24;
		vec3 g = joint * (0.56 + 0.39 * bare);
		// Dynamic cascades cover the pass. Cross-fade into the broad
		// baked mountain shadow only near the end of their range.
#ifdef ALPINE_BANKS
		float shade = UV.y * smoothstep(terrain_shadow_fade.x, terrain_shadow_fade.y, range_m);
#else
		vec2 h_uv = vec2(point.x - horizon_scale.y * point.z, point.z) * horizon_scale.xz + 0.5;
		vec2 cover = textureLod(horizon, h_uv, 0.0).rg * 255.0 - 32.0 - point.y;
		vec2 shelter = smoothstep(vec2(3.5), vec2(14.0, 23.0), cover);
		float shade = shelter.r * smoothstep(140.0, 186.0, range_m);
		occlusion *= 1.0 - rock * (0.14 * shelter.g + 0.20 * min(shelter.r, shelter.g));
#endif
		if (detail > 0.0) {
			vec2 a = relief(textureGrad(rock_normal, p.zy, dx.zy, dy.zy).rgb);
			vec2 b = relief(textureGrad(rock_normal, p.xz, dx.xz, dy.xz).rgb);
			vec2 c = relief(textureGrad(rock_normal, p.xy, dx.xy, dy.xy).rgb);
			g += projected(a, b, c, w) * detail;
			stone_r = mix(stone_r, granite(rock_roughness, p, w, dx, dy).r - 0.25 * seep, detail);
		}
#ifdef ALPINE_BANKS
		// Snow collects below broken ridges and on the sheltered faces.
		float frost = smoothstep(65.0, 110.0, height + 24.0 * hollow + 9.0 * shade);
		float snow = smoothstep(.86, .97, n.y + .39 * frost + .21 * hollow + .16 * grain + .21 * slope);
		snow *= smoothstep(.04, .37, frost);
#else
		float snow = smoothstep(84.0, 127.0, height + 17.0 * hollow - 9.0 * n.z);
		snow *= smoothstep(0.57, 0.80, n.y + 0.15 * grain + 0.26 * hollow);
#endif
		stone = mix(stone, vec3(0.66, 0.74, 0.83) * (0.88 + 0.17 * grain), snow);
		stone *= mix(vec3(1.0), vec3(0.40, 0.49, 0.62), shade);
		occlusion *= mix(1.0, (1.0 - 0.40 * seam) * strata.x, rock);
		gradient = mix(gradient, g * (1.0 - 0.63 * snow), rock);
		color = mix(color, stone, rock);
		roughness = mix(roughness, mix(stone_r, 0.84, max(moss, snow)), rock);
	}

#ifdef ALPINE_BANKS
	// Gravel above the splash line dries first at its raised edges.
	if (bar > 0.0) {
		float soaked = 1.0 - smoothstep(-0.43, 0.68, bank + (grain - 0.5) * 0.54);
		vec2 st = uv * 0.49;
		vec3 stones = textureGrad(gravel, st, dp.xz * 0.49, dq.xz * 0.49).rgb;
		vec3 arm = textureGrad(gravel_arm, st, dp.xz * 0.49, dq.xz * 0.49).rgb;
		vec2 bump = vec2(0.0);
		if (detail > 0.0) {
			bump = relief(textureGrad(gravel_normal, st, dp.xz * 0.49, dq.xz * 0.49).rgb);
		}
		color = mix(color, stones * vec3(0.75, 0.84, 0.94) * (1.0 - 0.49 * soaked), bar);
		roughness = mix(roughness, arm.g * (1.0 - 0.64 * soaked), bar);
		gradient = mix(gradient, vec3(bump.x, 0.0, bump.y) * detail, bar);
		occlusion *= mix(1.0, arm.r, bar);
	}
#endif
	ALBEDO = color * mix(0.40, 1.0, occlusion);
	AO = occlusion;
	ROUGHNESS = clamp(roughness, 0.24, 1.0);
	SPECULAR = 0.35;
	vec3 mapped = normalize(n + gradient - n * dot(n, gradient));
	NORMAL = normalize((VIEW_MATRIX * vec4(mapped, 0.0)).xyz);
}
