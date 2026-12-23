shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color;
uniform float intensity;
varying flat float focus;
varying flat float energy;

void vertex() {
	float index = float(INSTANCE_ID);
	focus = index == 0. ? 1. : 0.;
	float seed = fract(index * .618);
	float phase = fract(index * .3757 + TIME * (.57 + .51 * seed));
	float angle = TAU * (seed + phase * .53);
	vec3 path = vec3(cos(angle), sin(angle), .61 * cos(3. * angle + index));
	vec3 center = (MODELVIEW_MATRIX * vec4(0.,0.,0.,1.)).xyz;
	center += path * .23 * (1. - phase) * (1. - focus);
	energy = intensity * mix(sin(phase * PI), 1., focus) * smoothstep(.09, .38, -center.z);
	center.xy += VERTEX.xy * mix(.015 + .03 * seed, .41, focus);
	POSITION = PROJECTION_MATRIX * vec4(center, 1.);
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float d = length(p);
	float a = atan(p.y, p.x + .00001);
	float core = exp(-d * d * mix(8., 56., focus));
	float halo = exp(-d * d * 6.);
	float ring = abs(d - .35 - .045 * sin(6. * a + TIME * 3.2));
	float rim = focus * (1. - smoothstep(.0, .009 + fwidth(d), ring));
	ALBEDO = tint.rgb * (2.4 * halo + 2. * rim) + 3.1 * core;
	ALPHA = energy * (1. - smoothstep(.7, 1., d));
}
