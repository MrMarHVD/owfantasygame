shader_type spatial;

// Palette IDs follow CityPaint. Give the heated fluid a streaked vortex
// that contracts and brightens at the mouth of the mixing bowl.
uniform vec2 bowl = vec2(-2.4, -2.57);
varying vec3 local;
varying flat float dye;

void vertex() {
	dye = round(255.0 * COLOR.a);
	local = VERTEX;
	if (dye == 15.0 && VERTEX.x > 0.0) {
		VERTEX.x += 0.0035 * sin(TIME * 16.0 + 42.0 * VERTEX.y + VERTEX.x * 28.0);
	}
}

void fragment() {
	float heat = 0.5 + sin(2.4 * TIME + 14.0 * local.x) * 0.28 + 0.22 * sin(5.6 * TIME + 25.0 * local.z);
	vec3 color = vec3(0.036, 0.025, 0.28);
	if (dye == 15.0) {
		color = vec3(2.8, 0.61, 0.12) * (1.2 + 0.5 * sin(TIME * 14.2 + local.x * 7.0));
	} else if (dye == 27.0) {
		vec2 p = local.xz - bowl;
		float r = length(p);
		float phase = atan(p.y, p.x + 0.00001) * 3.0 + TIME * 3.6 + r * 79.0;
		float swirl = smoothstep(0.46, 1.0, sin(phase + 1.3 * sin(r * 112.0 - TIME * 3.0)));
		color = vec3(0.21, 0.04, 0.66) + vec3(0.32, 0.26, 1.16) * swirl;
	} else if (dye == 28.0) {
		color = vec3(0.035, 0.22, 0.37);
	}
	ROUGHNESS = 0.13;
	ALBEDO = 0.35 * color;
	EMISSION = color * (1.0 + heat * 0.5);
}
