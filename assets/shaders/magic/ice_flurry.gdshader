shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// One draw for the spindrift, snow and streaks of driven hail. Each quad
// carries four random values in INSTANCE_CUSTOM. All motion is relative to
// the effect so it pauses with the game and can travel with a hand or body.
uniform float age;
uniform float radius;
uniform float height;
uniform float strength;
uniform bool hail;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

varying flat float kind;
varying flat float opacity;
varying flat float seed;
varying flat float glint;

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	seed = r.x;
	bool mist = r.w < 0.12;
	bool streak = hail && r.w > 0.8;
	kind = mist ? 0.0 : (streak ? 2.0 : 1.0);
	float cycle = fract(r.z + age * (0.35 + r.y * 0.38));
	float lift = cycle * (mist ? 0.57 : 1.0);
	float reach = sqrt(r.y) * (0.56 + lift * 0.45);
	float angle = TAU * seed + age * (2.65 - r.y * 1.05) + lift * 1.84;
	float fade = smoothstep(0.0, 0.16, cycle) * (1.0 - smoothstep(0.72, 1.0, cycle));
	float size = mix(0.006, 0.017, r.z);
	if (mist) {
		size = mix(0.29, 0.62, r.z);
	} else if (streak) {
		// The volley falls into the next pulse. Keep a little sideways
		// velocity to bind the hail to the circulating wind.
		float fall = fract(age / 0.6 + r.z * 0.22);
		lift = 1.35 * (1.0 - fall * fall);
		angle = TAU * seed + age * 0.58;
		reach = sqrt(r.y) * 0.96;
		fade = smoothstep(0.36, 0.64, fall) * (1.0 - smoothstep(0.93, 1.0, fall));
		size = mix(0.005, 0.012, r.z);
	}
	glint = 0.0;
	if (!mist) {
		glint = pow(max(0.0, cos(age * 8.0 + seed * TAU)), 12.0);
	}
	vec2 radial = vec2(cos(angle), sin(angle));
	vec3 center = vec3(radial.x * reach * radius, lift * height, radial.y * reach * radius);
	vec3 eye = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
	float scale = length(MODEL_MATRIX[0].xyz);
	// Keep flakes visible on a palm and in the wake of a fleeing target.
	float width = max(size * radius, mist ? 0.074 : mix(0.0045, 0.011, r.z));
	vec2 offset = VERTEX.xy * width * scale;
	if (streak) {
		vec3 velocity = vec3(-center.z * 0.58, -height * 3.5, center.x * 0.58);
		vec2 travel = (MODELVIEW_MATRIX * vec4(velocity, 0.0)).xy;
		vec2 along = travel / max(length(travel), 0.001);
		offset = along * offset.y * 13.0 + vec2(along.y, -along.x) * offset.x;
	} else {
		float spin = mist ? 0.35 * radial.y : angle + age * (3.0 + r.z * 6.0);
		offset *= mist ? vec2(1.4, 0.49) : vec2(0.69, 1.0);
		offset = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * offset;
	}
	opacity = strength * fade * smoothstep(0.09, 0.36 + 0.27 * radius * scale, -eye.z);
	// Spent hail is invisible through most of the cycle.
	if (opacity < .003) {
		offset = vec2(0.0);
	}
	POSITION = PROJECTION_MATRIX * vec4(eye.xy + offset, eye.z, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float alpha;
	if (kind < 0.5) {
		vec2 at = UV * 0.65 + seed + vec2(0.19, 0.04) * age;
		float cloud = texture(grain, at).r * 0.69 + texture(grain, at * 2.6 - vec2(age * 0.4, 0.0)).r * 0.31;
		alpha = (1.0 - smoothstep(0.08, 1.0, dot(p, p))) * smoothstep(0.25, 0.7, cloud) * 0.28;
		ALBEDO = mix(vec3(.19, .42, .66), vec3(.93, 1.15, 1.28), cloud);
	} else if (kind > 1.5) {
		// The screen-space long axis follows the falling velocity. A hard
		// leading chip sheds a narrowing translucent trail behind it.
		float head = 1.0 - smoothstep(.0, .52, abs(p.y + .5));
		float taper = 1.0 - smoothstep(-.5, 1.0, p.y);
		float width = .17 + .26 * taper + .48 * head;
		alpha = (1.0 - smoothstep(.0, width, abs(p.x))) * taper * smoothstep(-1.0, -.6, p.y);
		ALBEDO = mix(vec3(.24, .63, 1.38), vec3(1.89, 2.59, 3.04), head + .36 * glint);
	} else {
		float shape = abs(p.x) + abs(p.y);
		alpha = 1.0 - smoothstep(0.45, 1.0, shape);
		ALBEDO = mix(vec3(0.46, 0.94, 1.46), vec3(2.7, 3.8, 4.0), glint);
	}
	ALPHA = alpha * opacity;
}
