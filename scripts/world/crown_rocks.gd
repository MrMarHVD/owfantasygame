extends RefCounted
## Jointed beds along Crown Forest and the windward shore. Lower fragments
## follow the slope into the woods and collect in bars along Crescent Beach.

const Plan := preload("res://scripts/world/crown_plan.gd")
const Stone := preload("res://scripts/world/alpine/stone.gd")
const BLUFF := Vector2(-415, -491)
const CELL := 12.0
const MARGIN := 4.0
enum Rock { CRAG, LEDGE, BLOCK, SLAB, CHIP, SHINGLE }

static var _feet: Dictionary[Vector2i, PackedVector3Array] = {}

var _rng := RandomNumberGenerator.new()
var _stone := Stone.new()
var _meshes: Array[ArrayMesh] = []
var _shapes: Array[Shape3D] = []
var _radii := PackedFloat32Array()
var _batches := {}
var _bodies: Dictionary[Vector2i, StaticBody3D] = {}


static func build(parent: Node3D) -> void:
	_feet.clear()
	var rocks := new()
	rocks._scatter()
	var outcrops := Node3D.new()
	outcrops.name = "Outcrops"
	outcrops.set_meta(&"bedrock", rocks._stone._stone)
	rocks._finish(outcrops)
	preload("res://scripts/world/crown_strand.gd").new().dress(outcrops, occupied)
	parent.add_child(outcrops)


## Read-only after build. Index each solid footprint into all cells it can
## touch, including up to four metres of extra clearance for tree roots.
static func occupied(x: float, z: float, margin := 0.0) -> bool:
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _feet.has(cell):
		return false
	for foot in _feet[cell]:
		var dx := x - foot.x
		var dz := z - foot.z
		if dx * dx + dz * dz < (foot.y + margin) * (foot.y + margin):
			return true
	return false


func _scatter() -> void:
	_stone._prepare(null, 712379)
	_stone._rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 7198)
	_template(Stone.Kind.LEDGE, Vector3(1, 2.85, .76))
	_template(Stone.Kind.LEDGE, Vector3(1, 1.89, .85))
	_template(Stone.Kind.SLAB, Vector3(1, 1.55, .91))
	_template(Stone.Kind.SLAB, Vector3(1, 1.11, .75))
	_template(Stone.Kind.CHIP, Vector3(1, .94, .85))
	_template(Stone.Kind.CHIP, Vector3(1, .59, .69))
	for z in range(-13, 13):
		for x in range(-15, 15):
			_rng.seed = WorldGen.chunk_seed(Vector2i(x, z), 712379)
			var origin := Vector2(x, z) * 64
			for i in 7:
				var p := origin + Vector2(_rng.randf(), _rng.randf()) * 64
				var y := Plan.get_height(p.x, p.y)
				if y < 3 or Plan.offset(p.x, p.y) < 176 or Plan.path(p.x, p.y) > .05:
					continue
				var fall := _downhill(p)
				var steep := smoothstep(.22, .84, fall.length())
				var exposure := maxf(steep, smoothstep(65, 161, y))
				if i < 3 and _rng.randf() < exposure * .84:
					_spur(p, fall, exposure)
				elif _rng.randf() < .052 + .23 * Plan.canopy(p.x, p.y) + .25 * exposure:
					_boulders(p, _rng.randf_range(.47, 1.79))
			# The narrow rocky coast and wide south beach both follow
			# the surveyed waterline, including deep inlets and headlands.
			for i in 32:
				var p := origin + Vector2(_rng.randf(), _rng.randf()) * 64
				if Plan.beach(p.x, p.y) > .58:
					_shore(p)


func _downhill(p: Vector2) -> Vector2:
	return Vector2(Plan.get_height(p.x - 2, p.y) - Plan.get_height(p.x + 2, p.y),
			Plan.get_height(p.x, p.y - 2) - Plan.get_height(p.x, p.y + 2)) * .25


## The exposed ridge follows the contour. Retreat at both ends leaves
## broken shoulders and a fan of smaller fallen blocks on the low side.
func _spur(p: Vector2, fall: Vector2, exposure: float) -> void:
	var strike := fall.angle() + PI * .5 + _rng.randf_range(-.32, .32)
	var axis := Vector2.from_angle(strike)
	var r := _rng.randf_range(2.5, 6.4) * lerpf(.62, 1.0, exposure)
	for i in range(-2, 3):
		var q := p + axis * r * i * .85 + axis.orthogonal() * _rng.randfn(0, r * .24)
		var width := r * (1.0 - absf(i) * .2) * _rng.randf_range(.78, 1.19)
		var kind := Rock.CRAG if abs(i) < 2 and _rng.randf() < .62 else Rock.LEDGE
		_place(q, kind, width, -strike + _rng.randf_range(-.38, .38))
	_boulders(p + fall.normalized() * r * 1.28, r * .42)


func _boulders(p: Vector2, r: float) -> void:
	var yaw := _rng.randf() * TAU
	for i in _rng.randi_range(2, 5):
		var q := p + Vector2.from_angle(yaw + i * 2.4) * r * sqrt(i) * 1.28
		var width := r * _rng.randf_range(.78, 1.22) / (1.0 + i * .61)
		var kind := Rock.BLOCK if _rng.randf() < .47 else Rock.SLAB
		_place(q, kind, width, _rng.randf() * TAU)
	_gravel(p, Vector2.from_angle(yaw), r * 1.65, r)


func _shore(p: Vector2) -> void:
	var y := Plan.get_height(p.x, p.y)
	if y < -1.7 or y > 7:
		return
	var fall := _downhill(p)
	var headland := fall.length() > .28
	# Leave a walkable strip of wet sand between the surf and the dunes.
	if headland and _rng.randf() < .28:
		_boulders(p, _rng.randf_range(1.1, 3.6))
	elif (y > 2 or y < -.48) and _rng.randf() < .08:
		_boulders(p, _rng.randf_range(.42, 1.05))
	elif y > -.23 and (y < .84 or _rng.randf() < .45):
		_gravel(p, fall.orthogonal().normalized(), _rng.randf_range(.67, 2.86), .29)


func _gravel(p: Vector2, axis: Vector2, length: float, width: float) -> void:
	for i in _rng.randi_range(8, 21):
		var q := p + axis * _rng.randfn(0, length) + axis.orthogonal() * _rng.randfn(0, width)
		var r := .033 + .182 * pow(_rng.randf(), 3)
		var kind := Rock.SHINGLE if _rng.randf() < .63 else Rock.CHIP
		_place(q, kind, r, _rng.randf() * TAU)


func _clear(p: Vector2, r: float) -> bool:
	if Plan.offset(p.x, p.y) < 176 + r * 1.02 or Plan.path(p.x, p.y) > .05:
		return false
	if p.y > 607 - r and absf(p.x) < 17 + r:
		return false
	var towards := -BLUFF.normalized()
	var distance := (p - BLUFF).dot(towards)
	if p.y < 0 and distance > -12 - r and absf((p - BLUFF).cross(towards)) < 16 + distance * .48 + r:
		return false
	if r > .26:
		for i in 8:
			var edge := p + Vector2.from_angle(TAU * i / 8) * r
			if Plan.path(edge.x, edge.y) > .05:
				return false
	return true


func _place(p: Vector2, kind: Rock, scale: float, yaw: float) -> void:
	var radius := _radii[kind] * scale
	if not _clear(p, radius):
		return
	var y := Plan.get_height(p.x, p.y)
	if y < -scale * 1.12:
		return
	var frame := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(p.x, y, p.y))
	var gravel := kind >= Rock.CHIP
	var tile := Vector2i((p / (64 if gravel else 128)).floor())
	# The sea washes the boulders below the strand line. Inland ledges
	# instead develop the Highroad material's cap of moss and lichen.
	var washed := gravel or y < .62 + .64 * scale or Plan.beach(p.x, p.y) > .5
	var batch := Vector4i(tile.x, kind, tile.y, int(washed))
	_batches.get_or_add(batch, []).append(frame)
	if gravel:
		return
	if not _bodies.has(tile):
		var body := StaticBody3D.new()
		body.name = "Stone_%d_%d" % [tile.x, tile.y]
		body.collision_layer = 2
		body.collision_mask = 0
		_bodies[tile] = body
	var collider := CollisionShape3D.new()
	collider.shape = _shapes[kind]
	collider.transform = frame
	_bodies[tile].add_child(collider)
	var span := Vector2.ONE * (radius + MARGIN)
	var start := Vector2i(((p - span) / CELL).floor())
	var end := Vector2i(((p + span) / CELL).floor())
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			_feet.get_or_add(Vector2i(x, z), PackedVector3Array()).append(Vector3(p.x, radius, p.y))


## Bake the shear and erosion before calculating normals. The resulting
## collision shell shares the same vertices and uniform scale as the draw.
func _template(kind: Stone.Kind, size: Vector3) -> void:
	var shell := Stone.Shell.new(0)
	var axes := Basis.from_scale(size)
	axes.y.x = size.y * .071
	var frame := Transform3D(axes, Vector3.DOWN * size.y * .41)
	var erosion := _stone._noise if kind == Stone.Kind.LEDGE else null
	var points := shell.append(_stone._block(kind), frame, 0, erosion)
	var radius := 0.0
	for p in points:
		radius = maxf(radius, Vector2(p.x, p.z).length())
	_radii.append(radius)
	_meshes.append(shell.finish(_stone._stone))
	if kind != Stone.Kind.CHIP:
		var shape := ConcavePolygonShape3D.new()
		var faces := PackedVector3Array()
		for i in shell._indices:
			faces.append(points[i])
		shape.set_faces(faces)
		_shapes.append(shape)


func _finish(parent: Node3D) -> void:
	var wet := ShaderMaterial.new()
	wet.shader = preload("res://scripts/world/alpine/river_stone.gdshader")
	wet.set_shader_parameter("granite", _stone._stone.get_shader_parameter("stone"))
	wet.set_shader_parameter("relief", _stone._stone.get_shader_parameter("relief"))
	for tile in _bodies:
		var body := _bodies[tile]
		body.set_meta(&"rock_tile", Rect2(Vector2(tile) * 128, Vector2.ONE * 128).grow(15))
		parent.add_child(body)
	for key: Vector4i in _batches:
		var items: Array = _batches[key]
		var washed := key.w == 1
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = washed
		batch.mesh = _meshes[key.y]
		batch.instance_count = items.size()
		for i in items.size():
			var frame: Transform3D = items[i]
			batch.set_instance_transform(i, frame)
			if washed:
				# The high-water stain tracks absolute sea level.
				batch.set_instance_custom_data(i, Color(-frame.origin.y, 0, _rng.randf(), _rng.randf()))
		var view := MultiMeshInstance3D.new()
		view.name = "%s_%d_%d_%d" % [Rock.keys()[key.y], key.x, key.z, key.w]
		view.multimesh = batch
		view.set_meta(&"blast_frames", items)
		if washed:
			view.material_override = wet
		if key.y >= Rock.CHIP:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.visibility_range_end = 88
		else:
			view.visibility_range_end = 820 if key.y <= Rock.LEDGE else 286
		var pitch := 64 if key.y >= Rock.CHIP else 128
		view.set_meta(&"rock_tile", Rect2(Vector2(key.x, key.z) * pitch, Vector2.ONE * pitch).grow(15))
		parent.add_child(view)
