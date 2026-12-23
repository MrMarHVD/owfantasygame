shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

varying flat float flare;
varying float power;

void vertex() {
	// Signed radius distinguishes a camera-facing glow from a wire.
	flare = step(UV2.x, 0.0);
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 point = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	power = UV2.y * smoothstep(0.085, 0.25, -point.z);
	if (flare > 0.5) {
		point.xy -= UV * (UV2.x * scale);
	} else {
		vec3 tangent = mat3(MODELVIEW_MATRIX) * NORMAL;
		vec3 side = cross(point, tangent);
		side *= inversesqrt(max(1e-12, dot(side, side)));
		// Keep subpixel veins readable at range without turning the
		// whole network into equally bright white threads.
		float pixel = -2.0 * point.z / (PROJECTION_MATRIX[1].y * VIEWPORT_SIZE.y);
		float radius = UV2.x * 8.0 * scale;
		float expanded = max(radius, pixel * 4.5);
		power *= sqrt(radius / max(expanded, 0.00001));
		point += side * (UV.x * expanded);
	}
	VERTEX = point;
}

void fragment() {
	vec3 white = vec3(7.1, 8.3, 10.0);
	vec3 blue = vec3(0.12, 0.37, 3.8);
	vec3 violet = vec3(0.10, 0.09, 0.80);
	vec3 radiance;
	float pulse = 0.5 + 0.5 * cos(TIME * 79.0 + 9.0 * UV.y);
	if (flare > 0.5) {
		float d = length(UV);
		float flash = exp(-d * 15.0);
		float corona = max(0.0, 1.0 - d);
		radiance = white * flash + mix(blue, violet, d) * pow(corona, 4.0);
	} else {
		float d = abs(UV.x);
		float pixel = clamp(fwidth(UV.x), 0.002, 0.24);
		float core = 1.0 - smoothstep(0.015, 0.08 + 0.45 * pixel, d);
		float corona = max(0.0, 1.0 - d);
		float sheath = exp(-d * 10.5);
		float hot = smoothstep(0.1, 0.85, power);
		radiance = mix(vec3(1.3, 1.9, 7.2), white, hot) * core;
		radiance += blue * sheath + violet * corona * corona * 0.36;
		// A fast bright return stroke travels back up the ionised path.
		radiance *= 0.88 + 0.51 * pow(pulse, 5.0);
	}
	ALBEDO = radiance;
	ALPHA = clamp(power, 0.0, 1.0);
}
