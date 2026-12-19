shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
varying vec3 point;
varying vec3 axis;

void vertex() {
	point = VERTEX;
	axis = NORMAL;
}

vec3 mineral(vec3 p, vec3 w) {
	return texture(stone, p.xy).rgb * w.z + texture(stone, p.zy).rgb * w.x + texture(stone, p.xz).rgb * w.y;
}

void fragment() {
	int id = int(round(COLOR.a * 255.0));
	vec3 dye = pow(max(COLOR.rgb, vec3(0.001)), vec3(2.2));
	vec3 w = axis * axis;
	w /= max(dot(w, vec3(1.0)), 0.001);
	vec3 vein = mineral(point * 0.78, w);
	float grain = dot(vein, vec3(0.3, 0.6, 0.1));
	vec2 streak = point.xz + vec2(0.36, -0.50) * point.y;
	float lime = texture(noise_map, streak * 0.56).r;
	float pit = texture(noise_map, streak * 5.5).r;
	float stain = smoothstep(0.45, 0.73, lime * 0.72 + pit * 0.28);
	float height = grain * 0.003 + pit * 0.00035;
	float dust = smoothstep(0.4, 0.68, lime) * max(axis.y, 0.0) * 0.38;
	float wet = (1.0 - smoothstep(0.01, 0.32, point.y + (pit - 0.5) * 0.15));
	float rough = 0.78 + 0.2 * pit;
	if (id == 255) {
		// The skull mesh carries the original socket occlusion in its dye.
		dye *= (0.74 + pit * 0.28) * (1.0 - stain * 0.56);
		height *= 0.22;
	} else {
		// Silt collects along the foot of rough-hewn stone and old clay.
		float luma = dot(dye, vec3(0.33, 0.55, 0.12));
		dye = mix(dye, luma * vec3(1.0, 0.95, 0.89), 0.43);
		dye *= 0.36 + 2.11 * vein;
		dye *= mix(vec3(1.0), vec3(0.41, 0.34, 0.27), stain);
	}
	// Screen-space derivative of the same mineral vein avoids tangent seams.
	vec3 a = cross(dFdy(VERTEX), NORMAL);
	vec3 b = cross(NORMAL, dFdx(VERTEX));
	float area = dot(dFdx(VERTEX), a);
	vec3 gradient = sign(area) * (a * dFdx(height) + b * dFdy(height));
	NORMAL = normalize(max(abs(area), 1e-10) * NORMAL - gradient);
	ALBEDO = mix(dye, vec3(0.22, 0.18, 0.143), dust) * (1.0 - 0.46 * wet);
	ROUGHNESS = mix(rough, 0.97, dust) - 0.16 * wet;
}
