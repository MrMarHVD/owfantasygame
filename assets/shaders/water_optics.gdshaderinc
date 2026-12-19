// Shared by the alpine river, inland basins and the open sea. Both buffers
// represent the opaque scene. Use the sky and local reflection probes when
// a ray leaves the screen or reaches the end of its short search.
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D scene_colour : hint_screen_texture, filter_linear, repeat_disable;

// Resolve individual patches of bubbles only along the broken edges of
// froth. Solid whitecaps and clear pools keep their original coverage.
float foam_cells(float coverage, vec4 wind_sample, float detail) {
	float cells = wind_sample.a + (wind_sample.b - 0.5) * 0.7;
	return clamp(coverage + (cells - 0.38) * 1.65 * detail * coverage * (1.0 - coverage), 0.0, 1.0);
}

float edge_fade(vec2 uv) {
	vec2 margin = min(uv, 1.0 - uv);
	return smoothstep(0.0, 0.055, min(margin.x, margin.y));
}

vec3 opaque_point(vec2 uv, mat4 inv_projection) {
	float z = textureLod(scene_depth, uv, 0.0).r;
	vec4 point = inv_projection * vec4(uv * 2.0 - 1.0, z, 1.0);
	return point.xyz / max(point.w, 1e-6);
}

// Trace above the surface in view space. March in metres with increasing
// stride, then bisect the first reversed-Z crossing. Reject silhouettes
// whose actual surface lies well in front of the predicted intersection.
vec4 bank_reflection(vec3 surface, vec3 ray, vec3 up, mat4 projection, float weight) {
	float rise = dot(ray, up);
	weight *= smoothstep(0.0, 0.12, rise);
	if (weight < 0.015 || ray.z > -0.025) {
		return vec4(0.0);
	}
	vec4 start = projection * vec4(surface, 1.0);
	vec4 delta = projection * vec4(ray, 0.0);
	float near_t = 0.0;
	float far_t = 0.14;
	for (int i = 0; i < 12; i++) {
		vec4 clip = start + far_t * delta;
		vec2 uv = 0.5 + 0.5 * clip.xy / clip.w;
		if (any(greaterThan(abs(uv - 0.5), vec2(0.5)))) {
			break;
		}
		float z = textureLod(scene_depth, uv, 0.0).r;
		if (z * clip.w >= clip.z) {
			for (int j = 0; j < 4; j++) {
				float mid = (near_t + far_t) * 0.5;
				vec4 test = start + mid * delta;
				vec2 sample_uv = 0.5 + 0.5 * test.xy / test.w;
				float sample_z = textureLod(scene_depth, sample_uv, 0.0).r;
				if (sample_z * test.w >= test.z) {
					far_t = mid;
					uv = sample_uv;
					z = sample_z;
				} else {
					near_t = mid;
				}
			}
			// For perspective projection clip.w is the forward distance.
			float observed = projection[3].z / max(z + projection[2].z, 1e-7);
			float error = start.w + far_t * delta.w - observed;
			weight *= 1.0 - smoothstep(0.04, 0.14 + far_t * 0.041, error);
			weight *= edge_fade(uv) * smoothstep(0.035, 0.25, far_t);
			weight *= 1.0 - smoothstep(13.0, 24.0, far_t);
			return vec4(textureLod(scene_colour, uv, 0.0).rgb, weight);
		}
		near_t = far_t;
		far_t = far_t * 1.47 + 0.12;
	}
	return vec4(0.0);
}

// Snell refraction toward the estimated bed. Limit the shift at grazing
// angles and inspect the candidate depth before sampling colour. A bank
// or a swimmer above water must never be pulled through the waterline.
vec3 refracted_bed(vec2 uv, vec3 surface, vec3 normal, vec3 up, float path, float depth,
		mat4 projection, mat4 inv_projection) {
	vec3 ray = refract(normalize(surface), normal, 0.7502);
	float travel = depth / max(0.2, -dot(ray, up));
	vec4 sample_clip = projection * vec4(surface + ray * min(3.5, travel), 1.0);
	vec2 shift = 0.5 + 0.5 * sample_clip.xy / max(sample_clip.w, 0.001) - uv;
	shift *= 0.042 / (0.042 + length(shift));
	shift *= smoothstep(0.01, 0.24, path) * edge_fade(uv);
	vec2 candidate = uv + shift;
	vec3 bed = opaque_point(candidate, inv_projection);
	float submerged = dot(surface - bed, up);
	float accept = smoothstep(0.0, 0.095, submerged) * smoothstep(0.0, 0.1, surface.z - bed.z);
	accept *= 1.0 - smoothstep(0.18 + depth * 0.5, 0.4 + depth, abs(submerged - depth));
	accept *= edge_fade(candidate);
	// Crossfade the two samples instead of moving UVs across an occluder.
	return mix(textureLod(scene_colour, uv, 0.0).rgb,
			textureLod(scene_colour, candidate, 0.0).rgb, accept);
}

// Split the optical path between light scattered by the water and the
// already-lit bed. Per-channel extinction consumes red before blue/green.
struct WaterLight {
	vec3 scatter;
	vec3 through;
	vec4 reflection;
};

WaterLight water_light(vec2 uv, vec3 surface, vec3 normal, vec3 up, mat4 projection,
		mat4 inv_projection, float path, float depth, vec3 extinction, float foam) {
	WaterLight result;
	float range = length(surface);
	float cosine = clamp(dot(-normalize(surface), normal), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - cosine, 5.0);
	vec3 transmission = exp(-path * extinction) * (1.0 - smoothstep(20.0, 26.0, path));
	result.scatter = vec3(1.0) - transmission;
	result.through = vec3(0.0);
	if (path < 26.0 && foam < 0.995) {
		vec3 colour = refracted_bed(uv, surface, normal, up, path, depth, projection, inv_projection);
		result.through = colour * transmission * (1.0 - fresnel) * (1.0 - foam);
	}
	float weight = (1.0 - smoothstep(24.0, 54.0, range)) * (1.0 - foam);
	weight *= 1.0 - smoothstep(0.75, 0.98, cosine);
	result.reflection = bank_reflection(surface, reflect(normalize(surface), normal), up, projection, weight);
	return result;
}
