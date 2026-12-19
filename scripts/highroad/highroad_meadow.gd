class_name HighroadMeadow
extends Node3D
## The grazed terrace behind the last row of houses gives way to a taller,
## rockier hay meadow before the first trees. Plants use the same clumps and
## slope fitting as the forest floor, with their own distribution here.

const LIMIT := 100
const CELL := 5
const OUTCROPS := [
	Vector2(-18, 66), Vector2(-29, 68), Vector2(-28, 62), Vector2(-37, 59),
	Vector2(-46, 51), Vector2(-58, 38),
	Vector2(33, 59), Vector2(42, 56), Vector2(57, 31), Vector2(54, -39),
	Vector2(-29, -59), Vector2(-50, -43), Vector2(13, -67)
]

var stone_feet := PackedVector4Array()
var plant_feet := PackedVector4Array()
var _rng := RandomNumberGenerator.new()
var _drifts := FastNoiseLite.new()
var _lots: Array[Rect2] = []
var _streets := Rect2()
var _exclusion: RefCounted
var _cover := HighroadForestFloor.new()
var _stones := {}


func build(library: VegetationLibrary, plan: Dictionary, exclusion: RefCounted) -> void:
	_exclusion = exclusion
	_drifts.seed = HighroadPlan.SEED + 133
	_drifts.frequency = 0.098
	_drifts.fractal_octaves = 2
	_reserve(plan)
	_rng.seed = HighroadPlan.SEED + 134
	for center: Vector2 in OUTCROPS:
		_talus(center, 0.96)
	_talus(Vector2(-6.54, 61.30), 0.63)
	_talus(Vector2(-11.35, 67.05), 0.7)
	for i in 420:
		_rng.seed = hash([HighroadPlan.SEED, i, 135])
		var center := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(49, 95)
		if center.y < 69 and _drifts.get_noise_2d(center.x, center.y) < 0.13:
			_talus(center, _rng.randf_range(0.22, 0.73))
	_emit_stones(library)


## Wait for trunks and roots in the overlapping forest margin.
func plant(library: VegetationLibrary) -> void:
	add_child(_cover)
	for z in range(-LIMIT, 80, CELL):
		for x in range(-LIMIT, LIMIT, CELL):
			_bank(x, z)
	_pockets()
	_cover.emit_plants(library)
	plant_feet = _cover.plant_feet
	_exclusion = null


func _reserve(plan: Dictionary) -> void:
	for path: PackedVector3Array in plan.streets:
		for p in path:
			_streets = _streets.expand(Vector2(p.x, p.z))
	_streets = _streets.grow(CityPlan.PAVEMENT_EDGE + 0.38)
	for lot: Dictionary in plan.houses:
		var frame: Transform3D = lot.frame
		var half := frame.basis.x * (0.5 * float(lot.width))
		var back := frame.origin - frame.basis.z * float(lot.depth)
		var footprint := Rect2(Vector2(back.x, back.z), Vector2.ZERO)
		for p: Vector3 in [back - half, back + half, frame.origin - half, frame.origin + half]:
			footprint = footprint.expand(Vector2(p.x, p.z))
		if not _streets.encloses(footprint):
			_lots.append(footprint.grow(0.5))
	for p: Vector3 in plan.trees:
		_lots.append(Rect2(Vector2(p.x, p.z), Vector2.ZERO).grow(1.1))


func _reserved(p: Vector2, clearance: float) -> bool:
	if p.y > 44:
		var verge := absf(p.x - HighroadPlan.road_x(p.y))
		# Reserve the slanted garden walls, then the road and embankment.
		var setback := lerpf(10.0, 3.75, smoothstep(56.5, 58.0, p.y))
		setback += 0.85 * smoothstep(65.0, 68.5, p.y)
		if verge < setback + clearance:
			return true
	if p.length_squared() > 64.0 * 64.0:
		return false
	if _streets.grow(clearance).has_point(p):
		return true
	for lot in _lots:
		if lot.grow(clearance).has_point(p):
			return true
	return false


## Low, exposed beds split into progressively finer, flatter chips down
## the slope. Fit each stone individually to the triangle under its centre.
func _talus(center: Vector2, width: float) -> void:
	if _reserved(center, width):
		return
	var soil := HighroadTerrain.visual_ground(center.x, center.y)
	var line := Vector2(soil.x, soil.z).normalized()
	if line == Vector2.ZERO:
		line = Vector2.from_angle(_rng.randf() * TAU)
	var strike := line.orthogonal()
	for i in _rng.randi_range(5, 12):
		var r := width if i == 0 else width * _rng.randf_range(0.09, 0.52)
		var p := center
		if i > 0:
			p += width * (strike * _rng.randfn(0, 1.15) + line * _rng.randf_range(-0.3, 2.8))
		if _reserved(p, r) or p.y > 70.0:
			continue
		var ground := HighroadTerrain.visual_ground(p.x, p.y)
		var foot := Vector3(p.x, ground.w, p.y)
		if ground.y < 0.6 or ground.w > 19.0 or _exclusion.blocked(foot, r * 0.65):
			continue
		var up := Vector3(ground.x, ground.y, ground.z)
		var angle := -strike.angle() + _rng.randfn(0, 0.41)
		var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, angle)
		var kind := "rock_boulder_a" if r >= 0.56 else "rock_stone_b"
		var scale_factor := r / (1.4 if kind == "rock_boulder_a" else 0.36)
		var size := Vector3(1.0, _rng.randf_range(0.58, 0.94), _rng.randf_range(0.76, 1.0))
		var tr := Transform3D(frame.scaled_local(size * scale_factor), foot - up * r * 0.12)
		var tile := Vector2i((p / 32.0).floor())
		var tiles: Dictionary = _stones.get_or_add(kind, {})
		tiles.get_or_add(tile, []).append(tr)
		stone_feet.append(Vector4(p.x, foot.y, p.y, r))
		_exclusion.add_stone(foot, r * 1.08)


func _emit_stones(library: VegetationLibrary) -> void:
	for kind: String in _stones:
		for transforms: Array in _stones[kind].values():
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = library.rocks[kind].mesh
			batch.instance_count = transforms.size()
			var mesh_bounds := batch.mesh.get_aabb()
			var bounds: AABB = transforms[0] * mesh_bounds
			for i in transforms.size():
				bounds = bounds.merge(transforms[i] * mesh_bounds)
				batch.set_instance_transform(i, transforms[i])
			batch.custom_aabb = bounds
			var instance := MultiMeshInstance3D.new()
			instance.name = kind
			instance.multimesh = batch
			instance.visibility_range_end = 82.0 if kind == "rock_boulder_a" else 54.0
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(instance)
	_stones.clear()


func _bank(x: int, z: int) -> void:
	var center := Vector2(x, z) + Vector2.ONE * (CELL * 0.5)
	var radius := center.length()
	if radius > LIMIT + CELL or radius < 28.0:
		return
	_rng.seed = hash([HighroadPlan.SEED, x, z, 0x4c27])
	# Concentrate fine blades at eye level along the gate and the south bank.
	var south := smoothstep(33, 53, center.y) * (1.0 - smoothstep(68, 80, center.y))
	var grid := roundi(lerpf(10.0 + 5.0 * south, 4.0, smoothstep(65, 91, radius)))
	var pitch := float(CELL) / grid
	for row in grid:
		for col in grid:
			var p := Vector2(x, z) + Vector2(col + _rng.randf(), row + _rng.randf()) * pitch
			if _reserved(p, 0.1):
				continue
			var drift := _drifts.get_noise_2d(p.x, p.y)
			var patch := _drifts.get_noise_2d(p.y * 3.4, p.x * 3.4)
			var cover := 0.68 + 0.44 * drift + 0.32 * patch + 0.16 * south
			cover *= 1.0 - smoothstep(84, LIMIT, p.length())
			cover *= 1.0 - smoothstep(68, 79, p.y)
			if _rng.randf() < cover:
				_sprout(p, drift, patch)


## Small crowns can root in the soil pockets along the lower, sheltered
## rim of the rock where there is no clearance for a full-sized clump.
func _pockets() -> void:
	_rng.seed = HighroadPlan.SEED + 136
	for rock in stone_feet:
		if rock.w < 0.22:
			continue
		var bed := HighroadTerrain.visual_ground(rock.x, rock.z)
		var lee := Vector2(bed.x, bed.z).angle() if bed.y < 0.99 else _rng.randf() * TAU
		for i in ceili(rock.w * 18.0):
			var yaw := lee + _rng.randfn(0.0, 1.07)
			var kind := "sedge" if _rng.randf() < 0.8 else "plantain"
			var size := _rng.randf_range(0.52, 1.12)
			var spread: float = HighroadForestFloor.SPREAD[kind] * size
			var distance := rock.w * 1.08 + spread + _rng.randf_range(0.01, 0.3)
			var p := Vector2(rock.x, rock.z) + Vector2.from_angle(yaw) * distance
			var g := HighroadTerrain.visual_ground(p.x, p.y)
			var point := Vector3(p.x, g.w, p.y)
			if g.y > 0.6 and not _reserved(p, spread) and not _exclusion.blocked(point, spread):
				_cover.plant(kind, point, Vector3(g.x, g.y, g.z), size, yaw)


func _sprout(p: Vector2, drift: float, patch: float) -> void:
	var ground := HighroadTerrain.visual_ground(p.x, p.y)
	if ground.y < 0.64 or ground.w > 20.0:
		return
	var root := Vector3(p.x, ground.w, p.y)
	var normal := Vector3(ground.x, ground.y, ground.z)
	var wild := smoothstep(51, 69, p.length())
	var size := _rng.randf_range(0.62, 1.17) * (0.8 + 0.29 * wild + 0.34 * patch)
	var roll := _rng.randf()
	var kind := "grass"
	# Cornflowers follow the dry lip of the bank above a golden strip
	# in the wetter hollow. Taller coppice breaks the distant skyline.
	var gate := absf(p.x - HighroadPlan.road_x(53)) < 28.0 and absf(p.y - 62.0) < 7.0
	if gate and absf(p.y - 62.0 + 3.8 * drift + patch) < 1.1 and roll < 0.24:
		kind = "cornflower" if p.y > 62.0 else "buttercup"
	elif drift > 0.17 and roll < 0.028 * wild:
		kind = "hazel_a"
		size *= 0.35 + 0.18 * wild
	elif drift > 0.18 and roll < 0.17:
		kind = "bracken"
	elif roll < 0.09 and patch > 0.13:
		kind = "cornflower" if drift < -0.08 else "buttercup"
	elif roll > 0.92:
		kind = "plantain"
	elif patch < -0.2 or roll < 0.19:
		kind = "sedge"
	var spread: float = HighroadForestFloor.SPREAD.get(kind, 0.32)
	if _exclusion.blocked(root, size * spread) or (spread > 0.5 and _reserved(p, size * spread)):
		return
	_cover.plant(kind, root, normal, size, _rng.randf() * TAU)
