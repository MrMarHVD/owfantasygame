shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Instance data stores arrival time, tint, thaw variation, and travel in
// shaft lengths. Positive travel is incoming, zero is fractured ice at
// the contact, and negative marks the spray of short-lived chips.
uniform float age;
uniform float lifetime;
uniform float thaw_start;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying float phase;
varying float flash;
varying vec3 local_point;

void vertex() {
	phase = INSTANCE_CUSTOM.g;
	local_point = VERTEX;
	if (lifetime > 0.0) {
		float elapsed = age - INSTANCE_CUSTOM.r;
		float travel = INSTANCE_CUSTOM.a;
		float thaw = smoothstep(0.0, 1.4, age - thaw_start - INSTANCE_CUSTOM.b);
		float scale = 1.0 - thaw;
		float lift = 0.0;
		if (travel > 0.0) {
			// Accelerate into the surface, burying the pointed lower fifth.
			// No bob, drift or rotation once the tip has seated.
			float fall = clamp(1.0 + elapsed / .26, 0.0, 1.0);
			scale *= smoothstep(.0, .25, fall);
			lift = travel * (1.0 - fall * fall);
		} else if (travel < 0.0) {
			float flight = clamp(elapsed / (.19 + phase * .14), 0.0, 1.0);
			lift = (2.0 - flight) * flight * 8.0;
			scale = step(.0, elapsed) * (1.0 - smoothstep(.22, 1.0, flight));
		} else {
			scale *= smoothstep(.0, .075, elapsed);
		}
		VERTEX *= scale * step(.0, INSTANCE_CUSTOM.r);
		VERTEX.y += lift;
		flash = 2.3 * exp(-18.0 * abs(elapsed))
				+ .5 * exp(-8.0 * mod(age, .6)) * (1.0 - smoothstep(lifetime - .4, lifetime, age));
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
	if (lifetime > 0.0) {
		// Cool from the buried end after the final pulse. Keep glassy
		// edges visible at night while letting sunlight pick out the facets.
		float base = smoothstep(.0, .35, local_point.y);
		float cold = smoothstep(lifetime, lifetime + .68, age);
		ALBEDO *= mix(.46, .87, base) * (1.0 - .3 * cold);
		EMISSION *= mix(.41, .88, base) * (1.0 - .8 * cold);
	}
}
