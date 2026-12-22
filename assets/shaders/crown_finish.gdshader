shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform sampler2D stains : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color;
uniform int kind;
varying vec3 point;
varying vec3 face;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(face);
	vec3 axis = abs(n);
	// Project by stone face in world metres, including the scaled arches.
	vec3 u = axis.x > axis.z ? vec3(0,0,1) : vec3(1,0,0);
	vec3 v = vec3(0,-1,0);
	if (axis.y > max(axis.x,axis.z)) {
		u = vec3(1,0,0);
		v = vec3(0,0,1);
	}
	vec2 p = vec2(dot(point,u),dot(point,v));
	vec2 uv = p * (kind == 0 ? .33 : .94);
	vec3 raw = texture(pigment, uv).rgb;
	vec2 bump = texture(relief, uv).rg - .5;
	float rough = texture(wear, uv).r;
	float age = texture(stains,p*vec2(.083,.053)+point.y*.007).g;
	float grit = dot(raw,vec3(.3,.57,.13));
	vec3 color = COLOR.rgb * tint.rgb;
	float strength = .9;
	if (kind == 0) {
		// Water lines at the foot of the masonry, mineral bloom and soot.
		float damp = (1.0-smoothstep(20.0,20.4+age,point.y)) * (1.0-age);
		float bloom = smoothstep(.21,.61,age);
		// Salt collects in the joints of the great exterior piers. Let the
		// smaller podium blocks and the benches keep their modelled edges.
		float outer = smoothstep(.951,.988,length(point.xz/vec2(384.,320.)));
		float height = point.y-20.;
		float streaks = texture(stains,vec2(p.x*.31, height*.056)).r;
		float wash = 1.0-smoothstep(.0,2.6+streaks*3.,height);
		if (outer > 0.0 && axis.y < .22) {
			vec2 tile = vec2(p.x/1.88, height/.85) + .009*(grit-.3);
			float width = length(fwidth(tile));
			tile.x += mod(floor(tile.y),2.)*.5;
			float shade = fract(52.982*fract(dot(floor(tile),vec2(.06711,.00584))));
			vec2 local = fract(tile)-.5;
			vec2 lip = (.5-abs(local))*vec2(1.88,.85);
			float edge = min(lip.x,lip.y);
			float joint = outer*(1.-smoothstep(.002,.019+width,edge))*(1.-smoothstep(.03,.13,width));
			color *= mix(1.,.84+shade*.22,outer)*(1.-.56*joint);
			bump += (lip.x<lip.y ? vec2(sign(local.x),0.) : vec2(0.,-sign(local.y)))*joint*.34;
		}
		color *= (1.-wash*(.13+.35*(1.-streaks))) * (.82+.36*streaks);
		color *= mix(vec3(.34,.29,.25),vec3(.79,.76,.73),bloom);
		color *= clamp(.45+2.25*grit,.34,1.34) * (1.0-.41*damp);
		rough = clamp(rough+.1-.24*damp,.38,.94);
	} else if (kind == 1) {
		color *= clamp(.69+grit+age*.16,.6,1.0);
		rough = .22+.28*rough;
		METALLIC = .84;
		strength = .18;
	} else if (kind == 2) {
		color *= clamp(.22+grit*3.5,.24,1.15);
	} else {
		color *= .63 + .57*grit;
		BACKLIGHT = color * .45;
		strength = .42;
	}
	vec3 detail = u*bump.x-v*bump.y;
	NORMAL = mat3(VIEW_MATRIX) * normalize(n+strength*(detail-n*dot(n,detail))) * (FRONT_FACING ? 1.0 : -1.0);
	ROUGHNESS = rough;
	ALBEDO = color;
}
