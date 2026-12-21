extends RefCounted
## North-up relief tiles sampled from the same terrain and water as gameplay.
## One extra pixel on each edge supplies linear filtering across tile seams.
## Worker code only touches local buffers, never scene nodes or GPU resources.

const FOREST := Color("596343")
const MEADOW := Color("cbb27a")
const HIGHLAND := Color("907b5d")
const BEACH := Color("ead498")
const LAKE := Color("638b93")
const OCEAN := Color("395972")
const SHOAL := Color("94b6aa")
const DEEP := Color("273d52")
const RIDGE := Color("dfcca5")
const DRY := Color("d3b884")

const WASHES := {
	&"magic": Color("a577ad"), &"elderwood": Color("425e45"), &"dead": Color("98745a"),
	&"frostfall": Color("b8d9e7"), &"strand": Color("805d52"), &"volcano": Color("7a5147"),
	&"heath": Color("ad845f"), &"tarn": Color("66837a"), &"spruce": Color("305442"),
	&"highlands": Color("abb3b5"), &"alpine": Color("647869"),
}

const SIZE := 96
const EDGE := SIZE + 2
const ROW := EDGE + 2

# The workers share one immutable CPU copy of the symbol sheet.
const TREE_ORIGIN := Vector2i(0, 768)
const TREE_SIZE := Vector2i(16, 24)
const PEAK_SIZE := Vector2i(192, 96)
const PEAK_RISE := [7, 11, 17, 24, 32]
const PEAK_SPACING := [72, 56, 44, 38]
static var _ink: Image = preload("res://assets/textures/map/ink.png").get_image()

var image: Image
var illustrate := true


## Integer tile keys store metres per texel at regional scales and
## negative texels per metre below 1 m. Both grids align at world zero.
static func sample_step(level: int) -> float:
	return -1.0 / level if level < 0 else float(level)


func paint(key: Vector3i) -> void:
	var step := sample_step(key.z)
	# Tile centre samples are at (n + 0.5) * step. Include a further
	# one-pixel skirt of heights for central differences at all scales.
	var start := (Vector2(key.x, key.y) * SIZE - Vector2.ONE * 1.5) * step
	var sampler := WorldGen.HeightSampler.new()
	var heights := PackedFloat32Array()
	heights.resize(ROW * ROW)
	for z in ROW:
		for x in ROW:
			heights[z * ROW + x] = sampler.get_height(start.x + x * step, start.y + z * step)

	var water := _water_planes(start, step)
	# Pictorial mountains and forest washes are regional symbols. Repeating
	# them every few centimetres would hide the surveyed terrain on foot.
	var marks: Image
	if illustrate and step >= 1.0:
		marks = _symbols(Vector2i(key.x, key.y) * SIZE - Vector2i.ONE, key.z)
	var glades := WorldGen.ClearingSampler.new()
	var wash := FastNoiseLite.new()
	wash.seed = WorldGen.world_seed + 901
	wash.frequency = 0.017 / step
	var grain := FastNoiseLite.new()
	grain.seed = WorldGen.world_seed + 902
	grain.frequency = 0.23 / step
	grain.fractal_octaves = 2
	image = Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGB8)
	for z in range(1, ROW - 1):
		var wz := start.y + z * step
		for x in range(1, ROW - 1):
			var wx := start.x + x * step
			var i := z * ROW + x
			var h := heights[i]
			var plane := water[i]
			var depth := plane - h
			var lake := plane != WorldGen.SEA_LEVEL
			var color: Color
			if depth > 0.0:
				color = _water(depth, lake)
			else:
				var cover := WorldGen.get_forest_weight(wx, wz)
				if cover > 0.0:
					cover *= 1.0 - glades.get_clearing_weight(wx, wz)
				color = _land(h, WorldGen.get_moisture(wx, wz), cover)
				if WorldGen.atlas:
					var region := WorldGen.atlas.regions.region_at(wx, wz)
					if WASHES.has(region):
						var pigment: Color = WASHES[region]
						if region in [&"alpine", &"highlands"]:
							pigment = pigment.lerp(Color("e4e5df"), smoothstep(121., 170., h))
						color = color.lerp(pigment, .74 if region in [&"frostfall", &"highlands", &"volcano"] else .45)
				var sand := TerrainSurface.LAKE_SAND if lake else TerrainSurface.OCEAN_SAND
				var inland := smoothstep(sand.x, sand.y, -depth)
				color = BEACH.lerp(color, inland)
				# North-west illumination. Keep slopes legible without
				# drowning the forest and glade boundary in shadows.
				var rise := heights[i+1] - heights[i-1] + heights[i+ROW] - heights[i-ROW]
				var slope := rise / (step * 2.0)
				var shade := slope / (1.0 + absf(slope) * 3.2)
				# Fine contour lines fade out at the regional scale.
				if step <= 2.0:
					var distance := absf(fposmod(h + 2.5, 5.0) - 2.5)
					shade -= 0.10 * (1.0 - smoothstep(0.0, 0.20, distance))
				shade += grain.get_noise_2d(wx, wz) * 0.10 + wash.get_noise_2d(wx, wz) * 0.21
				color *= 1.0 + shade
				if marks:
					var mark := marks.get_pixel(x - 1, z - 1)
					color = color.lerp(mark, mark.a * inland)
			image.set_pixel(x - 1, z - 1, color)


# Include neighbouring cells whose symbols can overlap the filtering skirt.
static func _cells(area: Rect2i, spacing: Vector2) -> Rect2i:
	var start := Vector2i((Vector2(area.position) / spacing).floor())
	var end := Vector2i((Vector2(area.end) / spacing).ceil())
	return Rect2i(start, end - start)


static func _symbols(origin: Vector2i, step: int) -> Image:
	var marks := Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGBA8)
	var area := Rect2i(origin, Vector2i.ONE * EDGE)
	# Only the roots need to be in forest, so the tips keep their silhouettes.
	var trees := _cells(area.grow_individual(8, 4, 8, 20), Vector2(8, 6))
	for z in range(trees.position.y, trees.end.y):
		for x in range(trees.position.x, trees.end.x):
			var bits := WorldGen.chunk_seed(Vector2i(x, z), 903)
			var root := Vector2i(x * 8 + (bits & 7), z * 6 + ((bits >> 3) % 6))
			var point := (Vector2(root) + Vector2.ONE * 0.5) * step
			var density := 0.92 * WorldGen.get_canopy(point.x, point.y)
			if density <= ((bits >> 8) & 255) / 255.0:
				continue
			if is_finite(WorldGen.get_water_level(point.x, point.y)):
				continue
			var tall := step <= 2 and ((bits >> 16) & 1) != 0
			var frame := Vector2i((bits >> 17) & 7, int(tall))
			var src := Rect2i(TREE_ORIGIN + frame * TREE_SIZE, TREE_SIZE)
			marks.blend_rect(_ink, src, root - origin - Vector2i(8, 20))

	var tier := mini(3, roundi(log(step) / log(2.0)))
	var spacing: int = PEAK_SPACING[tier]
	var peaks := _cells(area.grow(PEAK_SIZE.y), Vector2.ONE * spacing)
	for z in range(peaks.position.y, peaks.end.y):
		for x in range(peaks.position.x, peaks.end.x):
			_peak(marks, origin, Vector2i(x, z), tier, step)
	return marks


# Search each block for a dry summit. Its elevation determines the snow
# line independently of the symbol size, which shrinks on regional maps.
static func _peak(marks: Image, origin: Vector2i, cell: Vector2i, tier: int, step: int) -> void:
	var spacing: int = PEAK_SPACING[tier]
	var bits := WorldGen.chunk_seed(cell, 904)
	var jitter := Vector2((bits >> 8) & 255, (bits >> 16) & 255) / 255.0
	var high := 10.0
	var anchor := Vector2i.ZERO
	for j in 3:
		for i in 3:
			var local := Vector2(0.16, 0.16) + (Vector2(i, j) + jitter) * 0.23
			var pixel := cell * spacing + Vector2i(local * spacing)
			var point := (Vector2(pixel) + Vector2.ONE * 0.5) * step
			var h := WorldGen.get_height(point.x, point.y)
			if h <= high or WorldGen.get_canopy(point.x, point.y) >= 0.4:
				continue
			if not is_finite(WorldGen.get_water_level_at_height(point.x, point.y, h)):
				high = h
				anchor = pixel
	if high <= 10.0:
		return
	var size := clampi(floori((high - 10.0) / 3.0) + 1 - tier, 0, 4 - tier)
	var row := size + 3 if high >= 16.0 else size
	var src := Rect2i(Vector2i(bits & 7, row) * PEAK_SIZE, PEAK_SIZE)
	var base := anchor + Vector2i(0, PEAK_RISE[size])
	marks.blend_rect(_ink, src, base - origin - Vector2i(96, 92))


static func _land(height: float, moisture: float, cover: float) -> Color:
	var grass := DRY.lerp(MEADOW, smoothstep(0.12, 0.64, moisture))
	var high := HIGHLAND.lerp(RIDGE, smoothstep(18.0, 32.0, height))
	var base := grass.lerp(high, smoothstep(5.0, 19.0, height))
	var trees := FOREST.lerp(Color("768154"), 1.0 - moisture)
	return base.lerp(trees, smoothstep(0.0, 0.96, cover))


static func _water(depth: float, lake: bool) -> Color:
	if lake:
		return SHOAL.lerp(LAKE, smoothstep(0.0, 2.0, depth)).lerp(Color("42647c"), smoothstep(2.0, 9.0, depth))
	var sea := OCEAN.lerp(DEEP, smoothstep(6.0, 23.0, depth))
	return SHOAL.lerp(sea, smoothstep(0.0, 8.0, depth))


## On a continent view a tile can contain hundreds of lakes. Stamp the
## bounded disks once rather than checking the entire list per pixel.
static func _water_planes(start: Vector2, step: float) -> PackedFloat32Array:
	var planes := PackedFloat32Array()
	planes.resize(ROW * ROW)
	planes.fill(WorldGen.SEA_LEVEL)
	for lake in WorldGen.lakes_in_rect(Rect2(start, Vector2.ONE * ROW * step)):
		var centre: Vector2 = (lake.center - start) / step
		var radius: float = lake.radius / step
		for z in range(maxi(0, ceili(centre.y - radius)), mini(ROW, floori(centre.y + radius) + 1)):
			var width := sqrt(maxf(0, radius * radius - (z - centre.y) ** 2))
			for x in range(maxi(0, ceili(centre.x - width)), mini(ROW, floori(centre.x + width) + 1)):
				planes[z * ROW + x] = lake.level
	return planes
