shader_type spatial;
#include "res://assets/shaders/crown_crowd.gdshaderinc"

uniform sampler2D complexion : source_color, filter_linear_mipmap;
uniform sampler2D iris : source_color, filter_linear_mipmap;
uniform sampler2D strands : filter_linear_mipmap, repeat_enable;
uniform sampler2D linen : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 rest;
varying float crop;
varying float style;

void vertex() {
	rest = VERTEX;
	float seed = fract(INSTANCE_CUSTOM.w);
	style = fract(seed * 37.0);
	vec3 cloth_color, skin_color, trim_color;
	vec2 motion = crowd_motion(INSTANCE_CUSTOM, TIME, cloth_color, skin_color, trim_color);
	dye = cloth_color;
	skin = skin_color;
	trim = trim_color;
	float standing = step(2.0, INSTANCE_CUSTOM.w);
	float hip = 0.61 + 0.39 * standing;
	float weight = smoothstep(hip, hip + 0.72, VERTEX.y);
	VERTEX.xy += motion * weight;
	// Vary the line of sight, the width of the jaw and the height of the crop.
	float head = smoothstep(0.51, 0.60, rest.y - hip) * (1.0 - smoothstep(0.12, 0.17, abs(rest.x)));
	float turn = head * ((style - 0.5) * 0.65 + motion.x * 3.8);
	vec2 pivot = vec2(0.0, 0.05 + 0.09 * step(1.0, INSTANCE_CUSTOM.w) * (1.0 - standing));
	VERTEX.xz = pivot + mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * (VERTEX.xz - pivot);
	VERTEX.x *= 1.0 + (seed - 0.45) * head * 0.21;
	crop = COLOR.b * head;
	float nape = 1.0 - smoothstep(-.085,.02,rest.z-pivot.y);
	VERTEX += NORMAL * crop * (style - 0.5) * 0.043;
	VERTEX.y -= crop * nape * smoothstep(.64,.96,style) * .085;
	VERTEX.z += weight * (0.062 * (seed - 0.5) - motion.y * 2.5);
	// Raised arms move about the shoulder, keeping the hand and cuff together.
	float arm = smoothstep(0.14, 0.22, rest.x) * smoothstep(1.44, 1.85, rest.y);
	float wave = sin(TIME * (3.6 + seed * 1.4) + 97.0 * seed);
	VERTEX.xz += standing * arm * vec2(0.045, 0.092) * wave;
}

void fragment() {
	vec3 mask = COLOR.rgb;
	vec3 albedo = dye * mask.r + trim * mask.b;
	if (COLOR.a < 0.5) {
		albedo = texture(iris, UV).rgb * 0.55;
	} else if (mask.g > 0.0) {
		albedo += mask.g * skin * texture(complexion, UV).rgb * 1.74;
	} else {
		// Frayed narrow metallic edging on dyed linen.
		float thread = fract(52.982 * fract(dot(floor(rest * 540.0), vec3(0.067, 0.006, 0.014))));
		float band = UV.y - 1.414 - abs(UV.x) * 0.22;
		float hem = 1.0 - smoothstep(0.003, 0.008, abs(abs(band) - 0.009));
		hem *= step(0.32, style);
		float mantle = smoothstep(-0.003, 0.003, band) * mask.r;
		albedo = mix(albedo, trim * 0.77, mantle);
		albedo = mix(albedo, vec3(0.49, 0.264, 0.066), mask.r * hem * 0.77);
		float weave = texture(linen, UV*3.1 + style).g;
		float fold = sin(UV.x*87.0 + sin(UV.y*12.0 + 8.0*style) * 1.2);
		albedo *= .69 + thread*.15 + weave*.54 + mask.r*fold*.093;
	}
	if (crop > .01) {
		vec2 comb = vec2(rest.x + rest.y*(.31-style),rest.y);
		float strand = texture(strands,comb*vec2(1.38,.56)+style).g;
		float silver = smoothstep(.81,.98,fract(style*21.5));
		albedo = mix(albedo, mix(trim,vec3(.32,.26,.23),silver)*(.24+1.44*strand),crop);
	}
	ALBEDO = albedo;
	ROUGHNESS = 0.86;
	SPECULAR = 0.19;
}
