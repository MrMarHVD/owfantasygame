// Convert a height field in millimetres to a view-space normal. The gradients
// follow the deformed surface even on meshes without baked tangent frames.
// Limit the slope at UV discontinuities and tiny, edge-on triangles.
vec3 equipment_normal(vec3 p, vec3 n, float height_mm) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 rx = cross(dy, n);
	vec3 ry = cross(n, dx);
	float det = dot(dx, rx);
	vec3 slope = (rx * dFdx(height_mm) + ry * dFdy(height_mm)) * 0.001;
	float limit = max(abs(det), 0.00000001);
	return normalize(n - sign(det) * slope * inversesqrt(limit * limit + 6.25 * dot(slope, slope)));
}
