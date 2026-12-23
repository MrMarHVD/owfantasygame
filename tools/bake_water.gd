extends SceneTree
## godot --headless -s res://tools/bake_water.gd
## Pack slopes, ripple height and a lace of foam cells into one tileable map.
## No generation work is done when entering the world.

const SIZE := 512
const CELLS := 56
const OUTPUT := "res://assets/textures/water/wind.png"


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 942521
	var cell_points := PackedVector2Array()
	for i in CELLS * CELLS:
		cell_points.append(Vector2(rng.randf(), rng.randf()))

	# Integer harmonics join at the edges. Contributions to slope are
	# similar across octaves. The longest ripples carry most of the height.
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	for i in 72:
		var angle := rng.randfn(0.0, 0.53)
		var frequency := Vector2i(Vector2.from_angle(angle) * rng.randf_range(5, 58))
		var amplitude := 1.0 / Vector2(frequency).length()
		var phase := rng.randf() * TAU
		var wave := PackedFloat32Array()
		for j in SIZE:
			wave.append(sin(j * TAU / SIZE + phase) * amplitude)
		for y in SIZE:
			var offset := y * frequency.y
			for x in SIZE:
				heights[y * SIZE + x] += wave[(offset + x * frequency.x) & (SIZE - 1)]

	var result := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var height := heights[y * SIZE + x]
			var dx := heights[y * SIZE + (x + 1) % SIZE] - heights[y * SIZE + (x - 1) % SIZE]
			var dz := heights[((y + 1) % SIZE) * SIZE + x] - heights[((y - 1) % SIZE) * SIZE + x]
			var point := Vector2(x, y) * (float(CELLS) / SIZE)
			point += Vector2(height, heights[x * SIZE + y]) * 0.93
			result.set_pixel(x, y, Color(0.5 + dx * 0.95, 0.5 + dz * 1.6,
				0.5 + height * 0.36, _edge(point, cell_points)))
	quit(result.save_png(OUTPUT))


# Modulo wrapping keeps cells straddling either edge perfectly continuous.
func _edge(p: Vector2, points: PackedVector2Array) -> float:
	var first := INF
	var second := INF
	var cell := Vector2i(p.floor())
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var feature := points[posmod(z, CELLS) * CELLS + posmod(x, CELLS)]
			var distance := p.distance_squared_to(Vector2(x, z) + feature)
			second = minf(second, maxf(distance, first))
			first = minf(first, distance)
	return 1.0 - smoothstep(0.0, 0.34, sqrt(second) - sqrt(first))
