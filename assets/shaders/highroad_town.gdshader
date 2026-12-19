shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/highroad_contact.gdshaderinc"

uniform sampler2D limestone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mineral_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mineral_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D stains : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D timber_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D timber_rough : filter_linear_mipmap, repeat_enable;
instance uniform vec2 board_axis = vec2(1.0, 0.0);

// CityPaint palette. Keep all opaque finishes in each building's existing batch.
const int TRIM = 3, MARBLE = 4, MORTAR = 5, SLATE = 6, LIGHT_SLATE = 8;
const int CEDAR = 9, BLUE = 13, NAVY = 14, GOLD = 15, IRON = 16, GLASS = 17;
const int LINEN = 19, POTTERY = 20, LEAF = 21, LAVENDER = 27, WATER = 28;
const int COBBLE = 29, CURB = 32, SOIL = 34, BARK = 37;

#include "res://assets/shaders/city_pottery.gdshaderinc"

varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	// The banner and its applique share the same hem weights. Keep the
	// suspension rod fixed while gusts travel between the two towers.
	if (UV.x >= 1.0 && UV.y > 0.0) {
		float gust = sin(TIME * 1.44 - local.x * .31 + UV.y * 2.1);
		float ripple = sin(local.x * 5.3 + UV.y * 6.4 - TIME * 3.3);
		VERTEX.x += UV.y * (.046 + .057 * gust);
		VERTEX.z += UV.y * (.052 * gust + .049 * ripple);
	}
}

void fragment() {
	int id = int(round(255.0 * COLOR.a));
	vec3 color = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + .055) / 1.055, vec3(2.4)),
			step(vec3(.04045), COLOR.rgb));
	vec3 n = normalize(face);
	bool top = abs(n.y) > .7071;
	vec3 u = top ? vec3(board_axis.x, 0., board_axis.y) : normalize(vec3(n.z, 0., -n.x));
	vec3 v = top ? vec3(-board_axis.y, 0., board_axis.x) : vec3(0., 1., 0.);
	vec2 p = vec2(dot(local, u), dot(local, v));
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 relief = vec2(0.);
	float rough = .82;
	float metal = 0.;
	float cavity = 1.;
	vec3 world = (MODEL_MATRIX * vec4(local, 1.)).xyz;
	vec4 contact = highroad_contact(world.xz);
	bool paving = (id >= COBBLE && id <= CURB);
	bool roof = id >= SLATE && id <= LIGHT_SLATE;
	if (id >= BISQUE && id <= INK) {
		pottery(id, local, n, limestone, .36, color, rough, relief);
	} else if (id <= LIGHT_SLATE || paving || id == POTTERY || id == SOIL) {
		// Fine fissures in cut stone and larger patches of damp plaster
		// crossing consecutive blocks. Rain leaves much longer vertical runs.
		float freq = paving ? .94 : .57;
		vec2 uv = p * vec2(freq, -freq) + float(id) * vec2(.329, .617);
		vec2 scale = vec2(freq, -freq);
		vec3 pore = textureGrad(limestone, uv, dx * scale, dy * scale).rgb;
		vec2 tilt = textureGrad(mineral_normal, uv, dx * scale, dy * scale).rg;
		float grit = textureGrad(mineral_rough, uv, dx * scale, dy * scale).r;
		vec2 soak = top ? vec2(.176, .204) : vec2(.31, -.118);
		vec3 stain = textureGrad(stains, p * soak, dx * soak, dy * soak).rgb;
		float speckle = clamp(pore.g / .36, .32, 1.68);
		float shadow = 1. - smoothstep(.03, .245, stain.g);
		float worn = smoothstep(.021, .085, stain.g - stain.b + (1. - speckle) * .052);
		float low = 1. - smoothstep(.0, 1.05, local.y + .34 * (speckle - 1.) - shadow * .39);
		color *= mix(vec3(speckle), pore * vec3(1.55, 2.78, 5.62), .23);
		relief = (tilt - vec2(.538, .541)) * 1.72;
		rough = grit * .88;
		if (paving) {
			float joint = 1. - smoothstep(-.018, .002, local.y + (speckle - 1.) * .012);
			joint = mix(joint, 1. - smoothstep(.65, .995, abs(n.y)), smoothstep(60., 64., local.z));
			float pool = smoothstep(.64, 1.21, .73 * shadow + .55 * contact.a + joint * .61);
			float moss = smoothstep(.55, .92, joint * .58 + .52 * worn + .29 * shadow);
			color *= mix(1., .61, pool) * (1. - .19 * shadow);
			color = mix(color, vec3(.06, .076, .021) * speckle, moss * .8);
			rough = mix(rough * .78, .17, pool) + .22 * moss;
			relief *= .89 - .53 * pool;
			cavity -= .4 * joint;
		} else if (roof) {
			float growth = smoothstep(.66, 1.14, .76 * shadow + .39 * worn + .19 * (1. - speckle)) * max(n.y, 0.);
			color *= mix(.59, 1., abs(n.y));
			color = mix(color, vec3(.105, .124, .041), growth);
			relief *= vec2(.39, .85);
			rough = mix(grit * .54, .9, growth);
		} else if (id == POTTERY) {
			relief *= .24;
			rough *= .49;
		} else if (id == SOIL) {
			color *= .49 + stain.g;
		} else {
			float face_age = id == TRIM || id == MARBLE ? .56 : 1.;
			float water = low * (.41 + .48 * contact.a + .29 * shadow);
			float moss = smoothstep(.74, 1.2, .49 * worn + .39 * shadow + .49 * low + .19 * max(n.y, 0.));
			color *= mix(vec3(1.), vec3(.57, .48, .40), shadow * face_age);
			color *= mix(vec3(1.), vec3(.43, .48, .46), water);
			color = mix(color, vec3(.083, .096, .03) * speckle, moss * face_age);
			cavity -= .24 * low + .13 * shadow;
			rough = mix(.41, rough, face_age) - .17 * water;
			relief *= .76 * face_age;
			if (id == MORTAR) {
				rough = .94;
				color *= .53;
				cavity *= .55;
			}
		}
	} else if ((id >= CEDAR && id <= BLUE) || id == BARK) {
		vec2 scale = vec2(1.42, -.80);
		vec2 uv = p * scale + float(id) * vec2(.29, .43);
		vec3 rings = textureGrad(timber, uv, dx * scale, dy * scale).rgb;
		relief = (textureGrad(timber_normal, uv, dx * scale, dy * scale).rg - .49) * 1.21;
		rough = textureGrad(timber_rough, uv, dx * scale, dy * scale).r;
		if (id == BLUE) {
			float flakes = smoothstep(.62, .76, rough - rings.g * .26);
			color = mix(color, vec3(.27, .16, .077), flakes);
			relief *= .68;
		}
		color *= clamp(.48 + rings.g * 3.5, .38, 1.65);
		rough += .077;
	} else if (id == GLASS || id == IRON || id == GOLD) {
		float stain = textureGrad(stains, p, dx, dy).g;
		relief = textureGrad(mineral_normal, p, dx, dy).rg - .54;
		if (id == GLASS) {
			// Sky mirrored above warm reflected stone on uneven blown glass.
			vec3 bounce = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
			float sky = smoothstep(.01, .45, bounce.y + relief.y * .14);
			color *= mix(vec3(.66, .42, .23), vec3(.97, 1.18, 1.6), sky);
			rough = .105 + max(.0, .25 - stain) * .5;
			relief *= .10;
			SPECULAR = .78;
		} else {
			float oxide = 1. - smoothstep(.033, .207, stain);
			vec3 corrosion = id == GOLD ? vec3(.081, .117, .067) : vec3(.161, .061, .024);
			color = mix(color, corrosion, oxide * .68);
			rough = mix(id == GOLD ? .28 : .46, .76, oxide);
			metal = .92 - .57 * oxide;
			relief *= .35;
		}
	} else if (id == LINEN || id == NAVY) {
		float thread = 1. - smoothstep(.001, .005, max(length(dx), length(dy)));
		color *= .84 + textureGrad(stains, p, dx, dy).g + thread * .14 * sin(p.x * 1100.) * sin(p.y * 1100.);
	} else if (id == WATER) {
		relief = textureGrad(mineral_normal, p * .87 + TIME * vec2(.017, .029), dx * .87, dy * .87).rg - .54;
		rough = .12;
	} else if (id >= LEAF && id <= LAVENDER) {
		color *= .74 + textureGrad(stains, p, dx, dy).g;
		BACKLIGHT = color * .39;
		rough = .63;
	}
	float occlusion = contact.r * (1. - smoothstep(.02, .43, world.y));
	vec3 bump = relief.x * u - relief.y * v;
	n = normalize(n + bump - n * dot(n, bump));
	NORMAL = mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * (FRONT_FACING ? n : -n));
	ALBEDO = color * (1. - .22 * occlusion);
	ROUGHNESS = clamp(rough, .075, .99);
	METALLIC = metal;
	AO = max(.18, cavity * (1. - .48 * occlusion));
}
