shader_type spatial;

#include "res://assets/shaders/equipment_relief.gdshaderinc"

// Local millimetres keep the grind and engraving fixed during a swing.
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D inlay : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec2 steel;

void vertex() {
	steel = VERTEX.xy * 1000.0;
}

// Interpolate the profile stations in tools/sculta/weapons/longsword.sculta.
float half_width(float y) {
	float width = mix(28.0, 26.0, clamp((y-143.0)/12.0, 0.0, 1.0));
	width = mix(width, 18.5, clamp((y-155.0)/605.0, 0.0, 1.0));
	width = mix(width, 14.0, clamp((y-760.0)/140.0, 0.0, 1.0));
	width = mix(width, 8.5, clamp((y-900.0)/80.0, 0.0, 1.0));
	return mix(width, 0.2, clamp((y-980.0)/50.0, 0.0, 1.0));
}

void fragment() {
	float y = steel.y;
	float u = abs(steel.x) / half_width(y);
	float aa = clamp(fwidth(u)*0.48, 0.008, 0.25);
	float hollow = smoothstep(145.0, 180.0, y) * (1.0-smoothstep(650.0, 760.0, y));
	float floor_mask = hollow * (1.0-smoothstep(0.24-aa, 0.24+aa, u));
	float shoulder = hollow * (1.0-smoothstep(0.36-aa, 0.36+aa, u)) - floor_mask;
	float edge = smoothstep(0.85-aa, 0.85+aa, u);
	float forte = 1.0-smoothstep(142.0, 155.0, y);

	// Broad cloudy temper, fine lengthwise polish and a separate edge grind.
	float cloud = texture(grain, steel*vec2(0.005,0.0018)).r - 0.5;
	float brush = texture(grain, steel*vec2(0.41,0.009)).r - 0.5;
	float hone = texture(grain, vec2(steel.x, y+abs(steel.x)*0.73)*vec2(0.025,0.28)).r - 0.5;
	float grain_value = mix(brush, hone, edge);
	vec3 metal = mix(vec3(0.48,0.54,0.61), vec3(0.20,0.25,0.32), forte);
	metal = mix(metal, vec3(0.115,0.166,0.219), floor_mask);
	metal += shoulder*0.15;
	metal = mix(metal, vec3(0.83,0.87,0.90), edge);
	metal *= 1.0 + 0.17*cloud + 0.19*grain_value;
	// The honed line breaks at small nicks in the outer bevel. The inlay
	// sits in a channel, with the cutting tool's outline below the gold.
	float nick = smoothstep(0.23, 0.43, hone + 0.25 * cloud) * edge;
	metal *= 1.0 - nick * 0.19;
	float rough = 0.295 + 0.11*floor_mask + 0.04*forte - 0.08*shoulder - 0.115*edge;
	rough += 0.16*grain_value + 0.09*cloud + 0.20*nick;

	// Channel masks on both faces, with the sun centered on the ricasso.
	vec2 mark = texture(inlay, vec2(0.5, 0.0) + (steel-vec2(0.0,96.0))/vec2(32.0,512.0)).rg;
	metal = mix(metal, vec3(0.015,0.021,0.033), mark.g);
	ALBEDO = mix(metal, vec3(0.94,0.54,0.17)*(1.0+cloud*0.24), mark.r);
	ROUGHNESS = mix(mix(clamp(rough,0.14,0.55),0.58,mark.g),0.23,mark.r);
	METALLIC = 0.87 - 0.39*mark.g;
	float relief = 0.19 * cloud + 0.036 * grain_value - 0.11 * nick;
	NORMAL = equipment_normal(VERTEX, NORMAL, relief + 0.075 * mark.r - 0.18 * mark.g);
}
