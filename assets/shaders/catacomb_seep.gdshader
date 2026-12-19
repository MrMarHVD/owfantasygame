shader_type spatial;
render_mode depth_draw_never, ambient_light_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/catacomb_seep.gdshaderinc"

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform sampler2D bed_depth : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform vec3 hearth_a = vec3(0.0, -1.0, 0.0);
instance uniform vec3 hearth_b = vec3(0.0, -1.0, 0.0);
instance uniform float phase = 0.0;
instance uniform bool fissure = false;
varying vec3 point;

void vertex() {
	point = VERTEX;
}

// A short packet of ripples expands at each impact. The two drips have
// different periods and remain still for most of each cycle.
vec2 ripple(vec2 delta, float age) {
	float r = length(delta);
	float crest = r - 0.58 * age;
	float envelope = exp(-88.0 * crest * crest - 2.33 * age);
	return delta / max(0.018, r) * cos(66.0 * crest) * envelope * 0.083;
}

// Intersect the reflected ray with each column of fire. Test distance
// in metres so the reflection narrows as the camera draws away.
vec3 fire(vec3 ray, vec3 flame, float beat) {
	vec3 offset = flame - point;
	float t = max(0.0, dot(ray, offset));
	vec3 miss = ray * t - offset;
	miss.y *= 0.56;
	float dist = dot(miss, miss);
	float intensity = exp(-dist * 18.0) + 0.082 * exp(-dist * 1.5);
	float flicker = 0.91 + 0.064 * sin(6.3 * TIME + beat) + 0.035 * sin(19.8 * TIME + beat);
	return vec3(2.2, 0.82, 0.27) * intensity * flicker * step(0.0, flame.y);
}

void fragment() {
	vec2 pos = point.xz;
	float edge = seep_edge(pos, field);
	vec3 eye = VIEW * mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	float footprint = max(length(dFdx(pos)), length(dFdy(pos)));
	float grain = texture(field, pos * 1.2 + vec2(TIME * 0.013, 0.0)).r;
	if (edge > 1.13) {
		discard;
	}
	// Reversed-Z depth recovers the actual underfoot cracks. The sheet
	// reaches into open seams and thins out over the rounded stone edges.
	float z = textureLod(bed_depth, SCREEN_UV, 0.0).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float path = max(0.0, VERTEX.z - bed.z / max(bed.w, 0.000001)) / max(VIEW.z, 0.04);
	float depth = path * max(eye.y, 0.06);
	float joint = smoothstep(0.005, 0.035, depth);
	float damp = 1.0 - smoothstep(0.84, 1.0, edge - joint * 0.13);
	float film = damp * smoothstep(0.0001, 0.003, depth);
	vec2 delta = pos - seep.xy;
	vec2 slope = ripple(delta, mod(TIME + phase, 4.06));
	slope += ripple(delta - seep.zw * vec2(-0.29, 0.24), mod(TIME + phase * 1.87, 6.24));
	slope += (grain - 0.5) * vec2(0.014, -0.009);
	slope *= 1.0 - smoothstep(0.019, 0.085, footprint);
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 ray = reflect(-eye, n);
	float fresnel = pow(1.0 - clamp(dot(eye, n), 0.0, 1.0), 5.0);
	// A room-sized environment approximation avoids a second scene pass.
	// Repeat the split vault as a dim silhouette and reflect the open
	// western shaft only in galleries that actually have a fissure.
	vec2 roof = pos + ray.xz * (6.2 / max(ray.y, 0.12));
	float stone = textureLod(field, roof * 0.26, 3.0).r;
	vec3 image = vec3(0.022, 0.030, 0.038) * (0.42 + stone);
	if (fissure) {
		vec2 slit = (roof - vec2(-3.4, 0.0)) * vec2(1.33, 0.56);
		image += vec3(0.68, 0.62, 0.49) * exp(-dot(slit, slit) * 1.9);
	}
	image += fire(ray, hearth_a, 1.3) + fire(ray, hearth_b, 5.7);
	ALBEDO = vec3(0.012, 0.019, 0.017) * (0.96 - 0.42 * joint);
	EMISSION = image * (0.36 + fresnel * 0.64);
	NORMAL = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * n;
	ROUGHNESS = 0.125 + 0.054 * grain + 0.21 * (1.0 - damp);
	SPECULAR = 0.36;
	ALPHA = film * clamp(0.25 + 5.4 * path + 0.66 * fresnel, 0.0, 0.94);
}
