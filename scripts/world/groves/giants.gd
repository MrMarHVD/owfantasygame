extends RefCounted
## Elderwood. Each bole and fan of spreading roots is fitted to the actual
## terrain. The four high crowns share geometry, bark scans and wind.
const Surface := TreeGenerator.SurfaceArrays
const Crown := preload("res://scripts/world/groves/giants_crown.gd")
const BARK := preload("res://assets/groves/giants_bark.gdshader")
# The streamed forest also uses these grids to assemble its coarser
# distance and collision surfaces from the same vertices.
const BOLE := Vector2i(144, 40)
const RUNNER := Vector2i(18, 32)
const FORK := Vector2i(8, 16)
# Lateral offset from trail, north/south station, trunk radius, height.
const VETERANS := [
	Vector4(9.9, 12, 4.4, 132), Vector4(-10.6, 1, 5.2, 144),
	Vector4(8.7, -14, 3.6, 118), Vector4(-9.8, -27, 3.8, 115),
	Vector4(13.2, -44, 5.6, 149), Vector4(-11.7, 35, 4.6, 121),
	Vector4(9.3, 47, 3.5, 107), Vector4(-14.8, -57, 5.3, 139)
]

var _rng := RandomNumberGenerator.new()
var _land: RefCounted
var _bark: ShaderMaterial
var _surface: Surface
var _body: StaticBody3D
var _limbs: Array[ArrayMesh] = []
var _needles: Array[ArrayMesh] = []
var _shadows: Array[ArrayMesh] = []
var _ferns: Array[Transform3D] = []
var _sites: Array[Vector3] = []


func build(root: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = 782158
	_materials()
	_body = StaticBody3D.new()
	_body.name = "Redwoods"
	_body.collision_layer = 2
	_body.collision_mask = 0
	root.add_child(_body)
	for site: Vector4 in VETERANS:
		_tree(land.path_x(site.y) + site.x, site.y, site.z, site.w, true)
	for i in 320:
		var p := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf_range(340., 105. * 105.))
		var radius := _rng.randf_range(1.85, 4.2)
		if absf(p.x - land.path_x(p.y)) < radius * 1.6 + 4.5:
			continue
		if _clear(p, radius):
			_tree(p.x, p.y, radius, _rng.randf_range(60., 82.) + radius * 10., false)
		if _sites.size() >= 68:
			break
	_plant_ferns()


func _clear(p: Vector2, radius: float) -> bool:
	for pos in _sites:
		if p.distance_squared_to(Vector2(pos.x, pos.z)) < (pos.y + radius + 10.) ** 2:
			return false
	return true


func _materials(variants := 4) -> void:
	_bark = VegetationLibrary.bark_material("oak", BARK)
	_bark.set_shader_parameter("fibres", preload("res://assets/textures/vegetation/Bark012_1K-JPG_Color.jpg"))
	_bark.set_shader_parameter("moss", preload("res://assets/textures/vegetation/mossy_rock_diff_2k.jpg"))
	_bark.set_shader_parameter("moss_normal", preload("res://assets/textures/vegetation/mossy_rock_nor_gl_2k.jpg"))
	_bark.set_shader_parameter("tint", Color(.98, .67, .49))
	_bark.set_shader_parameter("bark_depth", .021)
	var limb := VegetationLibrary.bark_material("spruce", preload("res://assets/shaders/bark.gdshader"))
	limb.set_shader_parameter("bark_roughness", preload("res://assets/textures/vegetation/Bark012_1K-JPG_Roughness.jpg"))
	limb.set_shader_parameter("weathering", _bark.get_shader_parameter("bark_albedo"))
	var foliage := ShaderMaterial.new()
	foliage.shader = preload("res://scripts/world/alpine/forest_spray.gdshader")
	foliage.set_shader_parameter("leaf_texture", preload("res://assets/textures/vegetation/leaf_cluster_conifer.png"))
	foliage.set_shader_parameter("leaf_normal", preload("res://assets/textures/vegetation/leaf_cluster_conifer_normal.png"))
	foliage.set_shader_parameter("tint", VegetationLibrary.LEAF_TINTS.conifer)
	var shadow := ShaderMaterial.new()
	shadow.shader = preload("res://assets/shaders/forest_shadow.gdshader")
	shadow.set_shader_parameter("leaf_texture", foliage.get_shader_parameter("leaf_texture"))
	for variant in variants:
		# The broken stubs descend to 9 m while the first living branches
		# start at 25–44 m. Give the foliage its own frustum bounds.
		var crown := Crown.new()
		var data := crown.grow(variant)
		var needles := ArrayMesh.new()
		needles.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.leaves)
		needles.surface_set_material(0, foliage)
		_needles.append(needles)
		data.leaves = Surface.new().to_mesh_arrays()
		_limbs.append(TreeGenerator.build_mesh(data, limb, null))
		_shadows.append(VegetationLibrary.shadow_mesh(crown.grow(variant, true), shadow))


func _tree(x: float, z: float, radius: float, height: float, hero: bool) -> void:
	_sites.append(Vector3(x, radius, z))
	var base := Vector3(x, _land.height(x, z), z)
	_land.reserve(x, z, radius * 1.36)
	_surface = Surface.new()
	var phase := TAU * _rng.randf()
	var lobes := _rng.randi_range(6, 10)
	_bole(base, height, radius, phase, lobes, hero)
	for j in lobes:
		var theta := (TAU * j - phase) / lobes
		var ray := Vector3.RIGHT.rotated(Vector3.UP, theta)
		var reach := radius * _rng.randf_range(1.4, 2.4)
		var shoulder := radius * _rng.randf_range(.29, .45)
		_root(base + ray * radius * .8, ray, reach, shoulder, radius * _rng.randf_range(1.1, 2.3), hero)
	var tree := MeshInstance3D.new()
	tree.name = "Pillar%d" % _sites.size()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface.to_mesh_arrays())
	mesh.surface_set_material(0, _bark)
	tree.mesh = mesh
	_body.add_child(tree)
	var crown := MeshInstance3D.new()
	crown.name = "Canopy"
	var variant := _rng.randi_range(0, _limbs.size() - 1)
	crown.mesh = _limbs[variant]
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crown.position = base
	crown.rotation.y = phase
	crown.scale = Vector3.ONE * (height * .01)
	tree.add_child(crown)
	var needles := MeshInstance3D.new()
	needles.mesh = _needles[variant]
	needles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crown.add_child(needles)
	var shade := MeshInstance3D.new()
	shade.mesh = _shadows[variant]
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	crown.add_child(shade)
	# Only the ground-contact portion needs to block the player.
	var shape := ConcavePolygonShape3D.new()
	var faces := PackedVector3Array()
	for j in range(0, _surface.indices.size(), 3):
		var a := _surface.vertices[_surface.indices[j]]
		if a.y - base.y < 12.:
			faces.append(a)
			faces.append(_surface.vertices[_surface.indices[j + 1]])
			faces.append(_surface.vertices[_surface.indices[j + 2]])
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	_body.add_child(collider)


func _bole(base: Vector3, height: float, radius: float, phase: float, lobes: int, hero: bool) -> void:
	var sectors := BOLE.x if hero else 36
	var rows := BOLE.y if hero else 19
	var repeats := roundf(TAU * radius / 1.5)
	var wide := roundf(repeats * .45)
	for j in rows + 1:
		# Concentrate rings around the strongly curved foot.
		var t := float(j) / rows
		var y := (height + 3.) * t * t - 3.
		var lift := maxf(0., y) / height
		var girth := radius * pow(1. - lift, .61)
		var apron := exp(-maxf(0., y) / (radius * 1.18))
		var twist := .016 * y + .045 * sin(.32 * y + phase)
		var axis := Vector3(.82 * sin(phase + lift * 7.), 0., .61 * sin(lift * 13.)) * sin(lift * PI)
		for k in sectors + 1:
			var u := float(k) / sectors
			var angle := TAU * u
			var radial := Vector3.RIGHT.rotated(Vector3.UP, angle + twist)
			var rib := .5 + .5 * cos(angle * lobes + phase)
			var swell := .06 * sin(angle * 3. + phase + y * .04) + .032 * cos(angle * 13. - phase)
			var cleft := .5 + .5 * sin(26. * angle + 1.7 * cos(7. * angle + phase + y * .46))
			var flare := apron * (.14 + .38 * rib * rib)
			var depth := .036 * cleft + .021 * sin(43. * angle + y * .58)
			var p := base + axis + Vector3.UP * y + radial * maxf(.02, girth * (1. + swell + depth + flare))
			var moisture := (1. - smoothstep(.7, 6.2, y)) * (.48 + .51 * rib)
			var grain := Vector2(u * repeats + .07 * sin(4. * angle + y), y * .43 + .31 * sin(8. * angle))
			var wash := Vector2(u * wide, y * .085 + phase)
			var tint := Color(moisture, 0., .22 + .54 * cleft, .53 + .27 * cleft + .2 * rib)
			var d := _surface.add_vertex(p, radial, radial.cross(Vector3.UP), grain, wash, tint)
			if j and k:
				var a := d - sectors - 2
				_surface.indices.append_array([a, d, a + 1, a, d - 1, d])
	TreeGenerator._shape_normals(_surface, 0, sectors + 1, rows + 1)


## Split each longitudinal flute into a thin descending wall, then a fork
## of smaller exposed knuckles. Extend the buried skirts on sloping soil.
func _root(origin: Vector3, axis: Vector3, reach: float, girth: float, lift: float, hero: bool, fork := false) -> void:
	var start := _surface.vertices.size()
	var side := Vector3.UP.cross(axis)
	var steps := (FORK.y if fork else RUNNER.y) if hero else 7
	var sectors := (FORK.x if fork else RUNNER.x) if hero else 6
	var phase := _rng.randf() * TAU
	var bend := _rng.randf_range(-.14, .14)
	var joint := Vector3.ZERO
	var run := 0.
	var last := Vector3.ZERO
	for j in steps + 1:
		var t := float(j) / steps
		var ripple := sin(phase + t * 12.)
		var centre := origin + reach * (axis * t + side * (bend * sin(t * PI) + .035 * ripple * t))
		var width := girth * (1. - .88 * t) * (.90 + .10 * ripple + .08 * sin(phase + 29. * t))
		var arch := width * (.72 + .24 * ripple + .13 * sin(phase - 23. * t)) + lift * exp(-5.0 * t)
		var ground: float = _land.height(centre.x, centre.z)
		centre.y = ground + arch
		if j == steps / 2:
			joint = centre
		if j > 0:
			run += centre.distance_to(last)
		last = centre
		for k in sectors + 1:
			var u := float(k) / sectors
			var angle := (u - .5) * PI
			var crest := pow(maxf(0., cos(angle)), 1.65)
			var twist := .22 * sin(11. * t + phase) + .08 * sin(28. * t + phase)
			var p := centre + side * (width * (sin(angle) + twist * crest))
			var edge := absf(p.x - _land.path_x(p.z))
			var fall := smoothstep(2.55, 4.95, edge) * (1. - smoothstep(.8, 1., t))
			var h := crest * arch * (.94 + .072 * cos(23. * u + t * 8.) + .042 * sin(47. * u - t * 11. + phase))
			p.y = lerpf(_land.height(p.x, p.z) - .19, ground + h, minf(1., crest * 4.) * fall)
			var uv := Vector2((u - .5) * (width + .37 * girth) * 2., run * .57)
			var tint := Color(.54 + .40 * crest, 1., .35 + .32 * cos(23. * u + t * 8.), .32 + .68 * crest)
			var d := _surface.add_vertex(p, Vector3.UP, side, uv, uv * .38 + Vector2(phase, 0.), tint)
			if j and k:
				var a := d - sectors - 2
				_surface.indices.append_array([a, d, d - 1, a, a + 1, d])
			if hero and not fork and k == sectors / 2 and fall > .8 and t > .24 and _rng.randf() < .24:
				var pose := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(.37, .94))
				_ferns.append(Transform3D(pose, p - Vector3.UP * .03))
	_root_normals(start, steps, sectors)
	if hero and not fork:
		var turn := _rng.randf_range(.44, 1.25) * (-1. if bend > 0 else 1.)
		_root(joint, axis.rotated(Vector3.UP, turn), reach * .53, girth * .32, .1, hero, true)


func _root_normals(first: int, rows: int, sectors: int) -> void:
	var stride := sectors + 1
	var points := _surface.vertices
	for row in rows + 1:
		for k in stride:
			var i := first + row * stride + k
			var along := points[i + (stride if row < rows else 0)] - points[i - (stride if row else 0)]
			var across := points[i + (1 if k < sectors else 0)] - points[i - (1 if k else 0)]
			var tangent := across.normalized()
			_surface.normals[i] = along.cross(tangent).normalized()
			_surface.tangents[i * 4] = tangent.x
			_surface.tangents[i * 4 + 1] = tangent.y
			_surface.tangents[i * 4 + 2] = tangent.z
			_surface.tangents[i * 4 + 3] = -1.


func _plant_ferns() -> void:
	var plants := MultiMesh.new()
	plants.transform_format = MultiMesh.TRANSFORM_3D
	plants.mesh = ForestFlora.new().build_clumps().fern
	plants.instance_count = _ferns.size()
	for i in _ferns.size():
		plants.set_instance_transform(i, _ferns[i])
	var patch := MultiMeshInstance3D.new()
	patch.name = "RootFerns"
	patch.multimesh = plants
	_body.add_child(patch)
