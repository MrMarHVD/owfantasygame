shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform vec4 sediment : source_color;
instance uniform float age = 0.0;
instance uniform bool fiery = true;
instance uniform bool cold = false;
varying flat float phase;
varying flat float opacity;
varying flat float dust;
varying flat float jet;

void vertex() {
	// Layers are hot core, rolling dust, collapsing masonry and ballistic jets.
	dust = step(1.0, INSTANCE_CUSTOM.w);
	jet = step(3.0, INSTANCE_CUSTOM.w);
	float collapse = step(2.0, INSTANCE_CUSTOM.w) - jet;
	phase = fract(INSTANCE_CUSTOM.w);
	float radius = length(MODEL_MATRIX[0].xyz);
	float progress = age * mix(1., 1.8, dust - collapse);
	float surge = 1.0 - exp(-mix(12.0, 6.0, dust) * age);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 offset = radius * INSTANCE_CUSTOM.xyz;
	float size = mix(.96, .56, dust) * (.6 + .6 * phase);
	size *= .18 + .64 * surge + .42 * progress + collapse * (.62 - .18 * surge);
	vec3 across = INV_VIEW_MATRIX[0].xyz;
	vec3 along = INV_VIEW_MATRIX[1].xyz;
	if (jet > .5) {
		// Stretch each spray in its projected flight direction. Aerodynamic
		// resistance arrests the fine plume before the solid fragments land.
		float travel = 1. - exp(-5. * age);
		centre += offset * travel;
		centre.y -= 4.9 * age * age;
		vec3 velocity = offset * (5. * (1. - travel)) - vec3(0., 9.8 * age, 0.);
		vec3 tangent = cross(INV_VIEW_MATRIX[2].xyz, velocity);
		across = tangent / max(.001, length(tangent));
		along = cross(across, INV_VIEW_MATRIX[2].xyz);
		size = (.028 + .23 * travel + .24 * age) * (.65 + .48 * phase);
		along *= 1. + (5. + 3. * phase) * (1. - travel);
		progress = age * (cold ? 2.45 : 3.3);
	} else {
		centre += offset * (.04 + .96 * surge);
		centre += radius * vec3(.085, mix(.21 + phase * .19, .05, dust), -.038) * age;
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(across * radius * size, 0.),
			vec4(along * radius * size, 0.), INV_VIEW_MATRIX[2] * radius * size, vec4(centre, 1.0));
	opacity = (1.0 - smoothstep(.22, 1.4 + .8 * phase, progress))
			* smoothstep(.15 * radius * size, .52 * radius * size, -MODELVIEW_MATRIX[3].z);
	if (opacity < .004) {
		VERTEX.xy = vec2(0.0);
	}
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	vec2 flow = .29 * p + vec2(phase * 3.0, phase + .22 * age);
	float eddy = texture(turbulence, flow).r - .5;
	vec2 curl = vec2(eddy, texture(turbulence, flow + .3).r - .5);
	float lobes = texture(turbulence, 2.31 * flow + .32 * curl - vec2(0., .15 * age)).r - .5;
	float ash = texture(turbulence, 6.21 * flow + .8 * curl).r - .5;
	float volume = .57 - length(p + .27 * curl) + .58 * eddy + .39 * lobes + .18 * ash;
	float density = smoothstep(-.17, .17, volume) * (1.0 - smoothstep(.73, 1.0, length(p)));
	float cooling = age * (fiery ? 1. : 2.3) * (1.47 + .86 * phase);
	float heat = volume + .47 + .84 * lobes + .31 * ash - cooling;
	float hot = (1.0 - dust) * smoothstep(.04, .34, heat);
	vec3 flare = cold ? vec3(.42, .88, 1.) : vec3(1., .59, .13);
	vec3 core = mix(flare * 1.65, flare * 6., smoothstep(.21, .78, heat));
	core += vec3(6., 6., 4.6) * smoothstep(.51, .98, heat);
	vec3 smoke = mix(vec3(.079, .067, .054), sediment.rgb, max(dust, cold ? 1. : .37));
	smoke *= mix(1., cold ? 1.18 : .55, jet);
	ALBEDO = smoke * clamp(.91 - .32 * p.y + lobes + eddy, .32, 1.52);
	EMISSION = hot * core + flare * 10. * exp(-age * 23.) * (1.0 - dust);
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = -surface.z / max(surface.w, .000001) + VERTEX.z;
	float weight = mix(cold ? .27 : .39, .92, hot) + .27 * jet;
	ALPHA = density * opacity * smoothstep(.0, .23, gap) * weight;
}
