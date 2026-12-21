extends RefCounted
## Frostfall's broken ice streams follow warped ridges in world space.
## Reuse the study's fracture surfaces, angular erratics and silt layers.

const Ice := preload("res://scripts/world/frostfall/ice.gd")
const Moraine := preload("res://scripts/world/frostfall/moraine.gd")
const SPAN := WorldGen.CHUNK_SIZE
const RANGE := [180., 120., 105., 65.]
const NAMES := ["Serac", "CalvedIce", "Erratic", "Shale"]
enum Kind { TOWER, BLOCK, ROCK, GRAVEL }


class Form:
	var mesh: ArrayMesh
	var shape: Shape3D
	var radius := 0.0
	var kind: Kind

	func _init(geometry: ArrayMesh, type: Kind) -> void:
		kind = type
		mesh = geometry
		for v: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			radius = maxf(radius, Vector2(v.x, v.z).length())
		if type == Kind.TOWER:
			shape = mesh.create_trimesh_shape()
		elif type != Kind.GRAVEL:
			shape = mesh.create_convex_shape()


var _forms: Array[Array] = []
var _rng := RandomNumberGenerator.new()
var _flow := FastNoiseLite.new()
var _sites: Dictionary[Form, Array] = {}
var _corner: Vector2


func _prepare() -> void:
	_flow.seed = WorldGen.chunk_seed(Vector2i.ZERO, 31793)
	_flow.frequency = .011
	_flow.fractal_octaves = 3
	var ice := Ice.ice_material()
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://assets/shaders/highroad_rocks.gdshader")
	stone.set_shader_parameter("stone", Moraine.GROUND.get_shader_parameter("rock_albedo"))
	stone.set_shader_parameter("relief", Moraine.GROUND.get_shader_parameter("rock_normal"))
	stone.set_shader_parameter("rough", Moraine.GROUND.get_shader_parameter("rock_roughness"))
	stone.set_shader_parameter("fracture", Moraine.FRACTURE)
	stone.set_shader_parameter("macro_noise", Moraine.GROUND.get_shader_parameter("macro_noise"))
	var source := Moraine.new()
	source._rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 48239)
	_forms = [[], [], [], []]
	for i in 4:
		var mesh := Ice.serac(source._rng.randi(), 1.72 + i * .62, ice)
		_forms[Kind.TOWER].append(Form.new(mesh, Kind.TOWER))
		_forms[Kind.BLOCK].append(Form.new(source._shape(Moraine.Kind.ICE, i < 2, ice), Kind.BLOCK))
		_forms[Kind.ROCK].append(Form.new(source._shape(Moraine.Kind.BOULDER, i < 2, stone), Kind.ROCK))
		if i < 2:
			_forms[Kind.GRAVEL].append(Form.new(source._shape(Moraine.Kind.GRAVEL, false, stone), Kind.GRAVEL))


func populate(root: Node3D, coord: Vector2i) -> void:
	if _forms.is_empty():
		_prepare()
	_corner = Vector2(coord) * SPAN
	_rng.seed = WorldGen.chunk_seed(coord, 8573)
	# Thick overlapping teeth rise from the cores of parallel ice flows.
	# Their outer edges grade into broken blocks and fans of loose scree.
	for z in 8:
		for x in 8:
			var p := _corner + (Vector2(x, z) + Vector2(_rng.randf(), _rng.randf())) * (SPAN / 8)
			var fold := _flow.get_noise_2dv(p)
			var warp := _flow.get_noise_2dv(p * .38)
			var rib := sin(.064 * p.x + .027 * p.y + warp * 3.6)
			var tongue := smoothstep(-.46, .71, rib + fold * .94)
			var ice := tongue > .18 or _rng.randf() < .22
			if tongue > .18:
				var size := lerpf(1.8, 6.9, tongue) * _rng.randf_range(.74, 1.2)
				_place(p, size, Kind.TOWER)
			var r := _rng.randf_range(.29, 1.93) * (1.36 - tongue * .5)
			_place(p + _scatter(3), r, Kind.BLOCK if ice else Kind.ROCK)
			for i in 4:
				var q := p + _scatter(4)
				var s := _rng.randf_range(.08, .36)
				_place(q, s, Kind.BLOCK if ice and i == 0 else Kind.GRAVEL)
				_place(q + _scatter(.56), s * .54, Kind.GRAVEL)
	if _sites.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Frostfall"
	body.collision_layer = 2
	body.collision_mask = 0
	var marks := PackedVector3Array()
	for form in _sites:
		if form.kind == Kind.TOWER:
			for t: Transform3D in _sites[form]:
				marks.append(t.origin)
		_batch(body, form, _sites[form])
	if not marks.is_empty():
		var features: Dictionary = root.get_meta(&"atlas_marks", {})
		features[&"glacier"] = marks
		root.set_meta(&"atlas_marks", features)
	_sites.clear()
	root.add_child(body)


func _scatter(radius: float) -> Vector2:
	return Vector2.from_angle(TAU * _rng.randf()) * (_rng.randf() * radius)


func _place(p: Vector2, size: float, kind: Kind) -> void:
	var variants := _forms[kind]
	var form: Form = variants[_rng.randi_range(0, variants.size() - 1)]
	var angle := _rng.randf_range(-.58, .58) if kind == Kind.TOWER else _rng.randf() * TAU
	var atlas := WorldGen.atlas
	if atlas.regions.region_at(p.x, p.y) != &"frostfall":
		return
	var reach := form.radius * size
	# Keep the highest mass of ice behind a skirt of smaller debris.
	var shoulder := 6.0 if kind == Kind.TOWER else .45
	if atlas.coast.distance(p.x, p.y) < reach + 2 or atlas.roads.reserved(p, reach + shoulder):
		return
	var y := WorldGen.get_height(p.x, p.y)
	var offset := p - _corner
	var t := Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), Vector3(offset.x, y, offset.y))
	_sites.get_or_add(form, []).append(t)


func _batch(body: StaticBody3D, form: Form, sites: Array) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = form.mesh
	batch.instance_count = sites.size()
	for i in sites.size():
		var t: Transform3D = sites[i]
		batch.set_instance_transform(i, t)
		if form.shape and t.basis.y.length() >= .42:
			var owner := body.create_shape_owner(body)
			body.shape_owner_set_transform(owner, t)
			body.shape_owner_add_shape(owner, form.shape)
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.name = NAMES[form.kind] + str(_forms[form.kind].find(form))
	view.visibility_range_end = RANGE[form.kind]
	view.visibility_range_end_margin = 8
	if form.kind == Kind.GRAVEL:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(view)
