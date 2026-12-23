shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// One luminous inlay, a gathering focus, two palm flares and 96 drifting
// sparks. On death all instances become an upright shell of violet ash.
uniform vec4 tint : source_color;
uniform vec3 left;
uniform vec3 right;
uniform vec3 focus;
uniform bool frost = false;
uniform bool lightning = false;
uniform float charge = 0.0;
uniform float burst = 0.0;
uniform bool dying = false;

varying flat float kind;
varying flat float power;

void vertex() {
	float id = float(INSTANCE_ID);
	float side = mod(id, 2.0) * 2.0 - 1.0;
	float seed = fract(id * 0.618034 + 0.042);
	float scatter = fract(id * 0.27531 + 0.372);
	vec3 palm = side > 0.0 ? left : right;
	vec3 center;
	float size;
	power = 1.0;
	kind = min(id, 3.0);
	if (dying) {
		kind = 4.0;
		float t = clamp((burst - 0.32 * scatter) / 0.68, 0.0, 1.0);
		float height = 0.1 + 1.89 * seed;
		float radius = 0.32 - 0.11 * seed + 0.68 * t * t;
		float angle = id * 4.23 + side * (t * 2.1 + t * t);
		center = vec3(radius * sin(angle), height + t * (0.45 + scatter), radius * cos(angle));
		size = (0.036 + 0.095 * scatter) * (1.0 - t);
		power = sin(PI * t) * (0.62 + 0.38 * sin(id + t * 16.0));
	} else if (INSTANCE_ID == 0) {
		// Keep the inlay in the plane of the actual cloth medallion.
		center = vec3(0.0, 1.55, 0.222);
		size = 0.42;
		power = smoothstep(0.0, 0.25, charge);
	} else if (INSTANCE_ID == 1) {
		center = focus;
		size = 0.11 + 0.28 * charge + 0.65 * burst;
		power = smoothstep(0.22, 0.9, charge);
	} else if (INSTANCE_ID <= 3) {
		center = palm;
		size = 0.14 + 0.12 * charge;
		power = 0.6 + 0.15 * sin(TIME * 24.0 + id);
	} else {
		kind = 4.0;
		// Corkscrew paths run from animated palms toward the spell origin.
		float t = fract(floor((id - 4.0) * 0.5) / 48.0 + 1.43 * charge);
		float angle = side * (t * 11.0 + 8.0 * charge);
		vec3 arc = vec3(cos(angle), sin(angle), 0.5 * sin(angle * 2.0));
		// A sharp jumping current, a regular ice helix or a rising cinder.
		if (lightning) {
			arc *= 0.36;
			arc.y += sin(floor(t * 11.0) * 41.0 + floor(TIME * 15.0)) * 0.65;
		} else if (!frost) {
			arc.y += scatter * 1.6;
		}
		center = mix(palm, focus, t) + sin(PI * t) * (0.08 + scatter * 0.028) * arc;
		float a = TAU * seed;
		vec3 spray = vec3(cos(a), sin(a), scatter) * (0.35 + 0.4 * scatter);
		vec3 corona = focus + spray * (0.086 + burst);
		center = mix(center, corona, smoothstep(0.65, 1.0, charge));
		size = (0.024 + 0.055 * seed) * (1.0 - 0.67 * smoothstep(0.8, 1.0, charge));
		power = (0.2 + 0.8 * scatter) * sin(PI * t);
	}
	// All but the medallion are camera-facing. Stop drawing when the
	// camera is inside the effect in first person.
	vec3 point = (MODELVIEW_MATRIX * vec4(center, 1.0)).xyz;
	if (kind == 0.0) {
		point += mat3(MODELVIEW_MATRIX) * VERTEX * size;
	} else {
		point.xy += VERTEX.xy * size;
	}
	if (!dying) {
		power *= (1.0 - smoothstep(0.0, 1.0, burst)) * smoothstep(0.0, 0.12, charge);
	}
	power *= smoothstep(0.15, 0.55, -point.z);
	POSITION = PROJECTION_MATRIX * vec4(point, 1.0);
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float r = length(p);
	float aura = exp(-5.5 * r * r);
	float core = exp(-45.0 * r * r);
	if (kind == 0.0) {
		float a = atan(p.x, p.y + 0.00001);
		float pixel = max(fwidth(r), 0.003);
		// Echo the brooch's alternating 14 long and 14 short points.
		float reach = 0.74 + 0.10 * cos(14.0 * a);
		float d = abs(r - 0.50);
		float taper = 1.0 - smoothstep(0.5, reach, r);
		float spoke = abs(sin(a * 14.0)) * r;
		float rays = (1.0 - smoothstep(0.0, 0.12 * taper + pixel, spoke)) * taper;
		rays *= smoothstep(0.47, 0.52, r);
		float sweep = 0.54 + 0.46 * cos(2.0 * a - TAU * charge);
		core = (1.0 - smoothstep(0.01, 0.02 + pixel, d)) + rays * sweep;
		aura = exp(-15.0 * d) * 0.8;
	} else if (kind == 1.0) {
		// The crystal, lance and flame have distinct silhouettes before release.
		float angle = atan(p.y, p.x + 0.00001);
		float shape = cos(angle * 6.0 + charge * 4.0);
		if (frost) {
			shape = 2.0 * pow(max(0.0, shape), 3.0) - 0.5;
		} else if (lightning) {
			shape = 1.45 * cos(angle * 2.0) + 0.3 * sin(10.0 * angle + floor(TIME * 20.0));
		} else {
			shape += 0.5 * sin(angle * 4.0 - charge * 8.0);
		}
		float ring = 0.43 + 0.11 * shape * (1.0 - burst);
		float rim = abs(r - ring);
		core += 0.8 * (1.0 - smoothstep(0.0, 0.026 + fwidth(r), rim));
		aura += 0.6 * exp(-12.0 * rim);
	}
	ALBEDO = tint.rgb * (2.4 * aura + 1.5 * core) + vec3(2.2 * core);
	ALPHA = clamp(power, 0.0, 1.0) * (1.0 - smoothstep(0.82, 1.0, r));
}
