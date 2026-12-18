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

	// Two wind-driven spectra at different scales and bearings. Rotate
	// the second slope back into world XZ before adding it to the first.
	mat2 rotation = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	vec2 drift = water_xz - TIME * mix(0.26, 0.62, ocean) * vec2(0.8, 0.6);
	vec4 ripples = texture(wind, (rotation * drift) * 0.104);
	vec4 fine = texture(wind, water_xz * 0.257 - TIME * mix(0.042, 0.085, ocean) * vec2(0.96, -0.28));
	vec2 slope = transpose(rotation) * (ripples.rg - 0.5) + (fine.rg - 0.5) * 0.52;
	slope = slope * mix(0.22, 0.37, ocean) * mix(0.15, 1.0, detail) + large_slope;
	float bubbles = wake(slope, fine.a * 0.47 + ripples.b * 0.53);
	vec3 up = normalize(vec3(-slope.x, 1.0, -slope.y));
	float glancing = 1.0 - clamp(abs(dot(up, world_view)), 0.0, 1.0);
	float fresnel = glancing * glancing * glancing * glancing * glancing;
	NORMAL = mat3(VIEW_MATRIX) * (FRONT_FACING ? up : -up);

	// Thin lace collects along the instantaneous intersection. Incoming
	// breakers leave smaller separated fragments behind the leading edge.
	float froth = ripples.a * 0.23 + fine.b * 0.24 + fine.a * 0.29 + ripples.b * 0.24;
	float breaker = crest * 0.5 + 0.5;
	float width = mix(0.055, 0.23, ocean) * (0.55 + breaker + ripples.b * 0.45);
	float shoal = 1.0 - smoothstep(0.0, width, depth);
	float surf = smoothstep(0.68, 1.02, froth + 0.56 * shoal) * shoal;
	float caps = smoothstep(0.86, 1.15, crest + (froth - 0.34) * 0.45) * ocean;
	float foam = clamp(bubbles + detail * (surf * mix(0.36, 0.85, ocean) + caps), 0.0, 1.0);

	vec3 clear_water = mix(lake_shallows, sea_shallows, ocean);
	vec3 deep_water = mix(lake_depths, sea_depths, ocean);
	vec3 water = mix(clear_water, deep_water, 1.0 - exp(-0.44 * path));
	float opacity = 1.0 - exp(-path * mix(0.62, 0.43, ocean));
	if (!FRONT_FACING) {
		// The camera's underwater fog handles extinction below the surface.
		water = mix(clear_water, vec3(0.59, 0.77, 0.81), 0.5 + fresnel * 0.5);
		opacity = 0.27;
	}
	ALBEDO = mix(water, foam_color, foam);
	ROUGHNESS = mix(0.13 + 0.16 * (1.0 - detail), 0.73, foam);
	SPECULAR = 0.35;
	// PBR supplies reflected sky and sunlight. Preserve those reflections
	// even at grazing angles over transparent shallows.
	ALPHA = mix(opacity, 1.0, max(fresnel, foam)) * smoothstep(0.0, 0.028, path);
}
