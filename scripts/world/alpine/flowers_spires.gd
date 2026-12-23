extends RefCounted
## Hand-shaped lupine racemes and silver rosettes. Both use the world flower
## shader, so a gust moves the whole stalk, leaf fans and flowers together.

const GOLDEN := TreeGenerator.GOLDEN_ANGLE
const UP := Vector3.UP

var _rng := RandomNumberGenerator.new()
var _surface: FloraGenerator.BloomArrays
var _phase: float


func build(material: Material) -> Dictionary:
	_rng.seed = 721
	var meshes := {}
	for kind: String in ["lupine", "rose", "silver"]:
		_surface = FloraGenerator.BloomArrays.new()
		_phase = _rng.randf()
		if kind == "silver":
			_rosette()
		else:
			_spire(Color("503ac9") if kind == "lupine" else Color("dc3372"))
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface.to_mesh_arrays(),
				[], {.007: _surface.middle, .023: _surface.distant})
		mesh.surface_set_material(0, material)
		meshes[kind] = mesh
	return meshes


func _vertex(p: Vector3, n: Vector3, color: Color) -> int:
	return FloraGenerator._add_vertex(_surface, p, n.normalized(), color, _phase)


func _spire(pigment: Color) -> void:
	var base := UP * -.063
	var tip := Vector3(.093, 1.0, .055)
	FloraGenerator._add_stem(_surface, base, tip, _phase, 1.1)
	# Each petiole ends in a hand of seven narrow leaflets.
	for i in 5:
		var p := base.lerp(tip, .16 + .094 * i)
		var axis := Vector3.RIGHT.rotated(UP, GOLDEN * i)
		var scale := 1.0 - .11 * i
		var palm := p + (axis * .165 + UP * .096) * scale
		FloraGenerator._add_stem(_surface, p, palm, _phase, .34)
		for j in range(-3, 4):
			var ray := axis.rotated(UP, j * .81)
			var green := Color("52772e").lerp(Color("81aa46"), _rng.randf())
			var reach := scale * _rng.randf_range(.13, .18)
			_blade(palm, ray, reach, .016 * scale, .14, green)
	# The lower flowers open first. Smaller upright buds crowd the pale tip.
	for i in 52:
		var t := i / 51.0
		var axis := Vector3.RIGHT.rotated(UP, i * GOLDEN)
		var node := base.lerp(tip, .59 + .41 * (1.0 - (1.0 - t) ** 1.3))
		var size := (.063 - .045 * t * t) * _rng.randf_range(.91, 1.08)
		var tint := pigment.lerp(Color("e6dcff"), .54 * t ** 3) * _rng.randf_range(.87, 1.09)
		var side := axis.cross(UP)
		# A pale nectar guide on the standard above two folded wing petals.
		var banner := (UP * .78 + axis * .55).normalized()
		_petal(node, banner * size, side, tint, Color("ffe6ac"), true)
		for sign_side: int in [-1, 1]:
			var wing := axis * .95 + side * (.20 * sign_side) + UP * (.12 + t * t * .66)
			var across := side.rotated(axis, sign_side * .83)
			_petal(node, wing * size, across, tint.darkened(.13), tint, false)


## The shoulders catch light on either side of a shallow central fold.
func _petal(base: Vector3, axis: Vector3, side: Vector3, tint: Color, eye: Color, banner: bool) -> void:
	var normal := side.cross(axis).normalized()
	var width := axis.length() * (.38 if banner else .33)
	var a := _vertex(base, normal, tint.darkened(.4))
	_vertex(base + axis * .44 - side * width, normal + side * .55, tint)
	_vertex(base + axis * .84 - side * width * .76, normal + side * .36, tint.lightened(.11))
	_vertex(base + axis, normal - axis.normalized() * .32, tint.lightened(.22))
	_vertex(base + axis * .84 + side * width * .76, normal - side * .36, tint.lightened(.11))
	_vertex(base + axis * .44 + side * width, normal - side * .55, tint)
	_vertex(base + axis * .48 - normal * width * .39, normal, eye)
	for i in 6:
		_surface.indices.append_array([a + 6, a + i, a + (i + 1) % 6])
	_surface.middle.append_array([a, a + 1, a + 3, a, a + 3, a + 5])
	if banner:
		_surface.distant.append_array([a, a + 1, a + 3, a, a + 3, a + 5])


func _rosette() -> void:
	for i in 17:
		var age := i / 16.0
		var axis := Vector3.RIGHT.rotated(UP, i * GOLDEN)
		var length := _rng.randf_range(.28, .42) * (.63 + .54 * age)
		var color := Color("b6cba7").lerp(Color("5b8775"), age)
		_blade(UP * -.032, axis, length, .049, 1.36 - age * 1.22, color)


## Fold the blade on a lighter midrib and roll the edge towards the tip.
func _blade(base: Vector3, axis: Vector3, length: float, width: float, lift: float, color: Color) -> void:
	var a := _surface.vertices.size()
	var side := axis.cross(UP)
	for j in 5:
		var t := j * .25
		var angle := lift + .85 - 1.7 * t
		var dir := axis * cos(angle) + UP * sin(angle)
		var p := base + length / 1.7 * (axis * (sin(lift + .85) - sin(angle)) +
				UP * (cos(angle) - cos(lift + .85)))
		var across := side.rotated(dir, t * .39)
		var normal := across.cross(dir)
		var breadth := width * (.042 + sin(PI * t) * (.48 + t))
		for k in range(-1, 2):
			var point := p + breadth * (across * k + normal * (.33 * absi(k)))
			var tint := color * (.6 + .36 * t + (.12 if k == 0 else 0.0))
			var b := _vertex(point, normal - across * k * .32, Color(tint, .49 + .5 * t))
			if j > 0 and k < 1:
				_surface.indices.append_array([b - 3, b, b + 1, b - 3, b + 1, b - 2])
	_surface.middle.append_array([a + 1, a + 3, a + 5, a + 3, a + 9, a + 11,
			a + 3, a + 11, a + 5, a + 9, a + 13, a + 11])
	_surface.distant.append_array([a + 1, a + 6, a + 8, a + 6, a + 13, a + 8])
