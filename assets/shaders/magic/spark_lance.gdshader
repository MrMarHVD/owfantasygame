shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// The mesh is a collection of jagged 3D centrelines. Each point stores
// its tangent in NORMAL and half-width / jitter amplitude in UV2.
uniform float age = 0.0;
uniform bool palm = false;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	// Quantise motion to make the current jump between paths. Keep both
	// contact points fixed as the return stroke flickers back along the path.
	float tick = floor(age * (palm ? 13.0 : 29.0));
	float phase = dot(VERTEX, vec3(33.1, 45.2, 23.7)) + tick * 3.9;
	VERTEX += vec3(sin(phase), cos(phase * 1.3), sin(phase * 2.8)) * UV2.y;
	vec3 point = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 tangent = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = cross(point, tangent);
	side *= inversesqrt(max(1e-10, dot(side, side)));
	// Extrude towards the viewer's screen right or left around the wire.
	VERTEX += transpose(mat3(MODELVIEW_MATRIX)) * side * (UV.x * UV2.x / max(scale, 0.001));
}

void fragment() {
	float t = UV.y;
	float d = abs(UV.x);
	float core = 1.0 - smoothstep(0.0, 0.15 + 0.5 * fwidth(d), d);
	float aura = max(0.0, 1.0 - d);
	float current;
	if (palm) {
		current = 0.48 + 0.32 * pow(0.5 + 0.5 * cos(6.283 * t - 16.0 * age), 3.0);
	} else {
		float return_stroke = 1.0 - smoothstep(0.0, 0.055, abs(age - 0.14 + t * 0.045));
		current = exp(-age * 10.0) + 0.55 * return_stroke;
	}
	ALBEDO = vec3(5.8, 5.4, 4.1) * core + vec3(2.0, 1.15, 0.055) * pow(aura, 4.0);
	ALPHA = current * smoothstep(0.11, 0.33, -VERTEX.z);
}
