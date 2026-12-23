shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// CityMesh palette IDs live in the alpha byte. Work in object metres so
// stains stay attached to the moving gate leaves and cloth has a fixed weave.
uniform sampler2D strata : filter_linear_mipmap, repeat_enable;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D linen : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 point;
varying flat vec3 face;

void vertex() {
	point = VERTEX;
	face = NORMAL;
}

void fragment() {
	int id = int(round(COLOR.a * 255.0));
	vec3 dye = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), COLOR.rgb));
	vec3 n = normalize(face);
	bool top = abs(n.y) > 0.7071;
	vec3 u = top ? vec3(0.0, 0.0, 1.0) : normalize(vec3(n.z, 0.0, -n.x));
	vec3 v = top ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec2 p = vec2(dot(point, u), dot(point, v));
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);

	// Broad seep marks cross the different materials. Fine grit breaks up
	// their edges. Soot darkens the upper timber and damp creeps up the feet.
	vec2 plane = p + dot(n, point) * vec2(0.37, -0.21);
	float blotch = texture(strata, plane * 0.24).r;
	float grit = texture(strata, plane * 2.75).r;
	float stain = smoothstep(0.56, 0.71, mix(blotch, grit, 0.25));
	float damp = 1.0 - smoothstep(0.03, 0.45, point.y + 0.44 * (grit - 0.5));
	float dust = clamp(0.24 + 0.9 * (grit - 0.5) + 0.95 * (0.5 - blotch), 0.0, 0.83);
	dust *= mix(0.20, 1.0, smoothstep(0.1, 0.94, n.y));
	vec2 relief;
	float rough = 0.82;
	float metal = 0.0;
	if (id >= 9 && id <= 13) {
		// Split, unvarnished wood with long black grain checks and bleached ridges.
		vec2 scale = vec2(2.25, 0.153);
		vec2 board = (p + float(id) * vec2(0.89, 0.12)) * scale;
		board.x += (blotch - 0.5) * 0.095;
		float split = textureGrad(strata, board, dx * scale, dy * scale).r;
		relief = textureGrad(pores, board, dx * scale, dy * scale).rg * 2.0 - 1.0;
		relief *= vec2(0.61, 0.18);
		float check = 1.0 - smoothstep(0.19, 0.34, split);
		dye *= (0.40 + split * 0.97) * (1.0 - 0.72 * check);
		dye = mix(dye, vec3(0.19, 0.134, 0.095), 0.38 * smoothstep(0.55, 0.83, split));
		rough = 0.67 + 0.26 * grit;
	} else if ((id == 15 || id == 16) && point.y > 0.034) {
		// Iron scale and green-black copper corrosion. Leave polished islands
		// for the firelight to catch on latches and hammer heads.
		relief = textureGrad(pores, p * 1.8, dx * 1.8, dy * 1.8).rg * 2.0 - 1.0;
		float rust = smoothstep(0.39, 0.63, grit * 0.64 + blotch * 0.36 + 0.1 * relief.x);
		vec3 oxide = id == 15 ? vec3(0.057, 0.098, 0.075) : vec3(0.145, 0.038, 0.009);
		dye = mix(dye * 0.71, oxide, rust * 0.85);
		metal = mix(0.91, 0.09, rust);
		rough = mix(0.40, 0.92, rust);
		relief *= 0.16 + 0.27 * rust;
	} else if (id == 14 || id == 19 || id == 27 || point.y <= 0.034) {
		relief = textureGrad(linen, p * 1.95, dx * 1.95, dy * 1.95).rg * 2.0 - 1.0;
		relief *= 0.57;
		dye *= 0.58 + 0.49 * grit;
		// Dyes are rubbed away to the backing along old walkways.
		float rubbed = smoothstep(0.54, 0.77, blotch + (grit - 0.5) * 0.54);
		dye = mix(dye, vec3(0.119, 0.089, 0.066), rubbed * 0.70);
		rough = 0.95;
	} else {
		relief = (textureGrad(pores, p, dx, dy).rg * 2.0 - 1.0) * 0.31;
		dye *= 0.58 + 0.58 * grit;
		if (id == 17) {
			rough = 0.23;
			relief *= 0.17;
		}
	}

	dye *= 1.0 - 0.36 * damp - 0.17 * smoothstep(2.25, 3.1, point.y);
	dye *= mix(vec3(1.0), vec3(0.38, 0.31, 0.27), stain);
	vec3 ash = vec3(0.24, 0.202, 0.154) * (0.60 + 0.56 * grit);
	ALBEDO = mix(dye, ash, dust * 0.64);
	METALLIC = metal * (1.0 - dust);
	ROUGHNESS = mix(rough - damp * 0.12, 0.96, dust);
	vec3 bumped = normalize(n + u * relief.x - v * relief.y);
	NORMAL = mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * (FRONT_FACING ? bumped : -bumped));
}
