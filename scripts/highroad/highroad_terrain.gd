class_name HighroadTerrain
extends Node3D
## A fixed mountain pass. Resolution follows the walking corridor, with
## shared samples across changes of step so even oblique views have no seams.

const Massif := preload("res://scripts/highroad/highroad_massif.gd")
const GROUND := preload("res://assets/shaders/terrain_material.tres")
const SURFACE := preload("res://assets/shaders/highroad_terrain.gdshader")
const CELLS := 64

# Each interval terminates at its given endpoint and uses its own pitch.
# All junctions are exact multiples of the pitches on either side.
const EAST := [
	[-436, 0], [-184, 12], [-76, 4], [-44, 2], [-20, 1], [20, 0.5],
	[114, 1], [146, 2], [194, 4], [446, 12],
]
const SOUTH := [[-608, 0], [-224, 12], [32, 2], [304, 0.5], [340, 2], [400, 4], [592, 12]]

var surface := ShaderMaterial.new()
var _massif := Massif.new()

static var _xs := _axis(EAST)
static var _zs := _axis(SOUTH)
static var _heights := PackedFloat32Array()
static var _fold := _noise(47311, 0.033, 3)
static var _fracture := _noise(81997, 0.12, 2)


static func _noise(key: int, frequency: float, octaves: int) -> FastNoiseLite:
	var source := FastNoiseLite.new()
	source.seed = key
	source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	source.frequency = frequency
	source.fractal_octaves = octaves
	return source


## Elongate and skew each summit along its own fault. The sharp intersection
## between two spurs forms a ravine that carries the winter snow.
static func _spur(dx: float, dz: float, width: float, span: float, skew: float, peak: float) -> float:
	var u := (dx + skew * dz) / width
	var v := dz / span
	return peak * maxf(0.0, 1.0 - sqrt(u * u + v * v))


static func relief(x: float, z: float) -> float:
	var fold := _fold.get_noise_2d(x, z)
	var shards := _fracture.get_noise_2d(x, z)
	var ridge := 0.0
	# East escarpment, its south shoulder and a lower, broken western rim.
	var u := x + fold * 6.5
	var v := z + _fold.get_noise_2d(z + 31.0, -x) * 7.5
	if x > 12.0 and z > 10.0 and z < 310.0:
		ridge = _spur(u - 85, v - 145, 55, 89, -0.18, 114)
		ridge = maxf(ridge, _spur(u - 112, v - 116, 50, 74, 0.33, 98))
		ridge = maxf(ridge, _spur(u - 64, v - 174, 41, 55, -0.46, 69))
		ridge = maxf(ridge, _spur(u - 87, v - 211, 51, 73, 0.17, 52))
		ridge = maxf(ridge, _spur(u - 93, v - 80, 55, 63, -0.74, 38))
	if x < -12.0 and z > 0.0 and z < 370.0:
		ridge = _spur(u + 87, v - 187, 70, 74, 0.29, 30)
		ridge = maxf(ridge, _spur(u + 70, v - 102, 52, 79, 0.12, 17))
		ridge = maxf(ridge, _spur(u + 75, v - 264, 43, 81, -0.23, 27))
	if z < -36.0:
		ridge = _spur(u + 70, v + 160, 81, 98, -0.43, 119)
		ridge = maxf(ridge, _spur(u - 17, v + 181, 89, 95, 0.18, 82))
		ridge = maxf(ridge, _spur(u - 106, v + 145, 71, 91, -0.37, 96))

	# The distant ridgeline breaks up the horizon behind the nearer peaks.
	var rim := maxf(absf(x) - 130.0, absf(z - 80.0) - 248.0)
	if rim > 0.0:
		var range_noise := _fold.get_noise_2d(x * 0.36, z * 0.36)
		ridge = maxf(ridge, smoothstep(0.0, 150.0, rim) * (95.0 + 84.0 * range_noise))
	var hill := 3.0 + 3.0 * sin(0.047 * x + 0.022 * z + fold) + 4.6 * fold + 0.52 * shards
	if ridge <= 0.0:
		return hill
	# Erode chutes out of the softer beds behind the ribs of harder rock.
	if x > 10.0 and z > 40.0 and z < 280.0:
		var face := smoothstep(10., 16., x) * smoothstep(.0, 5., ridge)
		face *= smoothstep(40., 100., z) * smoothstep(280., 209., z)
		var valley := smoothstep(.57, .05, absf(_fold.get_noise_2d(u * .41, v * 1.23)))
		ridge *= 1.0 - face * (.11 + .16 * valley + .75 * smoothstep(62., 27., x))
	elif z < -76.0:
		ridge *= 1.0 - .22 * smoothstep(-76., -130., z) * smoothstep(0., 100., ridge)
	var rock := smoothstep(0, 22, ridge)
	# Fluted buttresses are narrow across the beds and long down the cliff.
	var flutes := absf(_fracture.get_noise_2d(u * 0.45, v * 0.89))
	var worn := ridge + rock * (6.0 - 13.0 * flutes + 4.1 * shards + 7.5 * fold)
	var bed := worn * 0.14 - x * 0.021 + z * 0.034
	var layer := smoothstep(0.26, 0.74, bed - floorf(bed)) - (bed - floorf(bed))
	return hill + worn + rock * 2.75 * layer


static func _axis(intervals: Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.append(intervals[0][0])
	for i in range(1, intervals.size()):
		var step: float = intervals[i][1]
		var start: float = intervals[i - 1][0]
		for j in int((intervals[i][0] - start) / step):
			result.append(start + (j + 1) * step)
	return result


## The city paving sits above bare soil, with its floor physics still at y=0.
static func drop(x: float, z: float) -> float:
	return 0.055 * (1.0 - smoothstep(62.0, 65.0, sqrt(x*x + z*z)))


static func _sample(i: int, j: int) -> float:
	var x := _xs[i]
	var z := _zs[j]
	var h := _heights[j * _xs.size() + i] if not _heights.is_empty() else HighroadPlan.height(x, z)
	return h - drop(x, z)


static func visual_height(x: float, z: float) -> float:
	return visual_ground(x, z).w


## Face normal and barycentric height at the actual triangle, for placing
## close vegetation on sloping banks without hovering or cutting into rock.
static func visual_ground(x: float, z: float) -> Vector4:
	var i := clampi(_xs.bsearch(x) - 1, 0, _xs.size() - 2)
	var j := clampi(_zs.bsearch(z) - 1, 0, _zs.size() - 2)
	var width := _xs[i+1] - _xs[i]
	var depth := _zs[j+1] - _zs[j]
	var u := (x - _xs[i]) / width
	var v := (z - _zs[j]) / depth
	var right := _sample(i+1, j)
	var back := _sample(i, j+1)
	var h: float
	var n: Vector3
	if u + v <= 1.0:
		var a := _sample(i, j)
		h = a + (right-a)*u + (back-a)*v
		n = Vector3((a-right)/width, 1, (a-back)/depth).normalized()
	else:
		var b := _sample(i+1, j+1)
		h = b + (back-b)*(1-u) + (right-b)*(1-v)
		n = Vector3((back-b)/width, 1, (right-b)/depth).normalized()
	return Vector4(n.x, n.y, n.z, h)


func build() -> void:
	if _heights.is_empty():
		var grid := PackedFloat32Array()
		grid.resize(_xs.size() * _zs.size())
		for j in _zs.size():
			for i in _xs.size():
				grid[j * _xs.size() + i] = HighroadPlan.height(_xs[i], _zs[j])
		_heights = grid
	surface.shader = SURFACE
	surface.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	for param in [&"grass_albedo", &"grass_normal", &"grass_roughness", &"dirt_albedo", &"dirt_normal",
			&"dirt_roughness", &"rock_albedo", &"rock_normal", &"rock_roughness", &"macro_noise"]:
		surface.set_shader_parameter(param, GROUND.get_shader_parameter(param))
	for z in range(0, _zs.size() - 1, CELLS):
		for x in range(0, _xs.size() - 1, CELLS):
			_patch(x, z, _xs, _zs, _heights, surface)
	_massif.build(self, surface)


func cliff_plants(library: VegetationLibrary) -> void:
	_massif.plant(self, library)


func _patch(x0: int, z0: int, xs: PackedFloat32Array, zs: PackedFloat32Array,
		h: PackedFloat32Array, surface: Material) -> void:
	var stride := xs.size()
	var width := mini(CELLS + 1, stride - x0)
	var depth := mini(CELLS + 1, zs.size() - z0)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var paint := PackedColorArray()
	var indices := PackedInt32Array()
	vertices.resize(width * depth)
	normals.resize(vertices.size())
	paint.resize(vertices.size())
	indices.resize((width - 1) * (depth - 1) * 6)
	var cursor := 0
	for row in depth:
		var j := row + z0
		var z := zs[j]
		var before := maxi(j - 1, 0)
		var after := mini(j + 1, zs.size() - 1)
		for column in width:
			var i := column + x0
			var x := xs[i]
			var left := maxi(i - 1, 0)
			var right := mini(i + 1, stride - 1)
			var index := row * width + column
			var y := h[j * stride + i]
			var dx := (h[j * stride + left] - h[j * stride + right]) / (xs[right] - xs[left])
			var dz := (h[before * stride + i] - h[after * stride + i]) / (zs[after] - zs[before])
			vertices[index] = Vector3(x, y, z)
			normals[index] = Vector3(dx, 1.0, dz).normalized()
			var hollows := (h[j * stride + left] + h[j * stride + right] - 2.0 * y) / (xs[right] - xs[left])
			hollows += (h[before * stride + i] + h[after * stride + i] - 2.0 * y) / (zs[after] - zs[before])
			var cover := 0.0
			if y < 26.0 and absf(x) < 102.0 and z > 63.0 and z < 359.0:
				cover = HighroadPlan.canopy(x, z)
			paint[index] = Color(cover, clampf(0.5 + hollows * 0.22, 0, 1), 0)
			if row == 0 or column == 0:
				continue
			indices[cursor] = index - width - 1
			indices[cursor + 1] = index - width
			indices[cursor + 2] = index - 1
			indices[cursor + 3] = index - 1
			indices[cursor + 4] = index - width
			indices[cursor + 5] = index
			cursor += 6

	# Use exactly the triangles seen on screen for grounding props and feet.
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for n in indices.size():
		faces[n] = vertices[indices[n]]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	ground.add_child(collision)
	add_child(ground)

	for k in vertices.size():
		vertices[k].y -= drop(vertices[k].x, vertices[k].z)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = paint
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tile := MeshInstance3D.new()
	tile.mesh = mesh
	tile.material_override = surface
	add_child(tile)
