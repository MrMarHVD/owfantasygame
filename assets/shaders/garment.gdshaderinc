// Shared body of the garment shaders (garment_cloth.gdshader, garment_solid.gdshader)
// for meshes baked by tools/clothing/bake_garment.gd. See docs/clothing-pipeline.md.
//
// Vertex data written by the bake:
//   UV       (distance to the piece's free edge in metres, arc length along that edge)
//   UV2      (distance to the nearest sewn seam in metres, length along the seam)
//   COLOR    r = baked cavity/contact occlusion, g = wear, b = per-piece dye shift
//   CUSTOM0  rest-pose model position (xyz)  -> textures stay glued to the deforming cloth
//   CUSTOM1  rest-pose model normal (xyz)    -> stable triplanar blending
//
// Surface detail: CC0 PBR maps (albedo/normal/roughness) projected triplanarly in rest
// space; edge binding, saddle stitching along edges and seams, burnished/worn edges and
// dye variation are procedural, driven by the distances above.

uniform vec3 albedo : source_color = vec3(0.4, 0.25, 0.14);
// Lining colour seen from the inside (FRONT_FACING == false) when use_lining is set.
uniform bool use_lining = false;
uniform vec3 lining_albedo : source_color = vec3(0.5, 0.45, 0.38);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// Texture repeats per metre, and the albedo texture's mean luminance (so only its
// relative detail is used and `albedo` sets the colour).
uniform float texture_scale = 3.0;
uniform float texture_mean_luminance = 0.25;
uniform float texture_contrast : hint_range(0.0, 2.0) = 1.0;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float roughness_texture_amount : hint_range(0.0, 1.0) = 0.5;
uniform float specular : hint_range(0.0, 1.0) = 0.4;
uniform float sheen : hint_range(0.0, 1.0) = 0.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.0;

// Dye variation: large blotches (rest space) and the per-piece shift in COLOR.b.
uniform float dye_variation : hint_range(0.0, 1.0) = 0.15;
uniform float dye_scale = 3.0;
uniform float piece_variation : hint_range(0.0, 1.0) = 0.12;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.7;

// Wear: crests and edges get lighter, drier and rougher (scuffed grain).
uniform vec3 wear_albedo : source_color = vec3(0.55, 0.42, 0.3);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.5;
uniform vec3 grime_albedo : source_color = vec3(0.12, 0.09, 0.07);
uniform float grime_strength : hint_range(0.0, 1.0) = 0.2;

// Edge binding: a darker, burnished band along every free edge, rolled over the edge.
uniform float binding_width = 0.0;
uniform vec3 binding_albedo : source_color = vec3(0.12, 0.07, 0.04);
uniform float binding_roughness : hint_range(0.0, 1.0) = 0.4;

// Saddle stitching: a dashed thread row `stitch_inset` metres in from each free edge and
// a row on each side of every seam (`seam_stitch_offset`). 0 length disables.
uniform vec3 thread_albedo : source_color = vec3(0.62, 0.55, 0.42);
uniform float stitch_length = 0.0;
uniform float stitch_gap = 0.0015;
uniform float stitch_width = 0.0011;
uniform float stitch_inset = 0.006;
uniform float seam_stitch_offset = 0.0045;
uniform float seam_groove_depth : hint_range(0.0, 3.0) = 1.0;
uniform float edge_stitches : hint_range(0.0, 1.0) = 1.0;
uniform float seam_stitches : hint_range(0.0, 1.0) = 1.0;

varying vec3 rest_position;
varying vec3 rest_normal;
varying vec3 model_normal;
varying vec4 garment_data;
varying vec2 edge_data;
varying vec2 seam_data;

void vertex() {
	rest_position = CUSTOM0.xyz;
	rest_normal = normalize(CUSTOM1.xyz + vec3(0.0, 1e-5, 0.0));
	model_normal = NORMAL;
	garment_data = COLOR;
	edge_data = UV;
	seam_data = UV2;
}

vec3 triplanar_weights(vec3 n) {
	vec3 n2 = n * n;
	vec3 w = n2 * n2 * n2;
	return w / max(w.x + w.y + w.z, 1e-5);
}

// One function per sampler (GLSL ES can't pass samplers with different hints to one function).
vec3 triplanar_albedo(vec3 p, vec3 w) {
	return (texture(albedo_texture, p.zy) * w.x + texture(albedo_texture, p.xz) * w.y + texture(albedo_texture, p.xy) * w.z).rgb;
}

float triplanar_roughness(vec3 p, vec3 w) {
	return texture(roughness_texture, p.zy).r * w.x + texture(roughness_texture, p.xz).r * w.y + texture(roughness_texture, p.xy).r * w.z;
}

float triplanar_noise(vec3 p, vec3 w) {
	return texture(detail_noise, p.zy).r * w.x + texture(detail_noise, p.xz).r * w.y + texture(detail_noise, p.xy).r * w.z;
}

// Whiteout-blended triplanar normal map, returned as a rest-space normal.
vec3 triplanar_normal(vec3 p, vec3 n, vec3 w) {
	vec3 tx = texture(normal_texture, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(normal_texture, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(normal_texture, p.xy).xyz * 2.0 - 1.0;
	tx.xy *= normal_strength;
	ty.xy *= normal_strength;
	tz.xy *= normal_strength;
	// Whiteout blend per projection (tangent xy follows the projected axes).
	vec3 nx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	vec3 ny = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	vec3 nz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(nx.zyx * w.x + ny.xzy * w.y + nz.xyz * w.z);
}

// 1 on the thread of a dashed stitch row at distance `inset`, 0 elsewhere (antialiased).
float stitch_row(float distance_to_line, float along, float inset) {
	float period = stitch_length + stitch_gap;
	float across = abs(distance_to_line - inset);
	float aa_across = max(fwidth(distance_to_line), 1e-5);
	float thread = 1.0 - smoothstep(stitch_width * 0.5 - aa_across, stitch_width * 0.5 + aa_across, across);
	float cell = fract(along / period) * period;
	float aa_along = max(fwidth(along), 1e-5);
	float dash = smoothstep(0.0, aa_along, cell) * (1.0 - smoothstep(stitch_length - aa_along, stitch_length, cell));
	// Fade out when a stitch is smaller than a pixel (avoids shimmering).
	float visible = clamp(stitch_length / (aa_along * 3.0) - 0.5, 0.0, 1.0);
	return thread * dash * visible;
}

// Height of the stitch row: raised thread, sunken channel between the holes.
float stitch_height(float distance_to_line, float thread, float inset) {
	float across = (distance_to_line - inset) / (stitch_width * 1.2);
	float channel = exp(-across * across);
	return thread * 0.6 - channel * 0.35;
}

void fragment() {
	vec3 w = triplanar_weights(rest_normal);
	vec3 p = rest_position * texture_scale;
	vec3 tex_albedo = triplanar_albedo(p, w);
	float tex_luminance = dot(tex_albedo, vec3(0.299, 0.587, 0.114));
	float detail = mix(1.0, tex_luminance / max(texture_mean_luminance, 0.01), texture_contrast);
	float tex_roughness = triplanar_roughness(p, w);

	float blotch = triplanar_noise(rest_position * dye_scale, w);
	float grime_noise = triplanar_noise(rest_position * 9.0 + vec3(3.1), w);
	vec3 base = (use_lining && !FRONT_FACING) ? lining_albedo : albedo;
	#ifdef WOVEN_BAND
	// Physical repeat of tunic_weave.py. The yarns follow the garment through folds.
	base *= texture(weave, edge_data / vec2(0.768, 0.192)).rgb;
	#endif
	vec3 color = base * detail;
	color *= 1.0 + (blotch - 0.5) * 2.0 * dye_variation;
	color *= 1.0 + (garment_data.b - 0.5) * 2.0 * piece_variation;

	float wear = clamp(garment_data.g * wear_strength * (0.5 + grime_noise), 0.0, 1.0);
	color = mix(color, wear_albedo * detail, wear);
	// Dirt collects where panels meet and along low hems. Break up the
	// splash line with the dye map rather than another triplanar sample.
	float cavity = 1.0 - garment_data.r;
	float splash = 1.0 - smoothstep(0.12, 0.58, rest_position.y + (blotch - 0.5) * 0.35);
	float grime = grime_strength * smoothstep(0.45, 0.80, grime_noise + 0.17 * cavity + 0.16 * splash)
			* (1.0 - wear);
	color = mix(color, grime_albedo * detail, grime);
	color *= 1.0 - (0.15 * cavity + 0.19 * splash) * (1.0 - metallic);
	float rough = mix(roughness, roughness * (0.5 + tex_roughness), roughness_texture_amount);
	rough = mix(rough, min(rough + 0.25, 1.0), wear);
	rough = mix(rough, 0.82, grime);

	// Edge binding (burnished, darker) and a slight rounded roll over the edge.
	float edge_distance = edge_data.x;
	float height = 0.0;
	if (binding_width > 0.0) {
		float aa = max(fwidth(edge_distance), 1e-5);
		float band = 1.0 - smoothstep(binding_width - aa, binding_width + aa, edge_distance);
		color = mix(color, binding_albedo * detail, band * 0.85);
		rough = mix(rough, binding_roughness, band);
		height -= (1.0 - smoothstep(0.0, binding_width * 0.6, edge_distance)) * 0.8;
		height += band * 0.25;
	}

	// Stitching along free edges and on both sides of every seam.
	float thread = 0.0;
	if (stitch_length > 0.0) {
		if (edge_stitches > 0.0) {
			float row = stitch_row(edge_distance, edge_data.y, stitch_inset);
			thread = row * edge_stitches;
			height += stitch_height(edge_distance, row, stitch_inset) * edge_stitches;
		}
		if (seam_stitches > 0.0) {
			// Cuffs carry a signed coordinate so the stitched join can cross
			// a triangle without depending on the spacing of its vertices.
			float seam_distance = abs(seam_data.x);
			float row = stitch_row(seam_distance, seam_data.y, seam_stitch_offset);
			thread = max(thread, row * seam_stitches);
			height += stitch_height(seam_distance, row, seam_stitch_offset) * seam_stitches;
			// The seam itself: a tight crease where the panels meet.
			float crease = exp(-pow(seam_distance / 0.002, 2.0));
			// Preserve the recessed stitch channel when individual threads
			// become too small to resolve at the normal follow-camera distance.
			float channel = 1.0 - smoothstep(0.0, seam_stitch_offset + 0.003, seam_distance);
			color *= 1.0 - 0.18 * channel * seam_stitches;
			height -= crease * seam_groove_depth;
			color *= 1.0 - crease * 0.35 * seam_stitches;
		}
	}
	color = mix(color, thread_albedo * (0.8 + 0.4 * grime_noise), thread);
	rough = mix(rough, 0.75, thread);

	float ao = mix(1.0, garment_data.r, ao_strength);
	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = metallic;
	SPECULAR = specular;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	SSS_STRENGTH = sss_strength;
	if (sheen > 0.0) {
		// Nap catches the grazing light on raised fibres and worn folds.
		RIM = sheen * ao * clamp(0.7 + 0.28 * detail + 0.48 * wear - grime, 0.35, 1.4);
		RIM_TINT = 0.68;
	}

	// Normal: triplanar map in rest space, its deviation applied to the current normal.
	vec3 perturbed_rest = triplanar_normal(rest_position * texture_scale, rest_normal, w);
	vec3 model_n = normalize(model_normal + (perturbed_rest - rest_normal));
	vec3 view_n = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(model_n, 0.0))).xyz);
	if (!FRONT_FACING) {
		view_n = -view_n;
	}
	// Procedural relief (binding roll, stitches, seam creases) as derivative bump mapping.
	float bump_height = height * 0.0008;
	vec3 dp_dx = dFdx(VERTEX);
	vec3 dp_dy = dFdy(VERTEX);
	float dh_dx = dFdx(bump_height);
	float dh_dy = dFdy(bump_height);
	vec3 r1 = cross(dp_dy, view_n);
	vec3 r2 = cross(view_n, dp_dx);
	float determinant = dot(dp_dx, r1);
	if (abs(determinant) > 1e-12) {
		vec3 gradient = sign(determinant) * (dh_dx * r1 + dh_dy * r2);
		view_n = normalize(abs(determinant) * view_n - gradient);
	}
	NORMAL = view_n;
}
