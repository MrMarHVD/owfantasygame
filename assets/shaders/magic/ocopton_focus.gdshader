shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// A jewel above the chosen creature. Retain world depth so cover hides it.
void vertex() {
	vec4 centre = MODELVIEW_MATRIX[3];
	float size = clamp(-centre.z * .040, .37, 1.3);
	centre.xyz += vec3(VERTEX.x, VERTEX.y + .09 * sin(TIME * 3.8), 0.) * size;
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float body = abs(p.x) + .72 * abs(p.y + .19);
	float arrow = max(abs(p.y + abs(p.x) * .8 - .74), abs(p.x) - .71);
	float edge = min(abs(body - .39), arrow);
	float ink = 1. - smoothstep(.035, .095, edge);
	float halo = exp(-5.5 * edge);
	ALBEDO = vec3(.017, .007, .056) + vec3(.30, .16, .92) * halo
			+ vec3(.5, 2., 2.75) * ink + vec3(2.) * (1. - smoothstep(.06, .13, body));
	ALPHA = max(halo, 1. - smoothstep(.08, .20, min(body - .4, arrow)));
}
