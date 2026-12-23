shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float span;
uniform float charge;
uniform vec2 pulse; // Heartbeats elapsed, travel time in beats.
uniform float release;

varying flat float strip;
varying float power;
varying float throb;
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
	power = 1.0;
	throb = 0.0;
	mat3 to_local = transpose(mat3(MODELVIEW_MATRIX));
	if (strip < 4.5) {
		along = UV.y;
		vec3 p = spine(along, strip);
		vec3 tangent = mat3(MODELVIEW_MATRIX) * (spine(along + 0.003, strip) - p);
		vec3 across = cross((MODELVIEW_MATRIX * vec4(p, 1.0)).xyz, tangent);
		across *= inversesqrt(max(1e-12, dot(across, across)));
		// The central current narrows toward the brooch. The outer
		// strands carry staggered, fainter surges inside the same mesh.
		float width = (strip < 0.5 ? .162 : .057) * (1.0 - .36 * along);
		float clock = pulse.x - along * pulse.y;
		float braid = strip < .5 ? 1.0 : .41 + .22 * sin(3.9 * strip - 12.0 * clock);
		power = braid * smoothstep(.44, 1.0, charge);
		width *= step(.001, power);
		VERTEX = p + to_local * across * UV.x * width;
	} else {
		// Both flares clear the body surface. A moving cloud of sparks
		// converges on the brooch, slowing briefly as it leaves the heart.
		vec3 p;
		float size;
		if (strip < 6.5) {
			along = strip - 5.0;
			p = vec3(0.0, 0.0, mix(min(0.22, span * 0.21), span - 0.038, along));
			// Match the two actual point lights. The heart expands on a
			// pulse and the brooch contracts when the packet arrives.
			throb = pow(.5 + .5 * cos(TAU * (pulse.x - along * pulse.y)), 8.0);
			size = mix(.29, .235, along);
			power = charge;
		} else {
			float seed = fract(strip * 0.618034);
			float flight = fract(seed + pulse.x * (0.39 + 0.21 * fract(strip * 0.31)));
			along = flight * (0.7 + 0.3 * flight);
			float angle = strip * 25.6 - 5.7 * along;
			p = spine(along, 0.0);
			p.xy += vec2(cos(angle), sin(angle)) * (0.08 + 0.15 * seed)
					* sin(PI * along) * (1.0 - along) * min(1.0, span);
			size = (.022 + .038 * seed) * sin(PI * along);
			power = smoothstep(.8, 1.0, charge);
			size *= step(.001, power);
		}
		VERTEX = p + to_local * vec3(UV.x, 2.0 * UV.y - 1.0, 0.0) * size;
	}
	float drain = smoothstep(along * .55, along * .55 + .45, release);
	power *= 1.0 - drain;
}

void fragment() {
	vec3 tint = mix(vec3(1.0, 0.009, 0.051), vec3(0.49, 0.027, 1.0),
			smoothstep(0.1, 1.0, along));
	float opacity;
	vec3 light;
	if (strip < 4.5) {
		// Keep the sharp packet front per pixel. Its trailing filament
		// rolls across the ribbon toward the caster between heartbeats.
		float clock = pulse.x - along * pulse.y;
		float offset = fract(clock + .5) - .5;
		float packet = exp(-abs(offset) * (offset < 0.0 ? 43.0 : 10.0));
		float d = abs(UV.x);
		float width = 0.062 + 0.12 * packet;
		float edge = max(fwidth(UV.x), 0.047);
		float thread = 1.0 - smoothstep(width, width + edge, d);
		float halo = max(0.0, 1.0 - d);
		float mist = halo * halo * halo;
		float shell = abs(d - .19 - .39 * packet);
		float filament = (1.0 - smoothstep(.0, .064 + edge, shell)) * packet;
		opacity = .49 * mist + .72 * thread + .51 * filament;
		light = tint * (0.52 + 1.45 * mist + 3.2 * packet)
				+ vec3(1.0, 0.52, 0.44) * thread * (0.33 + 3.8 * packet);
		light += tint * filament * 1.2;
	} else {
		vec2 q = vec2(UV.x, 2.0 * UV.y - 1.0);
		float d = length(q);
		float halo = max(0.0, 1.0 - d);
		float flare = exp(-d * 11.0);
		if (strip < 6.5) {
			float ring = abs(d - .36 - mix(.18, -.19, along) * throb);
			float rim = exp(-35.0 * ring) * throb;
			opacity = .65 * halo * halo + .36 * rim + .6 * flare;
			light = tint * (1.3 + 1.8 * throb + rim) + vec3(5.0, 2.4, 2.0) * flare;
		} else {
			opacity = halo * halo;
			light = tint * 3.0 + vec3(5.0, 2.8, 2.0) * flare;
		}
	}
	ALBEDO = light;
	ALPHA = clamp(opacity * power, 0.0, 1.0) * smoothstep(0.1, 0.32, -VERTEX.z);
}
