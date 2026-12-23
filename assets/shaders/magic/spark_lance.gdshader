shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// The mesh is a collection of jagged 3D centrelines. Each point stores
// its tangent in NORMAL and half-width / jitter amplitude in UV2.
uniform float age = 0.0;
uniform bool palm = false;
varying float current;
varying float rebound;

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
	// A second pulse runs from contact back toward the source. Even
	// the shortest branch has enough segments to sample this envelope.
	rebound = 0.0;
	if (palm) {
		float spark = .5 + .5 * cos(TAU * UV.y - 16.0 * age);
		current = .48 + .32 * spark * spark * spark;
	} else {
		rebound = 1.0 - smoothstep(0.0, .055, abs(age - .14 + UV.y * .045));
		current = exp(-age * 10.0) + .55 * rebound;
	}
	current *= smoothstep(.11, .33, -point.z);
	// Extrude towards the viewer's screen right or left around the wire.
	VERTEX += transpose(mat3(MODELVIEW_MATRIX)) * side * (UV.x * UV2.x / max(scale, 0.001));
}

void fragment() {
	// Limit widening of the white filament on subpixel forks. The
	// gold inner sheath brightens again on the returning discharge.
	float d = abs(UV.x);
	float pixel = min(.52, fwidth(UV.x));
	float core = 1.0 - smoothstep(0.0, .123 + .4 * pixel, d);
	float arc = max(0.0, 1.0 - d);
	float halo = arc * arc;
	float sheath = halo * halo;
	vec3 bolt = vec3(5.8, 5.4, 4.1) * core;
	bolt += vec3(2.05, 1.28, .089) * sheath;
	bolt += vec3(.65, .18, .014) * halo * (1.0 - sheath);
	ALBEDO = bolt + rebound * vec3(.52, 1.12, 1.95) * sheath;
	ALPHA = current;
}
