shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/bark_relief.gdshaderinc"

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fibres : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color;
varying vec3 site;
varying vec3 facing;

void vertex() {
	site = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	facing = NORMAL;
}

// A root turns from a vertical wall into a horizontal runner. Keep all
// three projections in metres even on the tightest bend.
vec3 scan(sampler2D source, vec3 p, vec3 w, vec3 dx, vec3 dy) {
	vec3 value = vec3(0.);
	if (w.x > 0.) {
		value += textureGrad(source, p.zy, dx.zy, dy.zy).rgb * w.x;
	}
	if (w.y > 0.) {
		value += textureGrad(source, p.xz, dx.xz, dy.xz).rgb * w.y;
	}
	if (w.z > 0.) {
		value += textureGrad(source, p.xy, dx.xy, dy.xy).rgb * w.z;
	}
	return value;
}

void fragment() {
	vec3 weights = facing * facing;
	weights *= weights;
	// Vertical boles rarely need the overhead projection. Drop axes
	// contributing less than one part in 512 and renormalise the rest.
	weights *= step(vec3(dot(weights, vec3(1.)) / 512.), weights);
	weights /= max(.0001, weights.x + weights.y + weights.z);
	vec3 sx = dFdx(site);
	vec3 sy = dFdy(site);
	vec3 weather = scan(moss, site * .157, weights, sx * .157, sy * .157);
	vec3 pad = scan(moss, site * 1.04, weights, sx * 1.04, sy * 1.04);
	vec3 grain;
	vec3 plates;
	vec3 wood;
	float visibility = 1.;
	if (COLOR.g > .5) {
		const vec3 scale = vec3(.83, .63, .83);
		vec3 pos = site * scale;
		plates = scan(bark_albedo, pos, weights, sx * scale, sy * scale);
		grain = scan(bark_normal, pos, weights, sx * scale, sy * scale);
		wood = scan(fibres, pos * .39, weights, sx * scale * .39, sy * scale * .39);
	} else {
		// Vertical fissures take a different course on each side. A second
		// sample at a wider pitch interrupts the periodic bark plates.
		vec2 uv = UV + vec2(.045 * sin(site.y * .72 + site.x), .27 * sin(site.z * 1.4 + site.y * .39));
		vec2 dx = dFdx(uv);
		vec2 dy = dFdy(uv);
		vec3 relief = bark_surface(uv, dx, dy, bark_ray(VIEW, NORMAL, TANGENT, BINORMAL), bark_detail(VERTEX));
		float break_up = smoothstep(.035, .23, weather.g);
		plates = mix(textureGrad(bark_albedo, uv, dx, dy).rgb, texture(bark_albedo, UV2).rgb, break_up * .57);
		grain = textureGrad(bark_normal, uv, dx, dy).rgb;
		grain.rg += relief.xy;
		wood = texture(fibres, UV2 * vec2(1., 1.89)).rgb;
		visibility = relief.z;
	}
	float groove = smoothstep(.06, .24, wood.g + plates.g * .32);
	float red = smoothstep(.24, .81, COLOR.b * .75 + wood.r);
	vec3 cedar = mix(vec3(.30, .26, .22), tint, red);
	vec3 base = (plates * .72 + wood * .28) * cedar * (.53 + .56 * groove);

	// Sheltered ledges hold moss. Leave the near-vertical flanks as
	// exposed, moisture-darkened bark, with flecks of lichen in recesses.
	float moisture = COLOR.r;
	float growth = .22 * moisture + .29 * max(0., facing.y) + pad.g + .92 * weather.g - .43 * wood.g;
	float carpet = smoothstep(.46, .65, growth) * (.13 + .87 * moisture);
	float lichen = smoothstep(.24, .39, pad.g + plates.g * .16) * smoothstep(.10, .36, moisture);
	base = mix(base, pad * vec3(.71, .84, .62), .68 * lichen);
	base *= 1. - .32 * moisture;
	ALBEDO = mix(base, pad * vec3(.47, .72, .28), carpet) * mix(.50, 1., COLOR.a);
	if (carpet > 0.) {
		grain = mix(grain, scan(moss_normal, site * 1.04, weights, sx * 1.04, sy * 1.04), carpet);
	}
	NORMAL_MAP = clamp(grain, vec3(0.), vec3(1.));
	NORMAL_MAP_DEPTH = mix(1.68, 1.08, carpet);
	ROUGHNESS = mix(.89 - .28 * moisture, .98, carpet);
	AO = COLOR.a * mix(visibility, 1., carpet);
	AO_LIGHT_AFFECT = .54;
	SPECULAR = .24;
}
