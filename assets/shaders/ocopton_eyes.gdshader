shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

instance uniform float energy = 1.0;

void fragment() {
	// The eye rosettes occlude the glow at oblique angles. Leave the
	// centre of each pupil open to show its recessed, black aperture.
	vec2 p = vec2(abs(UV.x - .5) * .188 - .039, (UV.y - .5) * .108);
	float d = length(p);
	float iris = exp(-pow(abs(d - .0058) * 220., 2.0));
	float halo = exp(-2200. * d * d);
	float flare = exp(-85. * abs(p.x) - 580. * abs(p.y));
	ALBEDO = vec3(.035,.29,1.) * (2.7 * iris + 1.26 * halo + .8 * flare);
	ALPHA = energy * smoothstep(.0017, .004, d) * smoothstep(.22, .92, dot(NORMAL, VIEW));
}
