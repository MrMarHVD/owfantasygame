extends RefCounted
## Trilliums have three broad, pointed bracts below one bloom. Starflowers
## put several fine stalks above a wider whorl of narrow, uneven leaves.
## These share the game's flower lighting, wind weights and LOD bands.

const UP := Vector3.UP
const TRILLIUM := {
	"petals": 3, "petal_width": .71, "head_radius": .034, "cup": .37,
	"petal": Color("fff5dc"), "center": Color("dda738"),
}
const STAR := {
	"petals": 7, "petal_width": .81, "head_radius": .017, "cup": .11,
	"petal": Color("d3b2ff"), "center": Color("ffe196"),
}

var _rng := RandomNumberGenerator.new()
var _surface: FloraGenerator.BloomArrays


func build(magic: bool) -> ArrayMesh:
	_surface = FloraGenerator.BloomArrays.new()
	_rng.seed = 57644 if magic else 1275
	for i in (3 if magic else 2):
		var ray := Vector3.RIGHT.rotated(UP, i * TreeGenerator.GOLDEN_ANGLE)
		var height := (.29 if magic else .38) * (1.0 - .18 * i)
		var base := ray * (.074 * i) - UP * .044
		var neck := base + UP * height + ray * .047
		var phase := _rng.randf()
		FloraGenerator._add_stem(_surface, base, neck, phase, height)
		var leaves := 6 if magic else 3
		for j in leaves:
			var axis := ray.rotated(UP, j * TAU / leaves + _rng.randf_range(-.13, .13))
			var reach := height * _rng.randf_range(.31, .44)
			_leaf(neck, axis, reach, reach * (.17 if magic else .42), phase)
		for j in (3 if magic else 1):
			var tilt := ray.rotated(UP, j * TAU / 3)
			var top := neck + UP * height * _rng.randf_range(.21, .37) + tilt * (.054 if magic else .024)
			var normal := (UP + tilt * _rng.randf_range(.2, .8)).normalized()
			FloraGenerator._add_stem(_surface, neck, top, phase, .16)
			FloraGenerator._add_head(_surface, _rng, STAR if magic else TRILLIUM, top, normal, phase)

	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/foliage_flower.gdshader")
	material.set_shader_parameter("fade_start", 20.0)
	material.set_shader_parameter("fade_end", 34.0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface.to_mesh_arrays(),
			[], {.006: _surface.middle, .018: _surface.distant})
	mesh.surface_set_material(0, material)
	return mesh


## Lift the margins along the three principal veins. The younger leaves
## stay nearly level while older blades turn down at their tips.
func _leaf(neck: Vector3, axis: Vector3, reach: float, width: float, phase: float) -> void:
	var across := axis.cross(UP)
	var lean := _rng.randf_range(-.35, .34)
	var twist := _rng.randf_range(-.28, .28)
	var first := _surface.vertices.size()
	for i in 7:
		var t := i / 6.0
		var spread := width * (.012 + sin(PI * t) * (1.15 - .4 * t))
		var mid := neck + (axis * t + UP * (lean * t + .114 * sin(PI * t))) * reach
		var side := across.rotated(axis, twist * t)
		var normal := side.cross(axis + UP * (lean + .358 * cos(PI * t))).normalized()
		for j in range(-2, 3):
			var f := j * .5
			var p := mid + spread * (f * side + absf(f) * .25 * normal)
			var n := (normal - side * signf(f) * .26).normalized()
			var color := Color("354d23").lerp(Color("658344"), _rng.randf_range(.14, .85))
			if j == 0:
				color = color.lightened(.15)
			var a := FloraGenerator._add_vertex(_surface, p, n, Color(color, .62 + .38 * t), phase)
			if i > 0 and j > -2:
				_surface.indices.append_array([a - 6, a - 1, a, a - 6, a, a - 5])
	var b := first + 2
	_surface.middle.append_array([b, b+8, b+12, b+8, b+18, b+22, b+8, b+22, b+12, b+18, b+30, b+22])
	_surface.distant.append_array([b, b+13, b+17, b+13, b+30, b+17])
