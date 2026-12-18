// Short winter coats have compact directional clumps under the finer guard
// hairs. Keep clumps visible at herd distance while filtering individual shafts.
float short_hair(vec2 hide) {
	float across = smoothstep(.5, .82, hide.y);
	vec2 flow = mix(vec2(-.84, .54), vec2(-.13, .99), across);
	vec2 strand = vec2(dot(hide,flow), dot(hide, vec2(-flow.y,flow.x)));
	strand.y += .011*sin(hide.x*13. + hide.y*17.) + .003*sin(hide.x*39. + hide.y*23.);
	vec2 detail = strand * vec2(94., 620.);
	float weight = 1. - smoothstep(.6, 2.4, length(fwidth(detail)));
	vec2 clumps = strand * vec2(18., 72.);
	float visible = 1. - smoothstep(.9, 3.5, length(fwidth(clumps)));
	return (spots(detail) - .5) * weight + (spots(clumps) - .5) * visible;
}
