// Lay short fibres diagonally on the barrel and down along the legs.
// Fade the smallest detail before it aliases into glints as the camera moves.
float short_hair(vec2 hide) {
	float across = smoothstep(.5, .82, hide.y);
	vec2 flow = mix(vec2(-.84, .54), vec2(-.13, .99), across);
	vec2 strand = vec2(dot(hide,flow), dot(hide, vec2(-flow.y,flow.x)));
	strand.y += .003*sin(hide.x*39. + hide.y*23.);
	vec2 detail = strand * vec2(94., 620.);
	float weight = 1. - smoothstep(.6, 2.4, length(fwidth(detail)));
	return (spots(detail) - .5) * weight;
}
