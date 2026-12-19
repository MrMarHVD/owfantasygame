shader_type spatial;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

uniform float polish : hint_range(0.0, 1.0) = 0.68;

// Each finger occupies two islands in the shared human hand atlas. Lay the
// articulated plates along the backs of the fingers, leaving the grip in hide.
// Coordinates below are thousandths of one atlas tile, mirrored at the wrist.
vec2 finger(vec2 p, vec2 knuckle, vec2 tip, float width) {
	vec2 axis = tip - knuckle;
	vec2 d = p - knuckle;
	float t = dot(d, axis) / dot(axis, axis);
	float side = length(d - axis * t) / width;
	return vec2(max(side, abs(t - 0.5) * 1.43), t);
}

void vertex() {
	VERTEX += NORMAL * 0.0016;
}

void fragment() {
	vec2 p = vec2(562.5 + abs(UV.x * 1000.0 - 562.5), UV.y * 1000.0);
	vec2 plate = finger(p, vec2(611,906), vec2(588,942), 11.2);
	vec2 index_plate = finger(p, vec2(636,938), vec2(623,984), 10.6);
	vec2 middle = finger(p, vec2(656,938), vec2(680,986), 10.8);
	vec2 ring = finger(p, vec2(674,928), vec2(711,954), 9.4);
	vec2 little = finger(p, vec2(687,917), vec2(717,917), 8.0);
	plate = plate.x < index_plate.x ? plate : index_plate;
	plate = plate.x < middle.x ? plate : middle;
	plate = plate.x < ring.x ? plate : ring;
	plate = plate.x < little.x ? plate : little;

	float detail = 1.0 - smoothstep(1.4, 5.0, length(fwidth(p)));
	float back = 1.0 - smoothstep(37.0, 40.0, length(p - vec2(635,899)));
	float guard = 1.0 - smoothstep(0.83, 1.0, plate.x);
	float coverage = max(guard, back);
	float lap = abs(fract(plate.y * 4.0 + 0.24) - 0.5);
	float joint = (1.0 - smoothstep(0.035, 0.102, lap)) * guard * detail;
	float rim = (1.0 - smoothstep(0.02, 0.077, abs(lap - 0.13))) * guard * detail;
	float steel = coverage * (1.0 - joint);
	float grain = sin(4.17 * p.x + sin(0.36 * p.y)) * sin(3.6 * p.y) * detail;
	vec3 hide = vec3(0.057, 0.027, 0.014) * (1.0 + 0.21 * grain);
	vec3 silver = mix(vec3(0.485, 0.468, 0.449), vec3(0.73, 0.49, 0.25), rim * 0.85);
	ALBEDO = mix(hide, silver, steel) * (1.0 - 0.55 * joint);
	METALLIC = 0.84 * steel;
	ROUGHNESS = mix(0.61, 0.32 + (0.68 - polish) * 0.32, steel) + 0.04 * grain;
	NORMAL = equipment_normal(VERTEX, NORMAL, steel * 0.54 + rim * 0.25 + grain * 0.026);
}
