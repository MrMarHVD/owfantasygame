shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D cover : filter_linear, repeat_disable;
uniform vec2 grid;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D trail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rut : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cut : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D caustics : filter_linear_mipmap, repeat_enable;
#include "res://assets/shaders/crown_sand.gdshaderinc"

varying vec3 wp;
varying vec3 normal;

void vertex() {
	wp = VERTEX;
	normal = NORMAL;
}

void island(vec2 p, vec3 n, out vec3 color, out vec2 detail, out float rough) {
	vec3 masks = texture(cover, .5+p/grid).rgb;
	float cloud = texture(macro_noise,p*.0038).r;
	float speckle = texture(macro_noise,p*.065).r;
	float washes = texture(macro_noise,p*.014).r;
	float variation = (washes-.5)*.44+ (cloud-.5)*.72+(speckle-.5)*.38;
	float apron = length(p/vec2(431.,367.));
	if (apron < .995) {
		// Stagger the coursing. Roll the exposed lips into dark, sandy joints.
		vec2 tile = p / vec2(1.41,.88) + (speckle-.5)*.029;
		float aa = max(.002, length(fwidth(tile)));
		tile.x += mod(floor(tile.y),2.)*.5;
		vec2 id = floor(tile);
		float tone = fract(52.982*fract(dot(id,vec2(.06711,.00584))));
		vec2 edge = fract(tile)-.5;
		vec2 gap = (.5-abs(edge))*vec2(1.41,.88);
		float edge_dist = min(gap.x,gap.y);
		float grout = (1.-smoothstep(.005,.014+aa,edge_dist))*(1.-smoothstep(.04,.21,aa));
		vec2 stone_uv = p*.39;
		float grain = texture(block,stone_uv).g;
		color = vec3(.49,.38,.267)*(.44+2.05*grain)*(.75+tone*.27+variation*.5);
		color = mix(color,vec3(.094,.067,.046),grout);
		detail = (texture(cut,stone_uv).rg-.5)*vec2(1.4,-1.4);
		vec2 bevel = gap.x < gap.y ? vec2(sign(edge.x),0) : vec2(0,sign(edge.y));
		detail += bevel*.38*(1.-smoothstep(.008,.036,edge_dist))*(1.-smoothstep(.01,.1,aa));
		rough = .71+grout*.17;
	} else {
		float canopy = smoothstep(.05,.72,masks.r+variation);
		float rock = smoothstep(.18,.46,1.-n.y+variation*.25+smoothstep(110.,192.,wp.y)*.29);
		float sand = smoothstep(.05,.9,masks.g+variation*.5);
		// Along the high ridge the path wears through shale, with short
		// runs of bare bedrock interrupting the packed earth.
		float ridge = smoothstep(50.,142.,wp.y);
		float path = smoothstep(.02,.95,masks.b+variation*.58);
		path *= 1.0-ridge*smoothstep(.1,.82,cloud+variation)*.60;
		const mat2 twist = mat2(vec2(.6,.8),vec2(-.8,.6));
		vec2 uv = twist*p*.296;
		vec2 alternate = p*.214;
		float blend = smoothstep(.26,.67,washes);
		vec2 trail_uv = p*.28;
		vec2 stone_uv = p*.16+vec2(.083,-.084)*wp.y;
		vec3 grass = mix(texture(grass_albedo,uv).rgb, texture(grass_albedo,alternate).rgb, blend);
		grass *= mix(vec3(.23,.56,.14),vec3(.75,.89,.39),clamp(.52+variation*1.65,0.,1.));
		color = mix(grass, texture(dirt_albedo,alternate).rgb*vec3(.60,.59,.45),canopy);
		vec2 turf_n = (texture(grass_normal,uv).rg-.5)*twist+.5;
		detail = mix(mix(turf_n,texture(grass_normal,alternate).rg,blend),texture(dirt_normal,alternate).rg,canopy);
		color = mix(color,texture(rock_albedo,stone_uv).rgb*1.43,rock);
		detail = mix(detail,texture(rock_normal,stone_uv).rg,rock);
		vec3 grit = texture(trail,trail_uv).rgb;
		vec2 rut_n = texture(rut,trail_uv).rg;
		vec3 road = grit*mix(vec3(.95,.84,.74),vec3(.65,.76,.88),ridge)*(.92+variation);
		color = mix(color,road,path);
		detail = mix(detail,rut_n,path);
		float wet = 1.-smoothstep(.17,.42,wp.y+variation*.25);
		vec3 shore = vec3(.66,.48,.28)*(.51+grit.g*.98+variation*.53)*(1.-.51*wet);
		color = mix(color,shore,sand);
		detail = mix(detail, mix(rut_n,texture(rut,p*1.4).rg,.58), sand);
		detail = (detail-.5)*vec2(1.65,-1.65)*(1.-.53*sand);
		rough = mix(texture(grass_roughness,uv).r,.82,max(sand,path))-.49*wet;
		if (wp.y < 0.) {
			float glints = texture(caustics,p*.12+TIME*.028).r + texture(caustics,p.yx*.16-TIME*.04).r;
			color *= .8+.42*glints;
		}
	}
}

void fragment() {
	vec2 p = wp.xz;
	vec3 n = normalize(normal);
	vec3 color = vec3(0.0);
	vec2 detail = vec2(0.0);
	float rough = 0.0;
	float ao = 1.0;
	float spec = 0.5;
	// Keep a subpixel-width blend where the sand meets the paving.
	float edge = length(p * vec2(0.75, 1.0)) - 192.0;
	float pixel = max(0.001, fwidth(edge) * 0.5);
	if (edge > -pixel) {
		island(p, n, color, detail, rough);
		if (UV.x > 0.0) {
			vec2 uv = p * 0.43;
			float rubble = texture(trail, uv).g;
			float broken = smoothstep(0.01, 0.19, UV.x * (0.65 + 1.9 * rubble));
			vec3 soil = texture(dirt_albedo, uv).rgb * vec3(0.51, 0.38, 0.27);
			soil *= (0.64 + 1.9 * rubble) * (1.0 - 0.57 * smoothstep(0.15, 1.20, UV.x));
			color = mix(color, soil, broken);
			detail = mix(detail, (texture(dirt_normal, uv).rg - 0.5) * vec2(2., -2.), broken);
			rough = mix(rough, 0.93 - 0.24 * rubble, broken);
		}
	}
	if (edge < pixel) {
		vec3 sand;
		vec2 relief;
		float sand_ao;
		float sand_rough;
		arena_sand(p, UV.x, sand, relief, sand_ao, sand_rough);
		float cover_sand = 1.0 - smoothstep(-pixel, pixel, edge);
		color = mix(color, sand, cover_sand);
		detail = mix(detail, relief, cover_sand);
		rough = mix(rough, sand_rough, cover_sand);
		ao = mix(ao, sand_ao, cover_sand);
		spec = mix(spec, 0.26, cover_sand);
	}
	AO = ao;
	SPECULAR = spec;
	NORMAL = mat3(VIEW_MATRIX)*normalize(n+vec3(detail.x,0,detail.y));
	ALBEDO = color;
	ROUGHNESS = clamp(rough,.19,.97);
}
