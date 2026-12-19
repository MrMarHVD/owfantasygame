// The same sawn stock runs through interior furniture and outdoor shop fronts.
uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D timber_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D timber_rough : filter_linear_mipmap, repeat_enable;

// CityMesh stores the upper hemisphere of the grain axis and a stable cut
// number in UV2. The projection stays in mesh space when a door swings.
vec2 timber_frame(vec2 stock, vec3 n, inout vec3 u, inout vec3 v) {
	float cut = round(stock.x * .25);
	if (cut == 0.0) {
		return vec2(0.0);
	}
	vec2 xz = vec2(stock.x - cut * 4.0, stock.y);
	vec3 axis = normalize(vec3(xz.x, max(0.0, 1.0 - abs(xz.x) - abs(xz.y)), xz.y));
	float alignment = dot(axis, n);
	if (abs(alignment) > .985) {
		return vec2(cut, 1.0);
	}
	// Keep the projection fixed along a bowed rail. Rotating it with each
	// facet shifts the grain by metres on houses far from the district centre.
	vec3 reference = abs(axis.y) < .985 ? vec3(0., 1., 0.) : vec3(board_axis.x, 0., board_axis.y);
	vec3 first = normalize(cross(reference, axis));
	vec3 second = cross(axis, first);
	v = axis;
	u = abs(dot(first, n)) < abs(dot(second, n)) ? first : second;
	return vec2(cut, 0.0);
}

void sawn_wood(vec2 p, vec2 dx, vec2 dy, vec2 cut, bool paint, bool outside,
		inout vec3 color, out float rough, out vec2 relief) {
	vec2 offset = fract(cut.x * vec2(.618034, .414214));
	vec2 scale = vec2(1.08 + .36 * offset.x, -.53 - .23 * offset.y);
	vec2 uv = p * scale + offset;
	vec3 fibres = textureGrad(timber, uv, dx * scale, dy * scale).rgb;
	vec2 grain_normal = textureGrad(timber_normal, uv, dx * scale, dy * scale).rg * 2.0 - 1.0;
	float grit = textureGrad(timber_rough, uv, dx * scale, dy * scale).r;
	float footprint = max(length(dx), length(dy));
	float close_up = 1.0 - smoothstep(.002, .009, footprint);
	float pore = 1.0 - smoothstep(.026, .105, fibres.g);
	float polish = smoothstep(.36, .65, 1.0 - grit) * (outside ? .35 : 1.0);
	float value = clamp(.45 + 3.85 * fibres.g - .12 * pore, .29, 1.69);
	relief = grain_normal * (outside ? .73 : .51);
	rough = clamp(grit + (outside ? .13 : .045) - .17 * polish + .13 * pore, .31, .95);
	if (cut.y > .5) {
		// Exposed ends absorb more oil. A curved cross section interrupts
		// the long fibres where the saw cuts across them.
		vec2 radial = p + offset * 2.0;
		float ring = length(radial) * 630.0 + fibres.g * 3.0;
		value = .78 * mix(1.0, value, .42) - .13 * cos(ring) * close_up;
		relief = relief * .55 + .055 * sin(ring) * close_up * radial / max(.001, length(radial));
		rough += .08;
	}
	if (paint) {
		float chip = smoothstep(.65, .82, grit + pore * .19 - fibres.g * .29);
		color = mix(color, vec3(.26, .13, .055), chip);
		value = mix(value, 1.0, .32);
		relief *= .68;
	}
	// Old oil pools independently of the cut. The high spots catch
	// light where the finish has been rubbed thin by hands and boots.
	vec2 soak = vec2(.88, -.41);
	float oil = textureGrad(stains, p * soak + offset.yx, dx * soak, dy * soak).g;
	float worn = smoothstep(.23, .38, oil + .065 * polish - .06 * pore);
	float dark = 1.0 - smoothstep(.047, .187, oil);
	color *= value * (.88 + .21 * offset.x) * (1.0 - .31 * dark);
	color = mix(color, vec3(.47, .285, .122) * value, worn * (paint ? .08 : .16));
	rough = max(.27, rough - .115 * worn + .06 * dark);
	color = mix(color, color * vec3(1.13, 1.25, 1.42), polish * .42);
	rough = min(.98, rough);
}
