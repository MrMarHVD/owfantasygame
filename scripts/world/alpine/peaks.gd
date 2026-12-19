extends RefCounted
## Snow range surrounding the valley. A finer lattice on the northern face
## resolves the summit ridges without paying that cost on every horizon.

const SURFACE := preload("res://scripts/world/alpine/peaks_snow.gdshader")
const FRACTURE := preload("res://assets/textures/highroad/fracture.png")
const GROUND := preload("res://assets/shaders/terrain_material.tres")

# x, z, summit elevation, horizontal drift of the descending ridge.
const SUMMITS := [
	Vector4(-545, -680, 203, 0.4), Vector4(-409, -762, 233, -0.6),
	Vector4(-328, -681, 195, 0.67), Vector4(-233, -794, 251, -0.65),
	Vector4(-177, -703, 205, 0.64), Vector4(-116, -764, 250, 0.39),
	Vector4(-72, -744, 278, -0.60), Vector4(-39, -773, 246, -0.24),
	Vector4(59, -809, 222, 0.62), Vector4(139, -733, 251, -0.53),
	Vector4(207, -708, 207, 0.71), Vector4(314, -792, 226, 0.43),
	Vector4(462, -683, 204, -0.72), Vector4(582, -739, 231, 0.54),
]

var _fold := FastNoiseLite.new()
var _gully := FastNoiseLite.new()


func build(parent: Node3D, land: RefCounted) -> void:
	_fold.seed = land.seed + 10921
	_fold.frequency = 0.006
	_fold.fractal_octaves = 3
	_gully.seed = land.seed + 8791
	_gully.frequency = 0.020
	_gully.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_gully.fractal_octaves = 4
	_gully.fractal_gain = 0.47

	var xs := _axis(-1500, [[-600, 9], [600, 2.5], [1500, 9]])
	var zs := _axis(-1400, [[-940, 10], [-440, 2.5], [680, 5], [1120, 10]])
	var stride := xs.size()
	var points := PackedVector3Array()
	points.resize(stride * zs.size())
	for j in zs.size():
		var z := zs[j]
		for i in stride:
			var x := xs[i]
			var edge := maxf(absf(x) - 420.0, maxf(-500.0 - z, z - 240.0))
			var y := -50.0
			if edge >= -30.0:
				y = _height(x, z, edge)
				if edge < 85.0:
					# Start buried, then carry the valley's edge into the first foothills.
					var ground: float = land.height(clampf(x, -420, 420), clampf(z, -500, 240))
					y = lerpf(ground + minf(2.5, edge + 1.5), y, smoothstep(0, 85, edge))
			points[j * stride + i] = Vector3(x, y, z)
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("fracture", FRACTURE)
	material.set_shader_parameter("macro_noise", GROUND.get_shader_parameter("macro_noise"))
	var ridge := MeshInstance3D.new()
	ridge.name = "SnowRange"
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridge.mesh = _mesh(points, xs, zs)
	ridge.material_override = material
	parent.add_child(ridge)


func _axis(first: float, spans: Array) -> PackedFloat32Array:
	var axis := PackedFloat32Array([first])
	for span in spans:
		var pitch: float = span[1]
		for i in roundi((span[0] - first) / pitch):
			axis.append(first + (i + 1) * pitch)
		first = span[0]
	return axis


func _height(x: float, z: float, edge: float) -> float:
	var fold := _fold.get_noise_2d(x, z)
	var cross_fold := _fold.get_noise_2d(z, -x)
	var u := x + 20.0 * fold
	var v := z + 18.0 * cross_fold
	var relief := _gully.get_noise_2d(u * 1.05 + v * 0.32, v * 0.55)
	var rim := 108.0 + 62.0 * fold + 38.0 * _gully.get_noise_2d(u * 0.21, v * 0.24)
	rim += 66.0 * smoothstep(65, 280, edge)
	if z < -430.0:
		# Far side of the col, visible through the gaps between the horns.
		rim += 117.0 * smoothstep(900.0, 1100.0, -v)
		if z > -980.0 and absf(x) < 820.0:
			var massif := 0.0
			for peak: Vector4 in SUMMITS:
				if absf(peak.x - u) > 350.0:
					continue
				var depth := v - peak.y
				var flank := absf(u - peak.x + depth * peak.w)
				var fall := maxf(flank * 0.82 + absf(depth) * 0.39,
						flank * 0.29 + absf(depth) * 0.88)
				massif = maxf(massif, peak.z - fall)
			var saddle := 156.0 + fold * 32.0 - absf(v + 685.0) * 0.36
			var skyline := maxf(massif, saddle)
			var focus := smoothstep(980, 890, -z) * smoothstep(820, 580, absf(x)) * smoothstep(430, 580, -z)
			rim = lerpf(rim, skyline, focus)
	# Fluted buttresses, with a finer set of oblique beds across the ribs.
	var rib := _gully.get_noise_2d(u * 2.3, v * 1.3)
	var h := rim + 11.0 * relief + 4.8 * rib
	var layer := h * 0.073 + u * 0.023 - v * 0.011
	return h + 0.73 * sin(layer * TAU)


## Sweep a sun ray from west to east along the same azimuth as the valley
## light. The range sits beyond the last dynamic shadow cascade.
func _mesh(points: PackedVector3Array, xs: PackedFloat32Array, zs: PackedFloat32Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	var paint := PackedColorArray()
	var indices := PackedInt32Array()
	var stride := xs.size()
	normals.resize(points.size())
	paint.resize(points.size())
	indices.resize((stride - 1) * (zs.size() - 1) * 6)
	var cursor := 0
	var shadow := PackedFloat32Array()
	shadow.resize(zs.size())
	for i in stride:
		var step := xs[i] - xs[maxi(0, i - 1)]
		for j in zs.size():
			var index := j * stride + i
			var p := points[index]
			var next := mini(j + 1, zs.size() - 1)
			var along := minf(1.0, 0.4125 * step / maxf(0.1, zs[next] - p.z))
			var cover := lerpf(shadow[j], shadow[next], along) - 0.70 * step
			shadow[j] = maxf(p.y, cover)
			if absf(p.x) < 390.0 and p.z > -470.0 and p.z < 210.0:
				normals[index] = Vector3.UP
				continue
			var left := points[index - 1] if i > 0 else p
			var right := points[index + 1] if i < stride - 1 else p
			var front := points[index - stride] if j > 0 else p
			var back := points[next * stride + i]
			normals[index] = (back - front).cross(right - left).normalized()
			var hollow := (left.y + right.y - p.y * 2.0) / (right.x - left.x)
			hollow += (front.y + back.y - p.y * 2.0) / (back.z - front.z)
			paint[index] = Color(smoothstep(0.25, 5.0, cover - p.y), clampf(0.5 + hollow * 0.3, 0, 1), 0)
			if i == 0 or j == 0:
				continue
			indices[cursor] = index - stride - 1
			indices[cursor + 1] = index - stride
			indices[cursor + 2] = index - 1
			indices[cursor + 3] = index - 1
			indices[cursor + 4] = index - stride
			indices[cursor + 5] = index
			cursor += 6
	indices.resize(cursor)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = paint
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
