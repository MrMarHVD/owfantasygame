shader_type spatial;
render_mode cull_disabled;

uniform float polish : hint_range(0.0, 1.0) = 0.68;

// Material IDs match bake_knight.gd. Values are linear. Use the skinned
// piece's unchanging millimetre UVs for both textile and metal detail.
const vec3 TINT[8] = {
	vec3(0.45,0.50,0.57), vec3(0.86,0.51,0.15), vec3(0.019,0.014,0.012),
	vec3(0.018,0.079,0.235), vec3(0.145,0.156,0.18), vec3(0.123,0.043,0.017),
	vec3(0.095,0.126,0.172), vec3(0.014,0.11,0.39)
};
const float LUSTRE[8] = {0.87,0.85,0.03,0.0,0.76,0.02,0.83,0.38};
const float ROUGH[8] = {0.29,0.255,0.74,0.83,0.46,0.54,0.33,0.15};


float noise_cell(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031,0.1011,0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x+a.y)*a.z);
}


float grain(vec2 st) {
	vec2 p = floor(st);
	vec2 f = smoothstep(vec2(0.0),vec2(1.0),fract(st));
	return mix(mix(noise_cell(p),noise_cell(p+vec2(1,0)),f.x),
			mix(noise_cell(p+vec2(0,1)),noise_cell(p+vec2(1,1)),f.x),f.y);
}


void fragment() {
	int finish = clamp(int(round(COLOR.r * 10.0)),0,7);
	float shade = COLOR.g;
	float variation = grain(UV * 0.052) - 0.5;
	// A few grooves from the raising hammer survive polishing. Filter
	// these slopes in screen space so the surface settles at a distance.
	vec2 hammer = vec2(dFdx(variation), dFdy(variation));
	float span = length(fwidth(UV));
	float detail = 1.0 - smoothstep(0.45,4.0,span);
	float roughness = ROUGH[finish];
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
		shade *= 0.36;
	}
	if (finish == 4) {
		// Stagger rows of interlocking riveted rings.
		vec2 mail = UV / vec2(8.8,5.7);
		mail.x += 0.5 * mod(floor(mail.y),2.0);
		vec2 q = (fract(mail)-0.5)*vec2(1.0,0.72);
		float wire = 1.0-smoothstep(0.047,0.13,abs(length(q)-0.345));
		float shine = smoothstep(0.0,0.3,q.y);
		float visible = 1.0-smoothstep(1.3,6.5,span);
		shade *= mix(0.79,0.23+wire*(0.84+shine*0.7),visible);
		roughness += (1.0-wire) * visible * 0.22;
	} else if (finish == 3 || finish == 5) {
		float weave = sin(4.7*UV.x)*sin(4.7*UV.y);
		shade *= 1.0 + detail * weave * 0.085 + variation * 0.28;
	} else {
		// Hammer marks, burnished high spots, oblique polishing scratches.
		vec2 uv = vec2(UV.x+UV.y*0.2,UV.y-UV.x*0.2);
		float brush = grain(uv*vec2(1.75,0.062))-0.5;
		float wear = smoothstep(0.2,0.41,brush) * detail;
		shade *= 1.0 + variation*0.11 + brush*detail*0.09 + wear*0.2;
		roughness += variation*0.139 + brush*detail*0.126;
		roughness += (0.68-polish)*0.32;
		n = normalize(n + vec3(hammer,0.0)*(0.38-0.22*polish)*detail);
	}
	ALBEDO = TINT[finish] * shade;
	METALLIC = LUSTRE[finish];
	ROUGHNESS = clamp(roughness,0.12,1.0);
	AO = clamp(COLOR.g,0.0,1.0);
	NORMAL = n;
}
