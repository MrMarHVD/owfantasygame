extends RefCounted
## A breached ridge flanked by exfoliating columns. The same jointed
## rock breaks into lower ribs on the flanks and scree near the water.

const GROUND := preload("res://assets/shaders/terrain_material.tres")
const ARCH_SITE := Vector2(58, -118)
const ARCH_YAW := -0.39
const VARIANTS := 5
enum Kind { NEEDLE, SLAB, CHIP, FIN, LEDGE }
enum Layer { SOLID, SCREE, LEDGES }

var _land: RefCounted
var _yaw := ARCH_YAW
var _rng := RandomNumberGenerator.new()
var _stone := ShaderMaterial.new()
var _noise := FastNoiseLite.new()
var _batches: Dictionary = {}


func _prepare(land: RefCounted, noise_seed: int) -> void:
	_land = land
	_noise.seed = noise_seed
	_noise.frequency = .29
	_noise.fractal_octaves = 3
	_stone.shader = preload("res://assets/shaders/highroad_rocks.gdshader")
	_stone.set_shader_parameter("fracture", preload("res://assets/textures/highroad/fracture.png"))
	_stone.set_shader_parameter("macro_noise", GROUND.get_shader_parameter("macro_noise"))
	_stone.set_shader_parameter("stone", GROUND.get_shader_parameter("rock_albedo"))
	_stone.set_shader_parameter("relief", GROUND.get_shader_parameter("rock_normal"))
	_stone.set_shader_parameter("rough", GROUND.get_shader_parameter("rock_roughness"))


func build(parent: Node3D, land: RefCounted) -> void:
	_rng.seed = hash([land.seed, "granite"])
	_prepare(land, _rng.randi())
	var frame := Transform3D(Basis(Vector3.UP, ARCH_YAW), _ground(ARCH_SITE.x, ARCH_SITE.y))
	_bridge(parent, frame)
	_spires(frame)
	_outcrops()
	_ledges()
	_terraces(frame)
	_finish(parent, true)


## Group neighbouring rocks for frustum and shadow culling. Keep their
## generation order independent of the render grid so every variant and
## ledge plant is identical when the camera crosses a cell boundary.
func _finish(parent: Node3D, home := false) -> void:
	var plants := {}
	var patches: Dictionary[Vector3i, Shell] = {}
	for key: int in _batches:
		var kind := floori(float(key) / VARIANTS)
		var placements: Array = _batches[key]
		# Bake the sheared and non-uniformly scaled faces before calculating
		# normals. Otherwise the projections smear along the axis of a spire.
		var block := _block(kind)
		var detail := kind == Kind.LEDGE or kind == Kind.NEEDLE
		var faces := PackedVector3Array()
		# Small gravel is decorative. Keep it separate from solid obstacles.
		var layer := Layer.SCREE if kind == Kind.CHIP else Layer.SOLID
		var size := 96.0
		if kind == Kind.LEDGE:
			layer = Layer.LEDGES
			size = 32.0
		for t: Transform3D in placements:
			# The streamed regions already have spatial bounds.
			var tile := Vector3i(0, layer, 0)
			if home:
				tile.x = floori(t.origin.x / size)
				tile.z = floori(t.origin.z / size)
			if not patches.has(tile):
				patches[tile] = Shell.new(0)
			var y: float = _land.height(t.origin.x, t.origin.z)
			var points := patches[tile].append(block, t, y, _noise if detail else null)
			if kind == Kind.LEDGE:
				for i in block._indices:
					faces.append(points[i])
		if kind == Kind.LEDGE:
			# Plants probe all ledges of the original variant, including
			# neighbouring cells where the shelves overlap.
			var surface := TriangleMesh.new()
			surface.create_from_faces(faces)
			_root_plants(surface, placements, plants)
	for tile in patches:
		var view := MeshInstance3D.new()
		view.mesh = patches[tile].finish(_stone)
		view.name = "%s_%d_%d" % [["Granite", "Scree", "Ledges"][tile.y], tile.x, tile.z]
		if tile.y == Layer.SCREE:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)
	_plant(parent, plants)
	_batches.clear()


## The chart and mesh generator share the exact seed, pier tests and first
## pinnacle position. No mesh needs to be constructed for a distant survey.
class Ridge:
	var noise_seed: int
	var yaw: float
	var axis: Vector3
	var base: Vector3
	var arch := false
	var count := 0
	var first: Vector3

	func _init(land: RefCounted, key: Vector2i, rng: RandomNumberGenerator) -> void:
		rng.seed = WorldGen.chunk_seed(key, land.seed + 827)
		noise_seed = rng.randi()
		yaw = rng.randf_range(-1.25, 1.25)
		axis = Vector3.RIGHT.rotated(Vector3.UP, yaw)
		var roll := rng.randf()
		var center: Vector2 = Rect2(land.bounds(key)).get_center()
		if roll >= .15 or land.bank(center.x, center.y) <= 74:
			return
		base = Vector3(center.x, land.height(center.x, center.y), center.y)
		var left := base - axis * 27
		var right := base + axis * 27
		var a: float = land.height(left.x, left.z) - base.y
		var b: float = land.height(right.x, right.z) - base.y
		arch = roll < .049 and minf(a, b) > -8 and maxf(a, b) < 17
		if not arch:
			count = rng.randi_range(4, 10)
			first = base + axis * rng.randf_range(-36, 36)


func scatter(parent: Node3D, land: RefCounted, key: Vector2i, close: bool) -> void:
	var ridge := Ridge.new(land, key, _rng)
	_prepare(land, ridge.noise_seed)
	var area := Rect2(land.bounds(key))
	var center := area.get_center()
	_yaw = ridge.yaw
	var axis := ridge.axis
	if ridge.arch:
		var frame := Transform3D(Basis(Vector3.UP, _yaw), ridge.base)
		frame.basis = frame.basis.scaled_local(Vector3(_rng.randf_range(.81, 1.04),
				_rng.randf_range(.83, 1.21), _rng.randf_range(.84, 1.26)))
		_bridge(parent, frame)
		_spires(frame)
	else:
		for i in ridge.count:
			var site := ridge.first if i == 0 else ridge.base + axis * _rng.randf_range(-36, 36)
			var h: float = land.height(site.x, site.z) + _rng.randf_range(13, 54)
			for j in 5:
				var point := site + Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU) * j * 1.35
				_tower(point, _rng.randf_range(2.0, 6.2), h - 3 * j)
	# Keep the landmark silhouette and trunk exclusions through the forest
	# distance band. Smaller ledges and scree only need the walking mesh.
	if not _batches.is_empty():
		_finish(parent)
	if not close:
		return
	var inner := area.grow(-11)
	for i in 12:
		var at := inner.position + inner.size * Vector2(_rng.randf(), _rng.randf())
		var slope: float = land.slope(at.x, at.y)
		if slope < .36 and _rng.randf() < .74:
			continue
		var r := _rng.randf_range(1.7, 6.3)
		for j in 5:
			var offset := axis * (j - 2) * r * .67
			var foot := _ground(at.x + offset.x, at.y + offset.z)
			var w := r * _rng.randf_range(.4, .98)
			if not _can_scatter(foot, w):
				continue
			var h := w * (1.7 + minf(3, slope) * _rng.randf_range(.63, 3))
			_place(Kind.FIN if h > 3 * w else Kind.LEDGE, foot - Vector3.UP * w,
					Vector3(w, h, w * .9), _yaw + _rng.randf_range(-.21, .21))
	var lane: int = land.basin(center.x)
	if key.x * land.SIZE.x == lane * land.DIVIDE:
		var drop: Vector2 = land.chute(key.y, lane)
		for i in 46:
			var z := _rng.randf_range(drop.x - 3, drop.y + 5)
			var x: float = land.river_x(z, lane) + land.width(z, lane) * _rng.randf_range(.71, 1.69) * (-1 if i % 2 else 1)
			var r := _rng.randf_range(.61, 2.6)
			var foot := _ground(x, z) - Vector3.UP * r
			_place(Kind.LEDGE, foot, Vector3(1.12, 2.1, .82) * r, _yaw)
	for i in 55:
		var at := area.position + area.size * Vector2(_rng.randf(), _rng.randf())
		_scree(_ground(at.x, at.y), _rng.randf_range(.36, 1.81), 10)
	_finish(parent)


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
	var surface := shell.triangles()
	for i in 72:
		var x := _rng.randf_range(-29, 29)
		var radius := _rng.randf_range(.9, 3.2)
		var z := _rng.randf_range(2.2, 5.1) * (-1 if i % 3 == 0 else 1)
		var hit := surface.intersect_ray(Vector3(x, 60, z), Vector3.DOWN)
		if hit.is_empty():
			continue
		var tall := _rng.randf_range(3.6, 8.1)
		var point: Vector3 = frame * (hit.position - Vector3.UP * (.63 * tall))
		_place(Kind.SLAB, point, Vector3(radius, tall, radius), _yaw + _rng.randf_range(-.26, .26))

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
		_place(Kind.SLAB, point - Vector3.UP * size.y * .48, size, _yaw + .26)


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
	if top <= p.y or _land.bank(p.x, p.z) < 3.5 + radius:
		return
	radius = maxf(radius, .069 * (top - p.y))
	var size := Vector3(radius, top - p.y, radius * _rng.randf_range(.85, 1.27))
	_place(Kind.NEEDLE, p, size, _yaw + _rng.randf_range(-.44, .44))


func _can_scatter(p: Vector3, r: float) -> bool:
	if p.x > -40 - r and p.x < -24 + r and p.z > 49 - r and p.z < 70 + r:
		return false
	if _land.bank(p.x, p.z) < 3.5 + r:
		return false
	if not _land.HOME.has_point(Vector2(p.x, p.z)):
		return true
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
			_place(Kind.LEDGE, p, Vector3(1.12, .94, .71) * r, -.54 + _rng.randf_range(-.25, .25))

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
			_place(Kind.LEDGE, foot, Vector3(r, h, r * .74), _rng.randf_range(-.49, .22))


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
	if size.x > .28 or (kind == Kind.LEDGE and size.x > .12):
		var foot := _ground(base.x, base.z)
		if base.y < foot.y + .12 and base.y + size.y > foot.y:
			_land.register_rock(foot, sqrt(size.x * size.z) * .93)
	var key := kind * VARIANTS + _rng.randi_range(0, VARIANTS - 1)
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(size)
	# Shear the vertical joints as a group, so the ridge leans with the strata.
	if kind == Kind.NEEDLE or kind == Kind.FIN:
		basis.y.x += size.y * _rng.randf_range(.035, .093)
		basis.y.z -= size.y * _rng.randf_range(.02, .066)
	_batches.get_or_add(key, []).append(Transform3D(basis, base))


## Weld successive cross sections. The pinched rows are eroded beds,
## the long notches are fractures continuing through several beds.
func _block(kind: Kind) -> Shell:
	var sides: int = [22, 12, 7, 10, 24][kind]
	var rows: int = [24, 6, 3, 8, 12][kind]
	var shell := Shell.new(sides)
	var tint := _rng.randf_range(.11, .94)
	var phase := _rng.randf_range(0, TAU)
	var lean := _rng.randf_range(-.14, .14)
	var cut := _rng.randf_range(.06, .23)
	var taper := _rng.randf_range(.24, .55) if kind == Kind.FIN else .13
	if kind == Kind.NEEDLE:
		taper = _rng.randf_range(.21, .46)
		cut *= .19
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
			var y := t + cut * width * d.x + (.012 if kind == Kind.NEEDLE else .044) * flake
			var p := Vector3(width * d.x + lean * t, y, width * d.y)
			var ao := (.76 + .24 * t) * (1 - .22 * fault) * (1 - .24 * seam)
			shell.add(p, Color(ao, tint, minf(1, t * 2.1)))
	shell.close()
	if kind == Kind.LEDGE:
		shell.ledge_lod(rows)
	return shell


class Shell:
	var _sides: int
	var _vertices := PackedVector3Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()
	var _distant := PackedInt32Array()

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

	func close() -> void:
		_cap(_vertices.size() - _sides, true)
		_cap(0, false)

	## Keep the outer bevel rings and the four diagonal corners of each
	## ledge. Distant draws reuse the original vertices and welded normals.
	func ledge_lod(rows: int) -> void:
		var top := (rows + 1) * _sides
		for i in range(1, _sides, 2):
			var j := (i + 2) % _sides
			var a := i
			var b := j
			_distant.append_array([top + 1, b, a])
			for row in range(1, rows + 1):
				if row < rows and row % 2 == 0:
					continue
				var c := row * _sides + i
				var d := row * _sides + j
				_distant.append_array([a, b, c, c, b, d])
				a = c
				b = d
			_distant.append_array([top, a, b])

	func append(block: Shell, t: Transform3D, ground_y: float, erosion: FastNoiseLite) -> PackedVector3Array:
		var start := _vertices.size()
		var points := t * block._vertices
		var radius := minf(2, t.basis.x.length())
		for i in points.size():
			var tint := block._colors[i]
			if erosion:
				# Bedding follows the same dip as the shared fracture map.
				var p := points[i]
				var bed := p.y - .15 * p.x + .243 * p.z
				var fracture := erosion.get_noise_3d(p.x, 5.8 * bed, p.z)
				var chip := erosion.get_noise_3dv(p * 6.4)
				var axis := (p - t.origin) * Vector3(1, 0, 1)
				points[i] += axis.normalized() * radius * (.14 * fracture + .09 * chip)
				tint.r *= .92 + fracture * .22
			tint.b = clampf((points[i].y - ground_y) * 1.4, 0, 1)
			_colors.append(tint)
		_vertices.append_array(points)
		for i in block._indices:
			_indices.append(i + start)
		for i in block._distant:
			_distant.append(i + start)
		return points

	## Project directly against the CPU vertices. Reading back an uploaded
	## mesh can block on the render thread while it waits for this worker.
	func triangles() -> TriangleMesh:
		var faces := PackedVector3Array()
		faces.resize(_indices.size())
		for i in _indices.size():
			faces[i] = _vertices[_indices[i]]
		var surface := TriangleMesh.new()
		surface.create_from_faces(faces)
		return surface

	func finish(material: ShaderMaterial) -> ArrayMesh:
		if _sides > 0:
			close()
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
		var lods := {} if _distant.is_empty() else {0.12: _distant}
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		mesh.surface_set_material(0, material)
		return mesh


## Fans of stepped beds spread out from the piers into a broken cliff where
## the terrace falls into the ravine. Keep the middle of the pass low.
func _terraces(frame: Transform3D) -> void:
	for i in 68:
		var along := _rng.randf_range(-31, 26)
		var offset := _rng.randf_range(12, 41)
		var near_pier := smoothstep(13, 23, absf(along)) * smoothstep(32, 13, offset)
		var p := frame * Vector3(along, 0, offset)
		if _land.slope(p.x, p.z) < .38 and near_pier < .3:
			continue
		if p.x - _land.river_x(p.z) < 7 + _land.width(p.z):
			continue
		var r := _rng.randf_range(1.6, 4.7)
		var rise := r * (.5 + near_pier * 2.9 + _rng.randf_range(.08, .61))
		var crown := _ground(p.x, p.z) + Vector3.UP * rise
		for j in 4:
			var dx := _rng.randf_range(-.65, .65) * r
			var foot := _ground(p.x + dx, p.z + j * .39 * r)
			foot.y -= r * .9
			var h := maxf(1.1 * r, crown.y - foot.y - rise * j * .24)
			var w := r * (1.0 - j * .16)
			_place(Kind.LEDGE, foot, Vector3(w, h, w * .87), _yaw + _rng.randf_range(-.26, .26))
		_scree(p, r, 12)

	# Chips, angular slabs and detached spalls below the ribs at the falls.
	for i in 84:
		var z := _rng.randf_range(-97, -70)
		var side := -1 if i % 2 else 1
		var bank := _rng.randf_range(1.7, 11.0)
		var x: float = _land.river_x(z) + side * (_land.width(z) + bank)
		var r := _rng.randf_range(.52, 2.44)
		var p := _ground(x, z)
		if _land.slope(x, z) > .29:
			_place(Kind.LEDGE, p - Vector3.UP * r, Vector3(1.27, 2.1, .89) * r, ARCH_YAW)
		_scree(p, r, 7)


## Root plants on the uppermost shelf along the probe ray, respecting
## weathered lips and the height of the glacial stream.
func _root_plants(surface: TriangleMesh, placements: Array, plants: Dictionary) -> void:
	for t: Transform3D in placements:
		var w := t.basis.x.length()
		if w < .28:
			continue
		for trial in 3:
			var ray := t * Vector3(_rng.randf_range(-.86, .86), 1.45, _rng.randf_range(.2, .81))
			var hit := surface.intersect_ray(ray, Vector3.DOWN)
			if hit.is_empty() or hit.normal.y < .72:
				continue
			var p: Vector3 = hit.position
			if p.y < maxf(_land.height(p.x, p.z), _land.water(p.z, _land.basin(p.x))) + .12:
				continue
			var scale := minf(1.58, w * .96) * _rng.randf_range(.59, 1.12)
			var axis := Basis(Quaternion(Vector3.UP, hit.normal)) * Basis(Vector3.UP, _rng.randf() * TAU)
			var kind := "fern" if _rng.randf() < .36 else "bramble"
			var sprout := Transform3D(axis.scaled(Vector3.ONE * scale), p - hit.normal * .025)
			plants.get_or_add(kind, []).append(sprout)


func _plant(parent: Node3D, plants: Dictionary) -> void:
	if plants.is_empty():
		return
	var clumps := ForestFlora.new().build_clumps()
	for kind: String in plants:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = clumps[kind]
		batch.mesh.surface_get_material(0).set_shader_parameter("fade_end", 168.0)
		batch.instance_count = plants[kind].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, plants[kind][i])
		var view := MultiMeshInstance3D.new()
		view.name = "Ledge" + kind.capitalize()
		view.multimesh = batch
		parent.add_child(view)
