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
	float fleck = sin(6.7 * x - y * 2.8) * sin(1.7 * y + x);
	float film = steel.y + coverage + run * 0.12 + fleck * 0.19;
	if (film < 1.0) {
		discard;
	}
	ALBEDO = mix(vec3(0.35, 0.007, 0.005), vec3(0.11, 0.001, 0.003), smoothstep(1.0, 1.7, film));
	ROUGHNESS = 0.23;
}
