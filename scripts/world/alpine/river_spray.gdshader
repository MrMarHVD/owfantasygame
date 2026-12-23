shader_type fog;

// Spray billows upwards and is carried downstream from the plunge pool.
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;

void fog() {
	vec3 p = UVW * 2.0 - 1.0;
	float falloff = 1.0 - smoothstep(0.02, 1.0, dot(p, p));
	vec2 drift = WORLD_POSITION.xy + WORLD_POSITION.z * vec2(0.28, 0.61);
	float vapour = textureLod(weather, drift * 0.061 - TIME * vec2(0.019, 0.072), 2.0).r;
	float swirl = textureLod(weather, drift * 0.125 - TIME * vec2(-0.026, 0.111), 3.0).r;
	DENSITY = falloff * (0.032 + 0.23 * smoothstep(0.31, 0.74, vapour * 0.68 + swirl * 0.32));
	ALBEDO = vec3(0.81, 0.93, 0.99);
	EMISSION = vec3(0.08, 0.13, 0.16);
}
