shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/bark_relief.gdshaderinc"

uniform vec2 sink_range;
uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D duff : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 soil;
varying float top;

void vertex() {
	soil = VERTEX.xz;
	top = NORMAL.y;
	// Sink the tips first, leaving the main buttress until the last few metres.
	float distance_to_eye = distance(VERTEX, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	VERTEX.y -= 1.9 * smoothstep(sink_range.x, sink_range.y, distance_to_eye);
}

void fragment() {
	// Above the root flare, carry the photographed cracks through from
	// the same tree. Below it the scan follows each individual fork.
	float collar = smoothstep(.06, .85, COLOR.r);
	vec2 along = UV;
	vec2 shoulder = UV2;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 sx = dFdx(UV2);
	vec2 sy = dFdy(UV2);
	float detail = bark_detail(VERTEX) * smoothstep(0.0, 0.06, COLOR.b);
	vec2 ray = bark_ray(VIEW, NORMAL, TANGENT, BINORMAL);
	// V travels outwards on the fork and upwards on the trunk projection.
	vec3 fork_relief = bark_surface(along, dx, dy, ray, collar < 1.0 ? detail : 0.0);
	vec3 stem_relief = bark_surface(shoulder, sx, sy, ray * vec2(1.0, -1.0), collar > 0.0 ? detail : 0.0);
	vec3 grain = mix(textureGrad(bark_albedo, along, dx, dy).rgb,
			textureGrad(bark_albedo, shoulder, sx, sy).rgb, collar);
	vec3 cushion = texture(moss, soil * .93).rgb;
	float moisture = COLOR.g * (1.0 - .67 * COLOR.b);
	float shelter = .23 * moisture + .19 * max(0., top);
	float cover = smoothstep(.30, .55, shelter + .91 * cushion.g - .48 * grain.g);
	cover *= 1.0 - collar * .89;
	// Project the same bed of fallen leaves as the terrain over the buried
	// edges. Small fragments of leaf litter break the line of root and soil.
	vec3 litter = texture(duff, soil * .244).rgb;
	float edge = smoothstep(.0, .075, COLOR.b + .055 * (grain.g - litter.g));
	vec3 wood = grain * tint * (1.0 - .35 * moisture);
	vec3 bark = mix(wood, cushion * vec3(.44, .68, .31), cover);
	ALBEDO = mix(litter * vec3(.48, .39, .31), bark, edge);
	vec3 grain_normal = textureGrad(bark_normal, along, dx, dy).rgb;
	vec3 shoulder_normal = textureGrad(bark_normal, shoulder, sx, sy).rgb;
	grain_normal.rg += fork_relief.xy;
	shoulder_normal.rg += stem_relief.xy;
	shoulder_normal.g = 1.0 - shoulder_normal.g;
	NORMAL_MAP = clamp(mix(grain_normal, shoulder_normal, collar), vec3(0.0), vec3(1.0));
	NORMAL_MAP_DEPTH = (1.46 - .81 * cover) * mix(.45, 1., edge);
	ROUGHNESS = mix(.82 - .28 * moisture, .95, cover);
	float visibility = mix(fork_relief.z, stem_relief.z, collar);
	AO = COLOR.a * mix(.58, 1., edge) * mix(visibility, 1.0, cover);
	AO_LIGHT_AFFECT = .36;
	SPECULAR = .27;
}
