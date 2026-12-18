shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// A hot centre with rising, sheared edges. Each wisp has its own noise
// phase (red) and lifetime envelope (alpha), both supplied by the emitter.
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float age = 0.0;
uniform float heat = 1.0;
uniform float density = 1.0;

void vertex() {
	// Keep the socket scale, discard its rotation. The rolls of the flame
	// should always rise, even when the caster turns their hand over.
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale,
		INV_VIEW_MATRIX[1] * scale, INV_VIEW_MATRIX[2] * scale, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float phase = COLOR.r;
	float cooling = 1.0 - COLOR.a;
	vec2 flow = p * vec2(.37, .22) + vec2(phase, age * .64 + phase);
	float eddy = texture(turbulence, flow).r - .5;
	flow += vec2(eddy * .28, -eddy * .16);
	float grain = texture(turbulence, flow * 2.85 - vec2(.18 * age, 0.)).r - .5;
	float curl = eddy + .48 * grain;
	vec2 flame = p;
	flame.x += (.28 - p.y * .24) * curl;
	flame.x *= 1.0 - .34 * p.y;
	flame.y = (p.y - .08) * (1.0 + .23 * p.y);
	float field = .66 - length(flame) + .78 * curl;
	float border = 1.0 - smoothstep(.76, 1.0, max(abs(p.x), abs(p.y)));
	float fuel = smoothstep(-.12, .17, field - .29 * cooling);
	float temp = clamp((field + .36) * heat - .53 * cooling, 0.0, 1.0);
	vec3 soot = mix(vec3(.026, .019, .018), vec3(.16, .14, .13), .5 + curl);
	vec3 fire = mix(vec3(.84, .033, .002), vec3(4.4, .57, .025), smoothstep(.18, .64, temp));
	fire += vec3(4.0, 3.8, .91) * smoothstep(.52, 1.0, temp);
	ALBEDO = mix(soot, fire, smoothstep(.04, .23, temp));
	float near_fade = smoothstep(.09, .32, -VERTEX.z);
	ALPHA = density * border * near_fade * fuel * COLOR.a;
}
