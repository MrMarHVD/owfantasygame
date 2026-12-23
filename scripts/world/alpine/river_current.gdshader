shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform sampler2D wind : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://assets/shaders/water_optics.gdshaderinc"
uniform vec3 shallows : source_color = vec3(0.25, 0.72, 0.64);
uniform vec3 pool : source_color = vec3(0.024, 0.26, 0.32);
uniform vec3 bubbles : source_color = vec3(0.87, 0.96, 0.98);

varying vec3 surface;
varying float crest;
varying vec2 wave_slope;

void vertex() {
	// Wind ripples cross the main current. Larger, almost stationary
	// breakers build on the upstream face of each submerged boulder.
	float churn = max(UV2.x, UV2.y);
	vec2 p = UV;
	vec2 phase = vec2(3.4, 4.7) * p.y + vec2(1.7, -2.6) * p.x - TIME * vec2(3.75, 4.35);
	float wave = sin(phase.x) + 0.56 * cos(phase.y);
	crest = wave * 0.5 + churn * 0.37;
	float centre = 1.0 - smoothstep(5.6, 7.0, abs(p.x));
	float lift = centre * (0.022 + churn * 0.108);
	VERTEX.y += wave * lift + centre * 0.08 * UV2.x;
	wave_slope = lift * (vec2(1.7, 3.4) * cos(phase.x) - vec2(-2.6, 4.7) * 0.56 * sin(phase.y));
	surface = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Measure the path through the water column and its vertical component
	// independently. Long grazing rays remain reflective even in shallows.
	vec3 bed = opaque_point(SCREEN_UV, INV_PROJECTION_MATRIX);
	float path = max(0.0, VERTEX.z - bed.z) / max(0.08, VIEW.z);
	vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float depth = path * max(0.09, abs(eye.y));
	float detail = 1.0 - smoothstep(22.0, 135.0, length(VERTEX));

	// UV runs downstream. Swirl around the persistent wake mask (UV2.x)
	// and stretch the foam along the fast current in steep reaches (UV2.y).
	float wake = UV2.x;
	float chute = UV2.y;
	float churn = max(wake, chute);
	vec4 curls = texture(wind, UV * vec2(0.058, 0.092) - TIME * vec2(0.001, 0.014));
	float shear = curls.b - 0.5;
	vec2 flow = vec2(UV.x, UV.y - 1.31 * TIME);
	flow += (curls.rg - 0.5) * (0.08 + 0.43 * churn);
	vec4 eddy = texture(wind, flow * vec2(0.064, 0.028));
	flow.x += (eddy.b - 0.5) * (0.48 + churn * 0.35);
	vec4 ripples = texture(wind, flow.yx * vec2(0.091, 0.072));
	vec4 chop = texture(wind, (flow + TIME * vec2(0.08, 0.35)) * vec2(0.24, 0.17));
	vec2 tilt = (ripples.gr - 0.5) + 0.57 * (chop.rg - 0.5);
	tilt += 0.58 * (eddy.rg - 0.5);
	tilt *= (0.45 + churn * 0.84) * mix(0.38, 1.0, detail);
	// Carry the crest normal around bends in the river. The derivative of
	// the flow coordinates tapers over chutes as the current accelerates.
	vec3 dx = dFdx(surface);
	vec3 dy = dFdy(surface);
	vec3 base = mat3(INV_VIEW_MATRIX) * NORMAL;
	base = base.y < 0.0 ? -base : base;
	vec3 a = cross(dy, base);
	vec3 b = cross(base, dx);
	float area = dot(dx, a);
	vec2 slope = wave_slope * detail - tilt;
	vec3 gradient = a * dot(slope, dFdx(UV)) + b * dot(slope, dFdy(UV));
	gradient *= sign(area) / max(abs(area), 1e-9);
	vec3 up = normalize(base - gradient / max(1.0, length(gradient)));
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? up : -up);

	// Thin, broken lines of white on the shoreline, and deeper plumes of
	// bubbles behind the rocks. A few lighter filaments escape into pools.
	float lace = ripples.a * 0.46 + chop.a * 0.24 + eddy.a * 0.30;
	float plume = (eddy.b - 0.5) * 1.6 + (ripples.b - 0.5) * 0.72;
	float shore = 1.0 - smoothstep(0.0, 0.19 + eddy.b * 0.16, depth);
	// Keep ribbons of dark water between the plunging jets. Surface
	// breakup is strongest on impact with upturned shelves.
	float jets = texture(wind, vec2((UV.x + shear * 0.6) * 0.076, UV.y * 0.014)).b;
	float impact = smoothstep(0.69, 0.99, up.y) * chute;
	float froth = smoothstep(0.22, 0.86, lace + shear * 0.76);
	float white = max(wake * 0.79, chute * (0.042 + 0.97 * jets)) + impact * 0.21;
	white += crest * 0.15 + plume * 0.91 + lace * 0.56 + shear * 0.68;
	float foam = smoothstep(0.64, 1.21, white) * (0.18 + 0.82 * churn);
	float wash = 1.0 - smoothstep(0.07, 0.62, depth + shear * 0.41);
	foam += detail * (shore * 0.41 + wash * froth * 0.71);
	foam *= 0.78 + froth * 0.34;
	foam = clamp(foam + 0.085 * churn, 0.0, 1.0);
	// Smaller pockets shear downstream through the larger white ribbons.
	vec4 film = texture(wind, flow * vec2(0.68, 0.39));
	foam = foam_cells(foam, film, 1.0 - smoothstep(8.0, 31.0, length(VERTEX)));

	vec2 bottom = surface.xz - eye.xz * min(path, 5.0);
	float light = texture(wind, bottom * 0.06 + tilt * 0.035).a;
	float caustic = smoothstep(0.55, 0.95, light) * (1.0 - smoothstep(0.45, 2.4, path));
	vec3 water = mix(pool, shallows, exp(-depth * 0.74));
	water += shallows * (churn * 0.17 + max(0.0, crest) * 0.10);
	float coverage = smoothstep(0.0, 0.024, path);
	EMISSION = vec3(0.0);
	RADIANCE = vec4(0.0);
	if (FRONT_FACING) {
		vec3 vertical = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
		WaterLight optics = water_light(SCREEN_UV, VERTEX, NORMAL, vertical,
				PROJECTION_MATRIX, INV_PROJECTION_MATRIX, path, depth, vec3(0.79, 0.38, 0.42), foam);
		// The filaments concentrate sunlight on the submerged stones. The
		// rapidly aerated patches scatter the view of the bed under the chute.
		EMISSION = optics.through * (1.0 + caustic * 0.57) * (1.0 - churn * 0.37);
		RADIANCE = optics.reflection;
		water *= optics.scatter;
	} else {
		float window = smoothstep(0.63, 0.70, abs(dot(eye, up)));
		coverage *= mix(mix(1.0, 0.18, window), 1.0, foam);
	}
	ALBEDO = mix(water, bubbles, foam);
	ROUGHNESS = mix(0.125 + 0.14 * (1.0 - detail) + 0.091 * churn, 0.74, foam);
	SPECULAR = 0.35;
	ALPHA = coverage;
}
