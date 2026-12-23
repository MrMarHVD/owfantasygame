// Both scenes share one seamless noise field. Only the open world uses
// TIME and a solar cycle, keeping the town's filtered reflection map static.
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float sun_disk_degrees = 0.5;
uniform float cloud_threshold = 0.535;

#ifdef DRIFTING_CLOUDS
#include "res://assets/shaders/night_sky.gdshaderinc"
#endif

void sky() {
	vec3 view = EYEDIR;
	float h = max(0.0, view.y);
	vec3 sun = LIGHT0_DIRECTION;
	vec3 light = LIGHT0_ENABLED ? LIGHT0_COLOR * LIGHT0_ENERGY : vec3(0.0);
	// Linear radiance. The pale band at grazing angles continues through
	// the fog on distant hills, then drops to muted bounce off the ground.
	vec3 horizon = vec3(0.599, 0.745, 0.969);
	vec3 zenith = vec3(0.017, 0.115, 0.525);
	vec3 ground = vec3(0.118, 0.111, 0.088);
	vec3 cloud_shade = vec3(0.355, 0.45, 0.63);
	vec3 cloud_reflection = vec3(0.90, 0.95, 1.02);
#ifdef DRIFTING_CLOUDS
	vec3 solar = solar_cycle.xyz;
	bool night = solar.y < -0.025;
	sun = night ? -solar : solar;
	float daylight = smoothstep(-0.075, 0.32, solar.y);
	float twilight = smoothstep(-0.16, -0.018, solar.y) * (1.0 - smoothstep(0.01, 0.28, solar.y));
	float warmth = pow(max(0.0, dot(view.xz, solar.xz)), 3.0);
	// Retain blue in the shadow of the earth opposite the setting sun.
	vec3 afterglow = mix(vec3(0.165, 0.082, 0.146), vec3(1.35, 0.30, 0.065), warmth) * twilight;
	horizon = mix(vec3(0.024, 0.042, 0.091), horizon, daylight) + afterglow;
	zenith = mix(vec3(0.002, 0.006, 0.026), zenith, daylight) + vec3(0.034, 0.016, 0.05) * twilight;
	ground *= mix(vec3(0.057, 0.087, 0.192), vec3(1.0), daylight);
	cloud_shade = mix(vec3(0.008, 0.015, 0.042), cloud_shade, daylight) + afterglow * 0.23;
	cloud_reflection = mix(vec3(0.036, 0.059, 0.12), cloud_reflection, daylight) + afterglow * 0.53;
	// Moonlight should softly silver cloud edges without blowing out the sky.
	light *= night ? 0.33 : 1.0;
#endif
	float alignment = clamp(dot(view, sun), 0.0, 1.0);
	float forward_scatter = pow(alignment, 8.0);
	float halo = pow(forward_scatter, 8.0);
	vec3 sky_color = mix(horizon, zenith, sqrt(h));
	sky_color += light * (0.112 * forward_scatter + 0.28 * halo);
	if (view.y < 0.0) {
		sky_color = mix(horizon, ground, smoothstep(0.0, 0.17, -view.y));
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
			sky_color = mix(sky_color, cloud_reflection, mass * haze);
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
			vec3 cloud = cloud_shade + light * illumination;
			cloud += light * (0.56 * forward_scatter + halo) * (1.0 - thickness);
			float radius = radians(sun_disk_degrees) * 0.5;
			float disk = smoothstep(cos(radius), cos(radius * 0.9), alignment);
#ifdef DRIFTING_CLOUDS
			if (night) {
				float darkness = smoothstep(0.03, 0.16, -solar.y);
				if (alignment > 0.9998) {
					sky_color += moon_disk(view, sun) * darkness;
				} else {
					sky_color += stars(view) * haze * darkness;
				}
			} else {
				// Keep the last amber rim visible as the direct shadows fade.
				vec3 disk_color = mix(vec3(2.15, 0.43, 0.08), light, smoothstep(0.0, 0.2, solar.y));
				sky_color += disk_color * (30.0 * disk);
			}
#else
			sky_color += light * (30.0 * disk);
#endif
			sky_color = mix(sky_color, cloud, cover * haze);
		}
	}
#ifdef DRIFTING_CLOUDS
	// Stone blocks the sky in the reflection capture. The exit remains
	// visible at normal luminance to someone looking out from inside.
	if (AT_CUBEMAP_PASS) {
		sky_color *= 1.0 - 0.98 * solar_cycle.w;
	}
#endif
	COLOR = sky_color;
}
