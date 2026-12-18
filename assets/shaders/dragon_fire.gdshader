shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

// The back faces of a capped cone cover only the pixels we need, including
// when the camera flies inside. Integrate in metres, up local +Y from the jaw.
uniform sampler3D eddies : repeat_enable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float reach = 0.0;
uniform float power = 0.0;
uniform float age = 0.0;
uniform float opening = 0.14;
uniform float nozzle = 0.22;
varying vec3 exit_point;
varying flat vec3 eye;

float envelope(float along) {
	return (nozzle + opening * along) * 1.42;
}

void vertex() {
	VERTEX.y = (VERTEX.y * 0.5 + 0.5) * reach;
	VERTEX.xz *= envelope(VERTEX.y);
	exit_point = VERTEX;
	eye = inverse(MODELVIEW_MATRIX)[3].xyz;
}

// Enter through the cap first, or solve |xz|² = radius(y)² for the nearer
// wall. Starting the quadratic near the exit avoids far-camera cancellation.
float thickness(vec3 p, vec3 ray) {
	float cap = ray.y < 0.0 ? reach : 0.0;
	float interval = abs(ray.y) < 0.0001 ? reach + 10.0 : (p.y - cap) / ray.y;
	interval = clamp(interval, 0.0, reach + 10.0);
	vec3 q = p - ray * interval;
	float r = envelope(q.y);
	float c = dot(q.xz, q.xz) - r * r;
	if (c <= 0.0) {
		return interval;
	}
	float slope = opening * 1.42 * ray.y;
	float a = dot(ray.xz, ray.xz) - slope * slope;
	float b = dot(q.xz, ray.xz) - r * slope;
	float entry = c / max(0.00001, sqrt(max(0.0, b*b - a*c)) - b);
	return max(0.0, interval - entry);
}

void fragment() {
	vec3 ray = normalize(exit_point - eye);
	float far_t = length(exit_point - eye);
	float near_t = max(0.1, far_t - thickness(exit_point, ray));
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 obstacle = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float limit = min(far_t, length(obstacle.xyz) / max(0.000001, obstacle.w));
	if (limit <= near_t) {
		discard;
	}

	// Interleaved jitter hides strata in the rolling edge of the flame.
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711,0.005837))));
	float step_size = (limit - near_t) / 18.0;
	vec3 p = eye + ray * (near_t + step_size * jitter);
	vec4 plume = vec4(0.0);
	for (int i = 0; i < 18; ++i) {
		float s = p.y / reach;
		float width = (nozzle + opening * p.y) * mix(0.53, 1.0, power);
		// Slow rolling folds carry a faster, stretched lattice of hot filaments.
		vec3 flow = vec3(p.x, p.y * 0.62 - age * 5.8, p.z);
		float roll = textureLod(eddies, flow * 0.064, 0.0).r - 0.5;
		float fleck = textureLod(eddies, flow * vec3(0.28,0.11,0.28) + vec3(roll * 0.22, -age * 0.51, 0.0), 0.0).r - 0.5;
		float fringe = length(p.xz) / width;
		float heat = 1.13 - fringe - s * 0.38 + (roll + 0.52 * fleck) * (0.78 + s);
		float density = smoothstep(-0.23, 0.22, heat) * (1.0 - smoothstep(1.06, 1.39, fringe));
		density *= 1.0 - smoothstep(0.78, 1.0, s);
		float opacity = 1.0 - exp(-density * step_size * 2.6 * power / max(0.28, width));
		vec3 tint = mix(vec3(0.085,0.025,0.018), vec3(3.4,0.17,0.012), smoothstep(-0.07,0.34,heat));
		tint += vec3(3.0,1.96,0.095) * smoothstep(0.25,0.68,heat);
		tint += vec3(2.5,4.0,2.6) * smoothstep(0.60,1.03,heat);
		plume += (1.0 - plume.a) * opacity * vec4(tint, 1.0);
		p += ray * step_size;
	}
	ALBEDO = plume.rgb / max(plume.a, 0.001);
	ALPHA = plume.a;
}
