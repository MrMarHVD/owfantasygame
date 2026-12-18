// Integrating the slope across the leg/barrel transition avoids pinching
// the hairs at a hard change of direction. The hide UV is scaled to metres.
vec4 short_hair(vec2 hide, vec3 position, vec3 normal) {
	float offset = hide.y - .55;
	float blend = clamp(offset, 0., .34);
	float sweep = .14 * hide.y + 2. * blend * blend + 1.36 * max(offset - .34, 0.);
	vec2 strand = vec2(hide.y, hide.x - sweep);
	strand.y += .011*sin(hide.x*13. + hide.y*17.) + .003*sin(hide.x*39. + hide.y*23.);
	vec4 nap = coat_clumps(strand * vec2(23., 52.), .0026, position, normal);
	nap.w += .82 * nap_detail(strand, vec2(110., 430.));
	return nap;
}
