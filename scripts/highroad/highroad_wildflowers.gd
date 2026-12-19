class_name HighroadWildflowers
extends Node3D
## Seed colonies, then filter each shoot against local conditions and the
## finished terrain. Release the exclusion index after creating the batches.

const Batches := preload("res://scripts/highroad/highroad_flora_batches.gd")
const Clearance := preload("res://scripts/highroad/highroad_clearance.gd")
const WOOD := [&"anemone", &"maidenhair", &"ginger"]
const SUNNY := [&"poppy", &"wild_carrot", &"quaking_grass"]
const DAMP := [&"marigold", &"horsetail", &"meadowsweet"]
# Leaf reach in metres, including a margin for wind.
const REACH := {&"anemone": .17, &"maidenhair": .37, &"ginger": .2,
	&"poppy": .31, &"wild_carrot": .39, &"quaking_grass": .31,
	&"pennywort": .14, &"houseleek": .18, &"harebell": .19,
	&"marigold": .26, &"horsetail": .26, &"meadowsweet": .53}

var _rng := RandomNumberGenerator.new()
var _exclusion: Clearance
var _meadow: HighroadMeadow
## The CPU placement record is also available in the headless survey.
var colonies := {}
var _crowns := {}
var _contacts := PackedVector4Array()


func build(forest: HighroadForest, meadow: HighroadMeadow,
		rocks: HighroadRocks, walls: HighroadWalls, exclusion: Clearance) -> void:
	_exclusion = exclusion
	_meadow = meadow
	_exclusion.add_roots(forest.plant_feet)
	_exclusion.add_roots(meadow.plant_feet)
	_rng.seed = HighroadPlan.SEED + 216
	_stonework(rocks, walls)
	# The two low sections hold rain after the rest of the route dries.
	for hollow: float in [229.0, 261.0]:
		for i in 28:
			var z := _rng.randfn(hollow, 4.1)
			var side := -1.0 if i % 2 else 1.0
			var dx := side * _rng.randf_range(3.8, 12.0)
			_drift(Vector2(HighroadPlan.road_x(z) + dx, z), DAMP[i % 3], 1.4)
	# Patches run along each bank. The sunny side of the saddle and the
	# birch clearing break up the sequence of shade-tolerant species.
	_rng.seed = HighroadPlan.SEED + 217
	for side in [-1.0, 1.0]:
		for i in 145:
			var z := _rng.randf_range(69, 304)
			var dx: float = side * (3.65 + 15.0 * pow(_rng.randf(), 2.35))
			var p := Vector2(HighroadPlan.road_x(z) + dx, z)
			var shaded := _shade(p) > .44
			var group := WOOD if shaded else SUNNY
			var kind: StringName = group[_rng.randi_range(0, 2)]
			# Tall grass persists through the tree line. Reserve the strongest
			# reds for the open, drier sections of the pass.
			if kind == &"poppy" and HighroadPlan.canopy(p.x, p.y) > .75:
				kind = &"quaking_grass"
			_drift(p, kind, 1.1 if shaded else 1.9)
	# Meadow drifts follow the outer lots and thin away from the town.
	_rng.seed = HighroadPlan.SEED + 218
	for i in 115:
		var angle := _rng.randf_range(0, TAU)
		var p := Vector2.from_angle(angle) * _rng.randf_range(51, 79)
		if i < 40:
			p = Vector2(_rng.randf_range(-39, 39), _rng.randf_range(55, 70))
		_drift(p, SUNNY[i % 3], 2.15)
	forest.plant_feet.append_array(_contacts)
	Batches.emit(self, colonies)
	_crowns.clear()
	_contacts.clear()
	_meadow = null
	_exclusion = null


static func _shade(p: Vector2) -> float:
	var verge := absf(p.x - HighroadPlan.road_x(p.y))
	return HighroadPlan.canopy(p.x, p.y) * smoothstep(3.1, 7.4, verge)


func _stonework(rocks: HighroadRocks, walls: HighroadWalls) -> void:
	# On exposed stone, keep the lower rosettes. Round pennywort leaves
	# favour damp joints under the trees. Never place them below a slab.
	for seat: Transform3D in walls.cap_joints + rocks.herb_ledges:
		var point := seat.origin
		if absf(point.z - 75) < 1.5 or absf(point.z - 212) < 2.3:
			continue
		var wet := HighroadPlan.moisture(point.x, point.z)
		if _rng.randf() > .40 + .22 * sin(point.z * .71 + point.x * .55):
			continue
		var kind := &"pennywort" if wet > .42 else &"houseleek"
		if kind == &"houseleek" and _rng.randf() < .31:
			kind = &"harebell"
		var size := seat.basis.y.length() * _rng.randf_range(.69, .99)
		_add(kind, point, seat.basis.y.normalized(), size)
	# Harebells root in the open, free-draining margins of broken stone.
	for rock in _meadow.stone_feet:
		if rock.w < .35 or _rng.randf() > .37:
			continue
		var p := Vector2(rock.x, rock.z) + Vector2.from_angle(_rng.randf() * TAU) * (rock.w + .42)
		_drift(p, &"harebell", .68)
	for site: Vector4 in HighroadRocks.CRAGS:
		var side := signf(site.x)
		var p := Vector2(HighroadPlan.road_x(site.y) + site.x - side * (site.z + .75), site.y)
		_drift(p, &"harebell", 1.05)


## An elongated seed plume, with daughter plants smaller near the perimeter.
func _drift(center: Vector2, species: StringName, reach: float) -> void:
	var axis := Vector2.from_angle(_rng.randf() * TAU)
	var spread: float = REACH[species]
	var attempts := _rng.randi_range(7, 15) if spread < .3 else _rng.randi_range(5, 11)
	var vigor := _rng.randf_range(.85, 1.17)
	for i in attempts:
		var offset := axis * _rng.randfn(0, .66) + axis.orthogonal() * _rng.randfn(0, .32)
		if offset.length_squared() > 2.25:
			continue
		var size := vigor * _rng.randf_range(.78, 1.16) * (1.0 - .23 * offset.length())
		_try_soil(center + offset * reach, species, size, spread * size)


func _try_soil(p: Vector2, kind: StringName, size: float, radius: float) -> void:
	if p.y < 70 and _meadow.reserved(p, radius):
		return
	if p.y > 44:
		var side := p.x - HighroadPlan.road_x(p.y)
		if absf(side * HighroadPlan.heading(p.y).z) < 3.15 + radius:
			return
		for run in HighroadWalls.RUNS:
			if side * run[0] > 0 and p.y > run[1] - 1.4 and p.y < run[2] + 1.4 and absf(side) < 5.18 + radius:
				return
	var wet := HighroadPlan.moisture(p.x, p.y)
	var shade := _shade(p)
	if kind in WOOD and (shade < .37 or (kind == &"maidenhair" and wet < .39)):
		return
	if kind in SUNNY and (shade > .55 or wet > .56):
		return
	if kind in DAMP:
		if wet < .59 or (kind == &"marigold" and wet < .67):
			return
		if kind == &"horsetail" and shade < .28:
			return
	if kind == &"harebell" and wet > .56:
		return
	var ground := HighroadTerrain.visual_ground(p.x, p.y)
	if ground.y < (.93 if kind in DAMP else .81):
		return
	var point := Vector3(p.x, ground.w, p.y)
	var up := Vector3(ground.x, ground.y, ground.z)
	if _exclusion.blocked(point, radius):
		return
	# All the roots of a clump need support across triangle boundaries.
	for direction: Vector3 in Clearance.RIM:
		var edge := point + direction * radius * .46
		var rise := HighroadTerrain.visual_height(edge.x, edge.z) - point.y
		if absf(rise + up.dot(edge - point) / up.y) > .011 * size:
			return
	if _add(kind, point, up, size):
		_contacts.append(Vector4(p.x, ground.w, p.y, .38 * radius))


func _add(kind: StringName, point: Vector3, up: Vector3, size: float) -> bool:
	var radius: float = REACH[kind] * size * .6
	var cell := Vector3i(point.floor())
	for z in range(cell.z - 1, cell.z + 2):
		for x in range(cell.x - 1, cell.x + 2):
			for other: Vector4 in _crowns.get(Vector2i(x, z), []):
				if point.distance_squared_to(Vector3(other.x, other.y, other.z)) < (radius + other.w) ** 2:
					return false
	_crowns.get_or_add(Vector2i(cell.x, cell.z), []).append(Vector4(point.x, point.y, point.z, radius))
	var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _rng.randf() * TAU)
	colonies.get_or_add(kind, []).append(Transform3D(frame.scaled(Vector3.ONE * size), point))
	return true
