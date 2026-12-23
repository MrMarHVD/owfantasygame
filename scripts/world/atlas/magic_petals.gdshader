shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// The instance sits at its resting place. Most petals lie on the trail,
// while a few tumble in a loose spiral before settling among them.
void vertex() {
	vec2 anchor = MODEL_MATRIX[3].xz;
	float phase = fract(dot(anchor, vec2(.617, .381)));
	if (phase < .29) {
		float t = fract(TIME / 9.0 + phase / .29);
		float glide = 1.0 - smoothstep(.02, .61, t);
		float turn = glide * (t * 32.0 + phase * 12.0);
		float s = sin(turn), c = cos(turn);
		mat2 spin = mat2(vec2(c, s), vec2(-s, c));
		VERTEX.yz = spin * VERTEX.yz;
		NORMAL.yz = spin * NORMAL.yz;
		VERTEX *= smoothstep(0., .07, t) * (1.0 - smoothstep(.94, 1., t));
		VERTEX += glide * vec3(.63 * sin(17.0 * t), 3.6 + phase, .54 * cos(24.0 * t));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	BACKLIGHT = COLOR.rgb * .4;
	ROUGHNESS = .56;
}
