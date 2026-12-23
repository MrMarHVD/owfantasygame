shader_type spatial;
// The opaque scene already contains atmospheric extinction.
render_mode depth_draw_never, ambient_light_disabled, fog_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/catacomb_seep.gdshaderinc"

uniform vec2 secondary_drip;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform sampler2D bed_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
instance uniform vec3 hearth_a = vec3(0.0, -1.0, 0.0);
instance uniform vec3 hearth_b = vec3(0.0, -1.0, 0.0);
instance uniform vec2 flicker_phase = vec2(0.0);
instance uniform float phase = 0.0;
instance uniform vec3 skylight = vec3(0.0);
varying vec3 point;

void vertex() {
	point = VERTEX;
}

// A leading crest outruns the short capillary waves behind each falling drop.
vec2 ripple(vec2 delta, float age) {
	float r = length(delta);
	float crest = r - 0.61 * age;
	float tail = r - 0.42 * age;
	float wave = cos(72.0 * crest) * exp(-135.0 * crest * crest);
	wave += 0.47 * cos(114.0 * tail) * exp(-97.0 * tail * tail);
	return delta / max(0.018, r) * wave * exp(-2.17 * age) * 0.084;
}

// Flames are transparent and absent from the opaque scene copy.
vec3 fire(vec3 ray, vec3 flame, float beat) {
	vec3 offset = flame - point;
	float t = max(0.0, dot(ray, offset));
	vec3 miss = ray * t - offset;
	miss.y *= 0.56;
	float dist = dot(miss, miss);
	float intensity = exp(-dist * 29.0) + 0.082 * exp(-dist * 1.5);
	float clock = TIME + beat;
	float flicker = 1.0 + 0.063 * sin(6.3 * clock) + 0.035 * sin(19.8 * clock);
	return vec3(5.2, 1.94, 0.65) * intensity * flicker * step(0.0, flame.y);
}

float coverage(vec2 uv) {
	vec2 border = min(uv, 1.0 - uv);
	return smoothstep(0.0, 0.048, min(border.x, border.y));
}

vec3 opaque_position(vec2 uv, mat4 inverse_projection) {
	float z = textureLod(bed_depth, uv, 0.0).r;
	vec4 p = inverse_projection * vec4(uv * 2.0 - 1.0, z, 1.0);
	return p.xyz / max(p.w, 0.000001);
}

// Bracket the first crossing in camera space, then refine only the hit.
// Rejected discontinuities and offscreen samples fall back to the vault.
vec4 reflection(vec3 origin, vec3 ray, mat4 projection, mat4 inverse_projection) {
	vec4 start = projection * vec4(origin, 1.0);
	vec4 step_clip = projection * vec4(ray, 0.0);
	float low = 0.0;
	float high = 0.085;
	for (int i = 0; i < 13; i++) {
		vec4 clip = start + step_clip * high;
		vec2 uv = 0.5 + 0.5 * clip.xy / max(clip.w, 0.001);
		if (clip.w < 0.001 || coverage(uv) == 0.0) {
			break;
		}
		float gap = opaque_position(uv, inverse_projection).z - (origin.z + ray.z * high);
		if (gap >= 0.0) {
			for (int j = 0; j < 4; j++) {
				float mid = (low + high) * 0.5;
				vec4 probe = start + step_clip * mid;
				vec2 next_uv = 0.5 + 0.5 * probe.xy / probe.w;
				float diff = opaque_position(next_uv, inverse_projection).z - (origin.z + ray.z * mid);
				if (diff >= 0.0) {
					high = mid;
					uv = next_uv;
					gap = diff;
				} else {
					low = mid;
				}
			}
			float trust = 1.0 - smoothstep(0.022, 0.055 + 0.032 * high, gap);
			trust *= coverage(uv) * smoothstep(0.04, 0.20, high) * (1.0 - smoothstep(9.0, 13.0, high));
			return vec4(textureLod(scene, uv, 0.0).rgb, trust);
		}
		low = high;
		high *= 1.52;
	}
	return vec4(0.0);
}

void fragment() {
	vec2 pos = point.xz;
	float edge = seep_edge(pos, field);
	mat3 to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 eye = VIEW * to_view;
	float footprint = max(length(dFdx(pos)), length(dFdy(pos)));
	float grain = texture(field, pos * 1.2 + vec2(TIME * 0.013, 0.0)).r;
	float drift = texture(field, pos.yx * 0.64 - vec2(0.0, TIME * 0.021)).r;
	// Capillary curl follows the irregular meniscus, including small islands.
	vec3 bed = opaque_position(SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth = max(0.0, dot(VERTEX - bed, to_view[1]));
	float joint = smoothstep(0.005, 0.035, depth);
	float rim = edge - joint * 0.13;
	vec2 grad = vec2(dFdx(rim), dFdy(rim));
	vec2 border = dFdx(pos) * grad.x + dFdy(pos) * grad.y;
	float damp = 1.0 - smoothstep(0.84, 1.0, rim);
	float film = damp * smoothstep(0.0001, 0.002, depth);
	if (film < 0.005) {
		discard;
	}
	vec2 delta = pos - seep.xy;
	vec2 slope = ripple(delta, mod(TIME + phase, 4.06));
	slope += ripple(delta - seep.zw * secondary_drip, mod(TIME + phase * 1.87, 6.24));
	slope += (vec2(grain, drift) - 0.5) * 0.017;
	float curl = smoothstep(0.77, 0.99, rim) * (1.0 - smoothstep(0.012, 0.033, depth));
	slope -= border / max(length(border), 0.000001) * 0.084 * curl;
	slope *= 1.0 - smoothstep(0.019, 0.085, footprint);
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));

	// Refract through the measured water column. Reject displaced samples
	// that land on foreground boots, projecting stones or another room.
	vec3 through = refract(-eye, n, 1.0 / 1.333);
	float thickness = min(depth, 0.085) / max(0.5, -through.y);
	vec4 bottom = PROJECTION_MATRIX * vec4(VERTEX + to_view * through * thickness, 1.0);
	vec2 offset = 0.5 + 0.5 * bottom.xy / max(bottom.w, 0.001);
	vec3 probe = opaque_position(offset, INV_PROJECTION_MATRIX);
	float below = dot(VERTEX - probe, to_view[1]);
	float valid = coverage(offset) * smoothstep(0.0, 0.002, below) * (1.0 - smoothstep(0.07, 0.11, below));
	vec3 floor_colour = mix(textureLod(scene, SCREEN_UV, 0.0).rgb, textureLod(scene, offset, 0.0).rgb, valid);
	vec3 transmission = exp(-vec3(7.8, 4.7, 3.8) * thickness);
	vec3 transmitted = mix(vec3(0.015, 0.023, 0.021), floor_colour, transmission);

	vec3 ray = reflect(-eye, n);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - clamp(dot(eye, n), 0.0, 1.0), 5.0);
	vec2 roof = pos + ray.xz * (6.2 / max(ray.y, 0.12));
	float stone = textureLod(field, roof * 0.26, 3.0).r;
	vec3 image = vec3(0.022, 0.030, 0.038) * (0.42 + stone);
	if (skylight.y > 0.0) {
		vec2 slit = (pos + ray.xz * (skylight.y / max(ray.y, 0.12)) - skylight.xz) * vec2(1.33, 0.56);
		image += vec3(3.6, 2.8, 1.8) * exp(-dot(slit, slit) * 1.9);
	}
	vec3 camera_ray = to_view * ray;
	float detail = (1.0 - smoothstep(10.0, 16.0, length(VERTEX))) * smoothstep(0.02, 0.21, -camera_ray.z);
	if (detail > 0.0) {
		vec4 reflected = reflection(VERTEX, camera_ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		image = mix(image, reflected.rgb, reflected.a * detail);
	}
	image += fire(ray, hearth_a, flicker_phase.x) + fire(ray, hearth_b, flicker_phase.y);
	ALBEDO = vec3(0.0);
	EMISSION = mix(transmitted, image, fresnel);
	NORMAL = to_view * n;
	ROUGHNESS = 0.105 + 0.054 * grain + 0.21 * (1.0 - damp);
	SPECULAR = 0.36;
	ALPHA = film;
}
