shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform sampler2D wind : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shallows : source_color = vec3(0.25, 0.72, 0.64);
uniform vec3 pool : source_color = vec3(0.032, 0.33, 0.39);
uniform vec3 bubbles : source_color = vec3(0.87, 0.96, 0.98);

varying vec3 surface;
varying float crest;

void vertex() {
	// Wind ripples cross the main current. Larger, almost stationary
	// breakers build on the upstream face of each submerged boulder.
	float churn = max(UV2.x, UV2.y);
	vec2 p = UV;
	float wave = sin(3.4 * p.y + 1.7 * p.x - TIME * 3.75);
	wave += 0.56 * cos(4.7 * p.y - 2.6 * p.x - TIME * 4.35);
	crest = wave * 0.5 + churn * 0.37;
	float centre = 1.0 - smoothstep(5.6, 7.0, abs(p.x));
	VERTEX.y += centre * (wave * (0.018 + churn * 0.076) + 0.08 * UV2.x);
	surface = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Measure the path through the water column and its vertical component
	// independently. Long grazing rays remain reflective even in shallows.
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float path = max(0.0, VERTEX.z - bed.z / max(0.000001, bed.w)) / max(0.08, VIEW.z);
	vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float depth = path * max(0.09, abs(eye.y));
	float detail = 1.0 - smoothstep(22.0, 135.0, length(VERTEX));

	// UV runs downstream. Swirl around the persistent wake mask (UV2.x)
	// and stretch the foam along the fast current in steep reaches (UV2.y).
	float wake = UV2.x;
	float chute = UV2.y;
	float churn = max(wake, chute);
	vec2 flow = vec2(UV.x, UV.y - 1.31 * TIME);
	vec4 eddy = texture(wind, flow * vec2(0.064, 0.028));
	flow.x += (eddy.b - 0.5) * (0.48 + churn * 0.35);
	vec4 ripples = texture(wind, flow.yx * vec2(0.091, 0.072));
	vec4 chop = texture(wind, (flow + TIME * vec2(0.08, 0.35)) * vec2(0.24, 0.17));
	vec2 tilt = (ripples.gr - 0.5) + 0.57 * (chop.rg - 0.5);
	tilt += 0.58 * (eddy.rg - 0.5);
	tilt *= (0.35 + churn * 0.63) * mix(0.38, 1.0, detail);
	vec3 up = normalize(mat3(INV_VIEW_MATRIX) * NORMAL + vec3(tilt.x, 0.0, tilt.y));
	NORMAL = mat3(VIEW_MATRIX) * up;

	// Thin, broken lines of white on the shoreline, and deeper plumes of
	// bubbles behind the rocks. A few lighter filaments escape into pools.
	float lace = ripples.a * 0.46 + chop.a * 0.24 + eddy.a * 0.30;
	float plume = (eddy.b - 0.5) * 1.6 + (ripples.b - 0.5) * 0.72;
	float shore = 1.0 - smoothstep(0.0, 0.19 + eddy.b * 0.16, depth);
	float jets = texture(wind, vec2(UV.x * 0.076, UV.y * 0.008)).b;
	float white = max(wake * 0.83, chute * (0.37 + 0.68 * jets)) + crest * 0.16 + plume + lace * 0.56;
	float foam = smoothstep(0.70, 1.28, white) * (0.19 + 0.81 * churn);
	foam += shore * detail * smoothstep(0.21, 0.87, lace + plume * 0.43) * 0.76;
	foam = clamp(foam + 0.22 * churn, 0.0, 1.0);

	vec2 bottom = surface.xz - eye.xz * min(path, 5.0);
	float light = texture(wind, bottom * 0.06 + tilt * 0.035).a;
	float caustic = smoothstep(0.55, 0.95, light) * (1.0 - smoothstep(0.45, 2.4, path));
	float transmission = exp(-path * 0.54);
	vec3 water = mix(pool, shallows, transmission * (0.86 + caustic * 0.46));
	water += shallows * (churn * 0.36 + max(0.0, crest) * 0.14);
	float fresnel = pow(1.0 - clamp(abs(dot(eye, up)), 0.0, 1.0), 5.0);
	ALBEDO = mix(water, bubbles, foam);
	ROUGHNESS = mix(0.155 + 0.1 * (1.0 - detail), 0.74, foam);
	SPECULAR = 0.34;
	ALPHA = mix(1.0 - transmission, 1.0, max(fresnel, foam)) * smoothstep(0.0, 0.024, path);
}
