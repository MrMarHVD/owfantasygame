// Shared body of the character shaders (character.gdshader, character_cloth.gdshader)
// for skinned meshes baked by tools/player/bake_player.gd.
//
// The bake stores each vertex's REST-pose model position in UV (x, y) and
// UV2.x (z). Detail is projected triplanarly in that rest space, so patterns
// stay glued to the cloth/skin while the skeleton deforms the mesh (no UV
// unwrap needed). Surface relief is applied as bump mapping from screen-space
// derivatives, so no tangents are needed either.

uniform vec3 albedo : source_color = vec3(0.7);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float sss_strength : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;
// Multiply albedo by the mesh vertex colour (skin paint: lips, flush, hair roots, stubble).
uniform bool use_vertex_color = false;

uniform sampler2D detail_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// Large-scale colour variation (blotches, wear) and its scale in metres^-1.
uniform float variation_scale = 3.0;
uniform float variation_strength : hint_range(0.0, 1.0) = 0.15;
// Fine relief noise (pores, grain).
uniform float grain_scale = 30.0;
uniform float grain_bump : hint_range(0.0, 4.0) = 0.3;
// Woven threads (cloth). 0 disables.
uniform float weave_frequency = 0.0;
uniform float weave_bump : hint_range(0.0, 4.0) = 0.0;
// Strands running along model Y (hair). 0 disables.
uniform float strand_bump : hint_range(0.0, 4.0) = 0.0;
// Darkens creases/under-side a little (cheap occlusion): fraction by rest height.
uniform float ao_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 rest_position;
varying vec3 blend_weights;

void vertex() {
	rest_position = vec3(UV.x, UV.y, UV2.x);
	vec3 weights = pow(abs(NORMAL), vec3(4.0));
	blend_weights = weights / max(weights.x + weights.y + weights.z, 1e-4);
}

float triplanar_noise(vec3 p, float scale) {
	return texture(detail_noise, p.zy * scale).r * blend_weights.x
		+ texture(detail_noise, p.xz * scale).r * blend_weights.y
		+ texture(detail_noise, p.xy * scale).r * blend_weights.z;
}

float weave_pattern(vec2 coordinates) {
	vec2 cell = coordinates * weave_frequency;
	// Fade the threads out once they get smaller than a pixel to avoid aliasing.
	float fade = clamp(1.5 - length(fwidth(cell)) * 1.2, 0.0, 1.0);
	float warp = abs(sin(cell.x * 3.14159));
	float weft = abs(sin(cell.y * 3.14159));
	float checker = step(0.5, fract((floor(cell.x) + floor(cell.y)) * 0.5));
	return mix(0.5, mix(warp, weft, checker), fade);
}

float triplanar_weave(vec3 p) {
	return weave_pattern(p.zy) * blend_weights.x
		+ weave_pattern(p.xz) * blend_weights.y
		+ weave_pattern(p.xy) * blend_weights.z;
}

void fragment() {
	float variation = triplanar_noise(rest_position, variation_scale);
	float grain = triplanar_noise(rest_position, grain_scale);
	float height = grain * grain_bump;
	if (weave_frequency > 0.0) {
		height += triplanar_weave(rest_position) * weave_bump;
	}
	if (strand_bump > 0.0) {
		vec2 strand_uv = vec2(atan(rest_position.x, rest_position.z) * 0.15, rest_position.y * 0.6);
		height += texture(detail_noise, strand_uv * vec2(18.0, 0.8)).r * strand_bump;
	}

	vec3 color = albedo * (1.0 + (variation - 0.5) * 2.0 * variation_strength);
	if (use_vertex_color) {
		color *= COLOR.rgb;
	}
	color *= 1.0 - (grain - 0.5) * 0.12;
	ALBEDO = color;
	ROUGHNESS = clamp(roughness + (variation - 0.5) * 0.1, 0.0, 1.0);
	SPECULAR = specular;
	SSS_STRENGTH = sss_strength;
	AO = 1.0 - ao_strength * (1.0 - clamp(grain * 1.4, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.3;
	if (rim_strength > 0.0) {
		RIM = rim_strength;
		RIM_TINT = 0.5;
	}

	// Bump mapping from screen-space derivatives (Mikkelsen 2010). The height
	// is in "millimetre-ish" units; scale converts it into view-space metres.
	float bump_height = height * 0.0015;
	vec3 dp_dx = dFdx(VERTEX);
	vec3 dp_dy = dFdy(VERTEX);
	float dh_dx = dFdx(bump_height);
	float dh_dy = dFdy(bump_height);
	vec3 r1 = cross(dp_dy, NORMAL);
	vec3 r2 = cross(NORMAL, dp_dx);
	float determinant = dot(dp_dx, r1);
	if (abs(determinant) > 1e-12) {
		vec3 gradient = sign(determinant) * (dh_dx * r1 + dh_dy * r2);
		NORMAL = normalize(abs(determinant) * NORMAL - gradient);
	}
}
