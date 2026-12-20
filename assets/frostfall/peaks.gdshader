shader_type spatial;

// The range is outside the cascades. Red holds ridge shadow, green
// measures local concavity (0.5 on planar slopes).
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D fracture : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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
	// Resolve the metre-scale shale with the same rock scans as the moraine.
	float detail = 1.0 - smoothstep(38.0, 144.0, distance(point, CAMERA_POSITION_WORLD));
	vec3 q = point * 0.38;
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	if (detail > 0.0) {
		vec3 scan = textureGrad(rock_albedo, q.zy, dx.zy, dy.zy).rgb * w.x
				+ textureGrad(rock_albedo, q.xz, dx.xz, dy.xz).rgb * w.y
				+ textureGrad(rock_albedo, q.xy, dx.xy, dy.xy).rgb * w.z;
		joint.x *= mix(1.0, clamp(0.48 + dot(scan, vec3(1.6, 2.2, 0.8)), 0.5, 1.6), detail);
		vec2 a = textureGrad(rock_normal, q.zy, dx.zy, dy.zy).gr - 0.5;
		vec2 b = textureGrad(rock_normal, q.xz, dx.xz, dy.xz).rg - 0.5;
		vec2 c = textureGrad(rock_normal, q.xy, dx.xy, dy.xy).rg - 0.5;
		slope += 1.5 * detail * (vec3(0.0, -a.x, a.y) * w.x
				+ vec3(b.x, 0.0, -b.y) * w.y + vec3(c.x, -c.y, 0.0) * w.z);
	}
	float hollow = COLOR.g - 0.5;
	float altitude = point.y + region * 47.0 + patch * 17.0;
	float shadow = smoothstep(0.12, 0.86, COLOR.r);
	// Snow lingers in shaded bowls. Sharp ridges shed it even at the summit.
	float frost = smoothstep(14.0, 190.0, altitude + 52.0 * hollow + 18.0 * shadow);
	float retention = n.y + 0.26 * hollow + patch * 0.23 + grain * 0.17 + 0.32 * slope.y;
	float snow = smoothstep(0.735, 0.826, retention + frost * 0.224);
	vec3 stone = mix(vec3(0.043, 0.054, 0.076), vec3(0.189, 0.177, 0.176),
			smoothstep(0.22, 0.88, joint.y + region + patch * 0.45));
	stone *= joint.x * (0.9 + patch * 0.6 + grain * 0.55);
	vec3 ice = mix(vec3(0.58, 0.694, 0.808), vec3(0.91, 0.94, 0.99),
			smoothstep(0.06, 0.9, frost + patch * 0.28));
	ALBEDO = mix(stone, ice, snow) * (1.0 - 0.63 * max(hollow, 0.0));
	ALBEDO *= mix(vec3(1.0), vec3(0.34, 0.47, 0.68), shadow);
	ROUGHNESS = 0.84;
	vec3 mapped = n + (slope - n * dot(n, slope)) * mix(1.1, 0.16, snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(mapped, 0.0)).xyz);
}
