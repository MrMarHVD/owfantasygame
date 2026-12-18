shader_type sky;

// The sun is fixed so the irradiance map only has to be filtered once.
// A high veil across the zenith and a broken cumulus bank over the pass
// share the seamless six-octave noise used by the open world.
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;

void sky() {
	vec3 ray = EYEDIR;
	float up = max(ray.y, 0.0);
	vec3 sun = LIGHT0_DIRECTION;
	vec3 warm = LIGHT0_COLOR * LIGHT0_ENERGY;
	float alignment = clamp(dot(sun, ray), 0.0, 1.0);
	float aureole = pow(alignment, 7.0);
	float glare = pow(alignment, 95.0);
	vec3 horizon = vec3(0.69, 0.794, 0.965) + vec3(0.34, 0.14, 0.045) * aureole;
	vec3 air = mix(horizon, vec3(0.025, 0.125, 0.434), sqrt(up));
	if (ray.y < 0.0) {
		// Muted reflected light under the eaves and the lower canopy.
		air = mix(horizon, vec3(0.148, 0.139, 0.107), smoothstep(0.0, 0.18, -ray.y));
	} else {
		vec2 deck = 0.215 * ray.xz / (0.145 + up) + vec2(0.785, 0.23);
		float haze = smoothstep(0.025, 0.22, up);
		float base = texture(weather, deck).r;
		if (AT_CUBEMAP_PASS) {
			// Exclude the solar disk to avoid a second specular hot spot.
			air = mix(air, vec3(1.03, 1.015, 1.05), smoothstep(0.52, 0.70, base) * haze);
		} else {
			vec2 veil_uv = mat2(vec2(0.63, 2.3), vec2(-0.54, 3.0)) * deck;
			float veil = texture(weather, veil_uv).r;
			air += vec3(0.32, 0.30, 0.27) * smoothstep(0.48, 0.77, veil) * up;
			air += warm * (0.19 * aureole + 0.49 * glare);
			air += warm * 20.0 * smoothstep(0.999967, 0.999988, alignment);

			// Curl the edge of the low bank and shade its belly according
			// to the thickness of cloud along the sunward slope.
			vec2 curl = vec2(0.7, -0.3) * (base - 0.5);
			float billow = texture(weather, deck * 3.2 + curl).r;
			float wisps = texture(weather, deck * 8.0 + curl).r;
			float mass = base * 0.72 + billow * 0.22 + wisps * 0.06;
			float cover = smoothstep(0.515, 0.605, mass);
			float thickness = smoothstep(0.53, 0.72, mass);
			float along_sun = texture(weather, deck + sun.xz * 0.047).r;
			float light = smoothstep(-0.055, 0.18, base - along_sun);
			vec3 cloud = mix(vec3(0.63, 0.685, 0.78), vec3(0.28, 0.342, 0.485), thickness);
			cloud += warm * (0.15 + 0.65 * light + (1.0 - thickness) * (0.18 + 0.8 * aureole));
			air = mix(air, cloud, cover * haze);
		}
	}
	COLOR = air;
}
