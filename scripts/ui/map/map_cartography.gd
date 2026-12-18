extends RefCounted
## North-up relief tiles sampled from the same terrain and water as gameplay.
## One extra pixel on each edge supplies linear filtering across tile seams.
## Worker code only touches local buffers, never scene nodes or GPU resources.

const FOREST := Color("396956")
const MEADOW := Color("bec17d")
const HIGHLAND := Color("aa8663")
const BEACH := Color("efd89a")
const LAKE := Color("49a7b1")
const OCEAN := Color("295779")
const SHOAL := Color("8cd0bf")
const DEEP := Color("1b3658")
const RIDGE := Color("dccea7")
const DRY := Color("dcbb76")

const SIZE := 96
const EDGE := SIZE + 2
const ROW := EDGE + 2

var image: Image


func paint(key: Vector3i) -> void:
	var step := float(key.z)
	# Tile centre samples are at (n + 0.5) * step. Include a further
	# one-pixel skirt of heights for central differences at all scales.
	var start := (Vector2(key.x, key.y) * SIZE - Vector2.ONE * 1.5) * step
	var heights := PackedFloat32Array()
	heights.resize(ROW * ROW)
	for z in ROW:
		for x in ROW:
			heights[z * ROW + x] = WorldGen.get_height(start.x + x * step, start.y + z * step)

	var water := _water_planes(start, step)
	var glades := WorldGen.ClearingSampler.new()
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
				var sand := TerrainSurface.LAKE_SAND if lake else TerrainSurface.OCEAN_SAND
				color = BEACH.lerp(color, smoothstep(sand.x, sand.y, -depth))
				# North-west illumination. Keep slopes legible without
				# drowning the forest and glade boundary in shadows.
				var rise := heights[i+1] - heights[i-1] + heights[i+ROW] - heights[i-ROW]
				var slope := rise / (step * 2.0)
				var shade := slope / (1.0 + absf(slope) * 3.2)
				# Fine contour lines fade out at the regional scale.
				if step <= 2.0:
					var distance := absf(fposmod(h + 2.5, 5.0) - 2.5)
					shade -= 0.10 * (1.0 - smoothstep(0.0, 0.20, distance))
				color *= 1.0 + shade + grain.get_noise_2d(wx, wz) * (0.05 + cover * 0.15)
			image.set_pixel(x - 1, z - 1, color)


static func _land(height: float, moisture: float, cover: float) -> Color:
	var grass := DRY.lerp(MEADOW, smoothstep(0.12, 0.64, moisture))
	var high := HIGHLAND.lerp(RIDGE, smoothstep(18.0, 32.0, height))
	var base := grass.lerp(high, smoothstep(5.0, 19.0, height))
	var trees := FOREST.lerp(Color("60905b"), 1.0 - moisture)
	return base.lerp(trees, smoothstep(0.0, 0.96, cover))


static func _water(depth: float, lake: bool) -> Color:
	if lake:
		return SHOAL.lerp(LAKE, smoothstep(0.0, 2.0, depth)).lerp(Color("30788f"), smoothstep(2.0, 9.0, depth))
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
