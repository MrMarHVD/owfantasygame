shader_type canvas_item;
render_mode unshaded;
uniform int severity;
uniform float age;
uniform float remaining;

void fragment() {
	float pulse = pow(.5 + .5 * sin(8.6 * age), 5.);
	float rim = smoothstep(.21, .71, length(UV - .5));
	float gate = smoothstep(.0, .24, age) * smoothstep(.0, .63, remaining);
	if (severity == 0) {
		COLOR = vec4(.29, .014, .008, rim * gate * (.29 + .23 * pulse));
	} else {
		float dark = severity >= 2 ? .91 : .0;
		vec3 shade = mix(vec3(.007, .005, .003), vec3(.75, .49, .18), exp(-4. * age));
		COLOR = vec4(shade, gate * min(1., dark + rim * (.28 + .14 * pulse)));
	}
}
