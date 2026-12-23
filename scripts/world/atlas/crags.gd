extends RefCounted
## Local ridges share the Alpine study's welded stone, fracture maps and
## flower heads. Only the placements, geological dip and scale vary per tile.

const Stone := preload("res://scripts/world/alpine/stone.gd")
const Spires := preload("res://scripts/world/alpine/flowers_spires.gd")
const REGIONS := [&"alpine", &"highlands", &"volcano", &"strand"]
const FLOWERS := [&"lupine", &"rose", &"silver"]
const CENTER := Vector3(32, 0, 32)
var _meshes := {}
var _shapes := {}
var _rock := Stone.new()
var _materials := {}
var _rng := RandomNumberGenerator.new()
var _origin: Vector2
var _marks: Dictionary
var _groups: Dictionary
var _body: StaticBody3D


func populate(root: Node3D, coord: Vector2i) -> void:
	_rng.seed = WorldGen.chunk_seed(coord, 842637)
	_origin = Vector2(coord) * WorldGen.CHUNK_SIZE
	_marks = {}
	_groups = {}
	_body = StaticBody3D.new()
	_body.name = "Outcrops"
	_body.collision_layer = 2
	_body.collision_mask = 0
	var yaw := _rng.randf() * TAU
	var middle := _origin + Vector2(32, 32)
	if _region(middle) == &"alpine" and _rng.randf() < .11:
		_arch(middle, yaw)
	for i in 10:
		var p := _origin + Vector2(_rng.randf_range(7, 57), _rng.randf_range(7, 57))
		var zone := _region(p)
		if zone not in REGIONS:
			continue
		var angle := yaw + _rng.randf_range(-.25, .25)
		if zone in [&"strand", &"volcano"]:
			_flow(p, zone, angle)
		elif i < 4 or (zone == &"highlands" and i < 7):
			_ridge(p, zone, angle)
		_talus(p, zone)
	for i in 25:
		var p := _origin + Vector2(_rng.randf(), _rng.randf()) * 64
		if _region(p) == &"alpine":
			_colony(p)
	if _body.get_child_count() > 0:
		root.add_child(_body)
	else:
		_body.free()
	_body = null
	for key: StringName in _groups:
		_batch(root, key, _groups[key])
	if not _marks.is_empty():
		root.set_meta(&"atlas_marks", _marks)


func _region(p: Vector2) -> StringName:
	return WorldGen.atlas.regions.region_at(p.x, p.y)


func _clear(p: Vector2, radius: float) -> bool:
	return WorldGen.atlas.coast.distance(p.x, p.y) > radius + 3.0 and not WorldGen.atlas.roads.reserved(p, radius + .72)


func _foot(p: Vector2) -> Vector3:
	return Vector3(p.x - _origin.x, WorldGen.get_height(p.x, p.y), p.y - _origin.y)


func _mark(kind: StringName, position: Vector3) -> void:
	_marks.get_or_add(kind, PackedVector3Array()).append(position)


## Exposed beds tilt together. A high crest weathers into a series of
## stepped fins with short, detached siblings at each end of the ridge.
func _ridge(p: Vector2, zone: StringName, yaw: float) -> void:
	var high := zone == &"highlands"
	var tower := _rng.randf() < (.39 if high else .12)
	var width := _rng.randf_range(1.45, 4.2) * (1.2 if high else .91)
	var axis := Vector2.from_angle(-yaw)
	for i in range(-2, 3):
		var point := p + axis * i * width * .73
		var radius := width * _rng.randf_range(.67, 1.13) * (1.0 - absf(i) * .12)
		if _region(point) != zone or not _clear(point, radius * 1.65):
			continue
		var kind := Stone.Kind.NEEDLE if tower else (Stone.Kind.FIN if high else Stone.Kind.LEDGE)
		var foot := _foot(point)
		_place(foot, yaw + _rng.randf_range(-.19, .19), radius, kind, &"granite")
		if i == 0:
			_mark(&"spires" if tower else &"boulder", foot)


## Close-packed columnar lava. The inland flanks preserve whole columns,
## while wave action leaves broken and salt-bleached steps on the Strand.
func _flow(p: Vector2, zone: StringName, yaw: float) -> void:
	var hot := zone == &"volcano"
	var radius := _rng.randf_range(.54, 1.38) * (1.5 if hot else 1.0)
	var count := _rng.randi_range(5, 13)
	for i in count:
		var step := Vector2.from_angle(yaw + i * 2.39996323) * sqrt(float(i)) * radius * .96
		var point := p + step
		if _region(point) != zone or not _clear(point, radius * 1.7):
			continue
		# The ash path widens on the caldera floor. Loose talus still
		# reaches the verge, but tall columns stand outside the wing flare.
		if hot and point.distance_squared_to(WorldGen.atlas.summit) < 64.0 * 64.0 \
				and WorldGen.atlas.roads.distance_to(point) < 11.0 + radius:
			continue
		var foot := _foot(point)
		var scale := radius * (1.0 - float(i) / count * .54) * _rng.randf_range(.86, 1.12)
		var kind := Stone.Kind.NEEDLE if hot and i < 3 else Stone.Kind.FIN
		if not hot and i > 3:
			kind = Stone.Kind.SLAB
		_place(foot, yaw, scale, kind, &"lava" if hot else &"ash")
		if i == 0:
			_mark(&"spires" if hot else &"boulder", foot)


func _talus(p: Vector2, zone: StringName) -> void:
	var material := &"ash" if zone in [&"strand", &"volcano"] else &"granite"
	for i in 16:
		var point := p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(2, 8)
		if _region(point) != zone or not _clear(point, .43):
			continue
		var radius := _rng.randf_range(.05, .27)
		_place(_foot(point), _rng.randf() * TAU, radius, Stone.Kind.CHIP, material)


func _place(foot: Vector3, yaw: float, radius: float, kind: int, material: StringName) -> void:
	var variant := _rng.randi_range(0, 1)
	var key := StringName("%s_%d_%d" % [material, kind, variant])
	if not _meshes.has(key):
		_template(key, kind, material, variant)
	var depth := .38 if kind == Stone.Kind.CHIP else .71
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * radius)
	var frame := Transform3D(basis, foot - Vector3.UP * depth * radius)
	_instance(key, frame)


func _instance(key: StringName, frame: Transform3D) -> void:
	_groups.get_or_add(key, []).append(frame)
	if _shapes.has(key):
		var collider := CollisionShape3D.new()
		collider.shape = _shapes[key]
		collider.transform = frame
		_body.add_child(collider)


func _material(key: StringName) -> ShaderMaterial:
	if _materials.is_empty():
		_rock._prepare(null, 8645)
		_materials[&"granite"] = _rock._stone
	if not _materials.has(key):
		var basalt := ShaderMaterial.new()
		basalt.shader = preload("res://assets/shaders/crags_basalt.gdshader")
		for channel in ["stone", "fracture", "macro_noise", "relief"]:
			basalt.set_shader_parameter(channel, _rock._stone.get_shader_parameter(channel))
		basalt.set_shader_parameter("heat", 1.0 if key == &"lava" else 0.0)
		_materials[key] = basalt
	return _materials[key]


## Bake the aspect ratio before calculating normals. All streamed instances
## subsequently use uniform scales, including the shared collision surfaces.
func _template(key: StringName, kind: int, material: StringName, variant: int) -> void:
	var shader := _material(material)
	_rock._rng.seed = hash(key)
	var block := _rock._block(kind)
	var height: float = [6.2, 1.64, 1.23, 3.22, 1.86][kind]
	height *= 1.23 if variant else .89
	var basis := Basis.from_scale(Vector3(1, height, .83))
	basis.y.x = height * (.066 if variant else -.035)
	var shell := Stone.Shell.new(0)
	shell.append(block, Transform3D(basis, Vector3.ZERO), .71, null if kind == Stone.Kind.CHIP else _rock._noise)
	_cache(key, shell, shader, kind != Stone.Kind.CHIP)


func _cache(key: StringName, shell: Stone.Shell, shader: ShaderMaterial, solid: bool) -> void:
	_meshes[key] = shell.finish(shader)
	if solid:
		var shape := ConcavePolygonShape3D.new()
		var faces := PackedVector3Array()
		for i in shell._indices:
			faces.append(shell._vertices[i])
		shape.set_faces(faces)
		_shapes[key] = shape


## Small stone windows on the divide. Both piers reach below the lower
## footing and face into solid land before allowing an opening.
func _arch(p: Vector2, yaw: float) -> void:
	var scale := _rng.randf_range(.78, 1.21)
	var axis := Vector2.from_angle(-yaw) * scale * 8
	if not _clear(p, 12 * scale) or _region(p - axis) != &"alpine" or _region(p + axis) != &"alpine":
		return
	var left := _foot(p - axis)
	var right := _foot(p + axis)
	var base := _foot(p)
	if absf(left.y - right.y) > 3 or absf(base.y - left.y) > 3:
		return
	if not _meshes.has(&"window"):
		var shader := _material(&"granite")
		var shell := Stone.Shell.new(22)
		for i in 49:
			var x := 10.0 - 20.0 * i / 48.0
			var roof := 13 + .16 * x + .8 * sin(x * 1.32)
			var lip := 8.9 - .097 * x * x - 6.7 * smoothstep(5, 8, absf(x))
			for j in 22:
				var ray := Vector2.from_angle(TAU * j / 22.0)
				var y := lerpf(lip, roof, .5 + ray.x * .5)
				var flank := ray.y * (2.6 + .2 * x * x * .11)
				var wear := _rock._noise.get_noise_3d(x, y * 2, flank)
				var pt := Vector3(x - .15 * flank, y + ray.x * wear, flank + ray.y * wear * .65)
				shell.add(pt, Color(.83 + ray.x * .15, .5 + wear * .5, clampf(y, 0, 1)))
		_cache(&"window", shell, shader, true)
	_instance(&"window", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), base))
	_mark(&"arch", base)


func _colony(p: Vector2) -> void:
	if not _clear(p, .25) or WorldGen.get_water_depth(p.x, p.y) > .0:
		return
	if not _meshes.has(&"lupine"):
		var wind := ShaderMaterial.new()
		wind.shader = preload("res://assets/shaders/foliage_flower.gdshader")
		wind.set_shader_parameter("fade_start", 24.0)
		wind.set_shader_parameter("fade_end", 39.0)
		wind.set_shader_parameter("wind_strength", .38)
		_meshes.merge(Spires.new().build(wind))
	var species: StringName = FLOWERS[_rng.randi() % FLOWERS.size()]
	for i in 8:
		var point := p + Vector2(_rng.randfn(0, .83), _rng.randfn(0, .39))
		if _region(point) != &"alpine" or not _clear(point, .2):
			continue
		var frame := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(.7, 1.29))
		var foot := _foot(point)
		_instance(species, Transform3D(frame, foot - Vector3.UP * .029))
		if i == 0 and species != &"silver":
			_mark(&"flower", foot)


func _batch(root: Node3D, key: StringName, items: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _meshes[key]
	mm.instance_count = items.size()
	var origin := CENTER
	origin.y = items[0].origin.y
	for i in items.size():
		var frame: Transform3D = items[i]
		frame.origin -= origin
		mm.set_instance_transform(i, frame)
	var node := MultiMeshInstance3D.new()
	node.name = key
	node.multimesh = mm
	node.position = origin
	node.visibility_range_end = 175
	if key in FLOWERS or key.contains("_2_"):
		node.visibility_range_end = 88
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
