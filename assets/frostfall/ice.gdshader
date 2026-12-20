shader_type spatial;

// Red measures exposure to skylight, green frosted edges, blue vault falloff.
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D fracture : filter_linear_mipmap, repeat_enable;
varying vec3 p;
varying vec3 face;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 facet = normalize(cross(dFdy(p), dFdx(p)));
	vec3 n = normalize(mix(face, facet * sign(dot(facet, face)), .46));
	vec2 uv = p.xy + p.z * vec2(-.48, .69);
	float fold = texture(noise_map, uv * .014).r - .5;
	float patch = texture(noise_map, uv * .096).r - .5;
	float grain = texture(noise_map, uv * .66).r - .5;
	// Flatten and fold accumulated strata as they emerge at the snout.
	float y = p.y + sin(.29 * p.x) + .17 * p.z + fold * 3.4 + .52 * patch;
	float layer = texture(noise_map, vec2(uv.x * .012, y * .098)).r;
	float melt = texture(noise_map, vec2((uv.x + y * .20) * .105, y * .014)).r;
	vec3 w = n * n;
	w *= w;
	w /= dot(w, vec3(1));
	vec3 st = vec3(p.x, .70 * p.y + .6 * fold, p.z) / 19.;
	vec4 a = texture(fracture, st.zy);
	vec4 b = texture(fracture, st.xz);
	vec4 c = texture(fracture, st.xy);
	vec2 split = a.ba*w.x + b.ba*w.y + c.ba*w.z;
	vec3 slope = vec3(0., a.gr - .5) * w.x + vec3(b.r - .5, 0., b.g - .5) * w.y + vec3(c.rg - .5, 0.) * w.z;
	float frost = smoothstep(.44, .94, n.y + patch * .32 + grain * .23 + COLOR.g * .32);
	float milk = smoothstep(.24, 1.02, COLOR.g * .64 + .34 * layer + .34 * split.y + .51 * fold + patch * .27);
	vec3 ice = mix(vec3(.007,.25,.325), vec3(.50,.76,.83), milk);
	ice += vec3(.17,.15,.14) * smoothstep(.63,.76,layer + patch * .17);
	float silt = smoothstep(.58,.84, .64 * melt + .35 * layer + .76 * fold + patch * .26 + .19 * grain);
	ice = mix(ice, vec3(.064, .078, .09), silt * .9);
	ice = mix(ice, vec3(.8,.89,.97), frost) * (1. + .25 * grain + .31 * patch);
	ice *= mix(.27, 1., split.x) * mix(vec3(.012,.15,.235), vec3(1), COLOR.r);
	ALBEDO = ice * mix(.21, 1., COLOR.b);
	ROUGHNESS = clamp(.36 + .31 * frost + .21 * milk + .24 * grain, .22, .92);
	SPECULAR = .35 * COLOR.b;
	EMISSION = vec3(.004,.068,.085) * COLOR.r * (1.0 - .65 * milk) * split.x;
	EMISSION += vec3(.003,.036,.068) * (1.0 - COLOR.b) * (.46 + split.x * .68 + patch);
	vec3 mapped = n + (slope - n * dot(n,slope)) * mix(.94, .31, frost);
	NORMAL = normalize((VIEW_MATRIX * vec4(mapped,0.)).xyz);
}
