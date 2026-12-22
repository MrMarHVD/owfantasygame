extends RefCounted
## Unreachable mainland across the northern strait. Its two highest summits
## frame the north gate from the south stands, with open water to the south.

# X, Z, elevation and drift of each spur towards the coast, in metres per metre.
const SUMMITS := [
	Vector4(-2260, -2830, 399, -.45), Vector4(-1630, -3270, 537, .23),
	Vector4(-1110, -2990, 471, -.37), Vector4(-814, -2680, 412, .47),
	Vector4(-672, -3120, 532, -.73), Vector4(-436, -2990, 581, .35),
	Vector4(-217, -2740, 577, -.64), Vector4(-132, -2770, 553, .63),
	Vector4(58, -2640, 475, .37), Vector4(224, -3330, 599, -.46),
	Vector4(461, -3490, 720, -.68), Vector4(652, -3380, 650, .42),
	Vector4(895, -3540, 646, -.45), Vector4(1075, -3170, 540, .55),
	Vector4(1290, -2590, 429, -.41), Vector4(1600, -3310, 532, -.54),
	Vector4(2190, -3030, 493, .63), Vector4(2440, -2480, 288, -.33),
]
const COLUMNS := 681
const ROWS := 122
const SHADOW_STEPS := [1, 2, 4, 7, 11, 17, 25]


static func build(parent: Node3D) -> void:
	var folds := FastNoiseLite.new()
	folds.seed = 18374
	folds.frequency = .0025
	folds.fractal_octaves = 4
	var ribs := FastNoiseLite.new()
	ribs.seed = 8641
	ribs.frequency = .008
	ribs.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ribs.fractal_octaves = 3
	var points := PackedVector3Array()
	points.resize(COLUMNS * ROWS)
	for j in ROWS:
		var z := -4080.0 + j * 24.0
		for i in COLUMNS:
			var x := (i - (COLUMNS - 1) * .5) * 9.0
			points[j * COLUMNS + i] = Vector3(x, _height(x, z, folds, ribs), z)

	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/crown_skyline.gdshader")
	material.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	var mainland := MeshInstance3D.new()
	mainland.name = "NorthernDivide"
	mainland.mesh = _surface(points)
	mainland.material_override = material
	mainland.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mainland.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mainland)


static func _height(x: float, z: float, folds: FastNoiseLite, ribs: FastNoiseLite) -> float:
	var fold := folds.get_noise_2d(x, z)
	var u := x + 42.0 * fold
	var v := z + 48.0 * folds.get_noise_2d(-z, x)
	# A lower, forested coastal range crosses in front of the alpine saddles.
	var foothills := 342.0 - .36 * absf(v + 2130.0 + u * .19) - .075 * absf(u)
	var h := maxf(foothills, 448.0 - .41 * absf(v + 3050.0 - u * .07)) + 78.0 * fold
	for summit: Vector4 in SUMMITS:
		var depth := v - summit.y
		if absf(depth) > 1240 or absf(u - summit.x) > 1900:
			continue
		var flank := absf(u - summit.x - depth * summit.w)
		var fall := maxf(.42 * flank + .2 * absf(depth), .21 * flank + .61 * absf(depth))
		h = maxf(h, summit.z - fall)
	# Oblique ribs run downhill into narrower chutes.
	var relief := ribs.get_noise_2d(u - .67 * v, .43 * v)
	relief += .38 * ribs.get_noise_2d(2.38 * u + .72 * v, v)
	h += 19.0 * (relief - .35)
	# Sea inlets cut into the foot of the hills between the smaller headlands.
	var inlet := 230.0 * sin(x * .006) + 115.0 * sin(x * .013) + 175.0 * fold
	var coast := smoothstep(-2110, -1320, z + inlet)
	var bluffs := 55.0 + 128.0 * fold + 22.0 * relief - .25 * (v + 1610.0)
	bluffs += 90.0 * folds.get_noise_2d(v * 1.4, u * .82)
	h = lerpf(h, bluffs, coast)
	var edge := maxf(smoothstep(2390, 3030, absf(x)), smoothstep(-1470, -1180, z))
	return h - 480.0 * edge - 630.0 * smoothstep(3610, 4070, -z)


## Bake shadows past the island's sun cascades. Each four columns east and
## one row south approximate the azimuth of the evening sun.
static func _surface(points: PackedVector3Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	var shade := PackedColorArray()
	var indices := PackedInt32Array()
	normals.resize(points.size())
	shade.resize(points.size())
	indices.resize((COLUMNS - 1) * (ROWS - 1) * 6)
	var k := 0
	for j in ROWS:
		for i in COLUMNS:
			var id := j * COLUMNS + i
			var p := points[id]
			var dx := (points[id + 1] if i + 1 < COLUMNS else p) - (points[id - 1] if i > 0 else p)
			var dz := (points[id + COLUMNS] if j + 1 < ROWS else p) - (points[id - COLUMNS] if j > 0 else p)
			normals[id] = dz.cross(dx).normalized()
			var slope := 0.0
			for step: int in SHADOW_STEPS:
				if i + step * 4 >= COLUMNS or j + step >= ROWS:
					break
				slope = maxf(slope, (points[id + step * (COLUMNS + 4)].y - p.y) / (36.0 * step))
			shade[id] = Color(smoothstep(.31, .52, slope), 0, 0)
			if i + 1 == COLUMNS or j + 1 == ROWS:
				continue
			indices[k] = id
			indices[k + 1] = id + 1
			indices[k + 2] = id + COLUMNS
			indices[k + 3] = id + COLUMNS
			indices[k + 4] = id + 1
			indices[k + 5] = id + COLUMNS + 1
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = shade
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
