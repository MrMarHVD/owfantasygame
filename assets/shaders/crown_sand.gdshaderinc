uniform sampler2D grit_arm : filter_linear_mipmap_anisotropic, repeat_enable;

// One seed per group of scratches, stride or scuff. Keep these independent
// of camera position and the time of day.
vec3 variation(vec2 cell) {
	vec3 h = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.xxy + h.yzz) * h.zyx);
}

// Preserve the weight of a narrow furrow as it crosses a pixel boundary.
float groove(float offset, float width, float pixel) {
	float span = max(width, pixel);
	return (1.0 - smoothstep(0.0, span, abs(offset))) * sqrt(width / span);
}

// Distinct heel and ball impressions, with the toe turned out slightly.
float boot(vec2 p, float jitter) {
	p.x -= p.y * 0.14;
	float toe = length((p - vec2(0.0, 0.054)) * vec2(1.0, 0.63));
	float heel = length(p + vec2(0.0, 0.094)) + 0.012;
	return 1.0 - smoothstep(0.032, 0.078, min(toe, heel) + jitter);
}

// Staggered steps on a curving path. Several of the older, larger prints
// have almost filled in with loose sand.
float boot_trail(vec2 path, float stride, float scale, float jitter, float pixel) {
	float step_id = floor(path.y / stride);
	vec3 seed = variation(vec2(step_id, stride));
	vec2 q = vec2(path.x, path.y - (step_id + 0.5) * stride) / scale;
	q.x *= mod(step_id, 2.0) * 2.0 - 1.0;
	q -= vec2(0.112, 0.0) + (seed.xy - 0.5) * 0.092;
	float mark = boot(q, jitter);
	float pad = length((q + vec2(0.0, 0.034)) * vec2(1.0, 0.84));
	float toes = length(vec2(abs(q.x) - 0.035, q.y - 0.087)) + 0.028;
	float worn = 1.0 - smoothstep(0.034, 0.095, min(pad, toes) + jitter);
	return mix(mark, worn, smoothstep(1.0, 2.0, scale)) * (0.46 + 0.54 * seed.z)
		* (1.0 - smoothstep(0.07, 0.42, pixel / scale));
}

// Clusters of three or four tapered cuts. Keep the trough and the bank
// separate so light picks out sand thrown up on one side.
vec2 scratches(vec2 p, float crust, float pixel) {
	vec2 cell = p * (1.0 / 63.0) + vec2(0.41, 0.23);
	vec3 seed = variation(floor(cell));
	vec2 q = (fract(cell) - 0.5) * 63.0 + (seed.xy - 0.5) * 40.0;
	if (seed.z < 0.39 || dot(q, q) > 85.0) {
		return vec2(0.0);
	}
	vec2 axis = normalize(seed.yx - 0.5);
	q = vec2(dot(q, axis), dot(q, vec2(axis.y, -axis.x)));
	float span = 3.0 + seed.y * 4.3;
	float x = q.x / span;
	float y = q.y + 0.89 * x * x;
	float pitch = 0.76 + 0.41 * seed.x + 0.059 * x;
	float tine = round(y / pitch);
	if (tine < -1.0 || tine > 1.0 + step(0.75, seed.z)) {
		return vec2(0.0);
	}
	float taper = 1.0 - smoothstep(0.17, 1.0, abs(x + tine * 0.097));
	float cut_depth = y - tine * pitch + crust * 0.17;
	return vec2(groove(cut_depth, 0.27, pixel), groove(cut_depth - 0.24, 0.132, pixel)) * taper;
}

void arena_sand(vec2 p, float depth, out vec3 color, out vec2 relief, out float ao, out float roughness) {
	// Reconstruct the old eight sectors on the shared, deformable survey.
	// Gate-relative coordinates keep the tracks anchored during excavation.
	vec2 radii = vec2(256.0, 192.0);
	float angle = round(atan(p.y / radii.y, p.x / radii.x + 1e-8) * (4.0 / PI)) * (PI * 0.25);
	vec2 gate = vec2(cos(angle), sin(angle)) * radii;
	vec2 inward = -normalize(gate);
	vec2 gate_uv = vec2(dot(p - gate, vec2(inward.y, -inward.x)), dot(p - gate, inward));
	vec2 seed_uv = vec2(sin(angle * 3.0), cos(angle));
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	float pixel = max(length(dx), length(dy));
	const mat2 turn = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6));
	float bleach = texture(macro_noise, p * 0.0038).r;
	float drift = texture(macro_noise, turn * p * 0.0197 + 0.29).r;
	float stain = texture(macro_noise, (p + 2.6 * (drift - 0.5)) * 0.0691).r;
	float crumble = texture(macro_noise, p * 0.46).r;

	// A finer aggregate from the Highroad scan. Cross the two courses to
	// bury recurring stones, leaving small chips exposed at hard patches.
	vec2 a = p * 1.15;
	vec2 b = turn * p * 1.91;
	float blend = smoothstep(0.27, 0.72, stain + 0.4 * (crumble - 0.5));
	vec3 scan = mix(texture(trail, a).rgb, texture(trail, b).rgb, blend);
	float grit_value = clamp(dot(scan, vec3(1.4, 3.1, 0.65)), 0.18, 2.1);
	float crust = crumble - 0.5 + 0.32 * (grit_value - 0.8);

	// Rakes pulled around the bowl leave grouped parallel furrows. The
	// outside teeth cut deeper and survive in places after the rest fade.
	float r = length(p * vec2(0.75, 1.0));
	float streak = texture(macro_noise, vec2(0.029 * (p.x + p.y), 0.22 * r)).r;
	float ridges = texture(macro_noise, vec2(0.17 * (p.x - p.y), 0.91 * r)).r;
	float radial_pixel = fwidth(r) * 0.58;
	float sweep = r + 0.51 * (drift - 0.5) + 0.15 * (stain - 0.5) + 0.05 * crust;
	float band = mod(sweep + 4.8 + 2.7 * sin(r * 0.099), 32.0) - 11.0;
	float teeth = groove(abs(band) - 1.38, 0.29, radial_pixel)
		+ groove(band, 0.24, radial_pixel);
	float worn = groove(abs(band - 7.0) - 0.85, 0.20, radial_pixel);
	float comb = groove(mod(sweep, 0.175) - 0.0875, 0.047, radial_pixel)
		* (1.0 - smoothstep(0.035, 0.13, radial_pixel));
	// Broad compressed swaths still read from the far seats after
	// the individual teeth fall below a pixel.
	float wheel = groove(abs(band + 3.6) - 0.96, 0.44, radial_pixel);
	float rake = teeth * 0.88 + worn * 0.57 + comb * 0.21 + wheel * 0.28;
	rake += 0.17 * groove(band, 5.5, radial_pixel);
	rake *= smoothstep(0.03, 0.55, bleach + 0.93 * (stain - 0.5) + 0.28 * crust)
		* smoothstep(14.0, 32.0, r);

	// Packed approaches fan out as combatants disperse from each gate.
	float lane = gate_uv.x - 1.8 * (drift - 0.5) - 0.74 * crust;
	float packed = (1.0 - smoothstep(2.0, 8.0 + 0.13 * gate_uv.y, abs(lane)))
		* (1.0 - smoothstep(9.0, 69.0, gate_uv.y));
	float tracks = 0.0;
	if (gate_uv.y < 138.0 && abs(gate_uv.x) < 31.0) {
		float path = gate_uv.y * (0.064 + 0.013 * seed_uv.x) + seed_uv.y * 2.1;
		float bow = sin(path) * min(gate_uv.y * 0.31, 11.0 + 3.0 * seed_uv.y);
		tracks = boot_trail(vec2(gate_uv.x - bow, gate_uv.y), 1.72 + 0.072 * seed_uv.y, 2.95, crust * 0.056, pixel);
		tracks += 0.68 * boot_trail(vec2(gate_uv.x + 2.4 + (0.12 + 0.054 * seed_uv.x) * gate_uv.y - 0.34 * bow, gate_uv.y),
			0.81, 1.0, crust * 0.049, pixel);
		tracks *= 1.0 - smoothstep(87.0, 134.0, gate_uv.y);
	}
	// Older broken prints from spars and bystanders. Densest at the gates.
	if (pixel < 0.19) {
		vec2 tile = p * 1.39;
		vec3 seed = variation(floor(tile));
		vec2 q = (fract(tile) - 0.5) / 1.39 + 0.32 * (seed.xy - 0.5);
		vec2 axis = normalize(seed.xy - 0.5);
		q = vec2(dot(q, axis), dot(q, vec2(-axis.y, axis.x)));
		tracks += boot(q, crust * 0.071) * smoothstep(0.69, 1.17, seed.z + 0.55 * packed)
			* (1.0 - smoothstep(0.03, 0.19, pixel)) * 0.55;
	}
	// The shock breaks the packed surface and erases old impressions.
	float churn = smoothstep(0.01, 0.21, depth * (1.0 + 0.8 * crust));
	vec2 cuts = scratches(p, crust, pixel * 0.40) * (1.0 - churn);
	tracks *= 1.0 - churn;
	rake *= 1.0 - churn;
	float hollow = min(1.0, cuts.x + tracks + rake * (1.0 - packed * 0.74));
	float hardpan = clamp(0.40 * packed + 0.84 * (1.0 - bleach) + 0.83 * (0.5 - drift)
		+ 0.71 * (0.5 - stain) + 0.82 * (0.5 - streak) - 0.31 * crust + 0.42 * smoothstep(186.0, 192.0, r), 0.0, 1.0);

	vec3 sand = mix(vec3(0.74, 0.405, 0.125), vec3(0.34, 0.145, 0.035), hardpan);
	sand *= (0.43 + 0.71 * grit_value + 0.42 * (crumble - 0.5) + 0.47 * (ridges - 0.5));
	sand *= 1.0 - 0.81 * hollow + 0.61 * cuts.y;

	// Recover the slope of the displaced sand in metres from screen-space
	// derivatives. This lets the lips of prints respond to changing light.
	float height = 0.031 * cuts.y - 0.079 * cuts.x - 0.024 * tracks - 0.023 * rake;
	vec2 grad = vec2(dFdx(height), dFdy(height));
	relief = vec2(0.0);
	ao = 1.0;
	roughness = 0.93;
	float area = dx.x * dy.y - dx.y * dy.x;
	if (pixel < 0.18 && abs(area) > 1e-10) {
		float detail = 1.0 - smoothstep(0.047, 0.18, pixel);
		vec2 n1 = textureGrad(rut, a, dx * 1.15, dy * 1.15).rg;
		vec2 n2 = textureGrad(rut, b, turn * dx * 1.91, turn * dy * 1.91).rg;
		vec2 arm = textureGrad(grit_arm, a, dx * 1.15, dy * 1.15).rg;
		vec2 slope = (grad.x * vec2(dy.y, -dy.x) - grad.y * vec2(dx.y, -dx.x)) / area;
		relief = mix((n1 - 0.5) * vec2(2., -2.), (n2 - 0.5) * vec2(2., -2.) * turn, blend);
		relief = (relief * (1.14 - 0.28 * hardpan) - clamp(slope, vec2(-0.83), vec2(0.83))) * detail;
		ao = mix(1.0, arm.r, (1.0 - blend) * detail);
		roughness = mix(roughness, 0.53 + arm.g * 0.46, detail);
	}
	vec3 exposed = vec3(0.23, 0.093, 0.028) * (0.31 + 0.81 * grit_value + 0.42 * crumble);
	color = mix(sand, exposed * (1.0 - 0.64 * smoothstep(0.10, 1.2, depth)), churn);
	relief *= 1.0 + churn * 0.34;
	ao *= 1.0 - 0.31 * hollow;
	roughness = mix(roughness - 0.12 * hardpan - 0.07 * hollow, 0.85 + 0.11 * crumble, churn);
}
