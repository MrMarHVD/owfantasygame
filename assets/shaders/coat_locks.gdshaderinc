// The same root UV and coarse markings as the skin. UV2 spans the lock,
// with the root at y=1. Use the existing atlas for all fine strand detail.
uniform sampler2D locks : filter_linear_mipmap, repeat_disable;

#ifndef SHORT_COAT
uniform vec2 lock_fade = vec2(7., 13.);
#endif

void fragment() {
#ifdef SHORT_COAT
	vec4 fiber = texture(locks, UV2, -.75);
	float fade = 1. - smoothstep(13., 17., length(VERTEX));
	float coverage = smoothstep(.035, .47, fiber.a);
#else
	vec4 fiber = texture(locks, UV2);
	float fade = 1. - smoothstep(lock_fade.x, lock_fade.y, length(VERTEX));
	float coverage = smoothstep(.12, .72, fiber.a);
#endif
	if (coverage * fade <= 0.) { discard; }

	// Soften the straight edge where the triangle meets the hide. Shaft
	// colour already brightens towards the tips in the mesh vertex colours.
	float tip = 1. - UV2.y;
	float root = smoothstep(0., .14, tip);
	float light = fiber.r - .78;
	vec3 dye = pigment(UV, COLOR.rgb);
	ALBEDO = dye * (.93 + .08 * root + .62 * light);
#ifdef SHORT_COAT
	ROUGHNESS = .72 - .20 * tip - .10 * light;
	SPECULAR = .27;
	RIM = .21 + .31 * tip;
#else
	ROUGHNESS = .86 - .15 * tip - .08 * light;
	SPECULAR = .21;
	RIM = .19 + .21 * tip;
#endif
	RIM_TINT = .9;
	BACKLIGHT = ALBEDO * (.18 * tip);
	ALPHA = coverage * fade;
}
