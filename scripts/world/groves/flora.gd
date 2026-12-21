extends RefCounted
## Two understories sharing the same folded leaves, wind and near/far herb
## geometry as Highroad. The trail interrupts the colonies, not their noise.

const Woodland := preload("res://scripts/world/alpine/flowers_woodland.gd")
const Herbs := preload("res://scripts/highroad/highroad_flora_batches.gd")
const Whorls := preload("res://scripts/world/groves/flora_whorls.gd")
const Land := preload("res://scripts/world/groves/land.gd")
const WET := ["maidenhair", "ginger", "pennywort", "horsetail"]
const DRY := ["anemone", "quaking_grass", "harebell"]
const TILE := 24.0

var _land: RefCounted
var _rng := RandomNumberGenerator.new()
var _beds := FastNoiseLite.new()
var _colonies := {}
var _groups := {}
var _bloom: String


func build(root: Node3D, land: RefCounted) -> void:
	_land = land
	_rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 13642 if land.magic else 6136)
	_beds.seed = _rng.seed + 17
	_beds.frequency = .10
	_beds.fractal_octaves = 3
	_bloom = "starflower" if land.magic else "trillium"
	var meshes := Woodland.new().meshes()
	meshes[_bloom] = Whorls.new().build(land.magic)
	var nursery := HighroadForestFloor.new()
	meshes.sedge = nursery._sedge()
	nursery.free()
	_woodland()
	_verges()
	_thickets()
	if land.magic:
		_shallows()
	for kind: String in _groups:
		var shrub := kind in Woodland.WOODY
		var fade := Woodland.SHRUB_FADE if shrub else Vector2.ZERO
		for group: Array in _groups[kind].values():
			var instance := HighroadForestFloor.plant_batch(meshes[kind], group, fade, kind == "sedge")
			instance.name = kind.capitalize()
			instance.set_meta(&"species", kind)
			if shrub:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if kind == "sedge":
				for i in group.size():
					var dryness := _rng.randf_range(.06, .32 if land.magic else .54)
					instance.multimesh.set_instance_custom_data(i, Color(dryness, _rng.randf(), _rng.randf(), 0))
			root.add_child(instance)
	Herbs.emit(root, _colonies)
	_groups.clear()
	_colonies.clear()
	_land = null


## The damp hollow favours broad leaves and woodland ferns. Drier slopes
## beneath the redwoods carry tall bracken, sorrel and patches of gold fungi.
func _woodland() -> void:
	for row in range(-90, 90):
		for column in range(-90, 90):
			var p := Vector2(column + _rng.randf(), row + _rng.randf())
			var distance := p.length()
			if distance > 90.0:
				continue
			var reach := 1.0 - .83 * smoothstep(48.0, 83.0, distance)
			var bed := _beds.get_noise_2d(p.x, p.y)
			if _rng.randf() > reach * (.65 + .56 * bed):
				continue
			var wet := _beds.get_noise_2d(52.0 + p.x * .45, p.y * .54)
			wet += .42 * (1.0 - smoothstep(1.0, 14.0, absf(p.y + 24.0)))
			if _land.magic:
				wet += .22
			var scale := _rng.randf_range(.72, 1.32) * (1.0 + .25 * bed)
			var roll := _rng.randf()
			if roll < .035 and bed > -.10:
				_plant(p, "hazel_a" if wet > .38 else "shrub_a", scale)
				_plant(p + Vector2(.94, .63), "shrub_b", scale * .67)
			elif roll < .49:
				_plant(p, "fern" if wet > .05 else "bracken", scale * 1.09)
			elif roll < .64:
				_plant(p, "bramble" if bed > -.04 else "plantain", scale)
			elif roll < .81:
				_patch(p, "wood_sorrel", 3, .51, scale)
			elif roll < .97:
				_patch(p, "sedge", 4, .53, scale)
			elif not _land.magic and bed > .08:
				_patch(p, "chanterelle", 3, .46, scale)


## A low fringe leaves individual fronds and flowers legible against the
## dark soil. In the gaps, taller ferns and shrubs take over further uphill.
func _verges() -> void:
	for side: int in [-1, 1]:
		for station in range(-250, 251):
			var z := station * .25 + _rng.randf_range(-.1, .1)
			var x: float = _land.path_x(z)
			var wet := _beds.get_noise_2d(x + side * 7.4, z) + (.14 if _land.magic else -.07)
			var edge := Vector2(x + side * _rng.randf_range(1.39, 2.0), z)
			var bank := Vector2(x + side * _rng.randf_range(2.23, 4.04), z)
			var scale := _rng.randf_range(.64, 1.17)
			_patch(edge, "sedge" if wet < .04 else "wood_sorrel", 3, .29, scale)
			if _rng.randf() < .46:
				_plant(bank, "bracken" if wet < -.09 else "fern", scale * 1.22)
			if station % 7 == 0:
				var pool := WET if wet > .0 else DRY
				_patch(edge, pool[_rng.randi() % pool.size()], 5, .64, scale)
			if station % 19 == 0 and wet > -.2:
				_patch(edge, _bloom, 6, .67, scale)

	# Seed small groups beneath the first arch and beyond two bends.
	for z: float in [18.45, 13.6, 1.35, -11.8, -31.3]:
		var side := 1.0 if z < 0 else -1.0
		var edge := Vector2(_land.path_x(z) + side * 1.76, z)
		_patch(edge, _bloom, 5, .52, 1.11)
		_patch(edge + Vector2(side * .83, -.34), "fern", 4, .60, 1.24)
		_patch(edge + Vector2(side * .27, .56), "maidenhair", 4, .49, .98)


## Fringes of horsetail and pennywort pick out the waterline. Leave open
## mud between colonies so the reflected sky is visible through the reeds.
func _shallows() -> void:
	var pool: Vector4 = Land.MAGIC_POOLS.back()
	for i in 23:
		var angle := _rng.randf_range(-1.49, 1.49)
		var z := pool.y + sin(angle) * pool.w * .91
		var x: float = _land.path_x(z) + pool.x + cos(angle) * pool.z * .91
		var p := Vector2(x, z)
		_patch(p, "horsetail" if i % 3 else "pennywort", 4, .28, .93)
		if i % 4 == 0:
			_patch(p + Vector2.RIGHT * .36, "marigold", 3, .44, .81)


## Tangled fern beds on the banks, with tall fronds above younger growth.
func _thickets() -> void:
	for i in 380:
		var z := _rng.randf_range(-55, 56)
		var side := -1 if i % 2 == 0 else 1
		var x: float = _land.path_x(z) + side * _rng.randf_range(2.6, 12.0)
		var p := Vector2(x, z)
		if _beds.get_noise_2d(x, z) < -.16:
			continue
		_patch(p, "bracken" if i % 3 else "fern", 5, 1.39, _rng.randf_range(1.0, 1.67))
		_patch(p, "sedge", 8, 1.6, .93)
		_patch(p, "wood_sorrel", 5, .86, 1.2)


func _patch(center: Vector2, kind: String, count: int, spread: float, scale: float) -> void:
	var phase := _rng.randf() * TAU
	for i in count:
		var ray := Vector2.from_angle(phase + TreeGenerator.GOLDEN_ANGLE * i)
		var radius := sqrt((i + _rng.randf()) / count)
		_plant(center + ray * spread * radius, kind, scale * _rng.randf_range(.79, 1.23))


func _plant(p: Vector2, kind: String, scale: float) -> void:
	var dx: float = p.x - _land.path_x(p.y)
	var shrub := kind in Woodland.WOODY
	var margin := 1.32 + scale * float(HighroadForestFloor.SPREAD.get(kind, .24)) * .61
	if absf(dx) < margin or (shrub and absf(dx) < 4.2):
		return
	# Preserve a sight line to the gills on the two fallen nurse logs.
	if _land.magic and absf(dx) < 3.4:
		if (dx > 0 and absf(p.y - 18.0) < 2.3) or (dx < 0 and absf(p.y + 12.0) < 2.3):
			if kind not in ["sedge", "wood_sorrel", "pennywort"]:
				return
			scale *= .63
	if _land.blocked(p.x, p.y):
		return
	var ground: Vector2 = _land.surface(p.x, p.y, dx)
	if ground.y > 0.0 and kind not in ["horsetail", "pennywort"]:
		return
	var slope_x: float = _land.height(p.x - .25, p.y) - _land.height(p.x + .25, p.y)
	var slope_z: float = _land.height(p.x, p.y - .25) - _land.height(p.x, p.y + .25)
	var normal := Vector3(slope_x, .5, slope_z).normalized()
	if normal.y < .74:
		return
	normal = normal.lerp(Vector3.UP, .73 if shrub else .22).normalized()
	var frame := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, _rng.randf() * TAU)
	var foot := Vector3(p.x, ground.x - .014 * scale, p.y)
	var tr := Transform3D(frame.scaled(Vector3.ONE * scale), foot)
	if kind == "chanterelle":
		_land.fungi.append(p)
	elif kind == _bloom:
		_land.flowers.append(p)
	if kind in Herbs.SPECIES:
		_colonies.get_or_add(StringName(kind), []).append(tr)
	else:
		var tiles: Dictionary = _groups.get_or_add(kind, {})
		# Keep thousands of small stems out of the largest LOD when
		# the camera passes just one clump in the corner of a tile.
		var cell := TILE * .5 if kind == _bloom or kind == "wood_sorrel" else TILE
		tiles.get_or_add(Vector2i((p / cell).floor()), []).append(tr)
