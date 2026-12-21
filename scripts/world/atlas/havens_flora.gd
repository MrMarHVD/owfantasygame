extends RefCounted
## Shore rushes and wind-pruned heather. Each plant shares stem, leaf and
## bloom wind phases with Highroad. The index LOD keeps the outer profile.

const UP := Vector3.UP
const GOLDEN := TreeGenerator.GOLDEN_ANGLE
var _surface := FloraGenerator.BloomArrays.new()
var _rng := RandomNumberGenerator.new()
var _phase := 0.0


func build(kind: StringName, material: Material) -> ArrayMesh:
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 86131)
	match kind:
		&"reed":
			_rush()
		&"heather":
			_heath()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface.to_mesh_arrays(),
			[], {.008: _surface.middle, .025: _surface.distant})
	mesh.surface_set_material(0, material)
	return mesh


func _vertex(p: Vector3, n: Vector3, color: Color) -> int:
	return FloraGenerator._add_vertex(_surface, p, n.normalized(), color, _phase)


## Fluted blade. The margin catches light while the rib stays in shade.
func _blade(start: Vector3, ray: Vector3, reach: float, width: float, lean: float,
		bend: float, shade: Color) -> void:
	var a := _surface.vertices.size()
	var side := ray.cross(UP)
	var pos := start
	for i in 5:
		var t := i * .25
		var angle := lean + t * bend
		var axis := UP * cos(angle) + ray * sin(angle)
		if i:
			pos += (UP * cos(angle - .125 * bend) + ray * sin(angle - .125 * bend)) * reach * .25
		var across := side.rotated(axis, t * .74)
		var normal := across.cross(axis)
		var span := width * (.015 + sin(PI * t) * (1.34 - .77 * t))
		for j in range(-1, 2):
			var p := pos + (across * j + normal * (.33 * absi(j))) * span
			var col := shade * (.54 + t * .46 + .09 * absi(j))
			var b := _vertex(p, normal - across * (.34 * j), Color(col, .5 + .5 * t))
			if i and j > -1:
				_surface.indices.append_array([b - 4, b - 1, b, b - 4, b, b - 3])
	_surface.middle.append_array([a+1, a+3, a+5, a+3, a+9, a+11, a+3, a+11, a+5, a+9, a+13, a+11])
	_surface.distant.append_array([a+1, a+6, a+8, a+6, a+13, a+8])


## Taper a seed spike or a small bell through four rings of changing pigment.
func _spike(base: Vector3, length: Vector3, width: float, tint: Color, tip: Color) -> void:
	var axis := length.normalized()
	var side := TreeGenerator._perpendicular(axis)
	var first := _surface.vertices.size()
	for i in 4:
		var point: Vector3 = base + length * [0., .13, .82, 1.][i]
		for j in 6:
			var ray := side.rotated(axis, TAU * j / 6.)
			var color := tint.lerp(tip, i * i / 9.) * _rng.randf_range(.88, 1.08)
			var p: Vector3 = point + ray * width * [.32, 1., .88, .25][i]
			var n := ray + axis * (1.3 if i == 3 else -.4 if i == 0 else 0.)
			var b := _vertex(p, n, Color(color, 1))
			if i:
				var c := b + (1 if j < 5 else -5)
				_surface.indices.append_array([b-6, b, c, b-6, c, c-6])
	for j in range(0, 6, 2):
		var b := first + j
		var c := first + (j + 2) % 6
		_surface.middle.append_array([b+6,b+12,c+12, b+6,c+12,c+6])
	_surface.distant.append_array([first+6,first+12,first+15, first+6,first+15,first+9])


func _rush() -> void:
	for i in 16:
		var ray := Vector3.RIGHT.rotated(UP, i * GOLDEN)
		_phase = _rng.randf()
		var age := i / 16.0
		var start := ray * .14 * age - UP * .069
		var hue := Color("889c4c").lerp(Color("b18042"), age * age)
		_blade(start, ray, _rng.randf_range(.85, 1.29), .021, .05 + age * .34, .14 + 1.35 * age, hue)
		if i % 6 == 0:
			var length := UP * _rng.randf_range(.97, 1.38) + ray * .19
			FloraGenerator._add_stem(_surface, start, start + length * 1.24, _phase, 1.26)
			_spike(start + length, length * .17, .026, Color("572817"), Color("bd8e5a"))


func _heath() -> void:
	for i in 12:
		var ray := Vector3.RIGHT.rotated(UP, i * GOLDEN)
		_phase = _rng.randf()
		var base := ray * .071 - UP * .057
		var top := ray * .29 + UP * _rng.randf_range(.27, .54) + Vector3.RIGHT * .21
		FloraGenerator._add_stem(_surface, base, top, _phase, .55)
		var hue := Color("755478").lerp(Color("c15996"), _rng.randf())
		for j in 10:
			var axis := ray.rotated(UP, GOLDEN * j)
			var pos := base.lerp(top, .21 + .076 * j)
			if j < 6:
				_blade(pos, axis, .136 - .011 * j, .025, .99, -.75, Color("718046"))
			else:
				var pigment := hue.lerp(Color("edbed8"), (j-6) * .19)
				_spike(pos, axis * .021 + UP * .025, .019, pigment.darkened(.22), pigment.lightened(.19))
