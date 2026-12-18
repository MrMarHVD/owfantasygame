shader_type spatial;
render_mode cull_disabled;

uniform float polish : hint_range(0.0, 1.0) = 0.68;

// Finishes follow tools/clothing/soldier/forge.gd. UVs are rest millimetres.
const vec3 TINT[11] = {
	vec3(0.57,0.51,0.46), vec3(0.78,0.43,0.148), vec3(0.035,0.014,0.007),
	vec3(0.076,0.105,0.14), vec3(0.196,0.152,0.112), vec3(0.105,0.047,0.022),
	vec3(0.125,0.097,0.074), vec3(0.82,0.449,0.142), vec3(0.13,0.060,0.029),
	vec3(0.051,0.037,0.033), vec3(0.139,0.062,0.027)
};
const float LUSTRE[11] = {0.82,0.78,0.02,0.53,0.72,0.03,0.78,0.29,0.0,0.0,0.0};
const float ROUGH[11] = {0.33,0.28,0.73,0.43,0.46,0.54,0.36,0.44,0.78,0.9,0.76};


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
	int finish = clamp(int(round(COLOR.r * 10.0)),0,10);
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
	} else if (finish == 2 || finish == 5 || finish >= 7) {
		vec2 yarn = vec2(UV.x + 0.13 * UV.y, UV.y - 0.13 * UV.x);
		float weave = sin(4.7*yarn.x)*sin(4.7*yarn.y);
		if (finish == 5) {
			weave = grain(yarn * 1.54) - 0.5;
			roughness += weave * 0.24;
		} else if (finish == 8 && UV.y < 0.0) {
			// The seam follows the same diagonal as the raised sleeve panels.
			vec2 lattice = vec2(UV.x / 90.0, (UV.y + 372.0) / 72.0);
			vec2 ridges = abs(fract(vec2(lattice.x+lattice.y,lattice.x-lattice.y)+0.5)-0.5);
			float seam = 1.0 - smoothstep(0.008, 0.054, min(ridges.x, ridges.y));
			float thread = smoothstep(0.22, 0.62, sin(UV.y*1.43));
			shade *= 1.0 - (0.45 - 0.3*thread*detail)*seam*(1.0-smoothstep(3.0,17.0,span));
		} else if (finish == 9) {
			float twill = sin((yarn.x + yarn.y) * 0.67) * sin((yarn.x - yarn.y) * 0.67);
			shade *= 1.0 + 0.074 * twill * detail;
		}
		shade *= 1.0 + detail * weave * 0.085 + variation * 0.28;
	} else {
		// Hammer marks, burnished high spots, oblique polishing scratches.
		vec2 uv = vec2(UV.x+UV.y*0.2,UV.y-UV.x*0.2);
		float brush = grain(uv*vec2(1.75,0.062))-0.5;
		float wear = smoothstep(0.2,0.41,brush) * detail;
		float scratch = abs(grain(uv * vec2(0.073, 0.16)) - 0.47);
		shade += (1.0 - smoothstep(0.0, 0.034, scratch)) * 0.13 * detail;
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
