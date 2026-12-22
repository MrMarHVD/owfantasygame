extends GrassField
## The island uses the same blade meshes, wind, player displacement and
## ranked distance thinning as the open world. Herbs travel with their tile.

const Plan := preload("res://scripts/world/crown_plan.gd")
const Rocks := preload("res://scripts/world/crown_rocks.gd")
const Herbs := preload("res://scripts/highroad/highroad_herbs.gd")
const ROOT_GRID := 4.0
const ROOT_MARGIN := 176.0

var _roots := {}
var _plants := {}
var _colonies := {}
var _beds := FastNoiseLite.new()


func prepare(library: VegetationLibrary) -> void:
	tile_cleared.connect(_clear_herbs)
	tile_size = 24
	radius = 122
	max_density = 7.5
	far_density_fraction = .16
	max_concurrent_builds = 4
	_beds.seed = WorldGen.chunk_seed(Vector2i.ZERO, 9955)
	_beds.frequency = .13
	_beds.fractal_octaves = 2
	var grass := HighroadForestFloor.GRASS_MATERIAL.duplicate() as ShaderMaterial
	grass.set_shader_parameter("wind_strength", .10)
	grass.set_shader_parameter("color_root", Color("38401b"))
	grass.set_shader_parameter("color_lush", Color("537135"))
	grass.set_shader_parameter("color_dry", Color("928345"))
	material = grass
	_plants = library.forest_plants.duplicate()
	var herbs := Herbs.new()
	_plants.merge(herbs.build(), true)
	var bloom := library.flower_material.duplicate() as ShaderMaterial
	bloom.set_shader_parameter("fade_start", 33.0)
	bloom.set_shader_parameter("fade_end", 54.0)
	for flower: String in HighroadForestFloor.FLOWERS:
		_plants[flower] = herbs.flower(flower, bloom)
	for shrub: String in HighroadForestFloor.SHRUBS:
		_plants[shrub] = library.bushes[shrub].woods_far


## Bin the stem flare into every cell it overlaps. This grid and the
## island stone index are read-only once terrain streaming starts.
func reserve(x: float, z: float, r: float) -> void:
	for j in range(floori((z - r) / ROOT_GRID), floori((z + r) / ROOT_GRID) + 1):
		for i in range(floori((x - r) / ROOT_GRID), floori((x + r) / ROOT_GRID) + 1):
			_roots.get_or_add(Vector2i(i, j), []).append(Vector3(x, z, r * r))


func _blocked(x: float, z: float) -> bool:
	var cell := Vector2i(floori(x / ROOT_GRID), floori(z / ROOT_GRID))
	if _roots.has(cell):
		for root: Vector3 in _roots[cell]:
			if (x - root.x) ** 2 + (z - root.y) ** 2 < root.z:
				return true
	return Rocks.occupied(x, z)


## Return the actual normal and height of the triangle under a crown.
## A central difference misses the lip of a cut bank or a gully.
static func ground(x: float, z: float) -> Vector4:
	var pitch := Plan.STEP
	var u := floorf(x / pitch) * pitch
	var v := floorf(z / pitch) * pitch
	if x - u + z - v > pitch:
		u += pitch
		v += pitch
		pitch = -pitch
	var h := Plan.get_height(u, v)
	var dx := (Plan.get_height(u + pitch, v) - h) / pitch
	var dz := (Plan.get_height(u, v + pitch) - h) / pitch
	var n := Vector3(-dx, 1.0, -dz).normalized()
	return Vector4(n.x, n.y, n.z, h + dx * (x - u) + dz * (z - v))


func _build_tile_task(coord: Vector2i) -> void:
	var layers := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var beds := {}
	var center := (Vector2(coord) + Vector2.ONE * .5) * tile_size
	if Plan.offset(center.x, center.y) > ROOT_MARGIN - tile_size and Plan.get_height(center.x, center.y) > -12:
		_scatter(coord, layers, beds)
	_finished_mutex.lock()
	_finished[coord] = layers
	_colonies[coord] = beds
	_finished_mutex.unlock()


func _scatter(coord: Vector2i, layers: Array, beds: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(coord, 9956)
	var count := int(tile_size * tile_size * max_density)
	for i in count:
		var lx := rng.randf() * tile_size
		var lz := rng.randf() * tile_size
		var x := coord.x * tile_size + lx
		var z := coord.y * tile_size + lz
		# Test against the exact promenade ellipse without solving for r.
		if (x / (256 + ROOT_MARGIN)) ** 2 + (z / (192 + ROOT_MARGIN)) ** 2 < 1.0:
			continue
		if z >= 607 and absf(x) < 12:
			continue
		var road := Plan.path(x, z)
		var sand := Plan.beach(x, z)
		if road > .38 or sand > .86:
			continue
		var soil := ground(x, z)
		if soil.y < .74 or soil.w < 1.35 or _blocked(x, z):
			continue
		var shade := Plan.canopy(x, z)
		var bed := _beds.get_noise_2d(x, z)
		var patch := _beds.get_noise_2d(z * 2.4, x * 2.4)
		var vigour := clampf(.75 + bed * .66 + patch * .41, .1, 1.0)
		vigour *= (1.0 - smoothstep(.0, .38, road)) * (1.0 - smoothstep(.03, .86, sand))
		vigour *= smoothstep(.74, .94, soil.y)
		if rng.randf() > vigour:
			continue
		var wet := clampf(.53 + shade * .23 + bed * .34 - sand * .5 - (1.0 - soil.y), .04, .90)
		var yaw := rng.randf() * TAU
		var size := rng.randf_range(.62, 1.20) * (.68 + .38 * vigour)
		var kind := _herb(shade, bed, patch, wet, rng.randf()) if i % 3 != 0 else ""
		if kind != "" and road < .13 and sand < .38:
			var up := Vector3(soil.x, soil.y, soil.z)
			var sink := .005
			if kind == "leaf_litter":
				if soil.y < .92:
					continue
				sink = -.001
			elif kind in HighroadForestFloor.SHRUBS:
				if road > .001 or Rocks.occupied(x, z, 1.0):
					continue
				up = up.lerp(Vector3.UP, .35).normalized()
				size *= .78
			var frame := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
			var pose := Transform3D(frame.scaled(Vector3.ONE * size), Vector3(lx, soil.w - sink, lz))
			beds.get_or_add(kind, []).append(pose)
			continue
		if rng.randf() < .49 * shade:
			continue
		var color := rng.randf()
		var attr := _clump_attributes(x, z, wet, sand, color)
		var species := 0
		if shade > .6 or road > .2:
			species = 3
			attr.x *= .73
		elif attr.z >= FLAG_STALKS:
			species = 2
		elif attr.y > .47 + color * .18:
			species = 1
		# Shear the blade bases onto this face, keeping the tips vertical.
		var spread := size * (1.0 if species == 3 else 1.47)
		var c := cos(yaw) * spread
		var s := sin(yaw) * spread
		var dx := -soil.x / soil.y
		var dz := -soil.z / soil.y
		layers[species].append_array(PackedFloat32Array([c, 0, s, lx,
				dx * c - dz * s, attr.x * size * 1.12, dx * s + dz * c, soil.w - .012,
				-s, 0, c, lz, attr.y, color, float(i) / count, attr.z]))


## Ferns fill damp, sheltered hollows. Drifts of wildflowers move with
## the changing drainage in the taller grasses of the eastern meadows.
static func _herb(shade: float, bed: float, patch: float, wet: float, roll: float) -> String:
	if bed > .16 and roll < .014 * (.25 + shade):
		return "hazel_a" if wet > .58 else "shrub_a"
	if shade > .42:
		if roll < .14 and wet > .58:
			return "bracken" if bed > .22 else "fern"
		if roll < .26 and patch < .12:
			return "leaf_litter"
		if roll > .91:
			return "wood_sorrel" if bed < .05 else "bramble"
	elif patch > .11 and roll < .17 * smoothstep(.02, .32, absf(bed)):
		if wet > .53:
			return "campion" if patch > .29 else "buttercup"
		return "knapweed" if patch > .29 else "cornflower"
	return "plantain" if roll < .037 else ""


## Let GrassField manage job completion and unloading. Attach companion
## species to fresh tiles only, discarding jobs left behind by a teleport.
func _apply_finished_tiles() -> bool:
	var pending := _building.keys()
	var changed := super._apply_finished_tiles()
	for coord: Vector2i in pending:
		if _building.has(coord):
			continue
		_finished_mutex.lock()
		var beds: Dictionary = _colonies[coord]
		_colonies.erase(coord)
		_finished_mutex.unlock()
		if not _tiles.has(coord):
			continue
		for kind: String in beds:
			var fade := Vector2.ZERO
			if kind in HighroadForestFloor.SHRUBS:
				fade = HighroadForestFloor.SHRUB_FADE
			var batch := HighroadForestFloor.plant_batch(_plants[kind], beds[kind], fade)
			batch.name = kind
			batch.set_meta(&"roots", beds[kind])
			_tiles[coord].add_child(batch)
		for circle: Vector3 in clearings.get(coord, PackedVector3Array()):
			_clear_herbs(coord, Vector2(circle.x, circle.y), circle.z)
	return changed


## Compact the companion species in place. Store the original transforms
## beside each tile to avoid a GPU readback during impact.
func _clear_herbs(coord: Vector2i, center: Vector2, reach: float) -> void:
	if not _tiles.has(coord):
		return
	for batch in _tiles[coord].get_children():
		if not batch.has_meta(&"roots"):
			continue
		var roots: Array = batch.get_meta(&"roots")
		for i in range(roots.size() - 1, -1, -1):
			var p: Vector3 = roots[i].origin
			if Vector2(p.x, p.z).distance_squared_to(center) >= reach * reach:
				continue
			roots[i] = roots.back()
			batch.multimesh.set_instance_transform(i, roots[i])
			roots.pop_back()
		batch.multimesh.visible_instance_count = roots.size()
