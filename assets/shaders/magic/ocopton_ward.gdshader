shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// The palm seeds a wave across an ellipsoid. Incoming magic strikes a second
// wave through the interlaced, fourteenfold tracery of the Oreic seal.
uniform float age = 0.0;
uniform float fade = 1.0;
uniform vec3 palm = vec3(0.0,0.0,1.0);
uniform vec3 impact = vec3(0.0,0.0,1.0);
uniform float since_hit = 1.0;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 p = normalize(local);
	float angle = atan(p.z, p.x + 0.00001);
	float rise = 0.29 + age * 9.0 - distance(p, palm);
	float d = distance(p, impact);
	float strike = exp(-6.2 * since_hit);
	float wave = abs(d - 3.4 * since_hit);
	float flare = strike * (exp(-13.0 * wave) + 2.4 * exp(-11.0 * d * d));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	float a = angle * 7.0 + age * 1.16 + 0.1 * sin(age * 8.0);
	float h = abs(p.y);
	float band = abs(h - .45);
	float lozenge = abs(band + .105 * abs(sin(a)) - .1);
	float edge = abs(band - .119);
	float petal = abs(h - .75 * pow(abs(cos(a)), 1.5));
	float line = min(min(lozenge, edge), petal);
	float pixel = max(.002, fwidth(line));
	float ink = (1.0 - smoothstep(.001, .004 + pixel, line)) * min(1.0, .007 / pixel);
	float glint = pow(abs(cos(3.0 * a + 2.0 * age)), 12.0);
	float stitch = ink * (.14 + .32 * rim + .22 * glint + 1.2 * flare);
	float haze = exp(-44.0 * line) * .18 + .87 * rim + .048 + flare;
	float bloom = exp(-8.0 * abs(rise));
	vec3 violet = mix(vec3(.055,.21,1.0),vec3(.65,.12,1.0), .5 + .5 * sin(2.0 * angle + age));
	ALBEDO = violet * (haze + 1.2 * bloom + stitch) + vec3(.92,.85,1.8) * (stitch + .56 * flare);
	float lit = max(smoothstep(-.16, .09, rise), min(1.0, flare));
	ALPHA = max(fade, strike) * lit * (FRONT_FACING ? 1.0 : .33);
}
