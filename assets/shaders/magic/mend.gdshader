shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform float age;
uniform bool release;
uniform vec3 palm;

varying flat float mote;
varying flat float seed;
varying float fade;

void vertex() {
	vec4 data = INSTANCE_CUSTOM;
	mote = data.r;
	seed = data.b;
	vec3 point;
	vec2 offset = vec2(0.0);
	float scale = length(MODEL_MATRIX[0].xyz);

	if (mote < 0.5) {
		float u = UV.x;
		float across = UV.y * 2.0 - 1.0;
		float taper = sin(PI * u);
		// Opposing pairs of threads. Stagger their sweep so each one
		// reaches the torso just as its partner begins to dissolve.
		float direction = data.g < 0.5 ? 1.0 : -1.0;
		float angle = data.g * TAU + direction * (u * TAU + age * 2.45);
		float reach = 0.047 + 0.013 * sin(angle * 2.0 + age);
		float height = (u - 0.5) * 0.13 + 0.014 * sin(angle);
		float width = 0.014;
		float sweep = 1.0;
		fade = 0.85;
		if (release) {
			sweep = smoothstep(u * 0.28, u * 0.28 + 0.29, age);
			fade = sweep * (1.0 - smoothstep(0.55 + u * 0.29, 1.01 + u * 0.29, age));
			height = 0.87 + (u - 0.5) * 1.15 * direction + 0.26 * age;
			reach = 0.45 + 0.09 * sin(u * PI + age * 5.0) - 0.17 * u;
			width = 0.07;
		}
		vec3 radial = vec3(cos(angle), 0.0, sin(angle));
		vec3 edge = radial * 0.54 + vec3(0.0, 0.84, 0.0);
		point = radial * reach + vec3(0.0, height, 0.0) + edge * (width * taper * across);
		if (release) {
			point = mix(palm, point, sweep);
		}
	} else {
		float cycle = fract(age * 0.68 + data.g);
		float size = 0.013 + 0.014 * data.a;
		float radius = (1.0 - cycle) * 0.083;
		float height = (cycle - 0.5) * 0.16;
		fade = sin(PI * cycle);
		if (release) {
			cycle = clamp((age - data.g * 0.42) / 0.96, 0.0, 1.0);
			fade = sin(PI * cycle);
			radius = 0.29 + cycle * 0.42;
			height = 0.14 + data.a * 1.15 + cycle * 0.65;
			size *= 2.2;
		}
		// One soft, breathing seed remains visible between the threads.
		if (!release && data.g == 0.0) {
			height = 0.0;
			radius = 0.0;
			size = 0.079 + 0.01 * sin(age * 4.7);
			fade = 0.76;
		}
		float angle = TAU * seed + 1.8 * cycle;
		point = vec3(cos(angle) * radius, height, sin(angle) * radius);
		offset = VERTEX.xy * size * scale;
	}
	vec3 eye = (MODELVIEW_MATRIX * vec4(point, 1.0)).xyz;
	fade *= smoothstep(0.12, release ? 0.68 : 0.32, -eye.z);
	POSITION = PROJECTION_MATRIX * vec4(eye.xy + offset, eye.z, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float glow;
	float core;
	if (mote < 0.5) {
		float wave = sin(UV.x * 14.0 - age * 7.0 + seed * TAU);
		float thread = abs(p.y - wave * 0.28);
		core = 1.0 - smoothstep(0.0, 0.24, thread);
		glow = (1.0 - p.y * p.y) * (0.24 + 0.08 * wave);
	} else {
		float star = min(abs(p.x), abs(p.y));
		glow = 1.0 - smoothstep(0.0, 1.0, length(p));
		core = (1.0 - smoothstep(0.0, 0.2, star)) * glow;
	}
	ALBEDO = mix(vec3(2.4, 0.48, 0.28), vec3(4.1, 2.8, 1.2), core);
	ALPHA = fade * min(1.0, glow + core * 0.67);
}
