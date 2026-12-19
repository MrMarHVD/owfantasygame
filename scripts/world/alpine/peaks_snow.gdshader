shader_type spatial;

// The range is outside the cascades. Red holds ridge shadow, green
// measures local concavity (0.5 on planar slopes).
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D fracture : filter_linear_mipmap, repeat_enable;
varying vec3 point;
varying vec3 face;

void vertex() {
	point = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 n = normalize(face);
	vec2 plane = point.xz + point.y * vec2(-0.49, 0.72);
	float region = texture(macro_noise, plane * 0.0016).r - 0.5;
	float patch = texture(macro_noise, plane * 0.0128).r - 0.5;
	float grain = texture(macro_noise, plane * 0.0378).r - 0.5;
	// Tilt the bedding planes into the same faults as the mesh.
	vec3 p = point;
	p.y += 0.315 * p.x - 0.15 * p.z + 8.0 * region + 2.2 * patch;
	p /= 108.0;
	vec3 w = n * n;
	w *= w;
	w /= dot(w, vec3(1.0));
	vec4 x = texture(fracture, p.zy);
	vec4 y = texture(fracture, p.xz);
	vec4 z = texture(fracture, p.xy);
	vec2 joint = x.ba * w.x + y.ba * w.y + z.ba * w.z;
	vec3 slope = vec3(0.0, x.gr - 0.5) * w.x
		+ vec3(y.r - 0.5, 0.0, y.g - 0.5) * w.y
		+ vec3(z.rg - 0.5, 0.0) * w.z;
	float hollow = COLOR.g - 0.5;
	float altitude = point.y + region * 47.0 + patch * 17.0;
	float shadow = smoothstep(0.12, 0.86, COLOR.r);
	// Snow lingers in shaded bowls. Sharp ridges shed it even at the summit.
	float frost = smoothstep(124.0, 234.0, altitude + 52.0 * hollow + 18.0 * shadow);
	float retention = n.y + 0.26 * hollow + patch * 0.23 + grain * 0.17 + 0.32 * slope.y;
	float snow = smoothstep(0.905, 0.97, retention + frost * 0.42)
			* smoothstep(0.02, 0.38, frost);
	vec3 stone = mix(vec3(0.072, 0.087, 0.120), vec3(0.245, 0.207, 0.197),
			smoothstep(0.22, 0.88, joint.y + region + patch * 0.45));
	float heath = (1.0 - smoothstep(78.0, 140.0, altitude)) * smoothstep(0.60, 0.89, retention);
	stone = mix(stone, vec3(0.062, 0.103, 0.056), heath);
	stone *= joint.x * (0.9 + patch * 0.6 + grain * 0.55);
	vec3 ice = mix(vec3(0.39, 0.55, 0.72), vec3(0.91, 0.94, 0.99),
			smoothstep(0.06, 0.9, frost + patch * 0.28));
	ALBEDO = mix(stone, ice, snow) * (1.0 - 0.63 * max(hollow, 0.0));
	ALBEDO *= mix(vec3(1.0), vec3(0.24, 0.37, 0.60), shadow);
	ROUGHNESS = 0.84;
	vec3 mapped = n + (slope - n * dot(n, slope)) * mix(1.1, 0.16, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(mapped, 0.0)).xyz);
}
