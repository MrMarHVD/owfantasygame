// Room-space centre and half extents. The same isocontour controls the
// thin reflective layer, soaked joints and drying band on the flagstones.
instance uniform vec4 seep = vec4(0.0);

float seep_edge(vec2 pos, sampler2D field) {
	vec2 radial = (pos - seep.xy) / max(seep.zw, vec2(0.001));
	float basin = texture(field, pos * 0.44).r - 0.5;
	float grain = texture(field, pos * 2.82).r - 0.5;
	float r = length(radial);
	return r + clamp(basin * 1.26 + grain * 0.58, -0.46, 0.46) * smoothstep(0.1, 0.94, r);
}

float seep_margin(vec3 pos, sampler2D field) {
	if (seep.z <= 0.0) {
		return 0.0;
	}
	float joint = 1.0 - smoothstep(-0.038, 0.011, pos.y);
	float edge = seep_edge(pos.xz, field) - joint * 0.15;
	return (1.0 - smoothstep(0.9, 1.26, edge)) * (1.0 - smoothstep(0.008, 0.036, pos.y));
}
