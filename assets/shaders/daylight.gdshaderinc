// Late morning. Both scenes share one seamless noise field. Only the open
// world uses TIME, allowing the town to keep its filtered reflection map.
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float sun_disk_degrees = 0.5;
uniform float cloud_threshold = 0.535;

void sky() {
	vec3 view = EYEDIR;
	float h = max(0.0, view.y);
	vec3 sun = LIGHT0_DIRECTION;
	vec3 light = LIGHT0_ENABLED ? LIGHT0_COLOR * LIGHT0_ENERGY : vec3(0.0);
	float alignment = clamp(dot(view, sun), 0.0, 1.0);
	float forward_scatter = pow(alignment, 8.0);
	float halo = pow(forward_scatter, 8.0);
	// Linear radiance. The pale band at grazing angles continues through
	// the fog on distant hills, then drops to muted bounce off the ground.
	vec3 horizon = vec3(0.599, 0.745, 0.969);
	vec3 sky_color = mix(horizon, vec3(0.017, 0.115, 0.525), sqrt(h));
	sky_color += light * (0.112 * forward_scatter + 0.28 * halo);
	if (view.y < 0.0) {
		sky_color = mix(horizon, vec3(0.118, 0.111, 0.088), smoothstep(0.0, 0.17, -view.y));
	} else {
		// Project the view onto a cloud deck. The bias rounds the distant
		// horizon and limits the texture footprint at very low elevations.
		vec2 uv = view.xz * (0.19 / (h + 0.16));
#ifdef DRIFTING_CLOUDS
		// Integer repeats over the engine's 3600 s clock rollover.
		uv += TIME * (vec2(6.0, 2.0) / 3600.0);
#endif
		float height = texture(cloud_noise, uv).r;
		float haze = smoothstep(0.01, 0.25, h);
		if (AT_CUBEMAP_PASS) {
			// One filtered octave for sky irradiance and glossy reflections.
			// Leave direct sunlight to the directional light.
			float mass = smoothstep(cloud_threshold, cloud_threshold + 0.19, height);
			sky_color = mix(sky_color, vec3(0.90, 0.95, 1.02), mass * haze);
		} else {
			// Erode the base shape with finer lobes. Sample towards the light
			// to approximate self-shadow in the bank and backlight its edges.
			float detail = texture(cloud_noise, uv * 3.0 + vec2(0.27, 0.71)).r;
			float shape = height * 0.78 + detail * 0.22;
			float thickness = smoothstep(cloud_threshold, cloud_threshold + 0.22, shape);
			float cover = smoothstep(cloud_threshold - 0.028, cloud_threshold + 0.09, shape);
			float blocker = texture(cloud_noise, uv + sun.xz * 0.045).r;
			float rim = smoothstep(-0.055, 0.19, height - blocker);
			float illumination = (1.0 - 0.68 * thickness) * 0.4 + rim * 0.6;
			vec3 cloud = vec3(0.355, 0.45, 0.63) + light * illumination;
			cloud += light * (0.56 * forward_scatter + halo) * (1.0 - thickness);
			sky_color = mix(sky_color, cloud, cover * haze);

			float radius = radians(sun_disk_degrees) * 0.5;
			float disk = smoothstep(cos(radius), cos(radius * 0.9), alignment);
			sky_color += light * (30.0 * disk) * (1.0 - cover * haze);
		}
	}
	COLOR = sky_color;
}
