shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec2 size;
uniform float charge;

void fragment() {
	// The same metric radius and line segment as the physical sweep.
	vec2 across = vec2(UV.x, UV.y-clamp(UV.y, 0., size.y));
	float d = length(across) / size.x;
	float edge = max(.015, fwidth(d));
	float wave = sin(18.0 * UV.y + 42.0 * UV.x - 19.0 * charge);
	float rim = 1. - smoothstep(.02, .02 + edge, abs(d - .91));
	float stroke = exp(-32. * abs(d - .88 * (1. - charge)));
	float hair = exp(-60. * abs(d - .73 + .045 * wave));
	float spark = .5 + .5 * cos(UV.y * 14.0 + 18.0 * charge);
	float glint = rim * (.5 + spark) + stroke + .55 * hair;
	ALBEDO = vec3(.014, .002, .035) + vec3(.81, .19, 1.66) * glint * (.62 + charge);
	ALPHA = clamp(.32 + glint, 0., .92) * smoothstep(.0, .19, charge) * (1. - smoothstep(.94, 1., d));
}
