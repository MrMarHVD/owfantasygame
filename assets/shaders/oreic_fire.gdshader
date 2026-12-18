shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

instance uniform float phase = 0.0;

void vertex() {
	// Face the observer, keeping the foot of the fire over the coals.
	mat4 billboard = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
}

float value(vec2 id) {
	vec3 a = fract(vec3(id.xyx) * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float flame_noise(vec2 p) {
	vec2 tile = floor(p);
	vec2 u = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(value(tile), value(tile + vec2(1, 0)), u.x),
			mix(value(tile + vec2(0, 1)), value(tile + vec2(1)), u.x), u.y);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.74 - UV.y);
	float t = TIME + phase;
	vec2 stream = vec2(p.x * 9.0, p.y * 6.0 - t * 3.0);
	float draft = flame_noise(stream * 0.72) - 0.5;
	float billow = flame_noise(stream * 2.3 + vec2(0, t)) - 0.5;
	float h = max(0.0, p.y);
	float x = p.x + h * (0.39 * draft + 0.13 * sin(t * 5.4 - h * 8.0));
	float heat = (0.56 - h) * 0.245 - abs(x) + draft * 0.118 + billow * 0.08;
	float fire = smoothstep(-0.035, 0.05, heat) * smoothstep(-0.075, 0.008, p.y)
			* (1.0 - smoothstep(0.43, 0.66, h));
	float core = smoothstep(0.01, 0.12, heat - h * 0.1);
	vec3 tint = mix(vec3(2.3, 0.28, 0.025), vec3(3.7, 2.25, 0.74), core);
	// Occasional sparks peel away from the main flame.
	float sparks = 0.0;
	for (int i = 0; i < 4; ++i) {
		float rise = fract(t * (0.41 + 0.06 * float(i)) + float(i) * 0.22);
		float drift = sin(t * 3.9 + float(i) * 7.4) * 0.048 + cos(9.0 * float(i)) * 0.141;
		vec2 dist = (p - vec2(drift, rise * 0.68)) * vec2(1.0, 0.38);
		sparks += (1.0 - smoothstep(0.0, 0.008, length(dist))) * (1.0 - rise);
	}
	float halo = max(0.0, 1.0 - 2.15 * length(p - vec2(0.0, 0.21)));
	ALBEDO = tint * fire + vec3(1.72, 0.55, 0.08) * (sparks + 0.2 * halo * halo);
	ALPHA = 1.0;
}
