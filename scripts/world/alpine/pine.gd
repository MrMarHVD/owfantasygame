extends TreeGenerator
## A solitary pine on the lookout. Its leader doubled back after losing a
## limb. Short shoots grow in discrete fans along the surviving scaffold.

const SITE := Vector2(-37.75, 59.0)
const BARK := preload("res://assets/shaders/bark.gdshader")
const NEEDLES := preload("res://assets/shaders/foliage.gdshader")

var _wood := SurfaceArrays.new()
var _sprays := SurfaceArrays.new()


func build(parent: Node3D, land: RefCounted) -> void:
	_rng.seed = land.seed + 321
	_params = TreeSpecies.SPRUCE.duplicate()
	_params.root_flare = 0.27
	_params.bark_tile = 0.63
	_height = 4.5
	near_trunk_segments = 48
	_crown_center = Vector3(0.2, 3.6, 0)
	_crown_radii = Vector3(2.2, 1, 1.75)
	var tree := MeshInstance3D.new()
	tree.name = "LookoutPine"
	tree.position = Vector3(SITE.x, land.height(SITE.x, SITE.y), SITE.y)
	_root_fan(land, tree.position)
	_trunk()
	_crown()
	var bark := VegetationLibrary.bark_material("spruce", BARK)
	bark.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark012_1K-JPG_Roughness.jpg"))
	bark.set_shader_parameter("weathering", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Color.jpg"))
	bark.set_shader_parameter("tint", Color(0.91, 0.79, 0.7))
	bark.set_shader_parameter("weather_contrast", 0.68)
	var needles := ShaderMaterial.new()
	needles.shader = NEEDLES
	needles.set_shader_parameter("leaf_texture", preload("res://assets/textures/vegetation/leaf_cluster_conifer.png"))
	needles.set_shader_parameter("leaf_normal", preload("res://assets/textures/vegetation/leaf_cluster_conifer_normal.png"))
	needles.set_shader_parameter("tint", Color(1.25, 1.14, 0.87))
	needles.set_shader_parameter("wind_strength", 0.34)
	bark.set_shader_parameter("wind_strength", 0.34)
	tree.mesh = build_mesh({"bark": _wood.to_mesh_arrays(), "leaves": _sprays.to_mesh_arrays()}, bark, needles)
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
			var flute := 0.112 * sin(5.0 * angle) + 0.054 * cos(11.0 * angle + p.y)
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
	var limb := _limb(path, thickness)
	for i in shoots:
		var t := lerpf(0.32, 1.0, (i + _rng.randf()) / shoots)
		var at := roundi(t * (limb.points.size() - 1))
		var p := limb.points[at]
		var along := (p - limb.points[at - 1]).normalized()
		var azimuth := _rng.randf_range(0.38, 1.24) * (-1 if i % 2 else 1)
		var heading := along.rotated(Vector3.UP, azimuth)
		heading.y = _rng.randf_range(-0.36, 0.42)
		var span := _rng.randf_range(0.26, 0.69) * (1.4 - 0.66 * t)
		var joint := p + heading * span * 0.51
		var end := p + heading * span + Vector3.UP * _rng.randf_range(0.05, 0.22)
		_limb([p, joint, end], 0.028 * (1.35 - t))
		_crown_center = joint
		_crown_radii = Vector3(0.64, 0.34, 0.64)
		for j in 5:
			var d := heading.rotated(Vector3.UP, 0.69 * (j - 2))
			d.y = _rng.randf_range(0.08, 0.87)
			var foot := joint.lerp(end, _rng.randf())
			var tip := foot + d * _rng.randf_range(0.1, 0.27)
			var twig := _limb([foot, tip], 0.009)
			for k in 7:
				var shoot := d.rotated(Vector3.UP, k * GOLDEN_ANGLE)
				shoot.y += 0.56
				_emit_leaf_card(_sprays, {
					"position": foot.lerp(tip, k / 6.0),
					"tangent": (shoot + d * 0.47).normalized(),
					"size": _rng.randf_range(0.19, 0.37),
					"sway": 0.1, "phase": twig.phase
				}, {}, 0.0)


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
			branch.radii.append(radius * pow(1.0 - t, 0.88))
			branch.sway.append(0.0)
	branch.points.append(path[-1])
	branch.radii.append(0)
	branch.sway.append(0)
	for i in range(1, branch.points.size()):
		branch.length += branch.points[i - 1].distance_to(branch.points[i])
	_emit_tube(_wood, branch, branch.radii[0], false)
	return branch
