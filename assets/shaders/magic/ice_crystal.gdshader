shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Instance data contains stagger, colour variation and local flash phase.
// The roots stay buried as the formation grows, then splinters recede.
uniform float age;
uniform float lifetime;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying float phase;
varying float flash;
varying vec3 local_point;

void vertex() {
	phase = INSTANCE_CUSTOM.g;
	local_point = VERTEX;
	if (lifetime > 0.0) {
		float start = INSTANCE_CUSTOM.r * 0.36;
		float thaw = lifetime + 0.1 + INSTANCE_CUSTOM.b * 0.75;
		float growth = smoothstep(start, start + 0.21, age) * (1.0 - smoothstep(thaw, thaw + 0.65, age));
		VERTEX *= growth;
		flash = exp(-8.0 * mod(age + 0.6 - start * 0.25, 0.6)) * (1.0 - smoothstep(lifetime - 0.4, lifetime, age));
	} else {
		flash = 0.5 + 0.5 * sin(age * 4.0 + phase);
	}
}

void fragment() {
	// Pale internal fractures set against the deeper core, with a bright
	// glancing face. The broken ridges use local coordinates across facets.
	vec2 p = vec2(local_point.x + local_point.z * 0.81, local_point.y * 1.7);
	float grain_value = texture(grain, p * vec2(0.65, 0.4) + phase).r;
	float veins = 1.0 - smoothstep(0.0, 0.045, abs(grain_value - 0.52));
	float height = smoothstep(0.05, 0.98, local_point.y + (grain_value - 0.5) * 0.38);
	float rim = pow(max(0.0, 1.0 - abs(dot(VIEW, NORMAL))), 3.0);
	vec3 core = mix(vec3(0.015, 0.085, 0.22), vec3(0.038, 0.23, 0.34), phase);
	vec3 frost = mix(core, vec3(0.49, 0.84, 0.96), height);
	ALBEDO = frost + veins * 0.14;
	ROUGHNESS = 0.1 + 0.15 * veins;
	SPECULAR = 0.82;
	EMISSION = frost * (0.28 + 0.7 * flash) + vec3(0.41, 0.86, 1.0) * (0.93 * rim + 0.33 * veins);
}
