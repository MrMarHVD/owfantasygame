shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, cull_front, shadows_disabled;

// Project the stationary seal onto opaque floors and stair treads. Drawing the
// back of a box keeps it visible even when the camera stands inside the field.
uniform sampler2D floor_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float age;
uniform float charge;
uniform float radius;
uniform float half_height;
uniform float beat;
uniform float release;

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

// The same fourteenfold symmetry as the Aptyne summoning mark. Fold the
// plane into repeating sectors to engrave just one quarter of each ornament.
vec2 sector(float r, float angle, float count) {
	float a = (fract(angle * count / TAU + 0.5) - 0.5) * TAU / count;
	return r * vec2(cos(a), abs(sin(a)));
}

// Seven strokes per inscription, cut into different forked and barbed forms.
float inscription(float r, float angle) {
	float u = angle * 98.0 / TAU + 0.5;
	float glyph = mod(floor(u) + 98.0, 14.0);
	vec2 p = vec2((r - 0.912) * 46.0, (fract(u) - 0.5) * 3.0);
	float slant = mod(glyph, 2.0) * 2.0 - 1.0;
	float spine = segment(p, vec2(-1.0, 0.0), vec2(1.0, 0.0));
	vec2 wing = vec2(mod(glyph, 3.0) * 0.45 - 0.48, 0.74 * slant);
	float fork = segment(p, vec2(-0.86, 0.0), wing);
	if (glyph < 9.0) {
		fork = min(fork, segment(p, vec2(0.79, 0.0), wing));
	}
	if (glyph > 2.0) {
		fork = min(fork, segment(p, vec2(0.24, 0.0), vec2(-wing.x, -wing.y)));
	}
	float stroke = min(spine, fork);
	if (glyph == 0.0 || glyph == 7.0) {
		stroke = abs(length(p) - 0.64);
	}
	return stroke / 46.0;
}

void fragment() {
	float depth = textureLod(floor_depth, SCREEN_UV, 0.0).r;
	vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 offset = mat3(INV_VIEW_MATRIX) * (point.xyz / max(point.w, .00001))
			+ (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	vec3 local = transpose(mat3(MODEL_MATRIX)) * offset;
	vec2 p = local.xz / radius;
	float r = length(p);
	// Keep the mark on walkable surfaces, off passing legs and nearby walls.
	vec3 surface = cross(dFdx(local), dFdy(local));
	float up = abs(surface.y) / max(length(surface), .0000001);
	float skin = smoothstep(.28, .62, up) * (1.0 - smoothstep(half_height - .08, half_height, abs(local.y)));
	float pixel = clamp(max(length(dFdx(p)), length(dFdy(p))), 0.0005, 0.023);
	if (r > 1.082 || skin < .001) {
		discard;
	}
	float a = atan(p.y, p.x + 0.000001);
	float pulse = beat + .32 * pow(0.5 + 0.5 * cos(3.0 * PI * age - 5.1 * r), 4.0);
	float seal = min(abs(r - 1.0), abs(r - .854));
	float line = min(abs(r - .969), abs(r - .864));
	line = min(line, min(abs(r - .711), abs(r - .303)));
	if (r > 0.863 && r < 0.962) {
		line = min(line, inscription(r, a - age * 0.052));
	}
	// Interlaced circles inside a seven-pointed star. The little lens
	// where adjacent rings meet swells and sends a glint into the air.
	vec2 fan = sector(r, a + age * 0.094, 7.0);
	vec2 petal = sector(r, a + age * 0.094 + PI / 7.0, 7.0);
	line = min(line, abs(length(fan - vec2(.426, 0.0)) - .38));
	line = min(line, abs(length(petal - vec2(.433, 0.0)) - .273));
	line = min(line, segment(fan, vec2(.85, 0.0), vec2(.145, .060)));
	line = min(line, segment(petal, vec2(.16, 0.0), vec2(.779, .337)));
	vec2 spoke = sector(r, a - age * .056, 14.0);
	line = min(line, abs(length(spoke - vec2(.779, 0.0)) - .046));
	line = min(line, abs(length(spoke - vec2(.255, 0.0)) - .032));
	line = min(line, segment(spoke, vec2(.632, 0.0), vec2(.857, 0.0)));
	line = min(line, segment(spoke, vec2(.0), vec2(.234, 0.0)));
	float gem = min(length(spoke - vec2(.779, .0)), length(fan - vec2(.851, .0)));
	gem = min(gem, min(length(petal - vec2(.303, .0)), r));
	vec2 scallop = sector(r, a, 42.0);
	float border = abs(abs(scallop.x - .984) + .25 * scallop.y - .015);
	line = min(line, border);
	float spark = exp(-60.0 * gem) * (1.6 + .9 * pulse);
	float ink = 0.0027;
	float stroke = min(seal * .67, line);
	float bright = (1.0 - smoothstep(.0, ink + pixel, stroke)) * ink / (ink + .57 * pixel);
	float corona = exp(-79.0 * stroke) + .58 * exp(-36.0 * seal);
	if (charge < 1.0) {
		// The perimeter stays at the capture radius. A second front lights
		// each rune it passes and meets the perimeter at the instant of capture.
		float edge = abs(r - 1.0);
		float front = abs(r - charge);
		float marked = 1.0 - smoothstep(1.0 - pixel, 1.0 + pixel, r);
		float lit = 1.0 - smoothstep(charge - .03, charge + .03, r);
		float rim = 1.0 - smoothstep(.006, .014 + pixel, edge);
		float wave = 1.0 - smoothstep(.003, .011 + pixel, front);
		float heat = exp(-35.0 * edge) + marked * exp(-32.0 * front);
		float glyphs = (.24 + .46 * lit) * (bright + .24 * corona + spark);
		float flare = smoothstep(.76, 1., charge);
		float fill = marked * (.52 + .17 * lit + .16 * flare);
		vec3 field = (vec3(.31, .005, .009) + vec3(.34, .024, .004) * (lit + flare)) * fill;
		field += vec3(1.0, .075, .008) * (glyphs + .56 * heat);
		field += vec3(3.9, .73, .075) * rim * (1. + .6 * flare);
		field += vec3(2.8, .32, .025) * wave * marked;
		ALBEDO = field * skin;
		ALPHA = skin * min(.98, fill + rim + wave * marked);
	} else {
		// Zero coverage preserves additive violet light once the seal is active.
		float sweep = .5 + .5 * sin(3.0 * a - age * 3.05 + 4.0 * r);
		vec3 violet = mix(vec3(.18, .029, .94), vec3(.81, .048, 1.0), sweep);
		float glow = corona * .64 + .088 * (1.0 - r) + .88 * spark;
		vec3 light = violet * glow + vec3(1.72, .87, 2.5) * (bright + spark);
		float drain = 1.0 - smoothstep(.0, 1.0, release + .54 * r * release);
		ALBEDO = light * (.86 + .36 * pulse) * skin * drain * (1.0 - smoothstep(1.005, 1.082, r));
		ALPHA = 0.0;
	}
}
