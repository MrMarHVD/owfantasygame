// R height, G sky visibility, BA broad ridge normals. All use the same
// wrapping coordinates as the species' colour and fine normal scans.
uniform sampler2D bark_relief : filter_linear_mipmap, repeat_enable;
uniform float bark_depth : hint_range(0.0, 0.025) = 0.012;

float bark_detail(vec3 position) {
	return 1.0 - smoothstep(3.0, 10.0, length(position));
}

// The view points towards the eye. Cap the offset and roll off at silhouettes
// where a height field cannot describe the back of a raised plate.
vec2 bark_ray(vec3 eye, vec3 normal, vec3 tangent, vec3 bitangent) {
	float facing = dot(normal, eye);
	return vec2(dot(tangent, eye), dot(bitangent, eye))
			* (smoothstep(0.04, 0.42, facing) / max(0.63, facing));
}

// March from the peaks to the floor, then interpolate the first crossing.
// The undisturbed mesh lies at mean scan height (0.6). Explicit gradients
// keep all maps on the original mip footprint at an occlusion boundary.
vec3 bark_surface(inout vec2 uv, vec2 dx, vec2 dy, vec2 ray, float detail) {
	if (detail <= 0.0) {
		return vec3(0.0, 0.0, 1.0);
	}
	vec2 offset = ray * (bark_depth * detail);
	float previous = 0.0;
	float height = 1.0;
	for (int i = 0; i <= 5; i++) {
		height = 1.0 - float(i) * 0.2;
		vec2 point = uv + offset * (height - 0.6);
		float gap = height - textureGrad(bark_relief, point, dx, dy).r;
		if (gap <= 0.0) {
			height += 0.2 * (-gap / max(previous - gap, 0.00001));
			break;
		}
		previous = gap;
	}
	uv += offset * (height - 0.6);
	vec4 surface = textureGrad(bark_relief, uv, dx, dy);
	return vec3((surface.ba - 0.5) * (0.34 * detail), mix(1.0, surface.g, detail));
}
