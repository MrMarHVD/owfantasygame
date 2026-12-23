shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/ocopton_flow.gdshaderinc"

uniform sampler2D weave : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 dye : source_color;
uniform float roughness;
uniform float metal;
uniform float specular;
uniform bool strands;
varying float shade;
uniform bool tassels;

// Rotation in the model's XZ plane, positive about Godot's Y axis.
mat2 swivel(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, -s), vec2(s, c));
}

void vertex() {
	vec3 p = VERTEX;
	float t = air.w;
	float charge = pulse.x;
	float life = 1.0 - pulse.y;
	float lift = inertia.z * inertia.z;
	mat2 turn;
	shade = 0.;
	if (strands) {
		// Pin the scalp to the skull. The locks resting on the collar
		// follow the torso sooner than those fanning behind the shoulders.
		vec2 neck = vec2(0., .053);
		float reach = length(p - vec3(0., 1.95, neck.y));
		float loose = smoothstep(.135, .88, reach) * life;
		float exposed = 1. - .68 * smoothstep(.015, .2, p.z);
		float lag = mix(inertia.x, inertia.y, .48 * loose);
		turn = swivel(loose * ((.35 + .48 * exposed) * lag - .68 * inertia.w));
		// The hair mesh inherits the head turn. Transform the air into
		// that frame too, keeping a gust flowing in one world direction.
		vec2 wind = swivel(-inertia.w) * air.xz;
		float wave = sin(2.72 * t - 6.2 * reach + 3.9 * p.x + .65 * sin(.89 * t));
		float ripple = sin(5.8 * t - 11.4 * reach - 9.5 * p.x + 4.2 * p.z);
		vec2 drift = wind * .024 + vec2(wave, .42 * ripple) * (.056 + .028 * charge);
		drift.x += .016 * ripple;
		VERTEX.xz = neck + turn * (p.xz - neck) + loose * exposed * drift;
		VERTEX.y += loose * exposed * (.024 * ripple + .032 * wave + .04 * charge + .063 * lift);
	} else {
		// Stitched edges and the train share a single distortion field,
		// with the weight of the sash pinning the front of the robe.
		float drop = smoothstep(0., 1.2, 1.14 - p.y);
		float radius = length(p.xz);
		vec2 seam = max(vec2(1.6 - p.y, radius - .22), vec2(0.));
		float edge = smoothstep(0., 1.35, length(seam));
		float free = mix(drop, edge, smoothstep(.19, .69, radius)) * life;
		float mantle = smoothstep(.12, .55, radius - .45 * p.z);
		shade = nightfall(p) * max(drop, mantle) * smoothstep(0., .41, 1.7 - p.y);
		// A turn propagates from the waist down. The train swings
		// further than the underskirt and rises on the trailing side.
		float lag = mix(inertia.x, inertia.y, .4 + .48 * drop) * (.68 + .18 * mantle);
		float travel = 1.61 - p.y + .46 * radius;
		float gust = sin(1.92 * t - 3.44 * travel + 2.35 * p.x + .74 * sin(.71 * t + p.z));
		float ripple = sin(4.27 * t - 6.9 * travel + 6.6 * p.x - 2.2 * p.z);
		turn = swivel(free * (lag + .105 * gust + .032 * ripple));
		vec2 train = turn * p.xz;
		VERTEX.xz = train + free * (.046 * air.xz + (.084 * charge + .048 * lift) * train);
		float bank = .062 * lift + .059 * inertia.z * p.x;
		VERTEX.y += free * (bank + .024 * ripple + .041 * gust + .008 * length(air.xz) + .068 * charge);
		if (tassels) {
			float length_free = smoothstep(.0, .33, 1.11 - p.y);
			VERTEX.xz += length_free * life * vec2(.031 * gust + .094 * inertia.x, .019 * (1. + ripple));
		}
	}
	NORMAL.xz = turn * NORMAL.xz;
	TANGENT.xz = turn * TANGENT.xz;
	BINORMAL.xz = turn * BINORMAL.xz;
}

void fragment() {
	vec3 cloth = dye.rgb * texture(weave, UV).rgb;
	if (strands) {
		cloth *= COLOR.rgb;
		RIM = .27;
		RIM_TINT = .85;
	} else {
		NORMAL_MAP = texture(relief, UV).rgb;
	}
	ALBEDO = cloth * mix(vec3(1.), vec3(.12, .1, .23), shade);
	ROUGHNESS = roughness;
	METALLIC = metal;
	SPECULAR = specular;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
