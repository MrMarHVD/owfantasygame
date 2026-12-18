// One continuous world-space wave field across the adaptive surface rings.
// The depth buffer supplies water thickness, including along moving objects.
// Native alpha blending avoids copying the scene colour to a refraction buffer.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

instance uniform float ocean = 0.0;
uniform sampler2D wind : filter_linear_mipmap, repeat_enable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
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
	float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float path = max(0.0, VERTEX.z - bed.z / max(bed.w, 1e-6)) / max(0.08, VIEW.z);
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
	float caustic = 0.0;
	float roughness = mix(0.275, 0.155, detail * resolved);
	// Project light onto the bed rather than pinning it to the moving
	// surface. Large derivatives at a silhouette blur the pattern away.
	vec2 bottom = water_xz - world_view.xz * min(path, 12.0);
	vec2 bed_u = dFdx(bottom);
	vec2 bed_v = dFdy(bottom);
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

		// Only the near, sunlit shallows need an extra packed-map sample.
		if (FRONT_FACING && range < 32.0 && depth < 2.25 && path < 5.0) {
			float sunlit = smoothstep(0.01, 0.35, depth) * (1.0 - smoothstep(0.6, 2.25, depth));
			sunlit *= (1.0 - smoothstep(16.0, 32.0, range)) * (1.0 - smoothstep(2.0, 5.0, path));
			vec2 bend = large_slope * 0.056 + (swell.rg - 0.5) * 0.012;
			float web = textureGrad(wind, bottom * 0.046 + bend, bed_u * 0.046, bed_v * 0.046).a;
			caustic = smoothstep(0.42, 0.94, web) * sunlit * mix(0.22, 0.53, ocean);
		}
	}

	vec3 up = normalize(vec3(-slope.x, 1.0, -slope.y));
	float glancing = 1.0 - clamp(abs(dot(up, world_view)), 0.0, 1.0);
	float fresnel = glancing * glancing * glancing * glancing * glancing;
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? up : -up);

	vec3 clear_water = mix(lake_shallows, sea_shallows, ocean);
	vec3 deep_water = mix(lake_depths, sea_depths, ocean);
	float transmission = exp(-path * mix(0.62, 0.43, ocean));
	// Red disappears first. Mineral-rich lakes hold green, the sea holds
	// blue. Share the path extinction term with opacity.
	vec3 tint = mix(vec3(1.0, 0.0, 0.48), vec3(1.0, 0.24, 0.0), ocean);
	vec3 filtered = mix(vec3(transmission), vec3(transmission * transmission), tint);
	vec3 water = mix(deep_water, clear_water, filtered) * (1.0 + caustic);
	float opacity = 1.0 - transmission;
	if (FRONT_FACING) {
		// Thin wave crests transmit some of the sun on their shaded side.
		float lip = smoothstep(0.16, 0.9, crest) * (1.0 - foam);
		BACKLIGHT = clear_water * lip * mix(0.20, 0.66, ocean);
		water += clear_water * lip * glancing * 0.24;
	} else {
		// From below, the visible sky narrows to Snell's window. Outside
		// this cone, approximate the reflected water column with its tint.
		float window = smoothstep(0.61, 0.72, 1.0 - glancing);
		water = mix(deep_water, clear_water, 0.24 + window * 0.76);
		opacity = mix(0.96, 0.19, window);
	}
	ALBEDO = mix(water, foam_color, foam);
	ROUGHNESS = mix(roughness, 0.73, foam);
	SPECULAR = 0.35;
	// PBR supplies reflected sky and sunlight. Preserve those reflections
	// even at grazing angles over transparent shallows.
	ALPHA = mix(opacity, 1.0, max(fresnel, foam)) * smoothstep(0.0, 0.028, path);
}
