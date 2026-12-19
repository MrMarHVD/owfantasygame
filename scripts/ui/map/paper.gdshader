shader_type canvas_item;
render_mode unshaded;

// Draw every atlas layer through the same lens, including partially loaded tiles.
uniform vec4 frame;
uniform bool round_lens;
varying vec2 place;

void vertex() {
	place = (VERTEX - frame.xy) / frame.zw;
}

void fragment() {
	vec3 dark = vec3(0.022, 0.046, 0.055);
	float shade;
	if (round_lens) {
		float r = length(place - 0.5) * 2.0;
		if (r > 1.0) {
			discard;
		}
		shade = smoothstep(0.66, 1.12, r) * 0.57;
	} else {
		float radius = length((place - vec2(0.51, 0.48)) / vec2(0.74, 0.85));
		float corner = length((place - vec2(0.04, 0.07)) / vec2(0.4, 0.37));
		float light = (1.0 - smoothstep(0.29, 0.9, radius) * 0.94) * smoothstep(0.0, 0.9, corner);
		light *= (0.35 + 0.65 * smoothstep(0.0, 0.2, place.y));
		light *= 1.0 - smoothstep(0.72, 0.94, place.y);
		shade = 1.0 - light;
	}
	float luma = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	vec3 ink = mix(vec3(luma), COLOR.rgb, 0.84) * 0.9;
	COLOR.rgb = mix(ink, dark, shade);
}
