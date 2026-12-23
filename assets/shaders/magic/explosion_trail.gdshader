shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
instance uniform float age = 0.0;
instance uniform vec3 wake = vec3(0.);
varying float fade;

void vertex() {
	vec3 eye = MODELVIEW_MATRIX[3].xyz;
	vec3 tail = mat3(VIEW_MATRIX) * wake;
	vec3 across = cross(tail, eye);
	vec3 side = across / max(.001, length(across));
	vec3 point = eye - tail * UV.y + side * (.15 + .15 * UV.y) * (UV.x * 2. - 1.);
	fade = smoothstep(.3, .75, -point.z);
	POSITION = PROJECTION_MATRIX * vec4(point, 1.);
}

void fragment() {
	float t = UV.y;
	vec2 flow = vec2(UV.x * .21 + age * .4, t * 1.55 - age * 4.);
	float curl = texture(turbulence, flow).r - .5;
	float s = UV.x * 2. - 1. + t * curl * .82;
	float filament = exp(-10. * abs(s));
	float stream = exp(-13. * s * s) * (1. + curl);
	float braid = exp(-58. * abs(abs(s) - (.48 + .12 * curl) * abs(sin(11. * t - age * 12.))));
	ALBEDO = vec3(6., 4.4, 2.) * filament + vec3(1.8, .51, .048) * stream + vec3(2., 1.5, .4) * braid;
	ALPHA = fade * pow(1. - t, 1.6) * smoothstep(.0, .08, t);
}
