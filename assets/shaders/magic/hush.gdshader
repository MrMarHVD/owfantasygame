shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Palm, silence seal, pressure wave, surface echo.
uniform int mode = 0;
uniform float age = 0.0;
uniform float reach = 0.0;
uniform float remaining = 1.0;
varying float progress;

void vertex() {
	progress = age;
	if (mode < 2) {
		// Keep the sound glyph facing the camera while the wrist rolls.
		float size = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size,
			INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	} else if (mode == 2) {
		// Five nested fronts rush into the contact point and collapse.
		float step_index = float(INSTANCE_ID);
		progress = clamp(age * 3.8 - step_index * 0.17, 0.0, 1.0);
		VERTEX.z += reach * (1.0 - progress);
		VERTEX.xy *= (0.14 + 0.25 * sin(PI * progress)) * (1.0 - step_index * 0.085);
	} else {
		progress = clamp(age * 1.85, 0.0, 1.0);
		VERTEX.xy *= 0.14 + 0.62 * (1.0 - pow(1.0 - progress, 3.0));
	}
}

float stroke(float dist, float width, float pixel) {
	return 1.0 - smoothstep(width, width + pixel, abs(dist));
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float r = length(p);
	float pixel = max(0.003, fwidth(r));
	float angle = atan(p.y, p.x + 0.00001);
	float gate = smoothstep(0.10, 0.33, -VERTEX.z);
	float ink;
	float aura;
	if (mode < 2) {
		// Flatten the waveform and close the seal on the recipient.
		float closed = mode == 1 ? smoothstep(0.03, 0.32, age) : 0.0;
		float phase = age * 5.8;
		float rim = 0.65 + 0.045 * sin(phase + 4.0 * angle) * (1.0 - closed);
		float spoke = round(p.x * 8.0);
		float height = 0.20 + 0.19 * sin(phase - spoke * 1.7) * cos(phase * 0.78 + spoke);
		height = mix(height, 0.025, closed);
		float bars = stroke(p.x - spoke * 0.125, 0.023, pixel);
		bars *= 1.0 - smoothstep(height, height + pixel, abs(p.y));
		bars *= 1.0 - step(4.0, abs(spoke));
		float slash = closed * stroke(p.x - p.y, 0.046, pixel) * (1.0 - step(0.65, r));
		float glint = smoothstep(0.25, 0.95, cos(angle * 3.0 - phase));
		ink = max(max(bars, slash), stroke(r - rim, 0.018, pixel));
		ink += glint * stroke(r - rim - 0.103, 0.014, pixel);
		aura = exp(-10.0 * abs(r - rim)) + 0.4 * (1.0 - smoothstep(0.1, 0.7, r));
		gate *= smoothstep(0.0, 0.25, remaining);
	} else {
		float ripple = 0.72 + 0.024 * sin(9.0 * angle + 16.0 * progress);
		float d = r - ripple;
		ink = stroke(d, 0.016, pixel) + 0.55 * stroke(d + 0.13, 0.009, pixel);
		ink *= 0.78 + 0.22 * cos(5.0 * angle - 13.0 * progress);
		aura = exp(-14.0 * abs(d));
		gate *= 1.0 - smoothstep(0.42, 1.0, progress);
		if (mode == 2) {
			gate *= smoothstep(0.0, 0.15, progress);
		}
	}
	ALBEDO = vec3(0.005, 0.07, 0.15) + vec3(0.01, 0.76, 1.24) * aura
		+ vec3(0.25, 2.55, 2.85) * ink;
	ALPHA = clamp(ink + 0.62 * aura, 0.0, 1.0) * gate * (1.0 - smoothstep(0.85, 1.0, r));
}
