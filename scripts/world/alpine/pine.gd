extends TreeGenerator
## A solitary pine on the lookout. Its leader doubled back after losing a
## limb. Short shoots grow in discrete fans along the surviving scaffold.

const SITE := Vector2(-37.75, 59.0)
const BARK := preload("res://assets/shaders/bark.gdshader")
const NEEDLES := preload("res://scripts/world/alpine/pine_needles.gdshader")

static var _bark: ShaderMaterial
static var _needles: ShaderMaterial

var _wood := SurfaceArrays.new()
var _sprays := SurfaceArrays.new()


## Share immutable pine materials. Workers only build the branch geometry.
static func _static_init() -> void:
	_bark = VegetationLibrary.bark_material("spruce", BARK)
	_bark.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark012_1K-JPG_Roughness.jpg"))
	_bark.set_shader_parameter("weathering", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Color.jpg"))
	_bark.set_shader_parameter("tint", Color(0.82, 0.84, 0.9))
	_bark.set_shader_parameter("weather_contrast", 0.89)
	_bark.set_shader_parameter("moss_amount", 0.53)
	_bark.set_shader_parameter("normal_strength", 1.68)
	_bark.set_shader_parameter("bark_depth", 0.022)
	_needles = ShaderMaterial.new()
	_needles.shader = NEEDLES
	_needles.set_shader_parameter("wind_strength", 0.34)
	_bark.set_shader_parameter("wind_strength", 0.34)


func build(parent: Node3D, land: RefCounted, site := SITE) -> void:
	_rng.seed = land.seed + 321 if site == SITE else WorldGen.chunk_seed(Vector2i(site), land.seed + 321)
	_params = TreeSpecies.SPRUCE.duplicate()
	_params.root_flare = 0.27
	_params.bark_tile = 0.81
	_height = 4.5
	near_trunk_segments = 48
	_crown_center = Vector3(0.2, 3.6, 0)
	_crown_radii = Vector3(2.2, 1, 1.75)
	var tree := MeshInstance3D.new()
	tree.name = "LookoutPine"
	tree.position = Vector3(site.x, land.height(site.x, site.y), site.y)
	land.register_tree(tree.position, 0.50)
	# CutTrunk expects trunk rings first, with roots indexed separately.
	_trunk()
	var roots := Vector4i(_wood.vertices.size(), _wood.indices.size(), 0, 0)
	_root_fan(land, tree.position)
	roots.z = _wood.vertices.size()
	roots.w = _wood.indices.size()
	_crown()
	tree.mesh = build_mesh({"bark": _wood.to_mesh_arrays(), "leaves": _sprays.to_mesh_arrays()}, _bark, _needles)
	tree.mesh.set_meta(&"root_span", roots)
	tree.set_meta(&"timber", {"woods_near": tree.mesh, "height": _height, "trunk_radius": .465,
			"trunk_stride": near_trunk_segments + 1, "crown_radius": _crown_radii.x})
	tree.add_to_group(&"blast_managed")
	parent.add_child(tree)


## Wind and age have twisted the outer wood into longitudinal ribs.
## Distort the rings before recomputing the normal map frames.
func _trunk() -> void:
	var start := _wood.vertices.size()
	var trunk := _limb([
		Vector3(0, -0.4, 0), Vector3(0, 0, 0), Vector3(-0.21, 0.59, 0.08),
		Vector3(-0.28, 1.02, -0.03), Vector3(-0.09, 1.44, -0.16),
		Vector3(0.29, 1.81, -0.13), Vector3(0.47, 2.09, 0.02),
		Vector3(0.45, 2.39, 0.10), Vector3(0.15, 2.69, 0.04),
		Vector3(0.25, 3.04, -0.11), Vector3(0.68, 3.3, -0.18),
		Vector3(0.73, 3.72, -0.1), Vector3(1.01, 4.03, 0.04)
	], 0.465, 0)
	var stride := near_trunk_segments + 1
	for i in trunk.points.size():
		var p := trunk.points[i]
		for side in stride:
			var angle := TAU * side / near_trunk_segments + p.y * 0.98 + 0.21 * sin(p.y * 4.0)
			var flute := 0.134 * sin(5.0 * angle) + 0.065 * cos(11.0 * angle + p.y)
			flute += 0.028 * sin(17.0 * angle - 3.6 * p.y)
			var v := start + i * stride + side
			_wood.vertices[v] += (_wood.vertices[v] - p) * flute
			_wood.uvs[v].x += p.y * 0.41 + sin(p.y * 3.2) * 0.084
	_shape_normals(_wood, start, stride, trunk.points.size())


func _root_fan(land: RefCounted, origin: Vector3) -> void:
	for i in 9:
		var ray := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + _rng.randf_range(-0.23, 0.23)) / 9)
		var extent := _rng.randf_range(1.25, 2.35)
		var path: Array[Vector3] = [Vector3(-0.20, 0.61, 0.08)]
		for j in 6:
			var t := (j + 1) / 6.0
			var p := ray.rotated(Vector3.UP, _rng.randf_range(-0.19, 0.19)) * t * extent
			p.y = land.height(origin.x + p.x, origin.z + p.z) - origin.y
			p.y += 0.41 * pow(1.0 - t, 3) + 0.06 * sin(t * 11 + i) - 0.21 * pow(t, 8)
			path.append(p)
		_limb(path, _rng.randf_range(0.135, 0.225))
		var fork := path[3] + ray.rotated(Vector3.UP, 0.76) * 0.65
		fork.y = land.height(origin.x + fork.x, origin.z + fork.z) - origin.y
		_limb([path[2], path[3], fork, fork + ray * 0.23 + Vector3.DOWN * 0.17], 0.067)


func _crown() -> void:
	# Old deadwood in the gap under the green boughs.
	_limb([Vector3(-0.19, 1.21, -0.09), Vector3(0.31, 1.26, 0.22),
			Vector3(0.53, 1.11, 0.39), Vector3(0.86, 1.16, 0.55)], 0.116)
	_limb([Vector3(0.31, 1.26, 0.22), Vector3(0.44, 1.39, 0.24),
			Vector3(0.53, 1.44, 0.29)], 0.052)
	_limb([Vector3(0.1, 1.61, -0.14), Vector3(-0.5, 1.58, -0.29),
			Vector3(-0.9, 1.36, -0.54), Vector3(-1.09, 1.42, -0.59)], 0.097)

	# The long lower limb bends down under the snow load. Its tips turn up.
	_bough([Vector3(0.44, 2.08, 0.02), Vector3(1.05, 1.96, -0.18),
			Vector3(1.49, 1.6, -0.26), Vector3(1.82, 1.57, -0.48),
			Vector3(2.03, 1.4, -0.52), Vector3(2.23, 1.52, -0.61)], 0.135, 6)
	_bough([Vector3(0.45, 2.36, 0.1), Vector3(0.93, 2.41, 0.35),
			Vector3(1.29, 2.68, 0.49), Vector3(1.91, 2.59, 0.61),
			Vector3(2.13, 2.84, 0.66), Vector3(2.57, 2.86, 0.54)], 0.16, 10)
	_bough([Vector3(0.14, 2.69, 0.04), Vector3(-0.4, 2.3, 0.21),
			Vector3(-1.13, 2.36, 0.42), Vector3(-1.76, 2.14, 0.26)], 0.14, 7)
	_bough([Vector3(0.16, 2.68, 0.04), Vector3(0.4, 2.38, -0.81),
			Vector3(0.46, 2.36, -1.47), Vector3(0.83, 2.62, -1.94)], 0.129, 8)
	_bough([Vector3(0.25, 3.04, -0.11), Vector3(-0.47, 3.02, -0.44),
			Vector3(-0.88, 3.32, -0.45), Vector3(-1.53, 3.35, -0.72)], 0.15, 10)
	_bough([Vector3(0.64, 3.26, -0.18), Vector3(1.2, 3.14, -0.72),
			Vector3(1.87, 3.14, -0.83), Vector3(2.2, 3.36, -1.13)], 0.11, 9)
	_bough([Vector3(0.25, 3.04, -0.11), Vector3(-0.14, 2.94, 0.59),
			Vector3(-0.48, 3.16, 1.03), Vector3(-0.31, 3.44, 1.48)], 0.132, 9)
	_bough([Vector3(0.73, 3.72, -0.1), Vector3(1.37, 3.63, 0.16),
			Vector3(1.66, 3.87, 0.33), Vector3(2.22, 3.81, 0.4)], 0.097, 9)
	_bough([Vector3(0.73, 3.72, -0.1), Vector3(0.24, 3.79, -0.16),
			Vector3(-0.31, 3.68, 0.18), Vector3(-0.77, 4.04, 0.1)], 0.08, 9)
	_bough([Vector3(0.73, 3.72, -0.1), Vector3(1.01, 4.03, 0.04),
			Vector3(1.3, 4.26, -0.26)], 0.067, 7)


## Keep the woody inner forks exposed, with fans of new growth at the ends.
func _bough(path: Array[Vector3], thickness: float, shoots: int) -> void:
	var limb := _limb(path, thickness * 0.83)
	# Torn lateral spurs on the windward side, some with surviving needles.
	for i in 3:
		var foot := limb.points[1 + i]
		var crossing := Vector3(_rng.randf_range(-0.47, 0.47), _rng.randf_range(-0.47, 0.25),
				_rng.randf_range(0.27, 0.59) * (1 if i % 2 else -1))
		var knee := foot + crossing * 0.56
		var point := foot + crossing + Vector3.UP * _rng.randf_range(0.08, 0.28)
		_limb([foot, knee, point], thickness * 0.26)
		_limb([knee, knee + crossing * 0.4, point + Vector3(0.12, -0.11, 0.02)], 0.012)
		if _rng.randf() < 0.38:
			_tuft(knee, point, 0.38)
	for i in shoots:
		var t := lerpf(0.18, 1.0, (i + _rng.randf()) / shoots)
		var at := roundi(t * (limb.points.size() - 1))
		var p := limb.points[at]
		var along := (p - limb.points[at - 1]).normalized()
		var azimuth := _rng.randf_range(0.38, 1.24) * (-1 if i % 2 else 1)
		var heading := along.rotated(Vector3.UP, azimuth)
		heading.y = _rng.randf_range(-0.36, 0.42)
		var span := _rng.randf_range(0.24, 0.72) * (1.4 - 0.66 * t)
		var joint := p + heading * span * 0.51
		var end := p + heading * span + Vector3.UP * _rng.randf_range(0.05, 0.22)
		_limb([p, joint, end], 0.028 * (1.35 - t))
		var sun := _rng.randf_range(0.06, 0.8)
		for j in 7:
			var d := heading.rotated(Vector3.UP, 0.59 * (j - 3))
			d.y = _rng.randf_range(0.24, 1.12)
			var foot := joint.lerp(end, _rng.randf())
			var tip := foot + d.normalized() * _rng.randf_range(0.21, 0.42)
			_limb([foot, tip], 0.009)
			_tuft(foot, tip, sun)


## A spiral of individual tapered bundles. The last year's growth spreads
## sideways, while fresh needles close around the terminal bud.
func _tuft(foot: Vector3, tip: Vector3, sun: float) -> void:
	var axis := (tip - foot).normalized()
	var across := _perpendicular(axis)
	var phase := _rng.randf()
	var bend := _bend_weight(tip)
	for i in 96:
		var t := i / 95.0
		var root := foot.lerp(tip, 0.18 + 0.82 * t)
		var ray := across.rotated(axis, i * GOLDEN_ANGLE + phase * TAU)
		var direction := (axis * (0.5 + t) + ray * (1.19 - 0.64 * t)).normalized()
		var edge := axis.cross(ray).rotated(direction, _rng.randf_range(-1.35, 1.35))
		var width := _rng.randf_range(0.0038, 0.008)
		var point := root + direction * _rng.randf_range(0.071, 0.157)
		var n := (ray * 0.68 + axis * t + Vector3.UP * 0.42).normalized()
		var tint := clampf(sun + 0.34 * t + _rng.randf_range(-0.27, 0.13), 0, 1)
		var wind := Vector2(bend, _rng.randf())
		var weight := Color(0.05, 0.0, phase)
		var start := _sprays.add_vertex(root - edge * width, n, edge, Vector2(tint, 0), wind, weight)
		_sprays.add_vertex(root + edge * width, n, edge, Vector2(tint, 0), wind, weight)
		weight.g = 0.22
		_sprays.add_vertex(point, n, edge, Vector2(tint, 1), wind, weight)
		_sprays.indices.append_array([start, start + 1, start + 2])


func _limb(path: Array[Vector3], radius: float, depth := 1) -> Branch:
	var branch := Branch.new()
	branch.phase = _rng.randf()
	branch.depth = depth
	var steps := 5 if depth == 0 else (3 if radius > 0.044 else 1)
	for i in path.size() - 1:
		for j in steps:
			var p := path[i].cubic_interpolate(path[i + 1], path[maxi(0, i - 1)],
					path[mini(path.size() - 1, i + 2)], float(j) / steps)
			var t := (i + float(j) / steps) / (path.size() - 1)
			branch.points.append(p)
			var knot := 1.0 + 0.082 * sin(t * 25.0 + branch.phase * TAU)
			branch.radii.append(radius * pow(1.0 - t, 0.88) * knot)
			branch.sway.append(0.0)
	branch.points.append(path[-1])
	branch.radii.append(0)
	branch.sway.append(0)
	for i in range(1, branch.points.size()):
		branch.length += branch.points[i - 1].distance_to(branch.points[i])
	_emit_tube(_wood, branch, branch.radii[0], false)
	return branch
