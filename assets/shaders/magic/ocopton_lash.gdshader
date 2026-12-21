shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 reach;
uniform float age;
uniform bool bind;
uniform bool slash;
uniform float growth;
uniform float lunge;
uniform float coil;
uniform sampler2D vapour : repeat_enable, filter_linear_mipmap;

varying flat float strand;
varying float ridge;
varying float blade;

vec3 spine(float t, float strip, vec3 side) {
	// The shoulder rears back, then the slack travels toward the tip.
	vec3 up = vec3(0.,1.,0.);
	float bend = sin(PI * t);
	float loose = (1. - lunge) * growth;
	vec3 hook = side * (1.06 * sin(t * 4.42) + .64 * t)
		+ up * (.81 * t + .53 * sin(5.9 * t)) + vec3(0.,0.,-.47*t);
	float u = mix(t, min(1., t / .59), coil);
	vec3 stem = hook * loose + reach * u * lunge;
	vec3 flex = side * (.69 * sin(4. * t + age * 4.) + .63) + up * (.25 + .28 * sin(t * 6.2 - age * 4.));
	stem += flex * sin(PI*u) * lunge * (slash ? 1.0 : .42);
	// Counter-rotating swells travel out from the shoulder. Keep the blade
	// tip on its strike path and the binding rings tight around the victim.
	float wave = 13. * t - age * 9. + .7*sin(t*17. + age*5.);
	stem += growth * sin(PI*u) * (side * .16*sin(wave) + up * .19*cos(wave*.86));
	// The tip encircles the ribs and wrists. Keep the spiral centred on
	// the held actor as the caster or another source lifts them.
	float winding = clamp((t-.55)/.45, 0., 1.);
	float a = winding * TAU * 2.51 + .15 * sin(5.*age);
	vec3 wrap = vec3(.325*cos(a), -.40 + .88*winding, .314*sin(a));
	stem += wrap * coil * smoothstep(.43,.59,t);
	float phi = strip*3.88 + t*(15.0 + strip*.21) - age*(5.0 + mod(strip,3.0));
	float amount = growth * (.014 + .26 * bend + .076 * sin(phi*1.67));
	amount *= (.67 + .54 * cos(1.36*strip)) * (1. - .48*t) * (1. - .58*coil);
	if (strip < .5 || strip > 13.5) amount = 0.;
	return stem + amount * (side*cos(phi) + up*sin(phi));
}

void vertex() {
	strand = VERTEX.x;
	float t = UV.y;
	vec3 side = vec3(-reach.z, 0., reach.x);
	side = length(side) < .05 ? vec3(1.,0.,0.) : normalize(side);
	vec3 p = spine(t,strand,side);
	vec3 tangent = spine(t+.002,strand,side) - spine(t-.002,strand,side);
	tangent *= inversesqrt(max(1e-12,dot(tangent,tangent)));
	float taper = (1. - smoothstep(.82, 1., t)) * (1. - .62*t);
	float swell = 1. + .34*sin(25.*t-age*14.) + .18*cos(39.*t-age*8.);
	float r = .105 * swell * taper * growth;
	blade = smoothstep(.49, .91, t) * lunge * float(!bind);
	ridge = 0.;
	if (strand < .5) {
		float a = UV.x*TAU + 2.*sin(4.*t+age);
		vec3 normal = abs(tangent.y) > .97 ? side : vec3(0.,1.,0.);
		vec3 wide = cross(tangent, normal);
		wide *= inversesqrt(max(1e-12, dot(wide, wide)));
		vec3 thin = cross(wide, tangent);
		float lobes = .87 + .13*cos(4.*a + 18.*t - age*11.);
		// Flatten the tip into a scythe on a cut and a needle on a thrust.
		float sharpening = slash ? 2.9 : .68;
		vec3 edge = wide * cos(a) * mix(1., sharpening, blade) + thin * sin(a) * (1. - .78*blade);
		VERTEX = p + r * edge * lobes;
		ridge = pow(abs(cos(a)),8.);
	} else {
		// Face the smoke to the camera while allowing each strand to coil
		// in its own plane. This also works when viewed along the stroke.
		vec3 across = cross((MODELVIEW_MATRIX * vec4(p,1.)).xyz, mat3(MODELVIEW_MATRIX)*tangent);
		across *= inversesqrt(max(1e-12, dot(across,across)));
		float width = strand < 6. ? 3.75 : .34 + .2*sin(strand*.75);
		if (strand > 13.5) width = 5.5;
		VERTEX = p + transpose(mat3(MODELVIEW_MATRIX))*across * r * width * (2.*UV.x-1.);
	}
}

void fragment() {
	float path = UV.y*28. - age*13.;
	float across = UV.x*2. - 1.;
	// Two speeds of flowing noise shear the vapour into fine streamers.
	vec2 flow = vec2(UV.y*1.32 - age*.46, across*.24 + strand*.37);
	float eddy = texture(vapour, flow + vec2(age*.24, age*.05)).r;
	float mist = texture(vapour, flow*2.4 + vec2(0., eddy*.22)).r;
	float cloud = smoothstep(.29, .72, .58*eddy + .42*mist);
	float pulse = pow(.5 + .5*sin(path*.61 + 2.4*eddy),4.);
	float ink;
	vec3 color = vec3(.004,.003,.012);
	vec3 light = vec3(.54,.28,1.4);
	if (strand < .5) {
		ink = .21 + .56*cloud;
		color += light * ridge * (.12 + blade) * (.05 + pulse*mist);
	} else {
		float soft = 1.-abs(across);
		ink = soft * cloud * (.64 + .33*sin(path*.72 + strand));
		if (strand > 13.5) {
			// A soft penumbra wraps the travelling flash.
			ink = soft*soft*pulse*(.035 + .33*cloud);
			color = light;
		} else if (strand > 10.) {
			color += light * (.14 + 2.5*pulse);
		} else {
			color += vec3(.041,.033,.085) * mist*mist;
		}
	}
	ALBEDO = color;
	ALPHA = ink * smoothstep(.0,.3,growth) * smoothstep(.07,.27,-VERTEX.z);
}
