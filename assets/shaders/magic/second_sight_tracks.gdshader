shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float age;
uniform float strength;
varying flat float opacity;
varying flat float species;
varying flat float glimmer;

void vertex() {
	// Alternating glints travel from the older prints towards the creature.
	float elapsed = age - INSTANCE_CUSTOM.x;
	glimmer = pow(0.5 + 0.5 * cos(TAU * 2.3 * elapsed), 4.0);
	opacity = strength * (1.0 - smoothstep(0.18, 1.0, elapsed));
	// Broaden the image beyond ten metres to keep a distant pad readable.
	float distance = length(MODELVIEW_MATRIX[3].xyz);
	VERTEX.xy *= mix(1.0, 1.6, smoothstep(10.0, 23.0, distance));
	species = INSTANCE_CUSTOM.y;
}

float oval(vec2 p, vec2 radius) {
	return length(p / radius) - 1.0;
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	float d;
	if (species < 0.25) {
		// A heel and a broad toe for a boot.
		d = min(oval(p - vec2(0.0, 0.29), vec2(0.34, 0.46)),
				oval(p + vec2(0.0, 0.48), vec2(0.29, 0.23)));
	} else if (species < 0.75) {
		// Paired hoof clefts.
		d = oval(vec2(abs(p.x) - 0.245 + 0.07 * p.y, p.y), vec2(0.195, 0.64));
	} else {
		// Four toes surrounding a wolf's pad.
		d = oval(p + vec2(0.0, 0.27), vec2(0.44, 0.32));
		p.x = abs(p.x);
		d = min(d, oval(p - vec2(0.20, 0.42), vec2(0.15, 0.22)));
		d = min(d, oval(p - vec2(0.54, 0.19), vec2(0.13, 0.19)));
	}
	float inner = 1.0 - smoothstep(-0.28, 0.1, d);
	float aura = 1.0 - smoothstep(0.0, 0.73, d);
	ALBEDO = mix(vec3(0.25, 0.08, 1.9), vec3(1.55, 1.25, 2.8), inner);
	ALBEDO *= 0.86 + 0.8 * glimmer;
	ALPHA = opacity * (0.44 * aura + 0.56 * inner);
}
