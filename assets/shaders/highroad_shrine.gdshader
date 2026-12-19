shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// CityPaint stores its swatch number in alpha. Finish the stone, enamel,
// brass, wax and flame in one draw using the same rain and mineral fields.
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 origin;
uniform vec3 along;
uniform float moisture : hint_range(0.,1.);
varying vec3 p;
varying vec3 world_normal;
varying float flicker;

void vertex() {
	world_normal = NORMAL;
	vec3 r = VERTEX - origin;
	p = vec3(dot(r,along),r.y,dot(r,cross(along,vec3(0.,1.,0.))));
	flicker = 0.;
	if (int(round(255. * COLOR.a)) == 26) {
		float phase = p.x * 15. + p.z * 26.;
		flicker = .6 * sin(TIME * 10. + phase) + .4 * sin(TIME * 17. + 2. * phase);
		VERTEX.xyz += along * flicker * .004;
		VERTEX.y += .003 * flicker;
	}
}

void fragment() {
	int id = int(round(255. * COLOR.a));
	vec3 n = normalize(world_normal);
	vec3 tangent = abs(n.y) > .86 ? normalize(cross(n,vec3(0.,0.,1.))) : normalize(cross(n,vec3(0.,1.,0.)));
	vec3 bitangent = cross(n,tangent);
	vec2 uv = vec2(dot(p.xz,vec2(.83,.64)),p.y + .39 * p.z);
	vec2 q = vec2(dot(p.xz,vec2(-.48,.89)),p.y - .54 * p.x);
	// Intersect two oblique projections to carry the patina continuously
	// across the radial cuts and the depth of the recessed arch.
	vec3 rock = texture(stone,uv * .85).rgb;
	vec3 fleck = texture(stone,q * 2.15).rgb;
	vec2 slope = texture(grain,uv * 1.45).rg * 2. - 1.;
	vec2 detail = texture(grain,q * 3.9).rg * 2. - 1.;
	float stain = texture(stone,uv * vec2(2.1,.26)).g;
	float pocket = smoothstep(.08,.25,rock.g + .47 * fleck.g);
	float wash = 1. - smoothstep(.052,.225,stain);
	float weather = (.54 * wash + .46 * pocket);
	float foot = 1. - smoothstep(.04,.72,p.y);
	float drip = smoothstep(.56,.99,abs(p.x)) * (1. - smoothstep(1.6,2.6,p.y));
	float wet = clamp(.24 * moisture + .52 * foot + .18 * drip + .32 * wash - .24,0.,1.);
	float shelter = 1. - smoothstep(.06,.38,p.z);
	float shade = shelter * smoothstep(.8,.94,p.y) * (1. - smoothstep(.53,.96,abs(p.x)));
	vec3 color = pow(COLOR.rgb,vec3(2.2));
	float rough = .76;
	float metal = 0.;
	vec2 perturb = .24 * slope + .09 * detail;

	if (id <= 8) {
		bool slate = id >= 6;
		// Oxide under the ledges, runoff on the faces, velvet moss where
		// the cap, base and shoulders hold rain. Keep the sheltered bay dry.
		float ledge = max(0.,n.y);
		float joint = smoothstep(.2,.85,-n.y);
		float crown = smoothstep(2.37,2.81,p.y);
		vec3 leaf = texture(moss,uv * 1.4).rgb;
		float bloom = .19*drip + .42*ledge + .28*foot + .26*crown + .40*weather
				+ .85*leaf.g + wet*.27 + .22 * (rock.g - rock.b) - .34*shade;
		float growth = smoothstep(.68,.97,bloom + .12*drip + .08*crown);
		// Wick soot feathers up under the stone canopy and along the
		// lower drum. Keep the dry arch crown in the open air clean.
		float plume = abs(abs(p.x) - .29 + .035*wash);
		float soot = (1.-smoothstep(.05,.34,plume)) * (1.-smoothstep(.04,.25,p.z));
		soot *= smoothstep(.85,1.14,p.y) * (1.-smoothstep(1.18,1.78,p.y));
		soot += smoothstep(.44,.94,-n.y) * smoothstep(1.84,2.36,p.y);
		color *= 1. - clamp(soot*(.41+.24*wash),0.,.67);
		color *= (.45 + .62*rock.g + .62*fleck.g + .11*(1.-wash)) * vec3(.91,.95,1.);
		color *= (1. - .24*joint - .32*wet);
		color = mix(color,leaf * vec3(.54,.74,.36),growth);
		rough = mix((slate ? .60 : .81) - .36*wet,.94,growth);
		perturb += slope * (.19 + .24 * growth);
	} else if (id == 15 || id == 16) {
		// Deep bronze in the cuts; abraded brass on the turned ridges.
		float oxide = smoothstep(.49,.80,weather + .4*(rock.g-rock.b) + .18*wet);
		if (id == 15) {
			color = mix(vec3(.39,.157,.036),vec3(.88,.526,.134),.26+.64*pocket);
		}
		color = mix(color,vec3(.055,.127,.118),oxide*.80);
		metal = .77 - oxide*.53;
		rough = .32 + .17*wash + oxide*.23;
		perturb = slope * .079 + detail * .095;
	} else if (id == 14) {
		float rim = smoothstep(.24,.50,length(p.xy - vec2(0.,1.655)));
		color *= (.82 + 1.38*rock.g + 1.70*fleck.g) * (1.-.52*rim);
		color += vec3(.63,.32,.055)*smoothstep(.33,.51,fleck.r)*pocket;
		rough = .35 + .16 * wash;
		perturb *= .24;
	} else if (id == 19) {
		color *= vec3(.88,.74,.54);
		rough = .56;
		perturb *= .04;
	} else if (id == 26) {
		EMISSION = vec3(1.,.46,.086) * (4.9 + flicker);
		color = vec3(.71,.25,.01);
		perturb = vec2(0.);
	}
	ALBEDO = color * (1.-.19 * shade);
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = 1.-.28 * shade;
	NORMAL = normalize((VIEW_MATRIX * vec4(n + perturb.x*tangent - perturb.y*bitangent,0.)).xyz);
}
