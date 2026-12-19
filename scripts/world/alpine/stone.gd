extends RefCounted
## A breached ridge flanked by exfoliating columns. The same jointed
## rock breaks into lower ribs on the flanks and scree near the water.

const GROUND := preload("res://assets/shaders/terrain_material.tres")
const ARCH_YAW := -0.39
const VARIANTS := 5
enum Kind { NEEDLE, SLAB, CHIP, FIN }

var _land: RefCounted
var _rng := RandomNumberGenerator.new()
var _stone := ShaderMaterial.new()
var _noise := FastNoiseLite.new()
var _batches: Dictionary = {}


func build(parent: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = hash([land.seed, "granite"])
	_noise.seed = _rng.randi()
	_noise.frequency = .29
	_noise.fractal_octaves = 3
	_stone.shader = preload("res://assets/shaders/highroad_rocks.gdshader")
	_stone.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	_stone.set_shader_parameter("macro_noise", GROUND.get_shader_parameter("macro_noise"))
	_stone.set_shader_parameter("stone", GROUND.get_shader_parameter("rock_albedo"))
	_stone.set_shader_parameter("relief", GROUND.get_shader_parameter("rock_normal"))
	_stone.set_shader_parameter("rough", GROUND.get_shader_parameter("rock_roughness"))
	var frame := Transform3D(Basis(Vector3.UP, ARCH_YAW), _ground(58, -118))
	_bridge(parent, frame)
	_spires(frame)
	_outcrops()
	_ledges()
	for key: int in _batches:
		var kind := floori(float(key) / VARIANTS)
		var placements: Array = _batches[key]
		var batch := MultiMesh.new()
		batch.mesh = _block(kind)
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = placements.size()
		for index in placements.size():
			batch.set_instance_transform(index, placements[index])
		var view := MultiMeshInstance3D.new()
		view.name = ["Pinnacles", "Granite", "Scree", "Fins"][kind] + str(key % VARIANTS)
		view.multimesh = batch
		if kind == Kind.CHIP:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)
	_batches.clear()


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, _land.height(x, z), z)


## The intrados is cut from below. Keep the top independent of the aperture
## so that the span resembles the remnant of a continuous sloping ridge.
func _bridge(parent: Node3D, frame: Transform3D) -> void:
	const RINGS := 129
	const SIDES := 48
	var shell := Shell.new(SIDES)
	for i in RINGS:
		var x := 31.0 - 62.0 * i / (RINGS - 1)
		var roof := 42.0 + .14 * x + 1.1 * sin(.29 * x) + 2.6 * cos(.17 * x + 1.8)
		var r := (x + 1.0) / 19.5
		var floor_y := 7.4 + 25.0 * sqrt(maxf(0, 1.0 - r * r)) + .1 * x
		if absf(r) > 1:
			floor_y = maxf(-12, floor_y - 150 * (absf(r) - 1))
		# An occasional deep vertical joint opens into a broken lip.
		var joint := 1.0 - smoothstep(0, .24, absf(sin(.75 * x + sin(.52 * x))))
		for j in SIDES:
			var a := TAU * j / SIDES
			var ray := Vector2(cos(a), sin(a))
			ray /= sqrt((ray * ray).length())
			var y := lerpf(floor_y, roof, .5 + .5 * ray.x)
			var z := ray.y * (5.6 + 3.7 * r * r + 1.25 * cos(.42 * x))
			var p := Vector3(x, y, z)
			var wear := _noise.get_noise_3dv(p)
			var fissure := _noise.get_noise_3d(x, y * .24, z)
			p.x += .51 * wear + .082 * (y - 29.0) - .19 * z
			p.y += ray.x * (1.65 * wear - .55 * joint) + .15 * z
			p.z += ray.y * (1.2 * wear - .95 * joint + 1.65 * fissure) + 1.3 * sin(.18 * x)
			var shade := (.84 + .16 * ray.x) * (1.0 - .25 * joint)
			shell.add(p, Color(shade, .52 + .48 * fissure, clampf(y * .15, 0, 1)))
	var arch := MeshInstance3D.new()
	arch.name = "StoneWindow"
	arch.mesh = shell.finish(_stone)
	arch.transform = frame
	parent.add_child(arch)

	# Project the cap rocks onto the actual eroded ridge.
	var surface := arch.mesh.generate_triangle_mesh()
	for i in 72:
		var x := _rng.randf_range(-29, 29)
		var radius := _rng.randf_range(.9, 3.2)
		var z := _rng.randf_range(2.2, 5.1) * (-1 if i % 3 == 0 else 1)
		var hit := surface.intersect_ray(Vector3(x, 60, z), Vector3.DOWN)
		if hit.is_empty():
			continue
		var tall := _rng.randf_range(3.6, 8.1)
		var point: Vector3 = frame * (hit.position - Vector3.UP * (.63 * tall))
		_place(Kind.SLAB, point, Vector3(radius, tall, radius), ARCH_YAW + _rng.randf_range(-.26, .26))

	# Thin vertical flakes held by the exposed front of the arch. Sampling
	# the mesh keeps the roots embedded even on the underside of the lip.
	for i in 110:
		var x := _rng.randf_range(-29, 29)
		var ray := Vector3(x, _rng.randf_range(5, 46), 24)
		var hit := surface.intersect_ray(ray, Vector3.FORWARD)
		if hit.is_empty():
			continue
		var w := _rng.randf_range(.45, 1.85)
		var size := Vector3(w, w * _rng.randf_range(1.4, 4.1), w)
		var point: Vector3 = frame * (hit.position - hit.normal * w * .52)
		_place(Kind.SLAB, point - Vector3.UP * size.y * .48, size, ARCH_YAW + .26)


func _spires(frame: Transform3D) -> void:
	# Local x, z, radius, crown above the saddle. The two towers have
	# different fracture heights, each trailing into a train of smaller fins.
	const RIDGE := [
		Vector4(-52, -8, 6, 28), Vector4(-44, -5, 6, 49),
		Vector4(-38, -3, 5.5, 59), Vector4(-33, -3, 7, 68),
		Vector4(-28, 1, 8.5, 53), Vector4(-25, 7, 5, 40),
		Vector4(26, -4, 8.5, 51), Vector4(30, 4, 8, 39),
		Vector4(34, -3, 8, 58), Vector4(43, -5, 7, 47),
		Vector4(50, -7, 10, 43), Vector4(59, -9, 6, 31),
	]
	for site: Vector4 in RIDGE:
		var p := frame * Vector3(site.x, 0, site.y)
		_tower(p, site.z, frame.origin.y + site.w)
		for j in 7:
			var dir := Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU)
			var child := p + dir * site.z * _rng.randf_range(.69, 1.18)
			var top := frame.origin.y + site.w * _rng.randf_range(.37, 1.06)
			_tower(child, site.z * _rng.randf_range(.24, .6), top)


func _tower(p: Vector3, radius: float, top: float) -> void:
	p.y = _land.height(p.x, p.z) - radius * 1.25
	if top <= p.y or absf(p.x - _land.river_x(p.z)) < _land.width(p.z) + 3.5 + radius:
		return
	var size := Vector3(radius, top - p.y, radius * _rng.randf_range(.74, 1.27))
	_place(Kind.NEEDLE, p, size, ARCH_YAW + _rng.randf_range(-.44, .44))


func _can_scatter(p: Vector3, r: float) -> bool:
	if p.x > -40 - r and p.x < -24 + r and p.z > 49 - r and p.z < 70 + r:
		return false
	if absf(p.x - _land.river_x(p.z)) < _land.width(p.z) + 3.5 + r:
		return false
	# Leave the sightline through the opening and down to the rapids.
	if r > 2 and p.z < 48 and absf(p.x - 58 + .5 * (p.z + 118)) < 28 + r:
		return false
	if r > 2 and p.z > -163 and p.z < 48 and absf(p.x) < 35:
		return false
	return true


func _outcrops() -> void:
	# Lower ribs emerge almost horizontally on shallow slopes and split
	# into tall, narrow fins at the crest. The fall line gets loose chips.
	for i in 178:
		var x := _rng.randf_range(-285, 285)
		var z := _rng.randf_range(-318, 142)
		var p := _ground(x, z)
		var slope: float = _land.slope(x, z)
		var r := _rng.randf_range(2.4, 8.4)
		if not _can_scatter(p, r * 1.8) or (slope < .49 and _rng.randf() < .84):
			continue
		var height := r * clampf(.44 + slope * 1.14, .65, 2.5)
		var yaw := _rng.randf_range(-.78, .18)
		for j in 5:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, yaw) * r * (.64 * j - 1.28)
			var at := _ground(x + offset.x, z + offset.z)
			var w := r * _rng.randf_range(.32, .92)
			if not _can_scatter(at, w):
				continue
			var h := height * _rng.randf_range(.54, 1.6) + w
			_place(Kind.FIN if h > 3.0 * w else Kind.SLAB, at - Vector3.UP * w,
					Vector3(w, h, w * 1.2), yaw + _rng.randf_range(-.31, .31))
		if absf(p.x) < 140 and absf(z) < 140:
			_scree(p, r, 8)

	for site: Vector3 in [Vector3(-43, 2.4, 60), Vector3(-42, 3.8, 55),
			Vector3(-39, 1.0, 48), Vector3(-21, 2.7, 56), Vector3(-39, 1.3, 73)]:
		_scree(_ground(site.x, site.z), site.y, 26)
	for i in 215:
		var p := _ground(_rng.randf_range(-114, 114), _rng.randf_range(-136, 116))
		var r := _rng.randf_range(.39, 1.85)
		if _can_scatter(p, r):
			_scree(p, r, 12)


## Pale beds of exposed granite break the lip of the overlook and buttress
## the steep riverbanks. The largest slabs lie across the flow at the falls.
func _ledges() -> void:
	for site: Vector3 in [Vector3(-38.5, 1.3, 60.8), Vector3(-37, .75, 60.6),
			Vector3(-31.6, .91, 61.6), Vector3(-30.2, 1.31, 62.1), Vector3(-29, .74, 62.8),
			Vector3(-32.5, .54, 62.75), Vector3(-35, .33, 62.5), Vector3(-36.7, .48, 61.5)]:
		var anchor := _ground(site.x, site.z)
		for j in 11:
			var r := site.y / (1.0 + j * .79)
			var p := anchor + Vector3.RIGHT.rotated(Vector3.UP, TAU * _rng.randf()) * site.y * minf(1.3, j)
			p.y = _land.height(p.x, p.z) - .37 * r
			_place(Kind.SLAB, p, Vector3(1.12, .94, .71) * r, -.54 + _rng.randf_range(-.25, .25))

	for drop: Vector2 in [Vector2(-36, 4), Vector2(-83, 7)]:
		for i in 62:
			var z := drop.x + _rng.randf_range(-1.38, 1.52) * drop.y
			var side := 1.0 if i % 2 == 0 else -1.0
			var bank := _rng.randf_range(.68, 1.82) if i > 7 else _rng.randf_range(.12, .78)
			var x: float = _land.river_x(z) + side * bank * _land.width(z)
			var foot := _ground(x, z)
			var r := _rng.randf_range(.69, 2.54) * minf(1, bank + .29)
			foot.y -= r * 1.3
			var h := maxf(_land.water(z) - foot.y, r * 1.33) + r * _rng.randf_range(.2, 1.35)
			_place(Kind.SLAB, foot, Vector3(r, h, r * .74), _rng.randf_range(-.49, .22))


func _scree(center: Vector3, r: float, count: int) -> void:
	for i in count:
		var radius := r * _rng.randf_range(.65, 1.0) / (1.0 + .58 * i)
		var offset := Vector3.BACK.rotated(Vector3.UP, TAU * _rng.randf()) * r
		var at := center + offset * _rng.randf_range(.4, 2.6)
		if not _can_scatter(at, radius):
			continue
		at.y = _land.height(at.x, at.z) - radius * .39
		var size := radius * Vector3(1, _rng.randf_range(.67, 1.71), _rng.randf_range(.65, 1.26))
		_place(Kind.SLAB if radius > .63 else Kind.CHIP, at, size, TAU * _rng.randf())


func _place(kind: Kind, base: Vector3, size: Vector3, yaw: float) -> void:
	var key := kind * VARIANTS + _rng.randi_range(0, VARIANTS - 1)
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	# Shear the vertical joints as a group, so the ridge leans with the strata.
	if kind == Kind.NEEDLE or kind == Kind.FIN:
		basis.y.x += size.y * _rng.randf_range(.035, .093)
		basis.y.z -= size.y * _rng.randf_range(.02, .066)
	_batches.get_or_add(key, []).append(Transform3D(basis, base))


## Weld successive cross sections. The pinched rows are eroded beds,
## the long notches are fractures continuing through several beds.
func _block(kind: Kind) -> ArrayMesh:
	var sides: int = [19, 12, 7, 10][kind]
	var rows: int = [21, 6, 3, 8][kind]
	var shell := Shell.new(sides)
	var tint := _rng.randf_range(.11, .94)
	var phase := _rng.randf_range(0, TAU)
	var lean := _rng.randf_range(-.14, .14)
	var cut := _rng.randf_range(.06, .23)
	var taper := _rng.randf_range(.24, .55) if kind == Kind.FIN else .13
	if kind == Kind.NEEDLE:
		taper = _rng.randf_range(.38, .70)
	for i in rows + 1:
		var t := float(i) / rows
		var bevel := .30 * smoothstep(.83, 1, t) + .19 * smoothstep(.17, 0, t)
		for j in sides:
			var a := TAU * j / sides
			var d := Vector2(cos(a), sin(a))
			d /= sqrt((d * d).length())
			var fault := 1 - smoothstep(.0, .31, absf(sin(2 * a + phase + .3 * t)))
			var layer := t + .044 * d.x + .025 * d.y
			var seam := 1 - smoothstep(.0, .28, absf(sin(10.0 * layer + phase)))
			var flake := _noise.get_noise_3d(4 * d.x + phase, t * rows, 4 * d.y)
			var width := 1.0 - bevel - taper * pow(t, 1.7)
			width = maxf(.12, width) * (1.0 + .14 * flake + .12 * sin(3 * a + phase))
			width *= 1.0 - .15 * fault - .18 * seam
			var y := t + cut * width * d.x + .044 * flake
			var p := Vector3(width * d.x + lean * t, y, width * d.y)
			var ao := (.76 + .24 * t) * (1 - .22 * fault) * (1 - .24 * seam)
			shell.add(p, Color(ao, tint, minf(1, t * 2.1)))
	return shell.finish(_stone)


class Shell:
	var _sides: int
	var _vertices := PackedVector3Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()

	func _init(sides: int) -> void:
		_sides = sides

	func add(p: Vector3, color: Color) -> void:
		var i := _vertices.size()
		_vertices.append(p)
		_colors.append(color)
		if i < _sides:
			return
		var j := i + 1 if (i + 1) % _sides else i + 1 - _sides
		_indices.append_array([i - _sides, j - _sides, i, i, j - _sides, j])

	func _cap(start: int, top: bool) -> void:
		var center := Vector3.ZERO
		for j in _sides:
			center += _vertices[start + j]
		var tip := _vertices.size()
		_vertices.append(center / _sides)
		_colors.append(_colors[start])
		for j in _sides:
			var a := start + j
			var b := start + (j + 1) % _sides
			_indices.append_array([tip, a, b] if top else [tip, b, a])

	func finish(material: ShaderMaterial) -> ArrayMesh:
		_cap(_vertices.size() - _sides, true)
		_cap(0, false)
		var normals := PackedVector3Array()
		normals.resize(_vertices.size())
		for i in range(0, _indices.size(), 3):
			var a := _indices[i]
			var b := _indices[i+1]
			var c := _indices[i+2]
			var n := (_vertices[c] - _vertices[a]).cross(_vertices[b] - _vertices[a]).normalized()
			normals[a] += n
			normals[b] += n
			normals[c] += n
		for i in normals.size():
			normals[i] = normals[i].normalized()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		return mesh
