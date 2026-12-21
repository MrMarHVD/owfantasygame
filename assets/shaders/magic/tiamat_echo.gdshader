shader_type spatial;
render_mode blend_add, cull_disabled, depth_draw_never, shadows_disabled, unshaded;

uniform bool word;
uniform float phase;
uniform bool mark = false;

void vertex() {
	float span = length(MODEL_MATRIX[0].xyz);
	if (!mark) {
		span *= 4.2 - 2.7 * smoothstep(.0,.50,phase) + 26.0 * smoothstep(.49,1.,phase);
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * span,
		INV_VIEW_MATRIX[1] * span, INV_VIEW_MATRIX[2] * span, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float a = atan(p.y, p.x + .0001);
	float t = phase * 12.;
	float wave = .025 * sin(8. * a - t) + .016 * cos(15. * a + t * 2.);
	float d = abs(radius - .68 + wave);
	float arcs = pow(abs(cos(a * 2.5 + t * .36)), 3.);
	float strands = exp(-45. * d) + .36 * exp(-62. * abs(d - .112));
	float halo = exp(-7. * d) * (.25 + .45 * arcs);
	float intensity = strands * (.4 + arcs) + halo;
	float fade = smoothstep(.0, .2, phase) * (1. - smoothstep(.51, .98, phase));
	if (mark) {
		// A split pupil above those who cower, a broken halo for the Word.
		if (!word) {
			float lid = abs(abs(p.y) - .33 * (1. - pow(abs(p.x) / .71, 2.)));
			intensity = exp(-34. * lid) + exp(-30. * abs(p.x)) * (1. - smoothstep(.05, .29, abs(p.y)));
			intensity += .3 * exp(-7. * lid);
		}
		fade = .68 + .23 * sin(t);
	}
	vec3 colour = word ? vec3(1.65, .98, .28) : vec3(1.72, .13, .041);
	ALBEDO = colour * (1. + .5 * strands);
	ALPHA = clamp(fade * intensity, 0., 1.) * (1. - smoothstep(.84,.97,radius)) * smoothstep(.4,.84,-VERTEX.z);
}
