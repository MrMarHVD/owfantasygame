shader_type sky;

// Static, including the cloud shadows. Capturing the two hemispheres once
// keeps the warm bounce off the valley floor distinct from the open sky.
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction;
uniform vec3 sun_radiance;
uniform float sun_radius;

float cloud_mass(vec2 deck) {
	float bank = texture(weather, deck).r;
	vec2 curl = vec2(0.32, -0.23) * (bank - 0.5);
	float billow = texture(weather, deck * 2.62 + curl).r;
	float fringe = texture(weather, deck * 6.4 + curl + billow * 0.09).r;
	return bank * 0.72 + billow * 0.22 + fringe * 0.06;
}

void sky() {
	vec3 ray = EYEDIR;
	float up = max(ray.y, 0.0);
	vec3 sun = sun_direction;
	vec3 warm = sun_radiance;
	float alignment = clamp(dot(sun, ray), 0.0, 1.0);
	float aureole = pow(alignment, 7.0);
	float glare = pow(alignment, 95.0);
	vec3 horizon = vec3(0.63, 0.756, 0.9) + vec3(0.41, 0.21, 0.095) * aureole;
	vec3 air = mix(horizon, vec3(0.037, 0.149, 0.315), sqrt(up));
	if (ray.y < 0.0) {
		air = mix(horizon, vec3(0.144, 0.124, 0.095), smoothstep(0.0, 0.18, -ray.y));
	} else {
		// Stereographic projection preserves local aspect at every elevation.
		// Sample the same field toward the sun to shade the self-occluded
		// parts of the bank and leave an incandescent rim at its thinner edge.
		vec2 deck = 0.367 * ray.xz / (1.0 + up) + vec2(0.22, 0.34);
		float mass = cloud_mass(deck);
		float haze = smoothstep(0.016, 0.25, up);
		float cover = smoothstep(0.56, 0.647, mass);
		float thick = smoothstep(0.55, 0.745, mass);
		vec2 toward = (sun.xz - ray.xz * (sun.y + dot(ray, sun)) / (1.0 + up));
		// Resolve local folds separately from shadows cast by larger banks.
		float near_mass = cloud_mass(deck + toward * 0.014);
		float far_mass = texture(weather, deck + toward * 0.055).r;
		float light = smoothstep(-0.048, 0.095, mass - near_mass);
		light *= 1.0 - 0.68 * smoothstep(0.56, 0.76, far_mass);
		vec3 cloud = mix(vec3(0.48, 0.565, 0.71), vec3(0.19, 0.247, 0.34), thick);
		float rim = (1.0 - thick) * (0.15 + 0.7 * aureole + 1.3 * glare);
		cloud += warm * (0.082 + light * 0.365 + rim);
		air += warm * 0.135 * aureole;
		if (!AT_CUBEMAP_PASS) {
			// Exclude the disk from reflections. The sun already contributes
			// its own direct specular lobe on water and metal.
			float disk = 1.0 - smoothstep(sun_radius * 0.89, sun_radius * 1.11, length(ray - sun));
			air += warm * (0.45 * glare + 21.0 * disk);
		}
		air = mix(air, cloud, cover * haze);
	}
	COLOR = air;
}
