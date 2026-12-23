shader_type spatial;
// Local coordinates keep the film attached through every sword pose.
uniform float coverage;
varying vec3 steel;

void vertex() {
	steel = VERTEX;
	VERTEX += NORMAL * 0.00015;
}

void fragment() {
	float x = steel.x * 240.0 + sign(steel.z);
	float y = steel.y * 42.0;
	float run = sin(x + y * 0.25) + sin(3.21 * x + 0.39 * y) * 0.45;
	// Fade individual droplets when the blade is smaller than their spacing.
	float phase = 6.7 * x - y * 2.8;
	float fleck = sin(phase) * sin(1.7 * y + x) * (1.0 - smoothstep(1.0, 4.0, fwidth(phase)));
	float film = steel.y + coverage + run * 0.12 + fleck * 0.19;
	if (film < 1.0) {
		discard;
	}
	// A thin, broken edge dries faster than the glossy pool above it.
	float pool = smoothstep(1.01, 1.32, film + run * 0.04);
	float skin = smoothstep(1.0, 1.07, film);
	ALBEDO = mix(vec3(0.29, 0.011, 0.006), vec3(0.085, 0.001, 0.003), pool)
			* (0.66 + skin * 0.34 + 0.11 * fleck);
	ROUGHNESS = mix(0.48, 0.19, skin * 0.61 + pool * 0.39) + 0.04 * fleck;
}
