shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float span;
uniform float charge;
uniform vec2 pulse; // Heartbeats elapsed, travel time in beats.
uniform float release;

varying float strip;
varying float along;

vec3 spine(float t, float strand) {
	float bend = sin(PI * t) * min(1.0, span * 0.49);
	float wave = TAU * (1.36 * t - 0.32 * pulse.x);
	vec2 path = vec2(0.056 * sin(wave), 0.093 + 0.045 * cos(wave * 1.32));
	if (strand > 0.5) {
		float twist = TAU * (t * (1.4 + 0.14 * span) - pulse.x * 0.39 + strand * 0.25);
		float radius = (0.093 + 0.04 * sin(wave + strand * 2.6)) * (1.23 - 0.65 * t);
		path += radius * vec2(cos(twist), sin(twist));
	}
	return vec3(path * bend, t * span);
}

void vertex() {
	strip = VERTEX.x;
	mat3 to_local = transpose(mat3(MODELVIEW_MATRIX));
	if (strip < 4.5) {
		along = UV.y;
		vec3 p = spine(along, strip);
		vec3 tangent = mat3(MODELVIEW_MATRIX) * (spine(along + 0.003, strip) - p);
		vec3 across = cross((MODELVIEW_MATRIX * vec4(p, 1.0)).xyz, tangent);
		across *= inversesqrt(max(1e-12, dot(across, across)));
		float width = strip < 0.5 ? 0.144 : 0.048;
		VERTEX = p + to_local * across * UV.x * width;
	} else {
		// Both flares clear the body surface. A moving cloud of sparks
		// converges on the brooch, slowing briefly as it leaves the heart.
		vec3 p;
		float size;
		if (strip < 6.5) {
			along = strip - 5.0;
			p = vec3(0.0, 0.0, mix(min(0.22, span * 0.21), span - 0.038, along));
			size = mix(0.29, 0.235, along);
		} else {
			float seed = fract(strip * 0.618034);
			float flight = fract(seed + pulse.x * (0.39 + 0.21 * fract(strip * 0.31)));
			along = flight * (0.7 + 0.3 * flight);
			float angle = strip * 25.6 - 5.7 * along;
			p = spine(along, 0.0);
			p.xy += vec2(cos(angle), sin(angle)) * (0.08 + 0.15 * seed)
					* sin(PI * along) * (1.0 - along) * min(1.0, span);
			size = (0.022 + 0.038 * seed) * sin(PI * along);
		}
		VERTEX = p + to_local * vec3(UV.x, 2.0 * UV.y - 1.0, 0.0) * size;
	}
}

void fragment() {
	// Travelling peaks have a short bright front and a tapering tail.
	float clock = pulse.x - along * pulse.y;
	float offset = fract(clock + 0.5) - 0.5;
	float packet = exp(-abs(offset) * (offset < 0.0 ? 43.0 : 10.0));
	float throb = pow(0.5 + 0.5 * cos(TAU * clock), 8.0);
	vec3 tint = mix(vec3(1.0, 0.009, 0.051), vec3(0.49, 0.027, 1.0),
			smoothstep(0.1, 1.0, along));
	float opacity;
	vec3 light;
	if (strip < 4.5) {
		float d = abs(UV.x);
		float width = 0.062 + 0.12 * packet;
		float edge = max(fwidth(UV.x), 0.047);
		float thread = 1.0 - smoothstep(width, width + edge, d);
		float mist = pow(max(0.0, 1.0 - d), 3.5);
		float strength = strip < 0.5 ? 1.0 : 0.39 + 0.24 * sin(3.9 * strip - 12.0 * clock);
		opacity = min(1.0, (0.57 * mist + 0.72 * thread) * strength);
		light = tint * (0.52 + 1.45 * mist + 3.2 * packet)
				+ vec3(1.0, 0.52, 0.44) * thread * (0.33 + 3.8 * packet);
		opacity *= smoothstep(0.44, 1.0, charge);
	} else {
		vec2 q = vec2(UV.x, 2.0 * UV.y - 1.0);
		float d = length(q);
		float halo = max(0.0, 1.0 - d);
		float flare = exp(-d * 11.0);
		if (strip < 6.5) {
			float ring = abs(d - 0.36 - 0.18 * throb);
			float rim = exp(-35.0 * ring) * throb;
			opacity = (0.65 * halo * halo + 0.36 * rim + 0.6 * flare) * charge;
			light = tint * (1.3 + 1.8 * throb + rim) + vec3(5.0, 2.4, 2.0) * flare;
		} else {
			opacity = halo * halo * smoothstep(0.8, 1.0, charge);
			light = tint * 3.0 + vec3(5.0, 2.8, 2.0) * flare;
		}
	}
	float drain = smoothstep(along * 0.55, along * 0.55 + 0.45, release);
	ALBEDO = light;
	ALPHA = clamp(opacity, 0.0, 1.0) * (1.0 - drain) * smoothstep(0.1, 0.32, -VERTEX.z);
}
