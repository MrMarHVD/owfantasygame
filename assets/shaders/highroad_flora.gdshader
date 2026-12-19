shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/foliage_wind.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool distant = false;
uniform float fade_end = 56.0;
uniform float detail_end = 10.5;
varying flat float transition;
varying float shade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float range_m = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	transition = smoothstep(detail_end * 0.72, detail_end, range_m);
	float fade = 1.0;
	float tint = fract(sin(dot(root.xz, vec2(37.8, 13.2))) * 23875.3);
	if (distant) {
		// Three orthographic views share the same root, wind and orientation as the mesh.
		float species = INSTANCE_CUSTOM.w;
		UV = (UV + vec2(mod(species, 2.0) * 3.0, floor(species * 0.5))) / 6.0;
		VERTEX += INSTANCE_CUSTOM.xyz;
		// The horizontal view is for looking down on the colony.
		vec3 sight = normalize(MAIN_CAM_INV_VIEW_MATRIX[3].xyz - root);
		float facing = abs(dot(normalize(mat3(MODEL_MATRIX) * NORMAL), sight));
		float cutoff = NORMAL.y > 0.5 ? 0.58 : 0.15;
		fade = 1.0 - smoothstep(fade_end * 0.76, fade_end, range_m);
		if (transition <= 0.0 || facing < cutoff) {
			fade = 0.0;
		}
	} else if (transition >= 1.0) {
		fade = 0.0;
	}
	float height = max(0.0, VERTEX.y);
	float rise = height * length(MODEL_MATRIX[1].xyz);
	shade = mix(0.49, 1.0, smoothstep(0.0, 0.18, rise));
	COLOR.rgb *= mix(vec3(0.87, 0.94, 1.03), vec3(1.13, 1.05, 0.84), tint);
	if (fade <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		vec2 bend = vec2(height * smoothstep(0.0, 0.46, rise) * 0.145, 0.0);
		vec4 branch = vec4(smoothstep(0.03, 0.68, rise) * 0.46, 0.0, tint, 1.0);
		VERTEX = wind_position(VERTEX, NORMAL, branch, bend, MODEL_MATRIX, TIME, 1.0 - transition) * fade;
	}
}

void fragment() {
	// Complementary screen-door coverage keeps the transition in the opaque pass.
	float dither = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
	if (distant != (dither < transition)) {
		discard;
	}
	vec3 pigment = COLOR.rgb;
	if (distant) {
		vec4 texel = texture(atlas, UV);
		if (texel.a < 0.35) {
			discard;
		}
		pigment *= texel.rgb;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float leaf = smoothstep(0.0, 0.06, pigment.g - max(pigment.r, pigment.b));
	ALBEDO = pigment * mix(1.0, 0.84, leaf);
	AO = shade;
	AO_LIGHT_AFFECT = 0.42;
	ROUGHNESS = mix(0.66, 0.78, leaf);
	SPECULAR = 0.18;
	BACKLIGHT = ALBEDO * mix(0.44, 0.28, leaf);
}
