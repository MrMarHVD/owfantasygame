uniform vec3 tint = vec3(1.0);
uniform float marking = 0.0;
uniform float seed_offset = 0.0;

float hash2(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y)*q.z);
}

float fibre(vec2 p) {
	vec2 i = floor(p);
	vec2 t = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),t.x),
			mix(hash2(i+vec2(0,1)),hash2(i+vec2(1,1)),t.x), t.y);
}

vec3 pigment(vec2 coords, vec3 color) {
	vec2 p = coords + vec2(seed_offset,0.0);
	float detail = 1.0 - smoothstep(0.42,1.3,length(fwidth(p))*140.0);
	float strand = (fibre(p*140.0)-0.5)*detail;
	float patch = smoothstep(.44,.62,fibre(p*4.)+.18*(fibre(p*26.)-.5));
	// The ewe's dark face and legs retain their pigment across fleece variants.
	if (color.r < .08) { return color; }
	return color * mix(tint, vec3(.092,.077,.064), patch*marking) * (1.0+.33*strand);
}
