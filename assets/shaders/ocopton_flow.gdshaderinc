instance uniform vec4 air; // body-local relative wind, phase
instance uniform vec4 inertia; // mid and tip lag in radians, signed turn rate, neck yaw
instance uniform vec2 pulse; // gesture strength, death

// Broad, travelling pools of darkness. Sample in rest space so the shadow
// on the cloth and the bases of all the smoke layers wax and wane together.
float nightfall(vec3 p) {
	float phase = dot(p, vec3(2.7, 4.6, -3.1)) - air.w * 2.36;
	float tide = sin(phase + .96 * sin(air.w * 1.54 + p.x * 3.9 + p.z));
	tide += .52 * cos(dot(p, vec3(4.2, -2.6, 5.4)) + air.w * 3.17);
	return smoothstep(-1.03, .65, tide + pulse.x * .24) * (1. - pulse.y);
}

// Bend the core and both smoke layers in the same rest-space field.
// Positive Godot yaw carries +Z toward +X.
mat2 shadow_yaw(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, -s), vec2(s, c));
}

vec3 warp_shadow(vec3 p, float ink, out mat2 spin) {
	float t = air.w;
	float life = 1. - pulse.y;
	float radius = length(p.xz);
	float reach = smoothstep(.23, 1.12, radius + .16 * abs(p.y - 1.23));
	// The base follows the shoulder. The outer hooks keep their heading
	// longer, fanning out briefly as the caster changes direction.
	float lag = mix(inertia.x, inertia.y, reach);
	float flare = inertia.z * inertia.z * reach;
	float tide = sin(t * 1.37 + 1.63 * p.y - radius * 1.54 + .76 * p.x);
	float wave = t * 2.09 - radius * 4.63 + p.y * 2.78 - 1.7 * p.z + .64 * tide;
	float tip = 3.76 * t - 6.5 * radius + 5. * p.z + 4. * p.y;
	float sweep = .46 * tide + .27 * cos(wave + p.x);
	spin = shadow_yaw((lag - sweep * (1. - .48 * flare)) * reach * life);
	vec3 curl = vec3(sin(wave + p.x), cos(wave - p.x * 2.), sin(wave * .78 + p.y * 1.4));
	curl += .30 * vec3(cos(tip), sin(tip + p.z), cos(tip - p.x));
	p.xz *= 1. + reach * ((ink - .61) * .19 + .17 * pulse.x + .12 * flare);
	curl.y *= smoothstep(.04, .46, p.y);
	p += reach * (.19 + pulse.x * .044) * curl * life;
	p.y += .095 * flare * life;
	p.xz = spin * p.xz + reach * air.xz * .025 * life;
	p.xz *= 1. - pulse.y * .67;
	p.y -= pulse.y * .57 * reach;
	return p;
}
