extends RefCounted
## Pioneer colonies take hold on older gravel bars. Mats and rosettes
## shelter the flower stems, with loose grass tufts around the fringes.

const Herbs := preload("res://scripts/highroad/highroad_flora_batches.gd")
const FLOWER := preload("res://assets/shaders/foliage_flower.gdshader")
const SAXIFRAGE := {
	"petal": Color("ffcf37"), "center": Color("cf790d"), "petals": 5,
	"head_radius": .015, "petal_width": .83, "cup": .22, "height": Vector2(.14, .26)
}

var _rng := RandomNumberGenerator.new()
var _land: RefCounted
var _herbs := {}
var _patches := {}


func build(root: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 1287)
	_herbs.clear()
	_patches.clear()
	var flora := Node3D.new()
	flora.name = "PioneerPlants"
	root.add_child(flora)
	# The sheltered foot of the split boulder just past the starting point.
	_patch(Vector2(1.92, 42.96), .46, 7)
	_patch(Vector2(2.23, 42.36), .36, 4)
	_patch(Vector2(1.41, 43.48), .24, 2)
	_patch(Vector2(-1.74, 40.16), .38, 3)
	_patch(Vector2(-2.1, 39.8), .31, 0)
	for i in 175:
		var p := Vector2(_rng.randf_range(-44, 44), _rng.randf_range(-17, 61))
		if i < 22:
			p.x = _rng.randf_range(1.45, 2.4) * (-1 if i % 2 else 1)
		if land.channel(p.x, p.y) < .45 or p.distance_to(Vector2(0, 45)) < 6:
			continue
		var maturity := smoothstep(-21, 27, p.y)
		var radius := _rng.randf_range(.21, .48) * lerpf(.6, 1.0, maturity)
		_patch(p, radius, _rng.randi_range(1, 4) if _rng.randf() < maturity else 0)

	Herbs.emit(flora, _herbs)
	var material := ShaderMaterial.new()
	material.shader = FLOWER
	material.set_shader_parameter(&"wind_strength", .38)
	material.set_shader_parameter(&"fade_start", 22.0)
	material.set_shader_parameter(&"fade_end", 36.0)
	var models := {
		&"saxifrage": FloraGenerator.build_clump(SAXIFRAGE, 811, material, true),
		&"moss": _moss(),
	}
	for kind: StringName in _patches:
		for transforms: Array in _patches[kind].values():
			var batch := HighroadForestFloor.plant_batch(models[kind], transforms)
			batch.set_meta(&"species", kind)
			flora.add_child(batch)


func _patch(center: Vector2, radius: float, blooms: int) -> void:
	var angle := TAU * _rng.randf()
	for i in int(42 * radius):
		var direction := Vector2.RIGHT.rotated(i * TreeGenerator.GOLDEN_ANGLE)
		var offset := direction * radius * sqrt(_rng.randf())
		offset = (offset * Vector2(1.25, .77)).rotated(angle)
		var p := center + offset
		_place(&"moss", p, _rng.randf_range(.7, 1.32))
		if i < blooms:
			_place(&"saxifrage", p, _rng.randf_range(.77, 1.15))
		elif i % 3 == 0:
			_place(&"houseleek", p, _rng.randf_range(.52, .92))
		if i % 4 == 0:
			_place(&"quaking_grass", center + offset * 1.6, _rng.randf_range(.31, .53))


func _place(kind: StringName, p: Vector2, size: float) -> void:
	var x := p.x
	var z := p.y
	if absf(x) < .88 or _land.channel(x, z) < .3:
		return
	var y: float = _land.height(x, z)
	if y < _land.level(z) + .08:
		return
	var normal := Vector3(_land.height(x - .1, z) - _land.height(x + .1, z),
			.2, _land.height(x, z - .1) - _land.height(x, z + .1)).normalized()
	if normal.y < .8:
		return
	var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, _rng.randf() * TAU)
	var tr := Transform3D(basis.scaled(Vector3.ONE * size), Vector3(x, y - .007, z))
	if kind in [&"moss", &"saxifrage"]:
		if kind == &"saxifrage":
			_land.blooms.append(p)
		var tile := Vector2i((p / 12.0).floor())
		_patches.get_or_add(kind, {}).get_or_add(tile, []).append(tr)
	else:
		_herbs.get_or_add(kind, []).append(tr)


## Small spreading colonies. Each lobe fades into the gravel separately,
## leaving irregular gaps between the youngest lobes at the margins.
func _moss() -> ArrayMesh:
	var s := FloraGenerator.BloomArrays.new()
	_lobe(s, Vector3.ZERO, .064, .026)
	for i in 5:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * TreeGenerator.GOLDEN_ANGLE)
		var offset := axis * _rng.randf_range(.048, .102)
		_lobe(s, offset, _rng.randf_range(.032, .053), _rng.randf_range(.014, .024))
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/frostfall/moss.gdshader")
	material.set_shader_parameter(&"fade_end", 24.0)
	material.set_shader_parameter(&"leaf_litter", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	material.set_shader_parameter(&"relief", preload("res://assets/textures/terrain/leafy_grass_nor_gl_2k.jpg"))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.to_mesh_arrays(), [],
			{FloraGenerator.MID_EDGE: s.middle, FloraGenerator.LOD_EDGE: s.distant})
	mesh.surface_set_material(0, material)
	return mesh


func _lobe(s: FloraGenerator.BloomArrays, base: Vector3, radius: float, height: float) -> void:
	const SIDES := 12
	var hue := Color("566336").lerp(Color("887532"), _rng.randf())
	var crown := base + Vector3.UP * height
	var hub := FloraGenerator._add_vertex(s, crown, Vector3.UP, hue, 0)
	for j in SIDES:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / SIDES)
		var width := radius * _rng.randf_range(.69, 1.26)
		var normal := (Vector3.UP + axis * .43).normalized()
		var point := base + axis * width * .65 + Vector3.UP * height * _rng.randf_range(.4, 1.05)
		var pigment := hue.darkened(_rng.randf_range(0, .28))
		FloraGenerator._add_vertex(s, point, normal, Color(pigment, .87), 0)
		FloraGenerator._add_vertex(s, base + axis * width + Vector3.DOWN * .013,
				normal, Color(.16, .125, .07, .32), 0)
	for j in SIDES:
		var a := hub + 1 + j * 2
		var b := hub + 1 + (j + 1) % SIDES * 2
		var face := PackedInt32Array([hub, b, a, a, b, a + 1, b, b + 1, a + 1])
		s.indices.append_array(face)
		s.middle.append_array(face)
		if j % 2 == 0:
			s.distant.append_array([hub, hub + 2 + (j + 2) % SIDES * 2, a + 1])
		# Root each star of new shoots directly in a triangle of the mat.
		var rim := s.vertices[a].lerp(s.vertices[b], _rng.randf())
		_shoot(s, crown.lerp(rim, _rng.randf_range(.15, .86)), hue)
		_shoot(s, rim.lerp(s.vertices[a + 1], _rng.randf_range(.01, .34)), hue)


func _shoot(s: FloraGenerator.BloomArrays, root: Vector3, hue: Color) -> void:
	var angle := _rng.randf() * TAU
	var pale := hue.lerp(Color("bdba65"), _rng.randf_range(.14, .77))
	var size := _rng.randf_range(.007, .016)
	for i in 5:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, angle + i * TreeGenerator.GOLDEN_ANGLE)
		var side := axis.cross(Vector3.UP) * .0018
		var n := (Vector3.UP - axis * .81).normalized()
		var tip := root + size * (axis * (1.0 - .18 * i) + Vector3.UP * (.5 + .16 * i))
		var a := FloraGenerator._add_vertex(s, root - side, n, Color(.16, .17, .06, .51), 1)
		FloraGenerator._add_vertex(s, tip, n, pale, 1)
		FloraGenerator._add_vertex(s, root + side, n, Color(.19, .21, .08, .57), 1)
		s.indices.append_array([a, a + 1, a + 2])
