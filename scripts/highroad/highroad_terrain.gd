class_name HighroadTerrain
extends Node3D
## A fixed mountain pass. Resolution follows the walking corridor, with
## shared samples across changes of step so even oblique views have no seams.

const Massif := preload("res://scripts/highroad/highroad_massif.gd")
const Crater := preload("res://scripts/world/blast_crater.gd")
const GROUND := preload("res://assets/shaders/terrain_material.tres")
const SURFACE := preload("res://assets/shaders/highroad_terrain.gdshader")
const CELLS := 64

# Each interval is an exact multiple of its pitch and ends at its stated boundary.
const EAST := [
	[-436, 0], [-316, 12], [-184, 4], [-76, 4], [-44, 2], [-20, 1], [20, 0.5],
	[114, 1], [146, 2], [194, 4], [446, 9],
]
const SOUTH := [[-608, 0], [-368, 12], [-224, 6], [-96, 2], [32, 1], [304, 0.5], [340, 2], [400, 4], [592, 12]]

# Columns run along the fixed sun's azimuth. Each cell covers 3 m.
const SKY_WIDTH := 544
const SKY_DEPTH := 416
const SKY_STEP := 3.0
const SUN := HighroadLight.SUN_DIRECTION
const SHEAR := SUN.x / SUN.z

var surface := ShaderMaterial.new()
var _massif := Massif.new()
var _horizon := PackedFloat32Array()
var _ground := PackedFloat32Array()
var _patches: Dictionary[Rect2i, Patch] = {}

class Patch:
	var tile := MeshInstance3D.new()
	var shape := ConcavePolygonShape3D.new()

static var _xs := _axis(EAST)
static var _zs := _axis(SOUTH)
static var _heights := PackedFloat32Array()
static var _range := _noise(21197, 0.011, 2)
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


## The old outer range sampled metre-wide cracks on a 12 m grid. A
## broad, warped watershed gives the distant ridgelines room to erode.
static func _ranges(x: float, z: float, rim: float) -> float:
	var bend := _range.get_noise_2d(x * .5, z * .5)
	var u := x + 26.0 * bend
	var v := z + 22.0 * _range.get_noise_2d(-z * .56, x * .56)
	var fault := absf(_range.get_noise_2d(u * .8, v * 1.04))
	var ridge := 80.0 + 46.0 * bend - 52.0 * fault
	# The fractured western headwall overlooks a lower scree fan. Keep
	# the saddle between the two high summits visible from the village.
	if x < -130.0:
		var west := _spur(u + 252, v - 38, 112, 109, .27, 119)
		west = maxf(west, _spur(u + 228, v - 145, 94, 89, -.45, 92))
		west = maxf(west, _spur(u + 279, v + 71, 117, 93, .21, 127))
		ridge = maxf(west * (1.0 - .23 * fault), ridge)
	return smoothstep(0.0, 107.0, rim) * ridge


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
		ridge = maxf(ridge, _ranges(x, z, rim))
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
	# Match the frequency of gullies to the sampling pitch, including
	# the narrow foreland where two resolutions meet.
	var outer := smoothstep(104., 165., maxf(absf(x), maxf(-z, z - 230.)))
	var talus := smoothstep(67., 102., -z) * smoothstep(60., 0., ridge)
	rock *= 1.0 - .64 * talus
	# Fluted buttresses are narrow across the beds and long down the cliff.
	var flutes := absf(_fracture.get_noise_2d(u * 0.45, v * 0.89))
	var chutes := 6.0 - 13.0 * flutes + 4.1 * shards + 7.5 * fold
	if outer > 0.0:
		var erosion := _fold.get_noise_2d(x * .72, z * .71)
		hill = lerpf(hill, 3. + 2. * erosion, outer * smoothstep(0., 16., ridge))
		var gorges := absf(_range.get_noise_2d(x * 1.32, z * 1.59))
		chutes = lerpf(chutes, 4. - 15. * gorges + 8. * erosion, outer)
	var worn := ridge + rock * chutes
	var bed := worn * 0.14 - x * 0.021 + z * 0.034
	var layer := smoothstep(0.26, 0.74, bed - floorf(bed)) - (bed - floorf(bed))
	return hill + worn + rock * (2.75 + 2.0 * outer) * layer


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


static func _sample(i: int, j: int, grid: PackedFloat32Array) -> float:
	var x := _xs[i]
	var z := _zs[j]
	var h := grid[j * _xs.size() + i] if not grid.is_empty() else HighroadPlan.height(x, z)
	return h - drop(x, z)


static func visual_height(x: float, z: float) -> float:
	return visual_ground(x, z).w


## Face normal and barycentric height at the actual triangle, for placing
## close vegetation on sloping banks without hovering or cutting into rock.
static func visual_ground(x: float, z: float, grid := _heights) -> Vector4:
	var i := clampi(_xs.bsearch(x) - 1, 0, _xs.size() - 2)
	var j := clampi(_zs.bsearch(z) - 1, 0, _zs.size() - 2)
	var width := _xs[i+1] - _xs[i]
	var depth := _zs[j+1] - _zs[j]
	var u := (x - _xs[i]) / width
	var v := (z - _zs[j]) / depth
	var right := _sample(i+1, j, grid)
	var back := _sample(i, j+1, grid)
	var h: float
	var n: Vector3
	if u + v <= 1.0:
		var a := _sample(i, j, grid)
		h = a + (right-a)*u + (back-a)*v
		n = Vector3((a-right)/width, 1, (a-back)/depth).normalized()
	else:
		var b := _sample(i+1, j+1, grid)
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
	# The deterministic placement grid stays pristine across scene reloads.
	_ground = _heights.duplicate()
	add_to_group(&"blast_terrain")
	_horizon.resize(SKY_WIDTH * SKY_DEPTH)
	_horizon.fill(-32.)
	surface.shader = SURFACE
	surface.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	for param in [&"grass_albedo", &"grass_normal", &"grass_roughness", &"dirt_albedo", &"dirt_normal",
			&"dirt_roughness", &"rock_albedo", &"rock_normal", &"rock_roughness", &"macro_noise"]:
		surface.set_shader_parameter(param, GROUND.get_shader_parameter(param))
	# Smaller collision shapes along the walking corridor keep blast
	# updates local without multiplying draws in the surrounding ranges.
	for z in range(0, _zs.size() - 1, CELLS):
		for x in range(0, _xs.size() - 1, CELLS):
			var width := mini(CELLS, _xs.size() - x - 1)
			var depth := mini(CELLS, _zs.size() - z - 1)
			var step := CELLS
			if _xs[x] <= 20 and _xs[x + width] >= -20 and _zs[z] < 304 and _zs[z + depth] > 62:
				step = CELLS / 2
			for j in range(0, depth, step):
				for i in range(0, width, step):
					var area := Rect2i(x + i, z + j, mini(step, width - i) + 1, mini(step, depth - j) + 1)
					_patch(area, _xs, _zs, _ground, surface)
	_massif.build(self, surface)
	surface.set_shader_parameter("horizon", _skyline())
	surface.set_shader_parameter("horizon_scale", Vector3(1. / (SKY_WIDTH * SKY_STEP), SHEAR,
			1. / (SKY_DEPTH * SKY_STEP)))
	_horizon.clear()


func ground_height(x: float, z: float) -> float:
	return visual_ground(x, z, _ground).w


## Cut the shared samples first. Expand the dirty range by one sample so
## opposite edges of a patch get identical positions and slope normals.
func excavate(point: Vector3, radius: float, lift_paving := false) -> bool:
	var p := to_local(point)
	if radius <= 0.0 or absf(p.y - ground_height(p.x, p.z)) > 0.5:
		return false
	var center := Vector2(p.x, p.z)
	if not lift_paving and center.length_squared() <= 62.0 * 62.0:
		return false
	var start := Vector2i(_xs.bsearch(p.x - radius), _zs.bsearch(p.z - radius))
	var stop := Vector2i(_xs.bsearch(p.x + radius), _zs.bsearch(p.z + radius))
	var changed := false
	var affected := false
	for j in range(start.y, stop.y):
		for i in range(start.x, stop.x):
			var site := Vector2(_xs[i], _zs[j])
			# Only the district can lift the paving over the festival square.
			var cut := Crater.depth(site - center, radius)
			if not lift_paving:
				cut *= smoothstep(62.0, 65.0, site.length())
			affected = affected or cut > 0.0
			var k := j * _xs.size() + i
			var y := _heights[k] - cut
			if y < _ground[k] - 0.0001:
				_ground[k] = y
				changed = true
	if not changed:
		return affected
	var dirty := Rect2i(start, stop - start).grow(1)
	for area in _patches:
		if dirty.intersects(area):
			_patch(area, _xs, _zs, _ground, surface)
	var low := Vector2(_xs[maxi(0, start.x - 1)], _zs[maxi(0, start.y - 1)])
	var high := Vector2(_xs[mini(stop.x, _xs.size() - 1)], _zs[mini(stop.y, _zs.size() - 1)])
	var bounds := Rect2(low, high - low)
	for part in get_parent().get_children():
		if part is HighroadLane or part is HighroadForest:
			part.excavate(self, bounds)
	_clear_cover(bounds)
	return true


## Remove uprooted clumps from both detail and distance batches. All pass
## plant batches use terrain-local coordinates and static bounds.
func _clear_cover(bounds: Rect2) -> void:
	for node: MultiMeshInstance3D in get_tree().get_nodes_in_group(&"highroad_cover"):
		if node.get_world_3d() != get_world_3d():
			continue
		var batch := node.multimesh
		var box := batch.custom_aabb
		if not bounds.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
			continue
		var count := batch.visible_instance_count
		if count < 0:
			count = batch.instance_count
		var remaining := count
		for i in range(count - 1, -1, -1):
			var p := batch.get_instance_transform(i).origin
			if not bounds.has_point(Vector2(p.x, p.z)):
				continue
			var y := visual_height(p.x, p.z)
			if absf(p.y - y) > 0.5 or y - ground_height(p.x, p.z) < 0.01:
				continue
			remaining -= 1
			if remaining != i:
				batch.set_instance_transform(i, batch.get_instance_transform(remaining))
				if batch.use_custom_data:
					batch.set_instance_custom_data(i, batch.get_instance_custom_data(remaining))
		if remaining < count:
			batch.visible_instance_count = remaining


## Stamp both the terrain and overhanging cliffs before mesh upload.
func record_horizon(vertices: PackedVector3Array) -> void:
	for p in vertices:
		if p.y < 8.0:
			continue
		var x := floori((p.x - p.z * SHEAR) / SKY_STEP) + SKY_WIDTH / 2
		var z := floori(p.z / SKY_STEP) + SKY_DEPTH / 2
		var i := z * SKY_WIDTH + x
		_horizon[i] = maxf(_horizon[i], p.y)


## Beyond the last cascade, a world-space height threshold approximates
## direct shadow. A second sweep from the opposite side measures how much
## of the sky is hidden between ridges. No per-frame shadow pass is needed.
func _skyline() -> ImageTexture:
	var bytes := PackedByteArray()
	bytes.resize(_horizon.size() * 2)
	var fall := SKY_STEP * SUN.y / SUN.z
	for x in range(1, SKY_WIDTH - 1):
		var shadow := -32.
		for z in range(SKY_DEPTH - 1, -1, -1):
			var i := z * SKY_WIDTH + x
			# Allow adjacent samples to cover holes on coarser slopes.
			var h := maxf(_horizon[i], maxf(_horizon[i-1], _horizon[i+1]) - 2.5)
			shadow = maxf(h, shadow - fall)
			bytes[2*i] = roundi(shadow + 32.)
		var opposite := -32.
		for z in SKY_DEPTH:
			var i := z * SKY_WIDTH + x
			opposite = maxf(_horizon[i], opposite - fall)
			bytes[2*i + 1] = roundi(opposite + 32.)
	var image := Image.create_from_data(SKY_WIDTH, SKY_DEPTH, false, Image.FORMAT_RG8, bytes)
	return ImageTexture.create_from_image(image)


func cliff_plants(library: VegetationLibrary, exclusion: RefCounted = null) -> void:
	_massif.plant(self, library, exclusion)


func _patch(area: Rect2i, xs: PackedFloat32Array, zs: PackedFloat32Array,
		h: PackedFloat32Array, surface: Material) -> void:
	var patch: Patch = _patches.get(area)
	var rebuilding := patch != null
	if not rebuilding:
		patch = Patch.new()
		_patches[area] = patch
	var x0 := area.position.x
	var z0 := area.position.y
	var stride := xs.size()
	var width := area.size.x
	var depth := area.size.y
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
			var cut := clampf(_heights[j * stride + i] - y, 0, 1) if rebuilding else 0.0
			paint[index] = Color(cover, clampf(0.5 + hollows * 0.22, 0, 1), cut)
			if row == 0 or column == 0:
				continue
			# The barrow cap covers this cut. Omit the same cells in both
			# physics and rendering so the underground stair has headroom.
			var lip := CatacombMouth.LIP
			if x > lip.x and x <= lip.x + 8 and z > lip.z - 3 and z <= lip.z + 3:
				continue
			indices[cursor] = index - width - 1
			indices[cursor + 1] = index - width
			indices[cursor + 2] = index - 1
			indices[cursor + 3] = index - 1
			indices[cursor + 4] = index - width
			indices[cursor + 5] = index
			cursor += 6
	indices.resize(cursor)

	# Use exactly the triangles seen on screen for grounding props and feet.
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for n in indices.size():
		faces[n] = vertices[indices[n]]
	patch.shape.set_faces(faces)
	if not rebuilding:
		var collision := CollisionShape3D.new()
		collision.shape = patch.shape
		var ground := StaticBody3D.new()
		ground.collision_layer = 1
		ground.collision_mask = 0
		ground.add_child(collision)
		add_child(ground)

	for k in vertices.size():
		vertices[k].y -= drop(vertices[k].x, vertices[k].z)

	if not rebuilding:
		record_horizon(vertices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = paint
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	patch.tile.mesh = mesh
	if not rebuilding:
		patch.tile.material_override = surface
		add_child(patch.tile)
