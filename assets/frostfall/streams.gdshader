shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/water_optics.gdshaderinc"
uniform sampler2D wind : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep : source_color = vec3(0.06, 0.23, 0.29);
uniform vec3 flour : source_color = vec3(0.28, 0.54, 0.56);
uniform vec3 whitewater : source_color = vec3(0.71, 0.82, 0.84);

varying vec2 position;
varying vec2 slope;
varying float crest;

void vertex() {
	position = VERTEX.xz;
	float lift = smoothstep(0.0, 0.53, UV2.y) * (0.026 + 0.08 * UV2.x);
	vec2 a = vec2(1.2, 4.5);
	vec2 b = vec2(-2.4, 5.9);
	vec2 phase = vec2(dot(position, a), dot(position, b)) - TIME * vec2(5.3, 6.7);
	crest = sin(phase.x) + 0.59 * cos(phase.y);
	slope = lift * (a * cos(phase.x) - 0.59 * b * sin(phase.y));
	VERTEX.y += lift * (crest + UV2.x * 0.94);
}

// Two overlapping flow cycles prevent texture stretching at forks.
vec4 advect(vec2 p, vec2 current, float cycle) {
	float phase = fract(cycle);
	float blend = abs(2.0 * phase - 1.0);
	vec2 first = p - current * (phase - 0.5);
	vec2 second = p - current * (fract(cycle + 0.5) - 0.5) + vec2(0.27, 0.62);
	return mix(texture(wind, first), texture(wind, second), blend);
}

void fragment() {
	vec3 bed = opaque_point(SCREEN_UV, INV_PROJECTION_MATRIX);
	float path = max(0.0, VERTEX.z - bed.z) / max(0.08, VIEW.z);
	vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float depth = path * max(0.09, abs(eye.y));
	float detail = 1.0 - smoothstep(18.0, 98.0, length(VERTEX));
	vec2 current = normalize(UV);
	vec4 eddy = texture(wind, position * vec2(0.077, 0.032) - TIME * vec2(0.002, 0.013));
	vec2 p = position + (eddy.rg - 0.5) * (0.14 + 0.24 * UV2.x);
	vec4 surge = advect(p * vec2(0.12, 0.054), current * vec2(0.29, 0.135), TIME * 0.56);
	vec4 chop = advect(p.yx * vec2(0.21, 0.26), current.yx * vec2(0.32, 0.39), TIME * 0.71);
	float wake = UV2.x;
	float riffles = smoothstep(0.53, 0.84, eddy.b + 0.21 * surge.b);
	float churn = max(wake, riffles * 0.48);
	vec4 film = advect(p * 0.58, current * 0.60, TIME);
	vec2 tilt = surge.rg + chop.gr * 0.70 + eddy.rg * 0.47 + film.rg * 0.33 - 1.25;
	tilt *= (0.76 + 0.88 * churn) * mix(0.44, 1.0, detail);
	vec3 up = normalize(vec3(tilt.x - slope.x, 1.0, 0.026 + tilt.y - slope.y));
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? up : -up);

	float lace = surge.a * 0.53 + chop.a * 0.32 + eddy.a * 0.15;
	float breakers = lace + (surge.b - 0.5) + 0.94 * (chop.b - 0.5) + crest * 0.18;
	float shore = 1.0 - smoothstep(0.005, 0.055 + 0.09 * eddy.b, depth);
	float foam = smoothstep(0.61, 1.22, breakers + 0.87 * churn + 0.30 * shore);
	foam *= clamp(0.14 + 0.96 * churn + 0.55 * shore, 0.0, 1.0);
	foam = clamp(foam + 0.08 * wake + 0.06 * shore, 0.0, 1.0);
	foam = foam_cells(foam, film, 1.0 - smoothstep(7.0, 32.0, length(VERTEX)));

	// Suspended rock flour softens the deep runs to blue-green. Shallow
	// gravel remains visible through refracted water at the margins.
	vec3 water = mix(deep, flour, clamp(0.25 + 0.50 * eddy.b + 0.21 * churn - 0.39 * depth, 0.0, 1.0));
	EMISSION = vec3(0.0);
	RADIANCE = vec4(0.0);
	if (FRONT_FACING) {
		vec3 vertical = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
		WaterLight optics = water_light(SCREEN_UV, VERTEX, NORMAL, vertical,
				PROJECTION_MATRIX, INV_PROJECTION_MATRIX, path, depth, vec3(1.62, 0.86, 0.76), foam);
		EMISSION = optics.through * (1.0 + 0.35 * smoothstep(0.58, 0.9, chop.a));
		// At grazing angles the surrounding dark moraine fills most of
		// the horizon, including banks outside the reflection trace.
		RADIANCE = vec4(mix(vec3(0.041, 0.074, 0.098), optics.reflection.rgb, optics.reflection.a),
				mix(0.72, 1.0, optics.reflection.a));
		water *= optics.scatter;
	}
	ALBEDO = mix(water, whitewater, foam);
	ROUGHNESS = mix(0.15 + 0.10 * churn + 0.13 * (1.0 - detail), 0.69, foam);
	SPECULAR = 0.32;
	ALPHA = smoothstep(0.0, 0.021, path);
}
