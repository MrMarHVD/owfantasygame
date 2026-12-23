shader_type spatial;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

instance uniform float bend = 0.0;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wood;

void vertex() {
	wood = VERTEX;
	// Bend smoothly from the rigid riser to the horn nock. Preserve the
	// undeformed position for grain, laminations and chased fittings.
	vec2 shoulder = vec2(0.29 * sign(VERTEX.y), 0.012);
	float a = -sign(VERTEX.y) * bend * smoothstep(0.15, 0.48, abs(VERTEX.y));
	mat2 flex = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX.yz = shoulder + flex * (VERTEX.yz - shoulder);
	NORMAL.yz = flex * NORMAL.yz;
}

float stripe(float d, float width) {
	float aa = max(fwidth(d) * 0.45, 0.00015);
	return 1.0 - smoothstep(width-aa, width+aa, abs(d));
}

void fragment() {
	float y = abs(wood.y);
	float x = abs(wood.x);
	// Growth grain runs continuously through both limbs. The two nocks
	// share the same fittings but never repeat the same maple markings.
	float rings = texture(grain, vec2(wood.x + wood.z*0.32, wood.y*0.042)*14.0).r;
	float width = mix(0.022, 0.011, clamp((y-0.24)/0.41, 0.0, 1.0));
	float bevel = smoothstep(0.78, 0.92, x/width);
	vec3 maple = mix(vec3(0.117,0.032,0.009), vec3(0.47,0.18,0.044), rings);
	vec3 colour = mix(maple, vec3(0.65,0.38,0.15), bevel);
	// A black horn overlay protects the recurve from string abrasion.
	colour = mix(colour, vec3(0.022,0.025,0.030), smoothstep(0.687,0.69,y));
	float collar = max(stripe(y-0.198,0.006), stripe(y-0.210,0.002));
	float cap = max(stripe(y-0.706,0.004), stripe(y-0.676,0.0025));
	float chevron = stripe(y-0.212 + x*1.4,0.0016);
	float vein = stripe(x - (0.010 - (y-0.210)*0.031),0.0013)
		* smoothstep(0.21,0.216,y) * (1.0-smoothstep(0.53,0.536,y));
	float brass = max(max(cap,collar),max(chevron,vein));
	ALBEDO = mix(colour,vec3(0.78,0.40,0.087),brass);
	float scuff = smoothstep(0.56, 0.78, rings) * (1.0 - bevel);
	ROUGHNESS = mix(0.35 + 0.15*rings, 0.23 + 0.12*scuff, brass);
	NORMAL = equipment_normal(VERTEX, NORMAL, rings * 0.12 + brass * 0.16);
	METALLIC = 0.74*brass;
}
