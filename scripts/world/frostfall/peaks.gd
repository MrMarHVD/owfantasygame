extends RefCounted
## The headwall, its hanging valleys and a second, more distant divide.
## Each summit sets x, z, height and the lean of its descending spur.

const DIVIDE := [
	Vector4(-764, -590, 454, .24), Vector4(-598, -628, 372, -.5),
	Vector4(-523, -733, 455, -.53), Vector4(-405, -818, 422, .6),
	Vector4(-364, -776, 452, .49), Vector4(-255, -854, 380, -.29),
	Vector4(-144, -705, 304, -.36), Vector4(-86, -685, 315, .47),
	Vector4(-46, -697, 286, .68), Vector4(97, -795, 346, -.64),
	Vector4(190, -781, 396, -.29), Vector4(274, -726, 389, .63),
	Vector4(326, -729, 457, .52), Vector4(382, -759, 413, .29),
	Vector4(504, -641, 429, -.38), Vector4(556, -655, 478, .37),
	Vector4(682, -586, 395, -.28),
]
const SPURS := [
	Vector4(-284, -221, 162, .32), Vector4(-202, -337, 175, -.58),
	Vector4(-117, -399, 155, .55), Vector4(-65, -383, 174, -.52),
	Vector4(-40, -398, 156, .21), Vector4(89, -443, 194, -.26),
	Vector4(167, -325, 191, .56), Vector4(195, -305, 167, .3),
	Vector4(242, -259, 177, -.2),
]
const GROUND := preload("res://assets/shaders/terrain_material.tres")
var _fold := FastNoiseLite.new()
var _rib := FastNoiseLite.new()


func build(root: Node3D, land: RefCounted) -> void:
	_fold.seed = 8739
	_fold.frequency = .009
	_fold.fractal_octaves = 3
	_rib.seed = 90134
	_rib.frequency = .029
	_rib.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_rib.fractal_octaves = 4
	_rib.fractal_gain = .5

	var xs := _axis(1170, 1170)
	var zs := _axis(1200, 860)
	var points := PackedVector3Array()
	var width := xs.size()
	points.resize(width * zs.size())
	for j in zs.size():
		for i in width:
			var x := xs[i]
			var z := zs[j]
			var h := _height(x, z)
			if absf(x) < 75.0 and absf(z) < 144.0:
				var edge := maxf(smoothstep(65, 75, absf(x)), smoothstep(126, 144, absf(z)))
				h = lerpf(minf(h, land.height(x, z) - 2.0), h, edge)
			points[j * width + i] = Vector3(x, h, z)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/frostfall/peaks.gdshader")
	mat.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	for parameter in ["macro_noise", "rock_albedo", "rock_normal"]:
		mat.set_shader_parameter(parameter, GROUND.get_shader_parameter(parameter))
	var range_mesh := MeshInstance3D.new()
	range_mesh.name = "FrostfallDivide"
	range_mesh.mesh = _surface(points, xs, zs)
	range_mesh.material_override = mat
	range_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(range_mesh)
	_add_collision(range_mesh, points, width)
	land.range_x = xs
	land.range_z = zs
	land.range_vertices = points


## Concentrate triangles at the feet of the cliffs.
func _axis(negative: float, positive: float) -> PackedFloat32Array:
	var axis := PackedFloat32Array([0.0])
	var t := 0.0
	while t < negative:
		t += maxf(1.54, t * .013)
		axis.append(-t)
	axis.reverse()
	t = 0.0
	while t < positive:
		t += maxf(1.54, t * .013)
		axis.append(t)
	return axis


func _height(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var scale := 1.0 + 2.6 * smoothstep(80, 800, d)
	var a := _fold.get_noise_2d(x * .69, z * .81)
	var b := _fold.get_noise_2d(-z, x)
	var u := x + a * 11.0 * scale
	var v := z + b * 8.0 * scale
	var lateral := absf(u) - 75.0 + 12.0 * sin(v * .018)
	var rise := maxf(lateral, v - 143.0)
	var wall := minf(rise * 1.23, 33.0 + rise * .29 + 32.0 * a)
	var outer := .33 * d + 93.0 * a + 38.0 * b
	var h := lerpf(wall, outer, smoothstep(220, 540, d))
	# Talus closes the sides of the ice tongue and rises with its upper sheet.
	if z < -12.0 and z > -240.0:
		var bench := smoothstep(55, 87, absf(x + 6.0 * a)) * smoothstep(12, 36, -z)
		bench *= 1.0 - smoothstep(175, 240, -z)
		var shelf := 28.0 - (z + 32.0) * .37 + 8.0 * b
		h = maxf(h, -8.0 + (shelf + 8.0) * bench)
	if z < -130.0:
		# The saddle under the ice flows continuously up to the upper firn.
		var bed := 70.0 + (-z - 165.0) * .258 + 9.0 * a
		h = lerpf(h, maxf(h, bed), smoothstep(130, 160, -z))
		if z > -625.0 and absf(x) < 510.0:
			h = _crest(SPURS, h, u, v)
		if z < -300.0:
			h = _crest(DIVIDE, h, u, v)
	# Two scales of eroded rock ribs and thinner tilted beds.
	var rib := _rib.get_noise_2d(u + v * .45, v * .49)
	var splinter := _rib.get_noise_2d(u * 2.47 - v * .65, v * 1.68)
	h += (6.6 * rib + 3.1 * splinter) * scale
	h += .73 * scale * sin((h + u * .31 - v * .15) * .59)
	return h - 290.0 * smoothstep(890, 1160, d)


func _crest(peaks: Array, base: float, u: float, v: float) -> float:
	for peak: Vector4 in peaks:
		var depth := v - peak.y
		var flank := absf(u - peak.x + depth * peak.w)
		var drop := maxf(flank * 1.33 + absf(depth) * .25, flank * .43 + absf(depth) * 1.02)
		base = maxf(base, peak.z - drop)
	return base


func _surface(points: PackedVector3Array, xs: PackedFloat32Array, zs: PackedFloat32Array) -> ArrayMesh:
	var width := xs.size()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	normals.resize(points.size())
	colors.resize(points.size())
	var rows := zs.size()
	indices.resize((width - 1) * (rows - 1) * 6)
	var k := 0
	for j in rows:
		for i in width:
			var id := j * width + i
			var p := points[id]
			var left := points[id - 1] if i > 0 else p
			var right := points[id + 1] if i < width - 1 else p
			var front := points[id - width] if j > 0 else p
			var back := points[id + width] if j < rows - 1 else p
			var dx := right - left
			var dz := back - front
			normals[id] = dz.cross(dx).normalized()
			var laplace := (left.y + right.y + front.y + back.y - 4.0 * p.y) / (dx.x + dz.z)
			colors[id] = Color(_shadow(points, xs, zs, p), clampf(.5 + laplace, 0, 1), 0)
			if i == width - 1 or j == rows - 1:
				continue
			indices[k] = id
			indices[k + 1] = id + 1
			indices[k + 2] = id + width
			indices[k + 3] = id + width
			indices[k + 4] = id + 1
			indices[k + 5] = id + width + 1
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Sample the ridge horizon along the fixed sun direction (-.82, .52, .24).
## This extends terrain self-shadowing beyond the dynamic shadow cascades.
func _shadow(points: PackedVector3Array, xs: PackedFloat32Array, zs: PackedFloat32Array, p: Vector3) -> float:
	if p.y < -2.0:
		return 0.0
	var horizon := 0.0
	var distance := maxf(5, absf(p.x) * .033)
	while distance < 285.0:
		var i := xs.bsearch(p.x - distance)
		var j := zs.bsearch(p.z + distance * .293)
		if i == 0 or j >= zs.size():
			break
		var delta := points[j * xs.size() + i] - p
		horizon = maxf(horizon, (delta.y - 1.0) / maxf(-delta.x, 1.0))
		if horizon > .81:
			return 1.0
		distance *= 1.78
	return smoothstep(.54, .81, horizon)


## Only the lower slopes intersect the traversable outwash terrain.
func _add_collision(parent: MeshInstance3D, points: PackedVector3Array, width: int) -> void:
	var faces := PackedVector3Array()
	for i in points.size() - width - 1:
		var p := points[i]
		if absf(p.x) > 220 or absf(p.z) > 220 or p.y < -12:
			continue
		faces.append(p)
		faces.append(points[i + 1])
		faces.append(points[i + width])
		faces.append(points[i + width])
		faces.append(points[i + 1])
		faces.append(points[i + width + 1])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
