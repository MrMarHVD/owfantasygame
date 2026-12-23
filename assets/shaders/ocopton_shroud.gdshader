shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/ocopton_flow.gdshaderinc"

uniform sampler2D vapour : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool spine;
uniform bool billows;

varying float ink;
varying float glint;
varying vec2 flow;

void vertex() {
	vec3 p = billows ? INSTANCE_CUSTOM.xyz : VERTEX;
	ink = nightfall(p);
	float t = air.w;
	float twist = dot(p, vec3(7.3, 5.6, -9.1)) - 4.4 * t;
	float phase = dot(p, vec3(4.7, -2.5, 5.2)) + 3.17 * t;
	glint = smoothstep(.54, 1., sin(twist + 1.38 * cos(phase)));
	flow = vec2(.42 * p.x + .31 * p.y - .35 * p.z - .28 * t, .5 + .24 * sin(phase));
	mat2 spin;
	vec3 stem = warp_shadow(p, ink, spin);
	if (billows) {
		// Wisps shed by the living spine swell as they rise. Orient the
		// soft outer layer towards the camera even at grazing angles.
		float seed = INSTANCE_CUSTOM.w;
		float age = fract(seed * 19. + t * (.51 + .39 * seed));
		float angle = TAU * seed + 1.35 * age;
		ink *= sin(PI * age);
		// Just-shed ink stays on the filament. Older wisps slip into
		// the space the turn just vacated before the wind carries them.
		stem.xz = shadow_yaw(.74 * inertia.y * age * (1. - pulse.y)) * stem.xz;
		stem.xz += age * (.18 * vec2(cos(angle), sin(angle)) + .044 * air.xz);
		stem.y += age * (.34 + .1 * sin(phase));
		float size = (.23 + .26 * seed) * (.77 + .84 * age);
		VERTEX = stem + transpose(mat3(MODELVIEW_MATRIX)) * VERTEX * size;
		flow = vec2(.18 * UV.x + seed - .17 * t, .19 + .62 * UV.y + .11 * sin(angle));
	} else {
		VERTEX = stem;
		NORMAL.xz = spin * NORMAL.xz;
		if (!spine) {
			float edge = abs(2. * UV.y - 1.);
			VERTEX += .055 * edge * vec3(sin(twist), cos(phase), sin(phase - twist));
			flow = vec2(UV.x - .226 * t + .037 * sin(twist), UV.y);
		}
	}
}

void fragment() {
	vec4 smoke = texture(vapour, flow);
	float density = smoke.a;
	float rim = 0.;
	float life = 1. - pulse.y;
	if (spine) {
		// Keep the middle solid as the edges tear away, exposing brief
		// violet-blue caustics on the silhouette beside the moving ink.
		float facing = abs(dot(NORMAL, VIEW));
		rim = glint * pow(1. - min(facing, 1.), 2.) * (.24 + density);
		density = (.055 * life + .945 * ink) * smoothstep(.03, .48, facing + .24 * density);
	} else if (billows) {
		vec2 d = UV * 2. - 1.;
		float z = texture(scene_depth, SCREEN_UV).r;
		vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
		float gap = VERTEX.z - scene.z / max(scene.w, .00001);
		density *= .76 * ink * (1. - smoothstep(.0, 1., dot(d,d))) * smoothstep(.0, .14, gap);
		rim = .11 * glint * density;
	} else {
		density *= (.052 * life + .86 * ink);
		rim = .19 * glint * smoke.a;
	}
	ALBEDO = vec3(.0013,.0011,.0041) + smoke.rgb * .22
			+ vec3(.10, .064, .28) * rim * (1. + pulse.x);
	ALPHA = density * smoothstep(.08, .36, -VERTEX.z);
}
