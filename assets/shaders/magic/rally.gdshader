shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, skip_vertex_transform;

// Two luminous laurel branches and rising pollen share a single surface.
// Age comes from the paused scene, so opening the book stops the pulse.
uniform bool held = false;
uniform float age;
uniform float strength = 1.0;

varying flat float particle;
varying float energy;

void vertex() {
	float layer = VERTEX.z;
	float beat = pow(0.5 + 0.5 * cos(age * 6.2), 5.0);
	float radius = held ? 0.055 : 0.43;
	float height = held ? 0.104 : 0.93;
	float base = held ? -0.052 : 0.14;
	float angle = age * (held ? 2.7 : 1.65);
	particle = layer - 2.0;
	if (layer < 2.0) {
		float t = UV.x;
		angle += layer * PI + t * 4.9;
		float spread = held ? sin(t * PI) : 1.05 - 0.4 * t;
		float r = radius * spread * (1.0 + 0.08 * beat);
		float y = t + 0.09 * sin(angle * 2.0 + age * 1.2);
		y += (UV.y - 0.5) * (held ? 0.53 : 0.24);
		vec3 local = vec3(cos(angle) * r, base + height * y, sin(angle) * r);
		VERTEX = (MODELVIEW_MATRIX * vec4(local, 1.0)).xyz;
		energy = sin(PI * t) * (0.74 + 0.48 * beat);
	} else {
		float seed = fract(layer * 0.618034);
		float t = fract(age * (0.61 + 0.52 * seed) + layer * 0.217);
		angle += seed * 6.283185 + t * 2.5;
		float r = radius * (0.74 + seed * 0.65);
		vec3 local = vec3(cos(angle) * r, base + height * t, sin(angle) * r);
		float width = (held ? 0.026 : 0.085) * (1.0 - seed * 0.53);
		energy = sin(PI * t) * (0.45 + 0.55 * beat);
		// The held seed shines through the leaves as they turn.
		if (particle == 0.0 && held) {
			local = vec3(0.0);
			width = 0.156;
			energy = 0.82 + beat * 0.32;
		}
		VERTEX = (MODELVIEW_MATRIX * vec4(local, 1.0)).xyz;
		VERTEX.xy += (UV - 0.5) * width * length(MODEL_MATRIX[0].xyz);
	}
}

void fragment() {
	vec3 emerald = vec3(0.075, 1.0, 0.45);
	vec3 gold = vec3(1.0, 0.78, 0.23);
	vec2 p = UV * 2.0 - 1.0;
	if (particle < 0.0) {
		// Fine gold stem, paired tapered leaves and a softer green corona.
		float stem = 1.0 - smoothstep(0.0, 0.115, abs(p.y));
		float u = fract(UV.x * (held ? 7.0 : 11.0));
		float leaf = 1.0 - smoothstep(0.0, 0.035 + 0.27 * sin(PI * u), abs(abs(p.y) - u * 0.7));
		float halo = max(0.0, 1.0 - abs(p.y));
		ALBEDO = gold * stem * 1.9 + emerald * (leaf * 1.6 + halo * halo * 0.5);
	} else {
		float d = length(p);
		float rays = pow(max(0.0, 1.0 - sqrt(abs(p.x * p.y)) * 3.0), 3.0);
		float glow = max(0.0, 1.0 - d);
		vec3 tint = mod(particle, 3.0) > 1.5 ? gold : emerald;
		ALBEDO = tint * (glow * glow * 1.6 + rays * glow * 2.0) + vec3(pow(glow, 8.0) * 2.8);
	}
	ALPHA = strength * energy;
}
