shader_type sky;

// Two cloud heights over the divide. A displaced lower deck casts a cool
// shadow on its own lee side, with warmer, finer billows along the rim.
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;

float density(vec2 p) {
	float ridge = texture(weather, p).r;
	vec2 offset = vec2(0.17, -0.23) * (ridge - 0.5);
	float billows = texture(weather, p * 2.34 + offset).r;
	float periphery = texture(weather, p * 6.3 + offset + vec2(billows * 0.11)).r;
	return ridge * 0.58 + billows * 0.30 + periphery * 0.12;
}

void sky() {
	vec3 ray = EYEDIR;
	vec3 sunlight = LIGHT0_DIRECTION;
	float sun = max(0.0, dot(ray, sunlight));
	float up = max(0.0, ray.y);
	vec3 horizon = vec3(0.69, 0.825, 1.1);
	vec3 zenith = vec3(0.017, 0.141, 0.46);
	vec3 air = mix(horizon, zenith, 1.0 - exp(-up * 4.85));
	air += vec3(1.2, 0.81, 0.48) * pow(sun, 8.0);
	if (ray.y < 0.0) {
		air = mix(horizon, vec3(0.13, 0.124, 0.097), smoothstep(0.0, 0.16, -ray.y));
	} else {
		vec2 deck = ray.xz * 0.586 / (up + 0.72) + vec2(0.34, 0.685);
		vec2 towards = sunlight.xz - ray.xz * sunlight.y / (up + 0.72);
		float vapour = density(deck);
		float veil = texture(weather, deck * vec2(0.52, 2.6) + 0.403).r;
		air += vec3(0.31, 0.29, 0.25) * smoothstep(0.5, 0.81, veil);
		float cover = smoothstep(0.505, 0.592, vapour) * smoothstep(0.05, 0.25, up);
		float light = smoothstep(-0.035, 0.135, vapour - density(deck + towards * 0.041));
		float thick = smoothstep(0.51, 0.71, vapour);
		vec3 cloud = mix(vec3(0.81, 0.867, 1.06), vec3(0.21, 0.262, 0.39), thick);
		cloud += vec3(1.56, 1.14, 0.78) * (light * 0.94 + 0.66 * (1.0 - thick));
		if (!AT_CUBEMAP_PASS) {
			air += LIGHT0_COLOR * LIGHT0_ENERGY * (0.43 * pow(sun, 85.0) + 21.0 * smoothstep(0.99997, 0.99999, sun));
		}
		air = mix(air, cloud, cover);
	}
	COLOR = air;
}
