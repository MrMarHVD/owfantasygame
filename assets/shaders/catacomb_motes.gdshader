shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.6, 0.5, 1.0, 1.0);
uniform float phase = 0.0;
varying float intensity;
varying flat float nucleus;

void vertex() {
	// Two currents curl up into the lamp. Fade both ends before wrapping.
	float index = float(INSTANCE_ID);
	float seed = fract(index * 0.618034);
	float clock = TIME / 3600.0;
	float life = fract(seed + clock * (291.0 + floor(199.0 * seed)) + phase);
	float angle = 2.40 * index + phase + life * (mod(index, 2.0) * 2.0 - 1.0) * 3.8;
	float radius = 0.08 + (1.0 - life) * (1.4 + 1.2 * seed);
	vec3 center = vec3(cos(angle) * radius, 2.56 * (life - 1.0), sin(angle) * radius);
	float span = 0.026 + 0.047 * seed;
	intensity = sin(PI * life) * (0.74 + 0.26 * sin(phase + index + TIME * 1.93));
	nucleus = index == 0.0 ? 1.0 : 0.0;
	if (nucleus > 0.5) {
		center = vec3(0.0, -0.031 + 0.02 * sin(TIME * 2.3 + phase), 0.0);
		span = 1.27 + 0.09 * sin(TIME * 1.7 + phase);
		intensity = 1.0;
	}
	vec3 offset = mat3(VIEW_MATRIX * MODEL_MATRIX) * center;
	vec3 eye = MODELVIEW_MATRIX[3].xyz + offset;
	intensity *= 1.0 - smoothstep(22.0, 30.0, length(eye));
	POSITION = PROJECTION_MATRIX * vec4(eye + VERTEX * span, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = dot(q, q);
	float haze = max(0.0, 1.0 - d);
	float core = exp(-d * mix(13.0, 61.0, nucleus));
	ALBEDO = tint.rgb * (0.24 * haze * haze * haze + 3.2 * core) + 1.7 * core * core;
	ALPHA = intensity;
}
