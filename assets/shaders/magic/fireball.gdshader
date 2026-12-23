shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Phase and lifetime come from the emitter. All points of one billboard
// have the same camera depth, even when the socket rolls over.
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float age = 0.0;
uniform float heat = 1.0;
uniform float density = 1.0;
uniform float fuel_left : hint_range(0., 1.) = 1.0;
varying flat float opacity;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	// Smoke expands as it rises. Dying flames contract towards their base.
	if (heat < .3) {
		VERTEX.xy *= mix(1.65, .77, COLOR.a);
	} else {
		VERTEX.y = (VERTEX.y + .33) * mix(.38, 1., fuel_left) - .33;
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale,
		INV_VIEW_MATRIX[1] * scale, INV_VIEW_MATRIX[2] * scale, MODEL_MATRIX[3]);
	opacity = density * (heat < .3 ? 1.0 : fuel_left) * COLOR.a * smoothstep(.09, .32, -MODELVIEW_MATRIX[3].z);
	if (opacity < .003) {
		VERTEX.xy = vec2(0.0);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float phase = COLOR.r;
	float cooling = 1.0 - COLOR.a;
	float border = 1.0 - smoothstep(.76, 1.0, max(abs(p.x), abs(p.y)));
	// Feather intersections with limbs, uneven ground and nearby walls.
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float clearance = -surface.z / max(surface.w, .000001) + VERTEX.z;
	border *= smoothstep(0., heat < .3 ? .26 : .064, clearance);
	vec2 flow = p * vec2(.37, .22) + vec2(phase, age * .64 + phase);
	float eddy = texture(turbulence, flow).r - .5;
	if (heat < .3) {
		// An expanding cap curls around a darker stem as the hot gases rise.
		// The amber lower edge loses its reflected light as the fire dies.
		vec2 plume = vec2(p.x * (1. + .27 * p.y) + .32 * eddy, p.y);
		float billow = texture(turbulence, flow * 2.1 + vec2(eddy * .6, -.27 * age)).r - .5;
		float ash = .72 - dot(plume, plume) + eddy + .52 * billow - cooling * .32;
		float light = clamp(.44 + .3 * p.y + eddy, 0.0, 1.0);
		ALBEDO = mix(vec3(.035, .026, .024), vec3(.19, .17, .155), light)
				+ vec3(.53, .12, .025) * light * fuel_left * (1.0 - smoothstep(.0, .43, cooling));
		ALPHA = opacity * border * smoothstep(-.08, .52, ash) * .84;
	} else {
		// Tilt the fine, faster tongues through the slower billows. The tips
		// cool before the base, opening gaps through the rolling orange edge.
		flow += vec2(eddy * .28, -eddy * .16);
		float grain = texture(turbulence, flow * 2.85 - vec2(.18 * age, 0.)).r - .5;
		float lace = texture(turbulence, flow * vec2(6.3, 3.4) + vec2(.16 * age, .32 * age)).r - .5;
		float curl = eddy + .48 * grain + .19 * lace;
		vec2 flame = p;
		float tip = .5 - .5 * p.y;
		flame.x += (.23 + .51 * tip) * curl + tip * tip * .17 * sin(age * 9. + 6.28 * phase + p.y * 3.);
		flame.x *= 1.0 - .34 * p.y;
		flame.y = (p.y - .08) * (1.0 + .23 * p.y);
		float field = .66 - length(flame) + .78 * curl - .29 * cooling;
		float fuel = smoothstep(-.12, .16, field);
		float seam = 1.0 - smoothstep(.0, .12, abs(field - .18 + .28 * grain));
		float temp = (field + .32 + .12 * p.y) * heat - .28 * cooling - .24 * (1. - fuel_left);
		vec3 fire = mix(vec3(.65, .017, .001), vec3(4.6, .60, .022), smoothstep(.13, .68, temp));
		fire += vec3(3.9, 3.8, 1.1) * smoothstep(.56, 1.06, temp);
		fire += vec3(1.18, .4, .06) * seam * fuel_left;
		fire += vec3(1.5, .41, .04) * smoothstep(.18, .43, lace + grain) * tip;
		ALBEDO = mix(vec3(.09, .038, .018), fire, smoothstep(.01, .22, temp));
		ALPHA = opacity * border * fuel;
	}
}
