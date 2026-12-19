shader_type fog;

// Cold air lingers just above pooled water. The two scales slip past one
// another with the same breeze as the leaves. Both wrap at the hour.
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;

void fog() {
	vec3 centre = UVW * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.13, 1.0, dot(centre, centre));
	vec2 wind = vec2(3.0, 1.0) * (TIME / 3600.0);
	vec2 p = WORLD_POSITION.xz + vec2(0.46, 0.21) * WORLD_POSITION.y;
	float bank = textureLod(weather, p * 0.018 - wind * 4.0, 2.5).r;
	float eddy = textureLod(weather, p * 0.042 - wind * 11.0, 3.5).r;
	float mist = smoothstep(0.35, 0.68, mix(bank, eddy, 0.32));
	DENSITY = edge * mist * 0.024;
	ALBEDO = vec3(0.72, 0.85, 0.98);
}
