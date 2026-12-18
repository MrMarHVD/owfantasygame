// xyz points to the sun even while the key light is the moon.
// w attenuates specular skylight when the observer is underground.
uniform vec4 solar_cycle = vec4(0.507, 0.616, -0.604, 0.0);

// Sample a shell of 3D cells so the pattern is continuous around the
// horizon, at the poles, and across the seam of any panorama projection.
vec3 stars(vec3 ray) {
	vec3 pos = ray * 112.0;
	vec3 seed = fract(floor(pos) * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yxz + 33.33);
	vec3 shift = fract((seed.xxy + seed.yxx) * seed.zyx);
	vec3 local = fract(pos) - (0.22 + 0.56 * shift);
	float intensity = fract(dot(shift, vec3(43.11, 17.23, 91.64)));
	float magnitude = smoothstep(0.84, 1.0, intensity);
	float size = mix(0.106, 0.213, magnitude);
	float core = 1.0 - smoothstep(0.0, size * size, dot(local, local));
	vec3 tint = mix(vec3(0.52, 0.72, 1.0), vec3(1.0, 0.79, 0.61), shift.y);
	return tint * core * magnitude * (1.2 + 0.23 * sin(shift.x * 61.0 + TIME * 3.14159265));
}

vec3 moon_disk(vec3 ray, vec3 moon) {
	// Small irregularities in the lunar surface catch the light along
	// a curved terminator. Project the cloud noise in a moon-local frame.
	vec3 east = normalize(cross(vec3(0.0, 1.0, 0.0), moon));
	vec2 uv = vec2(dot(ray, east), dot(ray, cross(moon, east))) * 58.0;
	float r2 = dot(uv, uv);
	float lit = smoothstep(-0.08, 0.08, sqrt(max(0.0, 1.0 - r2)) - 0.45 * uv.x);
	float maria = textureLod(cloud_noise, uv * 0.185 + 0.68, 1.0).r;
	float dust = textureLod(cloud_noise, uv * 0.47, 1.0).r;
	float albedo = 0.45 + 0.72 * smoothstep(0.33, 0.65, maria) + 0.26 * dust;
	return vec3(1.52, 1.85, 2.55) * (0.035 + lit * albedo) * (1.0 - smoothstep(0.84, 1.0, r2));
}
