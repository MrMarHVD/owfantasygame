extends RefCounted
## Perennial colonies on the valley floor. The river margins, shaded woods
## and sunny meadows draw from different plant communities.

const Spires := preload("res://scripts/world/alpine/flowers_spires.gd")
const Woodland := preload("res://scripts/world/alpine/flowers_woodland.gd")
const WIND := preload("res://assets/shaders/foliage_flower.gdshader")
const OPEN := ["lupine", "daisy", "buttercup", "rose", "silver", "campion"]
const WOOD := ["fern", "fern", "bramble", "plantain", "campion"]
const BANK := ["buttercup", "lupine", "daisy", "fern", "plantain"]
const TILE := 16.0
const REACH := 36.0

var _rng := RandomNumberGenerator.new()
var _land: RefCounted
var pickup: FlowerPickup
var meshes := {}
var _tiles := {}
var _roots := {}


func build(parent: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = land.seed + 373
	var material := ShaderMaterial.new()
	material.shader = WIND
	material.set_shader_parameter("fade_start", REACH * .72)
	material.set_shader_parameter("fade_end", REACH)
	material.set_shader_parameter("wind_strength", .38)
	meshes = Spires.new().build(material)
	for kind: String in ["daisy", "buttercup", "campion"]:
		meshes[kind] = FloraGenerator.build_clump(FloraGenerator.SPECIES[kind], _rng.randi(), material, true)
	var woodland := Woodland.new()
	meshes.merge(woodland.meshes())

	pickup = FlowerPickup.new()
	parent.add_child(pickup)
	_lookout()
	_banks()
	_catchment()
	attach(parent, meshes, pickup)
	woodland.build(parent, land, meshes)


func scatter(land: RefCounted, key: Vector2i) -> void:
	_land = land
	_rng.seed = WorldGen.chunk_seed(key, land.seed + 373)
	var area: Rect2 = Rect2(land.bounds(key))
	for i in 340:
		var p := area.position + area.size * Vector2(_rng.randf(), _rng.randf())
		var h: float = land.height(p.x, p.y) - land.datum(p.y)
		if h > 139 or land.bank(p.x, p.y) < 1.8:
			continue
		var flora := WOOD if land.tree_cover(p.x, p.y) > _rng.randf() else OPEN
		_drift(p, flora[_rng.randi() % flora.size()], _rng.randf_range(1.5, 3.6), _rng.randi_range(5, 12), 1.08)
	var lane: int = land.basin(area.get_center().x)
	if key.x * land.SIZE.x == lane * land.DIVIDE:
		for side: int in [-1, 1]:
			for i in 72:
				var z := _rng.randf_range(area.position.y, area.end.y)
				var x: float = land.river_x(z, lane) + side * (land.width(z, lane) + _rng.randf_range(.8, 4.1))
				_drift(Vector2(x, z), BANK[_rng.randi() % BANK.size()], 1.8, 7, 1.01)


func attach(parent: Node3D, library: Dictionary, collector: FlowerPickup) -> void:
	pickup = collector
	for tile: Vector2i in _tiles:
		for kind: String in _tiles[tile]:
			_batch(parent, kind, library[kind], _tiles[tile][kind], tile)
	_tiles.clear()
	_roots.clear()
	_land = null


## Tall blue spires along the exposed lip, lower drifts of gold and white
## across the middle and a second, smaller colony just downslope.
func _lookout() -> void:
	_drift(Vector2(-36.42, 63.61), "lupine", 1.08, 22, 1.42)
	_drift(Vector2(-36.6, 62.42), "rose", .92, 9, 1.08)
	_drift(Vector2(-35.7, 64.1), "campion", .73, 8, 1.12)
	_drift(Vector2(-35.39, 62.91), "fern", .57, 5, 1.32)
	_drift(Vector2(-34.93, 62.45), "silver", .91, 7, 1.24)
	_drift(Vector2(-37.1, 63.04), "daisy", 1.45, 15, 1.15)
	_drift(Vector2(-33.87, 62.24), "buttercup", 1.46, 18, 1.23)
	_drift(Vector2(-32.88, 61.27), "daisy", 1.42, 15, 1.15)
	_drift(Vector2(-32.24, 63.08), "silver", .86, 6, 1.07)
	_drift(Vector2(-31.55, 62.55), "lupine", 1.44, 11, 1.02)
	_drift(Vector2(-34.0, 59.05), "lupine", .84, 10, 1.07)
	_drift(Vector2(-33.12, 59.55), "daisy", .63, 9, 1.06)
	_drift(Vector2(-33.68, 59.67), "silver", .46, 3, .97)
	_drift(Vector2(-32.14, 59.21), "rose", .68, 6, .81)
	_drift(Vector2(-32.42, 59.77), "fern", .51, 3, .99)
	_drift(Vector2(-32.89, 58.76), "buttercup", .83, 11, 1.23)
	for i in 43:
		var p := Vector2(_rng.randf_range(-45, -23), _rng.randf_range(51, 66))
		if p.distance_to(Vector2(-33, 61)) > 1.75:
			_drift(p, OPEN[_rng.randi() % OPEN.size()], 1.73, 8, 1.16)


func _banks() -> void:
	var bank: float = _land.river_x(0) - _land.width(0)
	_drift(Vector2(bank - 3.26, -2.4), "lupine", 1.4, 13, 1.19)
	_drift(Vector2(bank - 2.87, -1.9), "fern", .77, 4, .94)
	_drift(Vector2(bank - 2.25, -2.75), "daisy", .84, 12, 1.19)
	_drift(Vector2(bank - 1.68, -2.6), "buttercup", .85, 10, 1.12)
	for side: int in [-1, 1]:
		for i in 97:
			var z := _rng.randf_range(-123, 101)
			var x: float = _land.river_x(z) + side * (_land.width(z) + _rng.randf_range(.8, 4.1))
			_drift(Vector2(x, z), BANK[_rng.randi() % BANK.size()], 1.8, 7, 1.01)


func _catchment() -> void:
	for i in 840:
		var p := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 124.0
		if p.distance_to(Vector2(-34, 61)) < 6.0:
			continue
		if absf(p.x - _land.river_x(p.y)) < _land.width(p.y) + 1.8:
			continue
		var flora := WOOD if _land.tree_cover(p.x, p.y) > _rng.randf() else OPEN
		var species: String = flora[_rng.randi() % flora.size()]
		_drift(p, species, _rng.randf_range(1.5, 3.6), _rng.randi_range(5, 12), 1.08)


func _drift(center: Vector2, kind: String, radius: float, count: int, vigor: float) -> void:
	var wind := Vector2.from_angle(_rng.randf_range(-.92, .92))
	for i in count:
		var offset := wind * _rng.randfn(0, .61) + wind.orthogonal() * _rng.randfn(0, .32)
		var p := center + radius * offset
		if _land.bank(p.x, p.y) < .29:
			continue
		if _land.slope(p.x, p.y) > .7:
			continue
		var size := vigor * _rng.randf_range(.84, 1.24) * (1.0 - .21 * minf(offset.length(), 1.4))
		var spread := size * (.21 if kind in ["fern", "silver", "bramble"] else .106)
		if not _reserve(p, spread):
			continue
		var root := Vector3(p.x, _land.height(p.x, p.y) - .022, p.y)
		var frame := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
		# Preserve the colony seed stream when rock or tree placement changes.
		if _land.blocked(p.x, p.y):
			continue
		var tile := Vector2i((p / TILE).floor())
		var plot: Dictionary = _tiles.get_or_add(tile, {})
		plot.get_or_add(kind, []).append(Transform3D(frame, root))


## Leave room for adjacent crowns while allowing the outer leaves to overlap.
func _reserve(p: Vector2, radius: float) -> bool:
	var cell := Vector2i(p.floor())
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			for other: Vector3 in _roots.get(Vector2i(x, z), []):
				if p.distance_squared_to(Vector2(other.x, other.y)) < (radius + other.z) ** 2:
					return false
	_roots.get_or_add(cell, []).append(Vector3(p.x, p.y, radius))
	return true


func _batch(parent: Node3D, kind: String, mesh: Mesh, transforms: Array, tile: Vector2i) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_colors = true
	batch.instance_count = transforms.size()
	var center := Vector3(tile.x + 0.5, 0, tile.y + 0.5) * TILE
	var buffer := PackedFloat32Array()
	for transform: Transform3D in transforms:
		var b := transform.basis
		var p := transform.origin - center
		var tint := Color(.78, .91, 1).lerp(Color(1, .92, .78), _rng.randf())
		buffer.append_array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, p.y,
				b.x.z, b.y.z, b.z.z, p.z, tint.r, tint.g, tint.b, tint.a])
	batch.buffer = buffer
	var plants := MultiMeshInstance3D.new()
	plants.name = kind.capitalize()
	plants.position = center
	plants.multimesh = batch
	plants.extra_cull_margin = .26
	var fade: float = mesh.surface_get_material(0).get_shader_parameter("fade_end")
	plants.visibility_range_end = fade + TILE
	parent.add_child(plants)
	if kind in ["lupine", "daisy", "buttercup", "rose", "campion"]:
		pickup.register_batch(plants, buffer)
