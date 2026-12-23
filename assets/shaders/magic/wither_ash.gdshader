shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Each quad is a cinder, fragment of black ash or patch of luminous mist.
// The same effect runs across the floor and pulls upward around each victim.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float age;
uniform float charge;
uniform float radius;
uniform float release;
uniform float beat;
uniform vec2 slope;
uniform vec3 palm;
instance uniform float height = 0.0;

varying flat float kind;
varying flat float seed;
varying flat float power;
varying flat float spark;

void vertex() {
	vec4 v = INSTANCE_CUSTOM;
	float i = float(INSTANCE_ID);
	float energy = smoothstep(.0, .4, charge);
	float t = fract(v.z + age * (.38 + .29 * v.x));
	float angle = TAU * v.y + age * .33 + t * .46;
	seed = v.w;
	spark = v.y + .7 * beat;
	float size;
	vec3 point;
	bool column = height > .0;
	bool mist = v.w < .18;
	kind = mist ? .0 : (v.w < .39 ? 1.0 : 2.0);
	power = energy * smoothstep(.0, .25, t) * (1.0 - smoothstep(.68, 1.0, t));
	if (column) {
		// Jets narrow below the feet, split round the torso and dissipate
		// at the shoulders. The core remains clear around the head.
		float y = height * t;
		float span = .06 + .40 * t + .12 * v.x;
		float spin = 3.14 * mod(i, 2.0) + age * 3.5 + t * 5.3 + .58 * sin(i * 90.0);
		vec2 radial = vec2(cos(spin), sin(spin));
		point = vec3(radial.x * span, y, radial.y * span);
		size = mist ? .69 + .42 * v.x : .026 + .09 * v.x;
		if (i < 43.0) {
			// Flakes peel away from the body and spiral out into the air.
			float lift = .12 + v.y * .72;
			float reach = .19 + .72 * t;
			point = vec3(cos(angle) * reach, (lift + .2 * t) * height, sin(angle) * reach);
			size = .02 + v.x * .071;
			kind = 1.0;
		}
	} else if (i < 116.0) {
		// A thin, falling stream from the occupied hand. The caster may
		// change position without pulling the seal along with it.
		float s = fract(v.z + age * (.57 + v.x * .32));
		float helix = s * TAU * 2.0 - 2.78 * age + PI * mod(i, 2.0) + v.w * .37;
		float reach = (.18 + v.y * .23) * sin(s * PI);
		point = mix(palm, vec3(.0, .096, .0), s)
				+ vec3(cos(helix), sin(helix) + .47, sin(helix * .93)) * reach;
		size = .048 + .13 * v.y;
		kind = 2.0;
		power = energy * (.57 + .43 * sin(PI * s)) * smoothstep(s * .63, s * .63 + .18, charge);
		if (INSTANCE_ID == 0) {
			point = palm;
			size = .76;
			kind = 3.0;
			power = energy;
		}
		power *= 1.0 - smoothstep(.0, .23, release);
	} else {
		float reach = (.8 + .18 * v.x) * (.94 + .06 * t);
		if (v.z < .65) {
			reach = sqrt(v.x) * (.78 + .15 * t);
		}
		vec2 xz = radius * reach * vec2(cos(angle), sin(angle));
		float y = .03 + t * (mist ? .57 : .25 + 1.94 * v.w);
		point = vec3(xz.x, dot(xz, slope) + y, xz.y);
		size = mist ? 1.32 + .64 * v.x : .02 + .086 * v.x;
		power *= smoothstep(reach * .49, reach * .49 + .25, charge);
	}
	vec3 eye = (MODELVIEW_MATRIX * vec4(point, 1.0)).xyz;
	power *= smoothstep(.21, .87, -eye.z) * (1.0 - smoothstep(.0, 1.0, release));
	float spin = age * (kind == 1.0 ? 6.08 : .23) + i * .86;
	vec2 offset = VERTEX.xy * size;
	if (kind == 0.0) {
		offset *= column ? vec2(.75, 1.63) : vec2(1.0, .42);
		spin = .45 * sin(angle * 3.4);
	} else if (kind == 1.0) {
		offset.x *= .47 + .4 * cos(4.7 * age + i);
	}
	offset = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * offset;
	POSITION = PROJECTION_MATRIX * vec4(eye.xy + offset * step(.001, power), eye.z, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float opacity;
	if (kind < .5) {
		vec2 flow = UV * .54 + seed * 45.0 + vec2(sin(age * .61) * .12, age * .48);
		float eddy = texture(grain, flow).r;
		float grainy = texture(grain, flow * 2.75 + vec2(eddy, age * .17)).r;
		float smoke = smoothstep(.28, .83, .65 * eddy + .35 * grainy);
		opacity = (.18 + .13 * beat) * smoke * (1.0 - smoothstep(.02, .97, r));
		ALBEDO = mix(vec3(.16, .038, .37), vec3(1.0, .32, 2.1), smoke);
	} else if (kind < 1.5) {
		float shard = abs(p.x + .36 * p.y) + abs(p.y - .16);
		opacity = 1.0 - smoothstep(.61, 1.0, shard);
		ALBEDO = mix(vec3(.008, .004, .017), vec3(.29, .042, .7), seed + beat * .22);
	} else {
		float star = pow(max(.0, 1.0 - r), 3.0);
		float core = exp(-91.0 * dot(p, p));
		opacity = min(1.0, 1.3 * star + core);
		ALBEDO = vec3(.72, .12, 2.38) * (.77 + spark) + vec3(2.7, 1.76, 2.89) * core;
		if (kind > 2.5) {
			opacity = min(1.0, opacity + .32 * exp(-abs(p.y) * 71.0) * (1.0 - r));
			ALBEDO += vec3(1.0, .76, 2.1) * star;
		}
	}
	ALPHA = clamp(opacity * power, .0, 1.0);
}
