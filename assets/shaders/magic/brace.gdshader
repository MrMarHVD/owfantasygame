shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// Each kite carries three edge distances and a facet tint. The ward
// flashes pale gold during the deflection window, then cools to amber.
uniform float age;
uniform float strength = 1.0;
uniform float flash;
uniform bool palm;
varying float local_height;
varying float phase;

void vertex() {
	phase = INSTANCE_CUSTOM.x;
	local_height = VERTEX.y;
	if (palm) {
		VERTEX.y += sin(3.4 * age + TAU * phase) * 0.13;
	} else {
		float start = phase * 0.055;
		float rise = smoothstep(start, start + 0.1, age);
		VERTEX.y -= (1.0 - rise) * 1.4;
	}
}

void fragment() {
	float edge = min(COLOR.r, min(COLOR.g, COLOR.b));
	float pixel = max(fwidth(edge), 0.003);
	float rim = 1.0 - smoothstep(0.014, 0.014 + pixel, edge);
	float stripe = abs(fract(local_height * 0.67 - age * 1.75 + phase * 0.5) - 0.5);
	float gleam = 1.0 - smoothstep(0.0, 0.065, stripe);
	float facet = 0.28 + 0.72 * COLOR.a;
	vec3 honey = vec3(1.0, 0.27, 0.025);
	vec3 gold = vec3(1.0, 0.68, 0.18);
	vec3 tint = mix(honey, gold, flash);
	float light = rim * 1.8 + facet * (0.09 + 0.41 * gleam + 0.18 * flash);
	if (palm) {
		light += 0.42 * facet;
	}
	// Avoid bright full-screen fragments if the eye clips a crystal.
	float visible = smoothstep(0.12, 0.32, length(VERTEX));
	ALBEDO = tint * light * (1.0 + 0.35 * flash);
	ALPHA = visible * strength;
}
