// Project at a constant scale through the whole chamber. World coordinates
// keep the joints aligned where different batches of masonry meet.
uniform sampler2D sandstone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cut : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D fracture : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_field : repeat_enable, filter_linear_mipmap;

struct Limestone {
	vec3 colour;
	vec3 normal;
	float rough;
	float visibility;
	float mottling;
};

vec3 scan_colour(sampler2D layer, vec3 q, vec3 w) {
	return texture(layer, q.zy).rgb * w.x + texture(layer, q.xz).rgb * w.y
			+ texture(layer, q.xy).rgb * w.z;
}

vec3 slopes(vec2 x, vec2 y, vec2 z, vec3 w) {
	return vec3(0.0, x.yx) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z, 0.0) * w.z;
}

vec3 scan_slope(sampler2D layer, vec3 q, vec3 w) {
	// The scanned normals use OpenGL's upward green channel.
	const vec2 unpack = vec2(2.0, -2.0);
	return slopes((texture(layer, q.zy).rg - 0.5) * unpack,
			(texture(layer, q.xz).rg - 0.5) * unpack,
			(texture(layer, q.xy).rg - 0.5) * unpack, w);
}

Limestone limestone(vec3 p, vec3 n, vec3 tint, float height, float shelter) {
	vec3 w = n * n;
	w *= w * w;
	w /= max(dot(w, vec3(1.0)), 0.001);
	vec2 skew = p.xz + p.y * vec2(0.63, -0.47);
	float bank = texture(noise_field, skew * 0.103).r;
	float bloom = texture(noise_field, skew * 0.68).r;
	float speck = texture(noise_field, skew * 3.31).r;
	// Slow, dipping bedding lines with closely spaced joints cutting across them.
	vec3 q = p * 0.42;
	q.y += dot(q.xz, vec2(-0.12, 0.19)) + (bank - 0.5) * 0.082;
	vec4 x = texture(fracture, q.zy);
	vec4 y = texture(fracture, q.xz);
	vec4 z = texture(fracture, q.xy);
	vec2 seam = x.ba * w.x + y.ba * w.y + z.ba * w.z;
	vec3 ridge = slopes(x.rg * 2.0 - 1.0, y.rg * 2.0 - 1.0, z.rg * 2.0 - 1.0, w);
	float cavity = 1.0 - seam.x;
	vec3 cut_uv = p * 0.63;
	vec3 grit_uv = p * 1.26;
	vec3 sand = scan_colour(sandstone, cut_uv, w);
	vec3 crust = scan_colour(rock, grit_uv, w);
	const vec3 luma = vec3(0.27, 0.59, 0.14);
	float grain = dot(sand, luma);
	float flakes = dot(crust, luma);
	float scale = smoothstep(0.36, 0.68, bank * 0.48 + bloom * 0.27 + seam.y * 0.25 + cavity * 0.24);
	// Preserve the scanned contrast even in the pale salts and orange deposits.
	vec3 base = mix(sand, vec3(grain), 0.78) * (0.34 + 1.29 * tint);
	base *= mix(0.52 + 3.1 * flakes, 0.32 + 4.0 * flakes, scale);
	base *= (0.56 + 0.87 * seam.y) * (0.67 + 0.68 * speck);
	vec2 flow = vec2(p.x + p.z + (bloom - 0.5) * 0.13, p.y);
	float stream = texture(noise_field, flow * vec2(0.57, 0.065)).r;
	float runs = texture(noise_field, flow * vec2(1.85, 0.14)).r;
	float trail = 0.54 * stream + 0.23 * runs + 0.23 * bank;
	float broken = (speck - 0.5) * 0.29 + (seam.y - 0.5) * 0.21 + (flakes - 0.16) * 0.37;
	float iron = smoothstep(0.564, 0.69, trail + broken) * (1.0 - 0.7 * abs(n.y));
	base *= mix(vec3(1.0), vec3(1.45, 0.55, 0.24), iron * 0.8);
	// Evaporating brine leaves a chalk edge along the runoff.
	float salt = 1.0 - smoothstep(0.012, 0.071, abs(trail + broken - 0.443));
	salt *= smoothstep(0.39, 0.69, bloom + 0.27 * cavity);
	base += vec3(0.27, 0.24, 0.19) * salt * (0.18 + 2.0 * flakes);
	float foot = 1.0 - smoothstep(0.02, 0.9, height + (bloom - 0.5) * 0.54);
	float damp = smoothstep(0.48, 0.83, trail + 0.34 * cavity + foot * (0.13 + 0.21 * shelter));
	float growth = smoothstep(0.57, 0.75, bloom * 0.54 + bank * 0.46 + broken + 0.23 * cavity);
	growth *= clamp(foot * (shelter + 0.17) + damp * 0.32, 0.0, 1.0);
	base *= 1.0 - 0.36 * damp;
	base = mix(base, vec3(0.32, 0.41, 0.095) * (0.031 + flakes), growth);
	vec3 slope = ridge * (0.54 + 0.40 * scale);
	slope += scan_slope(cut, cut_uv, w) * 0.72;
	slope += scan_slope(grit, grit_uv, w) * (0.38 + 0.47 * scale + 0.24 * salt);
	Limestone result;
	result.normal = normalize(n + slope - n * dot(n, slope));
	result.visibility = seam.x * (1.0 - 0.47 * foot * shelter);
	result.colour = base * mix(0.18, 1.0, result.visibility);
	result.rough = clamp(0.69 + 0.22 * speck - 0.36 * damp + 0.23 * growth + 0.12 * salt, 0.24, 0.98);
	result.mottling = bloom * 0.62 + speck * 0.38;
	return result;
}
