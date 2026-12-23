shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/highroad_contact.gdshaderinc"

// R is occlusion at fractured edges, G mineral tint, B distance from soil.
// A marks bare rock, fading to zero in the humus beneath ledge plants.
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D fracture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

vec3 projected(vec2 x, vec2 y, vec2 z, vec3 w) {
	return vec3(0.0, x.yx) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z, 0.0) * w.z;
}

void fragment() {
	// Retain hard shoulders where the smoother cliff faces break away.
	vec3 dx = dFdx(world);
	vec3 dy = dFdy(world);
	vec3 plane = normalize(cross(dx, dy));
	// Project textures with the welded normals. Using triangle normals
	// here switched textures at each diagonal across the rounded lips.
	vec3 n = normalize(face + plane * sign(dot(plane, face)) * 0.13);
	vec3 w = face * face;
	w = w * w * w;
	w /= w.x + w.y + w.z;
	vec4 soil = highroad_contact(world.xz);
	vec2 skew = world.xz + world.y * vec2(0.71, -0.42);
	float stain = texture(macro_noise, skew * 0.0453 + 0.51).r;
	float grain = texture(macro_noise, skew * 0.31).r;
	float trickle = texture(macro_noise, world.xz * 0.39 + world.y * 0.013).r;

	// Project smaller fissures along the tilted sediment beds of the massif.
	const vec3 dip = vec3(-0.15, 1.0, 0.243);
	float bed = dot(world, dip) + (stain - 0.5) * 0.32;
	vec3 q = vec3(world.x, bed, world.z);
	q += vec3(-0.49, 0.0, 0.72) * (stain - 0.5);
	q /= 9.0;
	vec4 fx = texture(fracture, q.zy);
	vec4 fy = texture(fracture, q.xz);
	vec4 fz = texture(fracture, q.xy);
	vec2 seams = fx.ba * w.x + fy.ba * w.y + fz.ba * w.z;
	vec3 joint = projected(fx.rg * 2.0 - 1.0, fy.rg * 2.0 - 1.0, fz.rg * 2.0 - 1.0, w);
	joint.xz += joint.y * dip.xz;

	// Warm iron-rich flanks, cool seepage lines and humid, sheltered bases.
	vec3 p = world * 0.38;
	vec3 rock = texture(stone, p.zy).rgb * w.x
			+ texture(stone, p.xz).rgb * w.y + texture(stone, p.xy).rgb * w.z;
	float value = dot(rock, vec3(0.25, 0.65, 0.1));
	// Mineral bands continue across neighbouring slabs at the same dip.
	float strata = texture(macro_noise, vec2(skew.y * 0.047, bed * 0.59)).r;
	float iron = smoothstep(0.37, 0.82, stain + seams.y - 0.5 + 0.31 * (COLOR.g - 0.5)
			+ 0.63 * (strata - 0.5));
	vec3 tint = mix(vec3(0.68, 0.75, 0.85), vec3(1.35, 1.07, 0.84), iron);
	vec3 base = mix(rock, tint * value, 0.74) * (0.61 + 0.84 * seams.y);
	float foot = 1.0 - smoothstep(0.14, 1.0, COLOR.b + 0.36 * (grain - 0.5));
	float wet = smoothstep(0.34, 0.95, foot * (0.39 + 0.68 * soil.a) + (1.0 - seams.x) * 0.5
			+ 0.72 * (trickle - 0.35) + (stain - 0.5) * 0.46);
	base *= mix(vec3(1.0), vec3(0.39, 0.47, 0.54), wet);
	float lichen = smoothstep(0.04, 0.13, rock.g - rock.b) * smoothstep(0.32, 0.65, grain);
	float moss = smoothstep(0.68, 1.05, n.y + wet * 0.47 + (grain - 0.5) * 0.83
			+ 0.3 * lichen + 0.21 * (seams.y - 0.5));
	base += vec3(0.086, 0.077, 0.028) * lichen;
	vec3 growth = mix(vec3(0.46, 0.57, 0.18), vec3(0.19, 0.32, 0.095), wet);
	base = mix(base, growth * (0.038 + rock.g), 0.94 * moss);
	vec3 humus = mix(vec3(0.28, 0.16, 0.083), growth, smoothstep(0.33, 0.61, grain));
	base = mix(humus * (0.032 + value), base, COLOR.a);

	vec3 slope = joint * 0.68;
	float surface = 0.84;
	float detail = 1.0 - smoothstep(26.0, 68.0, distance(world, CAMERA_POSITION_WORLD));
	if (detail > 0.0) {
		dx *= 0.38;
		dy *= 0.38;
		vec2 x = textureGrad(relief, p.zy, dx.zy, dy.zy).rg;
		vec2 y = textureGrad(relief, p.xz, dx.xz, dy.xz).rg;
		vec2 z = textureGrad(relief, p.xy, dx.xy, dy.xy).rg;
		vec2 unpack = vec2(2.0, -2.0);
		slope += detail * projected((x - 0.5) * unpack, (y - 0.5) * unpack, (z - 0.5) * unpack, w);
		surface = mix(surface, textureGrad(rough, p.zy, dx.zy, dy.zy).r * w.x
				+ textureGrad(rough, p.xz, dx.xz, dy.xz).r * w.y
				+ textureGrad(rough, p.xy, dx.xy, dy.xy).r * w.z, detail);
	}
	float occlusion = COLOR.r * seams.x * (1.0 - 0.36 * foot * soil.r);
	AO = occlusion;
	ALBEDO = base * mix(0.33, 1.0, occlusion);
	ROUGHNESS = clamp(mix(surface - 0.38 * wet, 0.85, moss), 0.27, 0.96);
	SPECULAR = 0.35;
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n + slope - n * dot(n, slope)));
}
