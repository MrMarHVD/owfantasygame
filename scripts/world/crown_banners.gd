extends RefCounted
## Crimson standards hung from the piers on both faces of the Crown arcade.

const Materials := preload("res://scripts/world/crown_materials.gd")

## Original embroidery mask. Rasterise once so the full lion and both rows
## of braid filter together when the camera moves across the bowl.
const EMBROIDERY := """
<svg xmlns="http://www.w3.org/2000/svg" width="640" height="1536" viewBox="0 0 200 480">
<rect width="200" height="480" fill="black"/>
<g fill="none" stroke="#ddd">
  <rect x="5" y="9" width="190" height="465" stroke-width="3"/>
  <rect x="11" y="15" width="178" height="453"/>
  <rect x="8.5" y="12.5" width="183" height="458" stroke-width="1.5" stroke-dasharray="2 3"/>
  <path d="M11 15L100 54L189 15M11 468L100 396L189 468" stroke-width="2.5"/>
  <path d="M11 26L100 65L189 26M11 454L100 382L189 454"/>
</g>
<g fill="#fff">
  <path d="M100 31L105 55L120 60L105 65L100 98L95 65L80 60L95 55Z
    M100 339L106 381L124 390L106 398L100 441L94 398L76 390L94 381Z"/>
  <!-- Plumed tail and haunches -->
  <path d="M131 245C187 232 123 186 156 166C176 151 187 182 168 184
    C179 174 168 162 159 174C139 199 191 231 140 254Z"/>
  <path d="M161 168C190 148 150 139 168 115Q152 122 155 143Q146 131 148 120
    Q135 145 155 158Q148 157 145 153Q148 165 161 168Z"/>
  <path d="M107 234Q102 242 85 242Q64 241 64 263Q64 276 49 272L38 265
    Q26 261 22 271Q31 268 34 275Q22 273 19 285Q30 279 35 287Q26 288 28 300
    Q33 292 46 295L59 289L56 298Q82 288 84 269Q92 258 109 262Z"/>
  <path d="M72 168Q52 198 88 226Q113 241 100 264Q97 281 128 286L139 305
    Q141 312 126 311Q109 309 108 320Q117 317 122 321Q109 323 112 333Q118 326 129 327
    L152 330L151 310L161 319L155 293Q162 301 172 299L148 274Q158 248 128 236
    Q110 225 120 190Z"/>
  <!-- Forelegs -->
  <path d="M87 172L61 159L52 138Q64 127 51 116Q53 125 45 129Q43 111 31 114
    Q38 122 35 130Q23 116 17 129Q27 126 29 142Q40 149 42 165
    Q48 178 68 182L62 188L85 186Z"/>
  <path d="M82 187L53 197L39 188Q36 172 23 177Q30 181 29 190Q18 181 16 194
    Q27 190 27 202Q16 200 18 214Q23 206 37 208L54 216L76 210L73 218Q89 212 92 201Z"/>
  <!-- Mane, muzzle and open jaw -->
  <path d="M83 124Q85 115 100 114L94 108Q109 108 118 121L126 112Q131 122 127 131
    L143 150L130 147Q132 162 145 169L134 168Q135 181 147 193L128 186
    Q137 202 149 205Q138 210 125 203L134 221Q118 220 109 208L102 221
    L90 202L80 208L84 192L69 195Q67 178 86 162L70 165L64 156L72 151L73 156
    Q96 155 82 143L73 146L70 151L61 143L59 131L79 129Z"/>
  <path d="M85 151Q76 146 65 151Q56 157 56 145Q59 151 64 148Q79 141 85 151Z"/>
</g>
<g fill="black">
  <path d="M82 129L99 122L90 131L85 131L82 128Z M58 132L68 133L60 139Z
    M114 133Q113 125 123 120L122 126Z M97 138Q112 149 91 162Q121 151 97 138Z"/>
  <path d="M117 146Q110 163 126 171Q116 160 117 146Z
    M85 181Q88 170 107 161Q89 166 85 181Z M102 171Q93 185 105 199Q98 183 102 171Z
    M112 174Q111 191 127 196Q116 187 112 174Z M87 212Q95 225 111 226L101 228Z
    M99 263Q99 243 125 245Q103 246 101 266Z M116 265Q121 277 140 280L130 281Z"/>
</g>
</svg>
"""

## The crossbar fixes the upper edge. Folds spread out from its rings
## and a slower wave travels down the free end, including the cut fringe.
const DAMASK := """
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D braid : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wool : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying float fade;

void vertex() {
	float u = UV.x;
	float v = UV.y;
	float seed = dot(MODEL_MATRIX[3].xz, vec2(1.73, 0.57));
	float wind = TIME * 1.3 + seed;
	float sway = 8.0 * v + 3.0 * u - wind;
	float gather = 31.416 * u + v * sin(sway);
	float roll = 12.566 * u + 4.0 * v + 0.6 * sin(wind);
	float tension = smoothstep(0.0, 0.17, v);
	float width = 0.14 + 0.03 * sin(seed);
	float tuck = abs(u - 0.5);
	VERTEX.x += v * (0.21 * sin(wind) + 0.38 * (0.5 - u));
	VERTEX.z += tension * (width * sin(gather) + 0.17 * sin(roll)) + 0.35 * v * sin(sway);
	VERTEX.y += tension * (0.09 * cos(gather) + 2.6 * tuck * pow(v, 4.0));
	if (v > 0.999) {
		VERTEX.y -= mod(round(u * 40.0), 2.0) * (0.49 + 0.11 * sin(seed + 70.0 * u));
	}
	float slope = tension * (width * (31.416 + 3.0 * v * cos(sway)) * cos(gather)
		+ 2.14 * cos(roll)) + 1.05 * v * cos(sway);
	NORMAL = normalize(vec3(-slope / 6.5, v * 0.18 * cos(sway), 1.0));
	TANGENT = normalize(vec3(1.0, 0.0, slope / 6.5));
	BINORMAL = -cross(NORMAL, TANGENT);
	fade = 0.86 + 0.13 * sin(seed) + 0.12 * sin(gather) + 0.19 * v;
}

void fragment() {
	float gold = max(texture(braid, UV).r, smoothstep(0.975, 0.988, UV.y));
	vec2 thread_uv = UV * vec2(14.0, 34.0);
	float thread = dot(texture(wool, thread_uv).rgb, vec3(0.3, 0.6, 0.1)) - 0.182;
	vec3 dye = mix(vec3(0.25, 0.009, 0.016), vec3(0.98, 0.52, 0.115), gold);
	ALBEDO = dye * fade * clamp(1.0 + thread * 2.1, 0.56, 1.5);
	METALLIC = 0.34 * gold;
	ROUGHNESS = 0.87 - gold * 0.36 - 0.35 * thread;
	NORMAL_MAP = texture(weave, thread_uv).rgb;
	NORMAL_MAP_DEPTH = 0.72;
}
"""


static var _cloth: PlaneMesh


## Shared with the pier. The origin is the centre of the spar, facing +Z.
static func cloth() -> PlaneMesh:
	if not _cloth:
		_cloth = PlaneMesh.new()
		_cloth.orientation = PlaneMesh.FACE_Z
		_cloth.size = Vector2(6.5, 16.0)
		_cloth.center_offset = Vector3.DOWN * 8.0
		_cloth.subdivide_width = 39
		_cloth.subdivide_depth = 23
		_cloth.material = _damask()
	return _cloth


static func build(parent: Node3D) -> void:
	var banners := MultiMesh.new()
	banners.transform_format = MultiMesh.TRANSFORM_3D
	banners.mesh = cloth()
	banners.instance_count = 72
	var spars := CityMesh.new()
	var brass := CityMesh.new()
	var frames: Array[Transform3D] = []
	for bay in 48:
		var angle := TAU * (bay + 0.5) / 48.0
		for exterior in [false, true]:
			if exterior and bay % 2:
				continue
			var radius := 129.8 if exterior else 106.2
			var point := Vector3((256 + radius) * cos(angle), 89 if exterior else 90,
					(192 + radius) * sin(angle))
			var normal := Vector3(cos(angle) / (256 + radius), 0, sin(angle) / (192 + radius)).normalized()
			if not exterior:
				normal = -normal
			var frame := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), point)
			spars.frame = frame
			brass.frame = frame
			_mount(spars, brass)
			if exterior:
				frame.basis.y *= 22.0 / 16.0
			banners.set_instance_transform(frames.size(), frame)
			frames.append(frame)
	var standards := MultiMeshInstance3D.new()
	standards.name = "LionStandards"
	standards.multimesh = banners
	standards.set_meta(&"blast_frames", frames)
	standards.extra_cull_margin = 1.0
	parent.add_child(standards)
	spars.colors.fill(Color.WHITE)
	brass.colors.fill(Color.WHITE)
	spars.instantiate(parent, "StandardSpars", Materials.timber())
	brass.instantiate(parent, "StandardFinials", Materials.gold())


static func _mount(spars: CityMesh, brass: CityMesh) -> void:
	spars.cylinder(Vector3.LEFT * 3.76, Vector3.RIGHT * 3.76, 0.115, 0.115, &"oak")
	spars.cylinder(Vector3.FORWARD * 3.5, Vector3.ZERO, 0.17, 0.16, &"oak")
	for side in [-1.0, 1.0]:
		var axis: Vector3 = Vector3.RIGHT * side
		spars.cylinder(Vector3.FORWARD * 1.55, axis * 2.5, 0.075, 0.075, &"oak", 6)
		brass.cylinder(axis * 3.44, axis * 3.66, 0.16, 0.16, &"gold")
		brass.cylinder(axis * 3.66, axis * 3.84, 0.12, 0.24, &"gold")
		brass.cylinder(axis * 3.84, axis * 4.31, 0.24, 0, &"gold")
		for i in 3:
			var x := 0.62 + i * 1.26
			brass.cylinder(axis * (x - 0.07), axis * (x + 0.07), 0.14, 0.14, &"gold", 8)


static func _damask() -> Material:
	var image := Image.new()
	var error := image.load_svg_from_string(EMBROIDERY)
	if error != OK:
		push_error("Crown lion embroidery failed to rasterise")
		return Materials.red()
	image.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = DAMASK
	material.set_shader_parameter("braid", ImageTexture.create_from_image(image))
	material.set_shader_parameter("wool", preload("res://assets/textures/clothing/wool_albedo.jpg"))
	material.set_shader_parameter("weave", preload("res://assets/textures/clothing/wool_normal.png"))
	return material
