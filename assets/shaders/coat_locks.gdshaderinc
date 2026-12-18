// Vertex UVs sample the coat at the root. UV2 spans a tapered bundle of hairs.
// Draw over the opaque body before wound overlays, without writing depth.
uniform sampler2D locks : filter_linear_mipmap, repeat_disable;

void fragment() {
#ifdef SHORT_COAT
	// A lock covers only a few pixels in the herd preview. Avoid losing
	// its tips to the transparent gutters of adjacent atlas columns.
	vec4 fiber = texture(locks, UV2, -.75);
	if (fiber.a < .035) { discard; }
	float fade = 1.0 - smoothstep(13., 17., length(VERTEX));
	float sheen = 1.0 - UV2.y;
	ALBEDO = pigment(UV, COLOR.rgb) * (.44 + .71 * fiber.r);
	ROUGHNESS = .73 - .22 * sheen;
	SPECULAR = .27;
	RIM = .32 + .24 * sheen;
	RIM_TINT = .91;
	ALPHA = smoothstep(.035, .47, fiber.a) * fade;
#else
	vec4 fiber = texture(locks, UV2);
	if (fiber.a < .12) { discard; }
	ALBEDO = pigment(UV, COLOR.rgb) * (.56 + .56 * fiber.r);
	ROUGHNESS = .78;
	SPECULAR = .22;
	RIM = .22;
	RIM_TINT = .88;
	float distance_fade = 1.0 - smoothstep(7., 13., length(VERTEX));
	ALPHA = smoothstep(.12, .72, fiber.a) * distance_fade;
#endif
}
