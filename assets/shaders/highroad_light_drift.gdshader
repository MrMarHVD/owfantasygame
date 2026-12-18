shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley;

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
uniform bool pollen = false;
uniform float woodland = 0.0;
varying float opacity;
varying float hue;

void vertex() {
	// Wrap whole trajectories about the moving camera. All instances are
	// invisible at the seams. Walking through a cloud leaves it behind.
	float seed = INSTANCE_CUSTOM.w;
	float loop = TIME / 3600.0;
	float phase = TAU * (seed + loop * (338.0 + floor(321.0 * seed)));
	vec3 extent = pollen ? vec3(16.0, 9.0, 16.0) : vec3(30.0, 17.0, 30.0);
	vec3 laps = pollen ? vec3(38.0, -6.0, 14.0) : vec3(62.0, -173.0, 22.0);
	laps += floor((INSTANCE_CUSTOM.yxz - 0.5) * abs(laps) * 0.63);
	vec3 shift = vec3(sin(phase), sin(phase * 2.0), cos(phase)) *
			(pollen ? vec3(0.14, 0.12, 0.18) : vec3(0.55, 0.13, 0.36));
	vec3 pos = (INSTANCE_CUSTOM.xyz + loop * laps) * extent + shift;
	vec3 local = mod(pos - MODEL_MATRIX[3].xyz, extent) - extent * 0.5;
	float d = length(local);
	float edge = length(local / extent);
	opacity = woodland * smoothstep(0.65, 1.65, d) * (1.0 - smoothstep(0.32, 0.49, edge));
	hue = seed;
	if (pollen) {
		float size = mix(0.010, 0.030, seed);
		opacity *= 0.43 + 0.36 * sin(phase * 2.0);
		VERTEX = local + mat3(INV_VIEW_MATRIX) * VERTEX * size;
	} else {
		float tilt = 0.8 * sin(phase * 3.0) + phase;
		vec3 axis = vec3(cos(phase), 0.0, sin(phase));
		vec3 blade = vec3(-axis.z * cos(tilt), sin(tilt), axis.x * cos(tilt));
		vec2 size = seed > 0.48 ? vec2(0.108, 0.189) : vec2(0.108, 0.125);
		size *= 0.7 + 0.55 * INSTANCE_CUSTOM.y;
		VERTEX = local + axis * VERTEX.x * size.x + blade * VERTEX.y * size.y;
		NORMAL = cross(axis, blade);
		vec2 frame = seed > 0.48 ? vec2(256.0, 512.0) : vec2(768.0, 256.0);
		UV = vec2(258.0 + UV.x * 252.0, frame.x + UV.y * frame.y) / 1024.0;
	}
}

void fragment() {
	if (pollen) {
		float core = 1.0 - smoothstep(0.04, 0.51, length(UV - 0.5));
		ALBEDO = vec3(0.93, 0.72, 0.37);
		EMISSION = vec3(1.1, 0.75, 0.41) * core;
		ALPHA = opacity * core;
	} else {
		vec4 leaf = texture(leaves, UV);
		ALBEDO = leaf.rgb * mix(vec3(1.12, 1.23, 0.83), vec3(1.44, 0.85, 0.55), hue);
		ALPHA = leaf.a * opacity;
		BACKLIGHT = ALBEDO * vec3(0.83, 0.74, 0.5);
		if (!FRONT_FACING) NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.83;
	SPECULAR = 0.14;
}
