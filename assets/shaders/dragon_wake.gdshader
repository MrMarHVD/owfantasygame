shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Discrete parcels shed from the jet move independently of the jaw. Their
// shared noise field keeps evolving after the dragon stops breathing fire.
uniform vec3 tint = vec3(0.0);
uniform sampler3D eddies : repeat_enable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat float phase;
varying flat float life;
varying flat float distance_to_eye;

void vertex() {
	phase = COLOR.r;
	life = 1.0 - COLOR.a;
	float size = length(MODEL_MATRIX[0].xyz) * (.62 + smoothstep(.0, .85, life));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size,
			INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	distance_to_eye = -MODELVIEW_MATRIX[3].z;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 flow = vec3(p * .29 + vec2(phase, .21 * TIME), phase * 5.3 + .16 * TIME);
	float roll = textureLod(eddies, flow, 0.0).r - .5;
	float detail = textureLod(eddies, flow * 2.61 + vec3(.24 * roll, -.21 * roll, life), 0.0).r - .5;
	float radius = dot(p, p);
	float body = .63 - radius + roll + .42 * detail;
	float density = smoothstep(-.18, .42, body) * (1.0 - smoothstep(.55, 1.0, radius));
	float light = clamp(.48 + .27 * p.y + roll + .26 * detail, .0, 1.);
	float heat = (1.0 - smoothstep(.0, .39, life)) * light;
	ALBEDO = mix(vec3(.027, .020, .017), vec3(.22, .19, .17), 1.0 - light)
			+ vec3(2.5, .46, .032) * heat * heat;
	if (dot(tint, tint) > 0.0) {
		ALBEDO = tint * (.17 + .75 * light + .58 * heat);
	}
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 obstacle = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float separation = -obstacle.z / max(.000001, obstacle.w) - distance_to_eye;
	float soften = smoothstep(0., .53, separation) * smoothstep(.12, 1.1, distance_to_eye);
	ALPHA = density * soften * .42 * smoothstep(0., .12, life) * (1.0 - smoothstep(.21, 1.0, life));
}
