shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// A fourteen-pointed Oreum seal, two counter-rotating strands of fire
// and splinters that break free as the skeleton breaches the floor.
uniform float charge = 0.0;
uniform float rise = 0.0;
uniform vec2 slope;
varying flat float kind;
varying flat float power;
varying flat float violet;

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = fract(id * 0.618034);
	float phase = fract(0.2713 * id + 0.313);
	float swell = smoothstep(0.0, 0.6, charge);
	float fade = 1.0 - smoothstep(0.36, 1.0, rise);
	kind = min(1.0, id);
	power = swell * fade;
	violet = seed;
	vec3 point;
	if (INSTANCE_ID == 0) {
		vec2 ground = VERTEX.xy * (1.7 + 0.65 * swell + 0.55 * rise);
		point = (MODELVIEW_MATRIX * vec4(ground.x, dot(slope, ground), ground.y, 1.0)).xyz;
	} else {
		float angle;
		float radius;
		float height;
		vec2 size;
		if (INSTANCE_ID <= 80) {
			float side = mod(id, 2.0) * 2.0 - 1.0;
			float t = fract(floor((id - 1.0) * 0.5) / 40.0 + charge * 0.7 + 1.3 * rise);
			angle = side * (t * 7.4 - 2.8 * charge - 6.7 * rise) + PI * side * 0.5;
			radius = mix(0.85, 0.37, t) + 0.2 * rise + seed * 0.05;
			height = t * (0.2 + 0.68 * charge + 1.43 * smoothstep(0.0, 0.3, rise));
			size = vec2(0.21, 0.32 + 0.17 * phase);
			power *= sin(PI * t) * (0.45 + 0.55 * seed);
			violet = 0.5 + side * 0.39;
		} else {
			kind = 2.0;
			float t = clamp((rise - 0.16 * phase) * 1.43, 0.0, 1.0);
			angle = TAU * seed + t * 1.3;
			radius = 0.3 + (0.24 + phase * 0.64) * t;
			height = (1.35 + phase * 1.65) * (2.0 * t - t * t) - 0.55 * t * t;
			size = vec2(0.045, 0.19) * (1.0 - t * 0.56);
			power *= sin(PI * t);
		}
		vec2 xz = radius * vec2(cos(angle), sin(angle));
		height += dot(xz, slope) * (1.0 - smoothstep(0.0, 0.7, height));
		point = (MODELVIEW_MATRIX * vec4(xz.x, height, xz.y, 1.0)).xyz;
		point.xy += VERTEX.xy * size;
	}
	power *= smoothstep(0.1, 0.48, -point.z);
	POSITION = PROJECTION_MATRIX * vec4(point, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float color_mix = violet;
	float core;
	float glow;
	if (kind == 0.0) {
		float a = atan(p.y, p.x + 0.00001);
		float azimuth = a + 0.3 * charge + 0.56 * rise;
		float pixel = max(0.002, fwidth(r));
		float ring = min(abs(r - 0.64), abs(r - 0.84));
		float diamond = abs(abs(r - 0.74) + 0.16 * abs(sin(7.0 * azimuth)) - 0.10);
		float spoke = max(abs(sin(7.0 * azimuth)) * r, abs(r - 0.46) - 0.15);
		float corona = abs(r - 0.42 - 0.11 * cos(14.0 * azimuth));
		float line = min(min(ring, diamond), min(spoke, corona));
		float sweep = 0.5 + 0.5 * sin(3.0 * a - 7.0 * charge + 4.0 * rise);
		core = (1.0 - smoothstep(0.006, 0.012 + pixel, line)) * (0.35 + 0.65 * sweep);
		glow = 0.52 * exp(-23.0 * line) + 0.19 * exp(-1.8 * r * r);
		color_mix = sweep;
	} else {
		core = exp(-22.0 * r * r) * (kind == 2.0 ? 1.7 : 0.6);
		glow = exp(-4.2 * r * r);
	}
	vec3 tint = mix(vec3(0.022, 0.058, 0.57), vec3(0.56, 0.042, 1.0), color_mix);
	ALBEDO = tint * (glow * 2.3 + core * 1.9) + vec3(0.83, 0.61, 1.35) * core;
	ALPHA = power * (1.0 - smoothstep(0.86, 1.0, r));
}
