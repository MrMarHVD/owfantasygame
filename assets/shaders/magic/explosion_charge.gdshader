shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
instance uniform float age = 0.0;
instance uniform float charge = 0.0;
varying flat float fade;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size,
		INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	fade = smoothstep(.08, .29, -MODELVIEW_MATRIX[3].z);
}

float orbit(vec2 p, float phase, float warp) {
	vec2 q = mat2(vec2(cos(phase), sin(phase)), vec2(-sin(phase), cos(phase))) * p;
	q.y *= 1.85 + .45 * sin(phase * 2.3);
	float d = abs(length(q) - (.51 - .15 * charge + warp));
	float intensity = .04 + .96 * smoothstep(-.23, .35, q.x + 2.6 * warp);
	return intensity * (.015 / (.016 + 1.8 * d)) * (1. - smoothstep(.035, .16, d));
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float d = length(p);
	float twist = age * (1.75 + charge * 1.25);
	vec2 radial = p / max(d, .001);
	vec2 stream = radial * .48 + vec2(d * .23 + age * .64, .17 * age);
	float etch = texture(turbulence, stream).r - .5;
	float rays = texture(turbulence, 2.8 * stream).r - .5;
	float arc = orbit(p, twist + .3, .105 * etch) + orbit(p, -twist - .4, -.15 * etch);
	float edge = d + .13 * etch + .055 * rays;
	float star = smoothstep(.49, .8, rays + .74 * etch + .34) * exp(-4.5 * d);
	float light = exp(-8. * edge);
	vec3 halo = vec3(1.65, .5, .08) * (2.2 * light + star * 8.);
	vec3 bands = vec3(3.3, 1.54, .29) * arc;
	vec3 core = vec3(8., 6.8, 4.) * (1. - smoothstep(.08, .21, edge));
	ALBEDO = halo + bands + core;
	ALPHA = (.87 + .42 * charge) * fade * (1. - smoothstep(.65, 1., d));
}
