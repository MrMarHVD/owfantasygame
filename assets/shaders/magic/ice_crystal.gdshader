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
	// One continuous grain field crosses all facets. Use its contours as
	// fissures, with a dark lip beside the ice catching internal light.
	vec2 p = vec2(local_point.x + local_point.z * .81, local_point.y * 1.7);
	float grain_value = texture(grain, p * vec2(.65, .4) + phase).r;
	float crack = grain_value - .52;
	float blur = min(.16, fwidth(grain_value));
	float clear = 1.0 - smoothstep(.045, .16, blur);
	float veins = (1.0 - smoothstep(.0, .033 + blur, abs(crack))) * clear;
	float lip = (1.0 - smoothstep(.0, .065, abs(crack + .068))) * clear;
	float height = smoothstep(.05, .98, local_point.y + (grain_value - .5) * .38);
	float rim = clamp(1.0 - abs(dot(VIEW, NORMAL)), 0.0, 1.0);
	rim = rim * rim * rim;
	// Vary optical depth across even a single side of the hexagonal shaft.
	vec2 cross_section = local_point.xz - local_point.y * vec2(.37, .23);
	float thin = smoothstep(.31, .93, dot(cross_section, cross_section));
	vec3 core = mix(vec3(.012, .061, .18), vec3(.024, .18, .29), phase);
	vec3 ice = mix(core, vec3(.12, .52, .69), thin * .5 + height * .5);
	vec3 frost = mix(ice, vec3(.68, .91, 1.0), height * height);
	ALBEDO = frost * (1.0 - .36 * lip) + veins * .23;
	ROUGHNESS = .085 + .17 * veins + .21 * height * height;
	SPECULAR = .82;
	EMISSION = ice * (.28 + .74 * flash) + vec3(.41, .86, 1.0) * (.9 * rim + .36 * veins)
			+ frost * height * (.26 + .45 * flash);
}
