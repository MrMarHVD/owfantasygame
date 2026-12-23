// All species share the same four-corner pigment noise. Keep the seed and
// interpolation identical on the opaque skin and on the roots of the locks.
float coat_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float spots(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(coat_hash(i), coat_hash(i + vec2(1, 0)), f.x),
			mix(coat_hash(i + vec2(0, 1)), coat_hash(i + vec2(1, 1)), f.x), f.y);
}

// Subpixel shafts should average back to the underlying colour. Only the
// broader clumps bend the highlights. Screen gradients follow the skinned
// surface without requiring tangents or a normal texture for each animal.
float nap_detail(vec2 coords, vec2 scale) {
	vec2 p = coords * scale;
	float resolved = 1. - smoothstep(.40, 1.35, length(fwidth(p)));
	if (resolved <= 0.) { return 0.; }
	return (spots(p) - .5) * resolved;
}

// Convert the height field in metres to a surface gradient (Mikkelsen).
// Return the filtered height in w so the same sample drives roughness.
vec4 coat_clumps(vec2 p, float relief, vec3 position, vec3 normal) {
	float height = spots(p) - .5;
	float resolved = 1. - smoothstep(.58, 1.8, length(fwidth(p)));
	vec3 dx = dFdx(position);
	vec3 dy = dFdy(position);
	vec3 u = cross(dy, normal);
	vec3 v = cross(normal, dx);
	float det = dot(dx, u);
	vec3 gradient = (dFdx(height) * u + dFdy(height) * v) * sign(det);
	return vec4(normalize(max(abs(det), 1e-12) * normal - relief * resolved * gradient),
			height * resolved);
}
