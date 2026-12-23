// One continuous world-space wave field across the adaptive surface rings.
// The depth buffer supplies water thickness, including along moving objects.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

instance uniform float ocean = 0.0;
uniform sampler2D wind : filter_linear_mipmap, repeat_enable;
#include "res://assets/shaders/water_optics.gdshaderinc"
uniform vec3 lake_shallows : source_color = vec3(0.27, 0.55, 0.44);
uniform vec3 lake_depths : source_color = vec3(0.07, 0.275, 0.26);
uniform vec3 sea_shallows : source_color = vec3(0.16, 0.59, 0.56);
uniform vec3 sea_depths : source_color = vec3(0.032, 0.215, 0.31);
uniform vec3 foam_color : source_color = vec3(0.87, 0.95, 0.93);
// Player XZ, immersion / movement intensity, still surface elevation.
uniform vec4 swimmer = vec4(0.0);
uniform vec2 swim_direction = vec2(0.0);

varying vec2 water_xz;
varying vec2 large_slope;
varying float crest;
varying float wake_strength;

void vertex() {
	water_xz = VERTEX.xz;
	float distance_to_eye = distance(VERTEX, INV_VIEW_MATRIX[3].xyz);
	wake_strength = swimmer.z * step(abs(VERTEX.y - swimmer.w), 0.1);
	large_slope = vec2(0.0);
	crest = 0.0;
	if (distance_to_eye < 120.0) {
		// Independent swells disperse at sqrt(g * k). Retire the short
		// wavelengths first, before the larger cells start aliasing them.
		vec3 k = vec3(0.39, 0.69, 1.13) * mix(1.35, 1.0, ocean);
		vec3 dx = vec3(0.8, 0.976, 0.32);
		vec3 dz = vec3(0.6, -0.218, 0.9474);
		vec3 amplitude = vec3(0.131, 0.072, 0.04) * mix(0.235, 1.0, ocean);
		amplitude *= 1.0 - smoothstep(vec3(46.0, 26.0, 12.0), vec3(120.0, 61.0, 31.0), vec3(distance_to_eye));
		vec3 phase = (water_xz.x * dx + water_xz.y * dz) * k - sqrt(9.81 * k) * TIME;
		float displacement = dot(amplitude, sin(phase));
		VERTEX.y += displacement;
		crest = displacement / mix(0.0571, 0.243, ocean);
		vec3 slope = amplitude * k * cos(phase);
		large_slope = vec2(dot(slope, dx), dot(slope, dz));
	}
}

// A ring travels away from the swimmer. Diverging bow waves and a narrow
// trail of churned bubbles follow the direction of travel.
float wake(inout vec2 slope, float turbulence) {
	vec2 offset = water_xz - swimmer.xy;
	float radius = length(offset);
	if (wake_strength <= 0.0 || radius > 4.0) {
		return 0.0;
	}
	float ring = (1.0 - smoothstep(0.2, 1.95, radius)) * wake_strength;
	slope += offset / max(radius, 0.04) * (0.17 * ring * cos(16.0 * radius - 17.0 * TIME));
	float trail = -dot(offset, swim_direction);
	vec2 side = vec2(-swim_direction.y, swim_direction.x);
	float lateral = dot(offset, side);
	float front = abs(lateral) - (0.24 + 0.34 * trail);
	float wash = smoothstep(0.0, 0.4, trail) * (1.0 - smoothstep(0.4, 3.6, trail)) * wake_strength;
	float ridge = 1.0 - smoothstep(0.05, 0.43, abs(front));
	slope += side * sign(lateral) * wash * ridge * 0.18 * cos(12.0 * front);
	float froth = ring * (1.0 - smoothstep(0.25, 0.7, radius)) + wash * (ridge + step(front, 0.0) * 0.25);
	return froth * smoothstep(0.23, 0.81, turbulence);
}

// A broken fringe at the waterline and a second, patchier band of
// backwash. Wind texture alpha is a network of cells, blue is wave height.
float whitewater(float depth, vec4 swell, vec4 chop) {
	float lace = swell.a * 0.58 + chop.a * 0.42;
	float lift = crest * 0.5 + 0.5;
	float width = mix(0.075, 0.28, ocean) * (0.36 + lift + swell.b * 0.6);
	float across = depth / width + (chop.b - 0.5) * 0.32;
	float edge = 1.0 - smoothstep(0.02, 0.51, across);
	float wash = smoothstep(0.22, 0.52, across) * (1.0 - smoothstep(0.52, 1.24, across));
	float holes = smoothstep(0.19, 0.74, lace + (swell.b - 0.5) * 0.5);
	float surf = edge * (0.38 + 0.62 * holes) + wash * holes * lift;
	float breaking = smoothstep(0.63, 0.99, crest + (swell.b - 0.5) * 0.36);
	return surf * mix(0.33, 0.92, ocean) + ocean * breaking * (0.15 + 0.85 * holes);
}

void fragment() {
	// Forward+ uses reversed Z. Reconstruct distance along the viewing ray
	// rather than using raw depth, which would change with the camera clip range.
	vec3 bed = opaque_point(SCREEN_UV, INV_PROJECTION_MATRIX);
	float path = max(0.0, VERTEX.z - bed.z) / max(0.08, VIEW.z);
	vec3 world_view = mat3(INV_VIEW_MATRIX) * VIEW;
	float depth = path * max(0.08, abs(world_view.y));
	float range = length(VERTEX);
	float detail = 1.0 - smoothstep(18.0, 130.0, range);

	// Explicit gradients let the horizon skip the ripple reads. Fade the
	// small ripples first on grazing pixels that span many centimetres.
	vec2 du = dFdx(water_xz);
	vec2 dv = dFdy(water_xz);
	float footprint = max(dot(du, du), dot(dv, dv));
	float resolved = 1.0 - smoothstep(0.0004, 0.027, footprint);
	vec2 slope = large_slope;
	float foam = 0.0;
	float roughness = mix(0.275, 0.155, detail * resolved);
	if (detail > 0.0) {
		mat2 rotation = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
		vec2 drift = water_xz - TIME * mix(0.26, 0.62, ocean) * vec2(0.8, 0.6);
		vec4 swell = textureGrad(wind, rotation * drift * 0.104,
				rotation * du * 0.104, rotation * dv * 0.104);
		vec2 fine_uv = water_xz * 0.257 - TIME * mix(0.042, 0.085, ocean) * vec2(0.96, -0.28);
		vec4 chop = textureGrad(wind, fine_uv, du * 0.257, dv * 0.257);
		// Capillary waves ride the windward faces. Sheltered troughs give
		// broader, uninterrupted reflections of the sky.
		float gust = clamp(0.46 + crest * 0.4 + (swell.b - 0.5) * 1.6, 0.0, 1.0);
		vec2 ripples = transpose(rotation) * (swell.rg - 0.5);
		ripples += (chop.rg - 0.5) * resolved * (0.24 + gust * 0.58);
		slope += ripples * mix(0.22, 0.37, ocean) * detail;
		roughness += (gust - 0.5) * detail * resolved * 0.075;
		float bubbles = wake(slope, chop.a * 0.47 + swell.b * 0.53);
		foam = clamp(bubbles + detail * whitewater(depth, swell, chop), 0.0, 1.0);

		// A finer opposing train breaks up highlights in the near field.
		float capillary = resolved * (1.0 - smoothstep(6.0, 21.0, range));
		if (capillary > 0.0) {
			vec2 ripple_uv = water_xz.yx * 0.81 + TIME * vec2(0.047, -0.094);
			vec4 fine = textureGrad(wind, ripple_uv, du.yx * 0.81, dv.yx * 0.81);
			slope += (fine.gr - 0.5) * capillary * (0.043 + 0.105 * gust);
			foam = foam_cells(foam, fine, capillary);
		}
	}

	vec3 up = normalize(vec3(-slope.x, 1.0, -slope.y));
	float glancing = 1.0 - clamp(abs(dot(up, world_view)), 0.0, 1.0);
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? up : -up);

	vec3 clear_water = mix(lake_shallows, sea_shallows, ocean);
	vec3 deep_water = mix(lake_depths, sea_depths, ocean);
	float coverage = smoothstep(0.0, 0.028, path);
	vec3 water;
	RADIANCE = vec4(0.0);
	EMISSION = vec3(0.0);
	if (FRONT_FACING) {
		vec3 extinction = mix(vec3(0.86, 0.46, 0.67), vec3(0.72, 0.31, 0.245), ocean);
		vec3 vertical = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
		WaterLight light = water_light(SCREEN_UV, VERTEX, NORMAL, vertical,
				PROJECTION_MATRIX, INV_PROJECTION_MATRIX, path, depth, extinction, foam);
		// Terrain applies the transmitted sun pattern at the actual bed.
		EMISSION = light.through;
		RADIANCE = light.reflection;
		water = mix(deep_water, clear_water, exp(-depth * 0.7)) * light.scatter;
		float lip = smoothstep(0.16, 0.9, crest) * (1.0 - foam);
		BACKLIGHT = clear_water * lip * mix(0.20, 0.66, ocean);
		water += clear_water * lip * glancing * 0.24;
	} else {
		// Looking up from below, only Snell's window transmits the sky.
		float window = smoothstep(0.63, 0.70, 1.0 - glancing);
		water = mix(deep_water, clear_water, 0.24 + window * 0.76);
		coverage *= mix(mix(1.0, 0.16, window), 1.0, foam);
	}
	ALBEDO = mix(water, foam_color, foam);
	ROUGHNESS = mix(roughness, 0.73, foam);
	SPECULAR = 0.35;
	ALPHA = coverage;
}
