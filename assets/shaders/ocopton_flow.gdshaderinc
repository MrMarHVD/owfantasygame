instance uniform vec4 air; // body-local relative wind, phase
instance uniform vec2 pulse; // gesture strength, death

// Broad, travelling pools of darkness. Sample in rest space so the shadow
// on the cloth and the bases of all the smoke layers wax and wane together.
float nightfall(vec3 p) {
	float phase = dot(p, vec3(2.7, 4.6, -3.1)) - air.w * 2.36;
	float tide = sin(phase + .96 * sin(air.w * 1.54 + p.x * 3.9 + p.z));
	tide += .52 * cos(dot(p, vec3(4.2, -2.6, 5.4)) + air.w * 3.17);
	return smoothstep(-1.03, .65, tide + pulse.x * .24) * (1. - pulse.y);
}

// Swivel the whole mantle, then curl the ends independently. Motion
// increases outwards to leave the tendrils rooted beneath the silk.
vec3 warp_shadow(vec3 p, float ink) {
	float t = air.w;
	float life = 1. - pulse.y;
	float radius = length(p.xz);
	float reach = smoothstep(.16, 1.12, radius + .16 * abs(p.y - 1.23));
	float wave = t * 2.13 - radius * 4.63 + p.y * 2.78 - 1.7 * p.z;
	float tip = 3.76 * t - 6.5 * radius + 5. * p.z + 4. * p.y;
	float turn = (.48 * sin(t * 1.27 + p.y * 1.63) + .25 * cos(wave + p.x)) * reach * life;
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	vec3 curl = vec3(sin(wave + p.x), cos(wave - p.x * 2.), sin(wave * .78 + p.y * 1.4));
	curl += .34 * vec3(cos(tip), sin(tip + p.z), cos(tip - p.x));
	p.xz *= 1. + reach * ((ink - .61) * .26 + .17 * pulse.x);
	p += reach * (.17 + pulse.x * .044) * curl * life;
	p.xz = spin * p.xz + reach * air.xz * .025 * life;
	p.xz *= 1. - pulse.y * .67;
	p.y -= pulse.y * .57 * reach;
	return p;
}
