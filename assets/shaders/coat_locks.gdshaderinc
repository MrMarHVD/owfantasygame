// Vertex UVs sample the coat at the root. UV2 spans a tapered bundle of hairs.
// Draw over the opaque body before wound overlays, without writing depth.
uniform sampler2D locks : filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 fiber = texture(locks, UV2);
	if (fiber.a < .12) { discard; }
	ALBEDO = pigment(UV, COLOR.rgb) * (.56 + .56 * fiber.r);
	ROUGHNESS = .78;
	SPECULAR = .22;
	RIM = .22;
	RIM_TINT = .88;
	float distance_fade = 1.0 - smoothstep(7., 13., length(VERTEX));
	ALPHA = smoothstep(.12, .72, fiber.a) * distance_fade;
}
