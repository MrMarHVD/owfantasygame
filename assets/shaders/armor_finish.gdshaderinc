#include "res://assets/shaders/equipment_relief.gdshaderinc"

float noise_cell(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031,0.1011,0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x+a.y)*a.z);
}


float grain(vec2 st) {
	vec2 p = floor(st);
	vec2 f = smoothstep(vec2(0.0),vec2(1.0),fract(st));
	return mix(mix(noise_cell(p),noise_cell(p+vec2(1,0)),f.x),
			mix(noise_cell(p+vec2(0,1)),noise_cell(p+vec2(1,1)),f.x),f.y);
}


// Both harnesses use the same codes for plate, lining, mail and hide.
// Millimetre-scale UVs follow the skin through attack and ragdoll poses.
void fragment() {
	int finish = clamp(int(round(COLOR.r * 10.0)), 0, LAST_FINISH);
	float shade = COLOR.g;
	float span = length(fwidth(UV));
	float fine = 1.0 - smoothstep(0.35, 1.5, span);
	float close = 1.0 - smoothstep(1.2, 5.5, span);
	float roughness = ROUGH[finish];
	float metal = LUSTRE[finish];
	vec3 pigment = TINT[finish];
	float height_mm = 0.0;
	if (finish == 4) {
		// Raised wire catches light as the wearer moves. Resolve the rings
		// into dull grey mail beyond the scale of an individual link.
		vec2 mail = UV / vec2(8.8, 5.7);
		mail.x += 0.5 * mod(floor(mail.y), 2.0);
		vec2 q = (fract(mail) - 0.5) * vec2(1.0, 0.72);
		float radius = abs(length(q) - 0.345);
		float wire = 1.0 - smoothstep(0.044, 0.13, radius);
		float top = smoothstep(-0.16, 0.29, q.y);
		height_mm = wire * close * (0.48 + 0.19 * top);
		shade *= mix(0.79, 0.21 + wire * (0.83 + top * 0.59), close);
		roughness += (0.22 - wire * 0.29) * close;
		metal *= mix(1.0, wire, close * 0.72);
	} else {
		float variation = grain(UV * 0.045) - 0.5;
		if (finish == 5) {
			// Raised leather grains take a wax polish before the pores do.
			float hide = grain(UV * vec2(0.57, 0.85)) - 0.5;
			float polish_mask = smoothstep(-0.15, 0.33, hide * fine + variation * 0.57);
			roughness += 0.12 - 0.22 * polish_mask;
			shade *= 0.94 + 0.15 * polish_mask + variation * 0.32;
			height_mm = hide * fine * 0.18 + variation * 0.33;
		} else if (finish == 2 || (finish == 3 && LAST_FINISH == 7) || finish >= 8) {
			vec2 yarn = vec2(UV.x + 0.13 * UV.y, UV.y - 0.13 * UV.x);
			float weave = sin(4.7 * yarn.x) * sin(4.7 * yarn.y) * fine;
			height_mm = weave * 0.068 + variation * 0.37;
			float rim = 1.0 - abs(dot(NORMAL, VIEW));
			shade *= 1.0 + weave * 0.16 + variation * 0.34 + rim * rim * 0.21;
			roughness -= weave * 0.085;
#ifdef SOLDIER_CLOTH
			if (finish == 8 && UV.y < 0.0) {
				// Thread lies in the channel cut by the quilted sleeve panels.
				vec2 lattice = vec2(UV.x / 90.0, (UV.y + 372.0) / 72.0);
				vec2 ridges = abs(fract(vec2(lattice.x+lattice.y,lattice.x-lattice.y)+0.5)-0.5);
				float seam = (1.0 - smoothstep(0.008, 0.054, min(ridges.x, ridges.y)))
						* (1.0 - smoothstep(3.0, 17.0, span));
				float thread = smoothstep(0.22, 0.62, sin(UV.y*1.43)) * close;
				shade *= 1.0 - (0.45 - 0.3 * thread) * seam;
				height_mm -= (0.68 - 0.18 * thread) * seam;
			} else if (finish == 9) {
				float twill = sin((yarn.x + yarn.y) * 0.67) * sin((yarn.x - yarn.y) * 0.67);
				shade *= 1.0 + 0.09 * twill * close;
			}
#endif
		} else {
			// Recesses keep dark oxide. Raised plate and gilt rolls get an
			// oblique burnish with interrupted, fine marks along the grain.
			float exposed = smoothstep(0.55, 0.98, shade + variation * 0.22);
			float brush = 0.0;
			if (close > 0.0) {
				vec2 uv = vec2(UV.x + UV.y * 0.2, UV.y - UV.x * 0.2);
				brush = (grain(uv * vec2(0.88, 0.043)) - 0.5) * close;
			}
			float wear = smoothstep(0.14, 0.40, brush) * exposed;
			pigment *= mix(vec3(0.79, 0.73, 0.66), vec3(1.0), exposed);
			shade *= 1.0 + 0.165 * variation + 0.10 * brush + 0.17 * wear;
			metal *= 0.79 + 0.21 * exposed;
			roughness += variation * 0.14 + brush * 0.09 - wear * 0.07
					+ (0.68 - polish) * 0.32 + (1.0 - exposed) * 0.16;
			height_mm = variation * (0.62 - 0.31 * polish) + brush * 0.057 - wear * 0.052;
#ifdef KNIGHT_PLATE
			if (finish == 7) {
				chasing(UV, COLOR.b, close, pigment, roughness, height_mm);
			} else if (finish == 0 && close > 0.0) {
				// Broken diagonal nicks across the grain catch a narrower
				// highlight than the burnished field around them.
				vec2 score_uv = vec2(UV.x - UV.y * 0.52, UV.y + UV.x * 0.52);
				float score = grain(score_uv * vec2(1.24, 0.066));
				float nick = smoothstep(0.77, 0.93, score) * close * exposed;
				height_mm -= 0.13 * nick;
				roughness -= 0.11 * nick;
				pigment *= 1.0 + 0.32 * nick;
			}
#endif
		}
	}
	ALBEDO = pigment * shade * (FRONT_FACING ? 1.0 : 0.36);
	METALLIC = metal;
	ROUGHNESS = clamp(roughness, 0.14, 1.0);
	AO = COLOR.g;
	NORMAL = equipment_normal(VERTEX, NORMAL, height_mm);
}
