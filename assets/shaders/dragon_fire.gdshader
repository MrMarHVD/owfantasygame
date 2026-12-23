shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

// The back faces of a capped frustum bound the ray march, even inside the
// plume. Coordinates are in metres, up local +Y from the dragon's jaw.
uniform sampler3D eddies : repeat_enable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
// Fire (default), acid spray, storm corona, poison gas, snow.
uniform int medium = 0;
uniform float reach = 0.0;
uniform float power = 0.0;
uniform float age = 0.0;
uniform float opening = 0.09;
uniform float nozzle = 0.22;
uniform float max_reach = 92.0;
uniform float tail = 0.0;
uniform float contact = 0.0;
uniform vec2 drift = vec2(0.0);
varying vec3 exit_point;
varying flat vec3 eye;

const float SHELL = 1.76;

float envelope(float along) {
	return (nozzle + opening * along) * SHELL;
}

void vertex() {
	VERTEX.y = (VERTEX.y * 0.5 + 0.5) * reach;
	VERTEX.xz *= envelope(VERTEX.y);
	exit_point = VERTEX;
	eye = inverse(MODELVIEW_MATRIX)[3].xyz;
}

// Enter through the cap first, or solve |xz|² = radius(y)² for the nearer
// wall. Starting the quadratic near the exit avoids far-camera cancellation.
float thickness(vec3 p, vec3 ray) {
	float cap = ray.y < 0.0 ? reach : 0.0;
	float interval = abs(ray.y) < 0.0001 ? reach + 16.0 : (p.y - cap) / ray.y;
	interval = clamp(interval, 0.0, reach + 16.0);
	vec3 q = p - ray * interval;
	float r = envelope(q.y);
	float c = dot(q.xz, q.xz) - r * r;
	if (c <= 0.0) {
		return interval;
	}
	float slope = opening * SHELL * ray.y;
	float a = dot(ray.xz, ray.xz) - slope * slope;
	float b = dot(q.xz, ray.xz) - r * slope;
	float entry = c / max(0.00001, sqrt(max(0.0, b*b - a*c)) - b);
	return max(0.0, interval - entry);
}

vec3 radiance(float temperature, float reaction) {
	// Hot gas behind a ragged orange combustion front, then incandescent
	// soot and ash. Low-temperature smoke absorbs light from behind it.
	vec3 light = mix(vec3(.050, .032, .026), vec3(2.9, .125, .005), smoothstep(-.12, .23, temperature));
	light += vec3(4.1, 1.64, .075) * smoothstep(.18, .52, temperature);
	light += vec3(3.2, 5.6, 3.7) * smoothstep(.41, .88, temperature);
	return light + vec3(1.38, .46, .03) * reaction;
}

void fragment() {
	vec3 ray = normalize(exit_point - eye);
	float far_t = length(exit_point - eye);
	float near_t = max(0.1, far_t - thickness(exit_point, ray));
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 obstacle = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float limit = min(far_t, length(obstacle.xyz) / max(0.000001, obstacle.w));
	if (limit <= near_t) {
		discard;
	}

	// Slow down and roll outwards as the jet entrains air. The broad
	// eddies advect more slowly than the narrow stream of hot filaments.
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .005837))));
	int samples = int(clamp(10.0 + (limit - near_t) * 1.7, 11.0, 24.0));
	float step_size = (limit - near_t) / float(samples);
	vec3 p = eye + ray * (near_t + step_size * jitter);
	vec4 plume = vec4(0.0);
	for (int i = 0; i < samples; ++i) {
		float s = clamp(p.y / reach, 0.0, 1.0);
		float hot_front = smoothstep(.76, 1.0, s) * contact;
		float expansion = medium == 0 ? mix(.53, 1.0, power) : 1.0;
		float width = (nozzle + opening * p.y) * (expansion + .19 * hot_front);
		if (medium == 1) {
			// Liquids emerge from a narrow mouth before fanning into spray.
			width *= .18 + .82 * smoothstep(0., 3.8, p.y);
		}
		vec2 lateral = p.xz - drift * s * s;
		float fringe = length(lateral) / width;
		if (fringe < 1.48) {
			// Eddies grow and slow gradually. Limit longitudinal compression
			// at long range so a distant jet retains distinct tongues of flame.
			float spread = p.y / (p.y + 18.0);
			float stream = p.y * (.51 + .59 * spread);
			if (medium == 1 || medium == 4) {
				stream *= .42; // elongate streaks of spray and driven sleet
			} else if (medium == 3) {
				stream *= 1.66;
			}
			vec2 column = lateral * (1.0 - .54 * spread);
			vec3 flow = vec3(column.x, stream - age * 15.4, column.y);
			float roll = textureLod(eddies, flow * .061, 0.0).r - .5;
			vec3 fold = vec3(column.x, stream - age * 21.6, column.y) * vec3(.19, .096, .19);
			fold += vec3(roll * .36, -roll * .28, -roll * .23);
			float curl = textureLod(eddies, fold, 0.0).r - .5;
			float streak = textureLod(eddies, fold * vec3(2.65, 1.33, 2.65)
					+ vec3(curl * .28, -.45 * age, roll * .48), 0.0).r - .5;
			float churn = (roll + curl * .61 + streak * .29) * (.80 + .75 * smoothstep(0., 9., p.y));
			// Round the advancing front in free air, but stay alight all the
			// way to a solid surface. The last parcel cools and detaches.
			float tip = (1.0 - contact) * smoothstep(.90, 1., s);
			float fuel = 1.0 - fringe + churn - tip * .52;
			float trailing = smoothstep(-.8, .15, s - tail);
			// Cool along the full rated range, keeping the hottest core
			// incandescent all the way to a distant impact.
			float cooling = .42 * spread + .17 * p.y / max_reach;
			float heat = fuel + .105 - cooling - (1.0 - trailing) * .55;
			float seam = 1.0 - smoothstep(.0, .11, abs(heat - .20 + .36 * streak));
			float density = smoothstep(-.31, .32, fuel) * (1.0 - smoothstep(1.05, 1.48, fringe));
			density *= (1.0 - tip) * trailing;
			float opacity = 1.0 - exp(-density * step_size * 2.25 * power / max(.24, width));
			vec3 light = radiance(heat, seam);
			if (medium == 1) {
				float fluid = smoothstep(.23, .52, fuel);
				float foam = smoothstep(.15, .28, streak + curl * .26);
				light = mix(vec3(.31, .18, .02), vec3(2.8, 2.25, .05), fluid)
						+ vec3(1.4, 1.7, .63) * foam;
				opacity *= .28 + .72 * max(foam, fluid);
			} else if (medium == 2) {
				// The branching ribbons supply the channel itself.
				light = vec3(.36, .76, 2.9) * (.75 + .2 * sin(64.0 * age));
				opacity *= .17 * (1.0 - smoothstep(.0, .93, fringe));
			} else if (medium == 3) {
				float billow = smoothstep(-.28, .47, roll + .35 * curl + .11 * seam);
				light = mix(vec3(.017, .063, .036), vec3(.46, 1.46, .14), billow);
				opacity *= .4;
			} else if (medium == 4) {
				float glint = pow(max(.0, 2.7 * streak), 4.0);
				light = mix(vec3(.17, .53, .89), vec3(1.34, 2.32, 2.63),
						smoothstep(-.2, .45, heat)) + glint * 4.0;
				opacity *= .42;
			}
			plume += (1.0 - plume.a) * opacity * vec4(light, 1.0);
			if (plume.a > .983) {
				break;
			}
		}
		p += ray * step_size;
	}
	ALBEDO = .69 * plume.rgb / max(plume.a, .001);
	ALPHA = plume.a;
}
