extends RefCounted
## Understorey along the alpine river. Tall clumps trace seepage lines below
## the bluffs. Low herbs and fungi follow the individual tree roots.

const Herbs := preload("res://scripts/highroad/highroad_herbs.gd")
const Wildflowers := preload("res://scripts/highroad/highroad_flora_batches.gd")
const WOODY := ["hazel_a", "shrub_a", "shrub_b"]
const SHRUB_FADE := Vector2(94, 122)

var _land: RefCounted
var _rng := RandomNumberGenerator.new()
var _beds := FastNoiseLite.new()
var _plots := {}
var _herbs := {}


## Grow just the woodland LOD of the Highroad shrubs, skipping all tree variants.
func meshes() -> Dictionary:
	var library := VegetationLibrary.new()
	var plants := library.forest_plants
	plants.merge(Herbs.new().build(), true)
	for variant: Dictionary in TreeSpecies.BUSH_VARIANTS:
		var species: Dictionary = variant.species
		var shrub := TreeGenerator.new().generate(species, variant.seed, TreeGenerator.Lod.FAR, true)
		plants[variant.name] = TreeGenerator.build_mesh(shrub.woods,
				library.bark_materials[species.bark], library.leaf_materials[species.leaf])
	var floor_plants := HighroadForestFloor.new()
	plants.chanterelle = floor_plants._chanterelles(library.flower_material)
	floor_plants.free()
	return plants


func build(parent: Node3D, land: RefCounted, plants: Dictionary) -> void:
	_land = land
	_rng.seed = land.seed + 402
	_beds.seed = land.seed + 403
	_beds.frequency = .091
	_beds.fractal_octaves = 2
	_bluffs()
	_woodland(Rect2i(-78, -144, 157, 243))
	_roots()
	_rock_gardens()
	attach(parent, plants)


func scatter(land: RefCounted, key: Vector2i) -> void:
	_land = land
	_rng.seed = WorldGen.chunk_seed(key, land.seed + 402)
	_beds.seed = land.seed + 403
	_beds.frequency = .091
	_beds.fractal_octaves = 2
	_woodland(land.bounds(key))
	_roots(true)
	_rock_gardens(true)


func attach(parent: Node3D, plants: Dictionary) -> void:
	for kind: String in _plots:
		var fade := SHRUB_FADE if kind in WOODY else Vector2.ZERO
		for group: Array in _plots[kind].values():
			var instance := HighroadForestFloor.plant_batch(plants[kind], group, fade)
			instance.name = kind.capitalize()
			if kind in WOODY:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(instance)
	Wildflowers.emit(parent, _herbs)


## A few larger thickets wrap the eroded ends of the arch and the east bank.
func _bluffs() -> void:
	_herb_bed(Vector2(-34.18, 59.56), "harebell", .94)
	_herb_bed(Vector2(-32.03, 59.43), "wild_carrot", .73)
	for center: Vector2 in [Vector2(28, -89), Vector2(37, -100), Vector2(50, -94),
			Vector2(65, -109), Vector2(73, -97), Vector2(47, -85), Vector2(30, -72)]:
		_thicket(center, 8, 1.23)
	for z: float in [-11, -20, -27, -42, -52, -67, -103]:
		var x: float = _land.river_x(z) + _land.width(z)
		_thicket(Vector2(x + _rng.randf_range(3.4, 6.6), z), 5, .99)


func _thicket(center: Vector2, count: int, vigor: float) -> void:
	var direction := Vector2.from_angle(_rng.randf() * TAU)
	for i in count:
		var p := center + direction * _rng.randfn(0, 2.35) + direction.orthogonal() * _rng.randfn(0, 1.02)
		var kind := "hazel_a" if i == 0 else ("shrub_a" if i % 2 else "shrub_b")
		_plant(p, kind, vigor * _rng.randf_range(.76, 1.13))
		_plant(p + direction * .89, "bracken", vigor * 1.27)


func _woodland(area: Rect2i) -> void:
	for row in range(area.position.y, area.end.y):
		for col in range(area.position.x, area.end.x):
			var p := Vector2(col + _rng.randf(), row + _rng.randf())
			var bank: float = _land.bank(p.x, p.y)
			if bank < .38 or p.distance_squared_to(Vector2(-34, 61)) < 49:
				continue
			var wet := 1.0 - smoothstep(1.6, 9.4, bank)
			var bed := _beds.get_noise_2d(p.x, p.y)
			var shade: float = _land.tree_cover(p.x, p.y)
			var density := .23 + .26 * shade + .59 * wet + bed * .57
			if _rng.randf() > density:
				continue
			var size := _rng.randf_range(.68, 1.21) * (1.0 + .26 * bed + .28 * wet)
			var roll := _rng.randf()
			if roll < .041 and bank > 2.5 and bed > .03:
				_thicket(p, _rng.randi_range(2, 4), size * .82)
			elif roll < .41 and wet + shade > .39:
				_plant(p, "bracken" if bed > .18 else "fern", size)
			elif roll < .64:
				_plant(p, "bramble" if bed > .04 else "plantain", size)
			elif roll < .72 and wet > .35:
				_herb_bed(p, "marigold" if bed > 0.0 else "meadowsweet", size * .84)
			elif roll < .76 and shade < .24:
				_herb_bed(p, "harebell" if bed > 0.0 else "wild_carrot", size)
			elif shade > .36:
				_plant(p, "wood_sorrel", size)


func _herb_bed(p: Vector2, kind: String, size: float) -> void:
	for i in 3:
		var offset := Vector2.from_angle(i * 2.4) * _rng.randf_range(.24, .91)
		_plant(p + offset, kind, size * _rng.randf_range(.72, 1.15), true)


func _roots(streamed := false) -> void:
	for foot: Vector4 in _land.tree_feet:
		if not streamed and (absf(foot.x) > 78 or foot.z < -144 or foot.z > 99):
			continue
		var base := Vector2(foot.x, foot.z)
		var bearing := _rng.randf() * TAU
		for i in 12:
			var direction := Vector2.from_angle(bearing + _rng.randfn(0, 1.4))
			var p := base + direction * (foot.w + _rng.randf_range(.24, 1.65))
			_plant(p, "leaf_litter", _rng.randf_range(.62, 1.02))
			match i:
				0: _plant(p, "fern", _rng.randf_range(.91, 1.41))
				1, 2: _plant(p, "wood_sorrel", _rng.randf_range(.71, 1.24))
				3:
					if _rng.randf() < .36:
						_plant(p, "chanterelle", _rng.randf_range(.8, 1.12))


## Sunny stone margins support low rosettes, with shelter for taller
## fronds on the damp side facing the stream.
func _rock_gardens(streamed := false) -> void:
	for rock: Vector4 in _land.rock_feet:
		if rock.w < .42 or rock.w > 5.0 or (not streamed and (absf(rock.x) > 78 or rock.z < -144 or rock.z > 99)):
			continue
		if _rng.randf() > .29:
			continue
		var base := Vector2(rock.x, rock.z)
		var offset := Vector2.from_angle(_rng.randf() * TAU) * (rock.w + .23)
		var p := base + offset
		if _land.bank(p.x, p.y) < 6.0:
			_plant(p, "fern", _rng.randf_range(.91, 1.4))
		else:
			_plant(p, "houseleek", _rng.randf_range(.93, 1.34), true)
			_plant(p + offset.orthogonal().normalized() * .29, "houseleek", .81, true)


## Fit the crown to the local tangent. Fallen leaves lie parallel to the
## soil, while woody stems and the upper parts of herbs turn towards the sky.
func _plant(p: Vector2, kind: String, size: float, herb := false) -> void:
	var bank: float = _land.bank(p.x, p.y)
	if kind in WOODY and p.distance_squared_to(Vector2(-10.3, -2.5)) < 32.0:
		return
	if bank < (.98 if kind in WOODY else .34) or _land.blocked(p.x, p.y):
		return
	var h: float = _land.height(p.x, p.y)
	if h - _land.datum(p.y) > 136:
		return
	var dx: float = _land.height(p.x - .5, p.y) - _land.height(p.x + .5, p.y)
	var dz: float = _land.height(p.x, p.y - .5) - _land.height(p.x, p.y + .5)
	var normal := Vector3(dx, 1.0, dz).normalized()
	if normal.y < (.89 if kind in ["leaf_litter", "chanterelle"] else .71):
		return
	var sink := .015
	if kind == "leaf_litter":
		sink = -.003
	elif kind in WOODY:
		normal = normal.lerp(Vector3.UP, .58).normalized()
	else:
		normal = normal.lerp(Vector3.UP, .18).normalized()
	var root := Vector3(p.x, h - sink, p.y)
	var frame := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, _rng.randf() * TAU)
	# Keep a small glade around the old roots. Consume the yaw first so
	# trimming one thicket leaves downstream planting deterministic.
	if kind in WOODY:
		# Keep the run between the old roots and the currants open. Young
		# shrubs survive along its edges but stay below the fruiting canes.
		var run := Geometry2D.get_closest_point_to_segment(p, Vector2(-28.2, -5.5), Vector2(-29, -20))
		var margin := p.distance_to(run)
		if margin < 3.7:
			return
		size *= lerpf(.28, 1.0, smoothstep(3.7, 6.3, margin))
	var tr := Transform3D(frame.scaled(Vector3.ONE * size), root)
	if herb:
		_herbs.get_or_add(StringName(kind), []).append(tr)
	else:
		var cell := Vector2i((p / 24.0).floor())
		var groups: Dictionary = _plots.get_or_add(kind, {})
		groups.get_or_add(cell, []).append(tr)
