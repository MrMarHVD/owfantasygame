shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Phase and lifetime come from the emitter. All points of one billboard
// have the same camera depth, even when the socket rolls over.
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float age = 0.0;
uniform float heat = 1.0;
uniform float density = 1.0;
varying flat float opacity;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale,
		INV_VIEW_MATRIX[1] * scale, INV_VIEW_MATRIX[2] * scale, MODEL_MATRIX[3]);
	opacity = density * COLOR.a * smoothstep(.09, .32, -MODELVIEW_MATRIX[3].z);
	if (opacity < .003) {
		VERTEX.xy = vec2(0.0);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float phase = COLOR.r;
	float cooling = 1.0 - COLOR.a;
	float border = 1.0 - smoothstep(.76, 1.0, max(abs(p.x), abs(p.y)));
	vec2 flow = p * vec2(.37, .22) + vec2(phase, age * .64 + phase);
	float eddy = texture(turbulence, flow).r - .5;
	if (heat < .3) {
		// The large smoke cards use only the coarse rolling field. A thin
		// warm lower rim catches the blast light before cooling to ash.
		float ash = .78 - dot(p, p) + eddy - cooling * .38;
		float light = clamp(.44 + .3 * p.y + eddy, 0.0, 1.0);
		ALBEDO = mix(vec3(.035, .026, .024), vec3(.19, .17, .155), light)
				+ vec3(.53, .12, .025) * light * (1.0 - smoothstep(.0, .43, cooling));
		ALPHA = opacity * border * smoothstep(-.08, .52, ash) * .84;
	} else {
		// Tilt the fine, faster tongues through the slower billows. The tips
		// cool before the base, opening gaps through the rolling orange edge.
		flow += vec2(eddy * .28, -eddy * .16);
		float grain = texture(turbulence, flow * 2.85 - vec2(.18 * age, 0.)).r - .5;
		float curl = eddy + .48 * grain;
		vec2 flame = p;
		flame.x += (.28 - p.y * .24) * curl;
		flame.x *= 1.0 - .34 * p.y;
		flame.y = (p.y - .08) * (1.0 + .23 * p.y);
		float field = .66 - length(flame) + .78 * curl - .29 * cooling;
		float fuel = smoothstep(-.12, .16, field);
		float seam = 1.0 - smoothstep(.0, .12, abs(field - .18 + .28 * grain));
		float temp = (field + .32 + .12 * p.y) * heat - .28 * cooling;
		vec3 fire = mix(vec3(.65, .017, .001), vec3(4.6, .60, .022), smoothstep(.13, .68, temp));
		fire += vec3(3.9, 3.8, 1.1) * smoothstep(.56, 1.06, temp);
		fire += vec3(1.18, .4, .06) * seam;
		ALBEDO = mix(vec3(.09, .038, .018), fire, smoothstep(.01, .22, temp));
		ALPHA = opacity * border * fuel;
	}
}
