shader_type spatial;
render_mode diffuse_burley;
instance uniform vec3 coat_tint = vec3(1.);
instance uniform float patch_seed = 0.;
instance uniform float paint_amount = 0.;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y)*q.z);
}

float spots(vec2 p) {
    vec2 i = floor(p);
    vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
               mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x), f.y);
}

void fragment() {
    vec2 p = UV * vec2(4.,2.5);
    float markings = smoothstep(.34,.48,COLOR.g);
    vec3 base = COLOR.rgb * mix(coat_tint, vec3(1.), markings);
    vec2 patch = p * 2.8 + patch_seed;
    float grain = spots(p*vec2(60.,150.));
    float pattern = spots(patch) + .20*(spots(patch*4.)-.5) + .08*(grain-.5);
    float white = smoothstep(.62,.67,pattern)*paint_amount;
    ALBEDO = mix(base,vec3(.69,.64,.56),white)*(.94+.12*grain);
    ROUGHNESS = .59+.12*grain;
    SPECULAR = .32;
}
