uniform float age;
uniform float strength = 1.0;
varying flat float visibility;

void vertex() {
	vec3 eye = MODELVIEW_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	visibility = smoothstep(0.10, 0.30, -eye.z);
	if (marker) {
		// Preserve a readable angular size at range.
		size *= clamp(-eye.z * 0.077, 0.6, 2.0);
		eye.y += 0.035 * sin(3.0 * age);
	} else {
		size *= 0.96 + 0.04 * sin(4.0 * age);
		eye.y += 0.006 * sin(2.8 * age);
	}
	POSITION = PROJECTION_MATRIX * vec4(eye.xy + VERTEX.xy * size, eye.z, 1.0);
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.012);
	float phase = atan(p.y, p.x + 0.00001);
	float aperture = marker ? smoothstep(0.0, 0.27, age) : 1.0;
	float lid = abs(p.y) - max(0.0, 0.255 - 0.89 * p.x * p.x) * aperture;
	float eye = 1.0 - smoothstep(0.0, aa, max(abs(p.x) - 0.52, lid));
	float edge = smoothstep(-aa - 0.031, 0.0, lid) * eye;
	float iris = (1.0 - smoothstep(0.17, 0.18 + aa, r)) * eye;
	float pupil = 1.0 - smoothstep(0.055, 0.062 + aa, r);
	float spokes = 0.85 + 0.15 * cos(phase * 17.0 + r * 10.0 - age);
	float halo = exp(-r * r * 5.5);
	float arc = 1.0 - smoothstep(0.009, 0.015 + aa, abs(r - 0.57));
	arc *= smoothstep(-0.45, 0.18, sin(phase * 4.0 + age * 2.4));
	float diamonds = abs(r - 0.71) + 0.46 * abs(sin(phase * 2.0 - age * 0.84));
	float lights = 1.0 - smoothstep(0.06, 0.068 + aa, diamonds);
	float glint = 1.0 - smoothstep(0.018, 0.034 + aa, length(p - vec2(-0.055, -0.071)));
	vec3 colour = vec3(0.11, 0.055, 0.72) * halo + vec3(0.14, 0.09, 0.51) * eye;
	colour += vec3(0.47, 0.72, 2.5) * iris * spokes * (1.0 - pupil);
	colour += vec3(1.38, 1.13, 2.2) * (edge + lights + 0.55 * arc + glint * eye);
	ALBEDO = colour;
	ALPHA = clamp(eye + 0.72 * halo + arc + lights, 0.0, 1.0) * strength * visibility;
}
