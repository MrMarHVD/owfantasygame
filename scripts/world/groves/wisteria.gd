extends TreeGenerator
## Ancient host trees and the woody climbers that span their lower forks.

const Blooms := preload("res://scripts/world/groves/wisteria_blooms.gd")
var _flowers := Blooms.new()
var _wood: SurfaceArrays
var _weave: SurfaceArrays
var _leaves: SurfaceArrays
var _origin: Vector3
var _bark: ShaderMaterial
var _vine: ShaderMaterial
var _leaf: ShaderMaterial


func build(root: Node3D, land: RefCounted) -> void:
	_rng.seed = 702319
	_prepare()
	# Rose over the entrance, then broken groups and open skylights across the glades.
	for site in [Vector2(-4.35,15), Vector2(4.75,2), Vector2(-5.6,-8), Vector2(4.5,-28),
			Vector2(-4.7,-44), Vector2(6.6,38), Vector2(-16,5), Vector2(17,-11),
			Vector2(12,24), Vector2(-12,-24), Vector2(-19,26), Vector2(26,2),
			Vector2(32,21), Vector2(-34,-9), Vector2(19,-37), Vector2(-12,49)]:
		_plant(root, land, site)
	_flowers.plant(root)


func _prepare() -> void:
	_params = TreeSpecies.OAK.duplicate()
	_params.bark_tile = 1.12
	_params.root_flare = 0.33
	_params.leaf = "ash"
	_crown_center = Vector3.UP * 8.7
	_crown_radii = Vector3(6, 4, 6)
	_height = 13.0
	_bark = VegetationLibrary.bark_material("oak", preload("res://assets/shaders/bark.gdshader"))
	_bark.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark001_1K-JPG_Roughness.jpg"))
	_bark.set_shader_parameter("weathering", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Color.jpg"))
	_bark.set_shader_parameter("moss_amount", 0.68)
	_bark.set_shader_parameter("normal_strength", 1.48)
	_bark.set_shader_parameter("wind_strength", 0.07)
	_bark.set_shader_parameter("tint", Color(0.69, 0.59, 0.51))
	_bark.set_shader_parameter("weather_contrast", 1.04)
	_vine = _bark.duplicate()
	_vine.set_shader_parameter("bark_albedo", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Color.jpg"))
	_vine.set_shader_parameter("bark_normal", preload("res://assets/textures/vegetation/Bark007_1K-JPG_NormalGL.jpg"))
	_vine.set_shader_parameter("bark_relief", preload("res://assets/textures/vegetation/Bark007_1K-JPG_Relief.png"))
	_vine.set_shader_parameter("tint", Color(0.58, 0.47, 0.35))
	_vine.set_shader_parameter("moss_amount", 0.85)
	_leaf = ShaderMaterial.new()
	_leaf.shader = preload("res://assets/shaders/foliage.gdshader")
	_leaf.set_shader_parameter("leaf_texture", preload("res://assets/textures/vegetation/leaf_cluster_ash.png"))
	_leaf.set_shader_parameter("leaf_normal", preload("res://assets/textures/vegetation/leaf_cluster_ash_normal.png"))
	_leaf.set_shader_parameter("tint", Color(0.78, 0.83, 0.60))
	_leaf.set_shader_parameter("wind_strength", 0.22)


func _plant(root: Node3D, land: RefCounted, site: Vector2) -> void:
	var x: float = land.path_x(site.y) + site.x
	_origin = Vector3(x, land.height(x, site.y), site.y)
	var hero := site.y == 15
	var size := 1.12 if hero else _rng.randf_range(0.69, 1.02)
	var radius := 0.98 * size
	var side := -signf(site.x)
	land.reserve(x, site.y, radius * 1.55)
	var tree := MeshInstance3D.new()
	tree.position = _origin
	tree.name = "WisteriaGate" if hero else "HostOak"
	root.add_child(tree)
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius * 1.05
	cylinder.height = 4.5
	shape.shape = cylinder
	shape.position = Vector3(-0.08 * side, 1.72, 0.11)
	body.add_child(shape)
	tree.add_child(body)

	tree.mesh = _host(land, site, size, side, hero)


## The survey stream reuses a few whole hosts. Keep the loom, hanging
## flowers and trunk in the same local coordinates for instancing.
func specimen(seed_value: int, veteran: bool) -> ArrayMesh:
	_prepare()
	_rng.seed = seed_value
	_origin = Vector3.ZERO
	_flowers = Blooms.new()
	return _host(null, Vector2(0, _rng.randf() * TAU), 1.0, 1.0, veteran)


func _host(land: RefCounted, site: Vector2, size: float, side: float, hero: bool) -> ArrayMesh:
	var radius := 0.98 * size
	_wood = SurfaceArrays.new()
	_weave = SurfaceArrays.new()
	_leaves = SurfaceArrays.new()
	var trunk: Array[Vector3] = [
		Vector3(0,-0.72,0), Vector3.ZERO, Vector3(-0.24 * side,1.12,0.09),
		Vector3(0.08 * side,2.1,0.31), Vector3(0.3 * side,3.08,-0.1),
		Vector3(-0.3 * side,4.1,-0.4), Vector3(-0.9 * side,5.5,-0.12),
		Vector3(-0.86 * side,7.1,0.54), Vector3(-1.37 * side,8.44,0.78),
		Vector3(-0.64 * side,10.04,0.5), Vector3(-1.12 * side,11.7,0.82)]
	for i in range(5, trunk.size()):
		trunk[i] += _random_unit_vector() * (i - 4) * 0.16
	if not hero:
		# Each host leaned in a different direction before the climber took hold.
		var lean := Vector3.RIGHT.rotated(Vector3.UP, site.y * 1.32)
		trunk[2] += lean * 0.31
		for i in range(3, trunk.size()):
			trunk[i] += lean * (i - 2) * 0.56 + _random_unit_vector() * 0.33
	near_trunk_segments = 42 if hero else 26
	var trunk_branch := _limb(trunk, radius, true)
	# Broad spiralling fissures change the silhouette and carry the bark UVs.
	for ring in trunk_branch.points.size():
		var y := trunk_branch.points[ring].y
		for j in near_trunk_segments + 1:
			var v := ring * (near_trunk_segments + 1) + j
			var angle := TAU * j / near_trunk_segments + 0.46 * y + 0.09 * sin(3.2 * y)
			var ripple := 0.104 * sin(6.0 * angle + 0.72 * y) + 0.058 * cos(11.0 * angle)
			_wood.vertices[v] += (_wood.vertices[v] - trunk_branch.points[ring]) * ripple
			_wood.uvs[v].x += 0.18 * sin(y * 1.2) + y * 0.2
	_shape_normals(_wood, 0, near_trunk_segments + 1, trunk_branch.points.size())
	_roots(land, radius)
	_twist(trunk_branch, 3, 0.104 * size)
	var gap: float = land.height(land.path_x(site.y), site.y) - _origin.y if land else 0.0
	_arch(side, size, gap, hero, trunk[3])
	for i in 9:
		var at := trunk[5 + i / 2]
		var bearing := Vector3.RIGHT.rotated(Vector3.UP, i * GOLDEN_ANGLE + site.y)
		var tip := at + bearing * _rng.randf_range(3.4, 6.5) * size
		tip.y += _rng.randf_range(1.18, 3.92)
		var limb := _limb([at, at.lerp(tip,0.31) + _random_unit_vector() * 0.61,
				at.lerp(tip,0.63) + _random_unit_vector() * 0.53, tip], 0.29 * size)
		_sprays(limb, false, false)
	if hero:
		_old_climber()
	var mesh := build_mesh({"bark":_wood.to_mesh_arrays(), "leaves":_leaves.to_mesh_arrays()}, _bark, _leaf)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _weave.to_mesh_arrays(), [], {},
			Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(2, _vine)
	return mesh


## A pair of woody lianas follow the split in the old host and cross the
## low fork together. The larger sweeps carry new flowering wood.
func _old_climber() -> void:
	var route: Array[Vector3] = [
		Vector3(-1.94,-0.74,1.68), Vector3(-1.35,0.19,1.02),
		Vector3(-0.74,0.73,1.19), Vector3(-0.25,1.27,1.06),
		Vector3(0.62,1.66,1.01), Vector3(0.84,2.19,0.85),
		Vector3(1.66,2.45,1.22), Vector3(2.32,2.68,0.97),
		Vector3(2.75,3.13,0.87), Vector3(3.52,3.64,0.58),
		Vector3(4.26,3.44,0.41), Vector3(5.21,3.62,0.57),
		Vector3(5.84,4.26,0.73), Vector3(6.86,3.94,0.98),
		Vector3(7.42,4.03,0.79), Vector3(7.88,4.71,0.13)]
	# Wind the climber up the trunk before it reaches across the path.
	# The buds and shoots grow from this same raised line.
	for i in range(4, route.size()):
		route[i].y += 1.92 * smoothstep(.28, 3.5, route[i].x)
	var leader := _limb(route, 0.214, false, 5, true)
	_twist(leader, 2, 0.087)
	_limb([Vector3(1.93,-0.81,1.5),Vector3(1.27,0.3,0.81),
			Vector3(0.55,1.12,0.86),Vector3(0.43,1.49,1.17),
			Vector3(-0.41,2.09,1.14),Vector3(-0.74,2.62,0.62),
			Vector3(-0.41,3.21,0.07),Vector3(0.04,3.58,-0.86)], 0.154, false, 6, true)
	# Clusters occur in uneven groups along the liana. Leave gaps between
	# curtains to keep the split limbs visible against the sun.
	for j in [6, 7, 8, 9, 10, 11, 13, 14]:
		var bud: Vector3 = route[j]
		var reach := Vector3(_rng.randf_range(-0.5,0.5), _rng.randf_range(-0.25,0.1), 0.64)
		_limb([bud, bud + reach * 0.42 + Vector3.UP * 0.14, bud + reach], 0.031, false, 4, true)
		_spray(bud, reach, 0.56, 6)
		_spray(bud + reach * 0.75, reach, 0.41, 5)
		for k in 4:
			var shoot := bud + reach * (0.27 + 0.22 * k)
			shoot.y += 0.09 if k < 3 else 0.0
			var length := _rng.randf_range(0.55, 1.28) * (0.65 if j < 8 else 1.0)
			_flowers.hang(_origin + shoot, length, _rng)


func _roots(land: RefCounted, radius: float) -> void:
	for i in 11:
		var ray := Vector3.RIGHT.rotated(Vector3.UP, (i + _rng.randf() * 0.44) * TAU / 11)
		var path: Array[Vector3] = [Vector3.UP * 1.36]
		var reach := _rng.randf_range(2.8, 5.1) * radius
		for j in range(1, 9):
			var t := j / 8.0
			var p := ray.rotated(Vector3.UP, 0.14 * sin(10.0 * t + i)) * reach * t
			var gx := p.x + _origin.x
			var gz := p.z + _origin.z
			var space: float = absf(gx - land.path_x(gz)) if land else 10.0
			p.y = (land.height(gx, gz) - _origin.y if land else -0.57 * t * t)
			p.y += 1.26 * pow(1.0 - t, 5)
			p.y += sin(16 * t + i) * 0.07 - pow(t, 9.0) * 0.23
			if space < 2.2:
				p.y -= 0.36
				path.append(p)
				break
			path.append(p)
		_limb(path, _rng.randf_range(0.23, 0.45) * radius)


func _arch(side: float, scale_factor: float, gap: float, hero: bool, collar: Vector3) -> void:
	var rise := maxf(0.0, gap) + (0.0 if hero else _rng.randf_range(0.0, 1.55))
	var bend := 0.0 if hero else _rng.randf_range(-2.1, 1.8)
	var elbow := Vector3(side * 2.84, 5.17 + rise, 0.45 + 0.48 * bend)
	var crown := Vector3(side * 4.55, 5.88 + rise + bend * 0.22, 0.14 + bend)
	var bough := _limb([Vector3(0,1.68,0.12) if hero else collar, Vector3(1.14 * side,3.16,0.56),
			Vector3(side * 1.92,4.18 + rise,0.84), elbow, crown,
			Vector3(side * 5.66,6.23 + rise,0.38), Vector3(side * 7.12,6.05 + rise,0.6),
			Vector3(side * 8.62,6.98 + rise,0.09)], 0.5 * scale_factor)
	_twist(bough, 3, 0.09)
	_sprays(bough, true, hero)
	var branch := _limb([crown, crown + Vector3(0.39 * side,0.13,1.08),
			crown + Vector3(1.32 * side,-0.31,2.05), crown + Vector3(1.64 * side,-0.63,3.25),
			crown + Vector3(2.52 * side,-0.28,4.07)], 0.19)
	_twist(branch, 2, 0.051)
	_sprays(branch, true, hero)
	var fork := _limb([elbow, elbow + Vector3(-1.06 * side,1.1,-0.41),
			elbow + Vector3(-0.6 * side,1.89,-1.82), elbow + Vector3(2.26 * side,1.7,-2.88)], 0.22)
	_sprays(fork, true, false)


## A few living strands wrap the branch on a transported frame.
func _twist(branch: Branch, count: int, radius: float) -> void:
	var points := branch.points
	for strand in count:
		var path: Array[Vector3] = []
		var axis := points[0].direction_to(points[1])
		var normal := _perpendicular(axis).rotated(axis, TAU * strand / count)
		var pitch := _rng.randf_range(1.24, 2.24)
		for j in range(0, points.size() - 1):
			var next := points[j].direction_to(points[j + 1])
			normal = normal.slide(next).normalized()
			axis = next
			if j > 0:
				normal = normal.rotated(axis, pitch * points[j - 1].distance_to(points[j]))
			var p := points[j] + normal * branch.radii[j] * (1.01 + 0.082 * sin(j * 0.7))
			path.append(p)
			if j % 5 == 1:
				_spray(p, normal, 0.41, 4)
		_limb(path, radius, false, 1, true)


func _sprays(limb: Branch, low: bool, hero: bool) -> void:
	var count := (13 if hero else 8) if low else 6
	for i in count:
		var t := lerpf(0.19 if low else 0.31, 1.0, (i + _rng.randf()) / count)
		var j := clampi(roundi(t * (limb.points.size() - 1)), 1, limb.points.size() - 1)
		var foot := limb.points[j]
		var axis := limb.points[j-1].direction_to(foot)
		var ray := axis.rotated(Vector3.UP, _rng.randf_range(0.74, 1.48) * (-1 if i % 2 else 1))
		ray.y = _rng.randf_range(-0.28, 0.35) if low else _rng.randf_range(0.1, 0.88)
		var tip := foot + ray * (_rng.randf_range(0.52, 1.32) if low else _rng.randf_range(1.2, 2.43))
		var mid := foot.lerp(tip, 0.52) + _random_unit_vector() * 0.18
		_limb([foot,mid,tip], 0.035 if low else 0.062, false, 2)
		for k in 3:
			var shoot := mid.lerp(tip, k * 0.5)
			var dir := ray.rotated(Vector3.UP, (k - 1) * 1.15)
			dir.y += 0.22
			var end := shoot + dir * (0.31 if low else 0.83)
			_limb([shoot,end], 0.013, false, 2)
			_spray(end, dir, 0.61 if low else 1.2, 6)
			if low and _rng.randf() < (0.88 if hero else 0.57):
				var length := _rng.randf_range(0.43, 1.28)
				_flowers.hang(_origin + shoot.lerp(end, _rng.randf()), length, _rng)


func _spray(point: Vector3, direction: Vector3, size: float, count: int) -> void:
	for i in count:
		_emit_leaf_card(_leaves, {"position":point, "tangent":direction + _random_unit_vector() * 0.7,
				"size":size * _rng.randf_range(0.68, 1.3), "phase":_rng.randf(), "sway":0.25}, {}, 0)


func _limb(path: Array[Vector3], radius: float, main := false, steps := 4, vine := false) -> Branch:
	var branch := Branch.new()
	branch.phase = _rng.randf()
	branch.depth = 0 if main else 1
	for i in path.size() - 1:
		for j in steps:
			var u := float(j) / steps
			var t := (i + u) / (path.size() - 1)
			var p := path[i].cubic_interpolate(path[i + 1], path[maxi(0, i - 1)],
					path[mini(path.size() - 1, i + 2)], u)
			branch.points.append(p)
			var knot := 1.0 + 0.073 * sin(t * 23.0 + branch.phase * TAU)
			branch.radii.append(radius * pow(1.0 - t, 0.67) * knot)
			branch.sway.append(0.0)
	branch.points.append(path[-1])
	branch.radii.append(0)
	branch.sway.append(0)
	for i in range(1, branch.points.size()):
		branch.length += branch.points[i - 1].distance_to(branch.points[i])
	_emit_tube(_weave if vine else _wood, branch, radius, false)
	return branch
