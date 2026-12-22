shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 reach;
uniform vec3 axis;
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
varying float rim;

vec3 spine(float t, float strip, vec3 side) {
	// The shoulder rears back, then the slack travels toward the tip.
	vec3 up = vec3(0.,1.,0.);
	float bend = sin(PI * t);
	float loose = (1. - lunge) * growth;
	// Draw a high loop clear of the idle shroud. A thrust coils above
	// the right shoulder, while the cleaver curls over to the left.
	vec3 behind = cross(up, side) * (slash ? 1. : -1.);
	vec3 hook = side * (1.49 * sin(t * 4.42) + .61 * t) * (slash ? -1. : 1.)
		+ up * (1.58 * t + .55 * sin(5.9 * t))
		+ behind * (.86 * sin(t * PI) - .39 * t);
	float u = mix(t, min(1., t / .59), coil);
	vec3 stem = hook * loose + reach * u * lunge;
	if (!bind && !slash) {
		// At the start of a thrust the contact point is directly below
		// the shoulder. Store the slack in a coil until the spear runs out.
		float slack = 1. - smoothstep(.6,4.,length(reach));
		stem += (side * sin(t * TAU) + up * 1.26 + behind * .82)
				* slack * sin(PI*t) * lunge;
	}
	vec3 flex = side * (.57 * sin(4. * t + age * 3.) + .62) + up * (.39 + .28 * sin(t * 6.2 - age * 3.));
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
	vec3 side = bind && length(reach.xz) > .05 ? normalize(vec3(-reach.z, 0., reach.x)) : axis;
	vec3 p = spine(t,strand,side);
	vec3 tangent = spine(t+.002,strand,side) - spine(t-.002,strand,side);
	tangent *= inversesqrt(max(1e-12,dot(tangent,tangent)));
	float taper = (1. - smoothstep(.82, 1., t)) * (1. - .45*t);
	float swell = 1. + .21*sin(25.*t-age*11.) + .11*cos(39.*t-age*6.);
	float r = mix(.165, .10, coil) * swell * taper * growth;
	blade = smoothstep(.49, .91, t) * lunge * float(!bind);
	ridge = 0.;
	rim = 0.;
	if (strand < .5) {
		float a = UV.x*TAU + 2.*sin(4.*t+age);
		vec3 normal = abs(tangent.y) > .97 ? side : vec3(0.,1.,0.);
		vec3 wide = cross(tangent, normal);
		wide *= inversesqrt(max(1e-12, dot(wide, wide)));
		vec3 thin = cross(wide, tangent);
		// Cant the cutting edge so its width reads in profile too.
		if (slash) {
			wide = .8 * wide + .6 * thin;
			thin = cross(wide, tangent);
		}
		float lobes = .87 + .13*cos(4.*a + 18.*t - age*11.);
		// Flatten the tip into a scythe on a cut and a needle on a thrust.
		float sharpening = slash ? 4.1 : 1.2;
		vec3 edge = wide * cos(a) * mix(1., sharpening, blade) + thin * sin(a) * (1. - .53*blade);
		VERTEX = p + r * edge * lobes;
		ridge = pow(abs(cos(a)),4.);
		vec3 normal_view = mat3(MODELVIEW_MATRIX) * (wide * cos(a) + thin * sin(a));
		vec3 eye = normalize((MODELVIEW_MATRIX * vec4(p,1.)).xyz);
		rim = 1. - smoothstep(.0, .45, abs(dot(normal_view, eye)));
	} else {
		// Face the smoke to the camera while allowing each strand to coil
		// in its own plane. This also works when viewed along the stroke.
		vec3 across = cross((MODELVIEW_MATRIX * vec4(p,1.)).xyz, mat3(MODELVIEW_MATRIX)*tangent);
		across *= inversesqrt(max(1e-12, dot(across,across)));
		float width = strand < 6. ? 2.8 : .33 + .16*sin(strand*.75);
		if (strand > 13.5) width = 4.;
		VERTEX = p + transpose(mat3(MODELVIEW_MATRIX))*across * r * width * (2.*UV.x-1.);
	}
}

void fragment() {
	float path = UV.y*28. - age*10.;
	float across = UV.x*2. - 1.;
	// Two speeds of flowing noise shear the vapour into fine streamers.
	vec2 flow = vec2(UV.y*1.32 - age*.46, across*.24 + strand*.37);
	float eddy = texture(vapour, flow + vec2(age*.24, age*.05)).r;
	float mist = texture(vapour, flow*2.4 + vec2(0., eddy*.22)).r;
	float cloud = smoothstep(.29, .72, .58*eddy + .42*mist);
	float pulse = pow(.5 + .5*sin(path*.61 + 2.4*eddy),4.);
	float ink;
	vec3 color = vec3(.004,.003,.012);
	vec3 light = vec3(.67,.22,1.91);
	if (strand < .5) {
		ink = .82 + .17*cloud;
		color += light * rim * (.36 + .9*cloud + pulse);
		color += light * ridge * (.11 + blade*1.5) * (.52 + pulse*mist);
	} else {
		float soft = 1.-abs(across);
		ink = soft * cloud * (.47 + .29*sin(path*.72 + strand));
		if (strand > 13.5) {
			// A soft penumbra wraps the travelling flash.
			ink = soft*soft*(.03 + pulse*(.045 + .29*cloud) + .11*blade);
			color = light;
		} else if (strand > 10.) {
			ink += soft * (.12 + .06 * blade);
			color += light * (.27 + 2.1*pulse + blade);
		} else {
			color += vec3(.041,.033,.085) * mist*mist;
		}
	}
	ALBEDO = color;
	ALPHA = ink * smoothstep(.0,.3,growth) * smoothstep(.07,.27,-VERTEX.z);
}
