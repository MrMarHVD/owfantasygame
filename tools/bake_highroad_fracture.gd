extends SceneTree
## godot --headless -s res://tools/bake_highroad_fracture.gd
## Periodic bedding planes and cross-joints. Pack two signed slopes, cavity
## light and mineral variation into one sample, including for distant rock.

const SIDE := 1024
const MASK := SIDE - 1
const OUTPUT := "res://assets/textures/highroad/fracture.png"


func _field(key: int, scale: float, octaves: int) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.seed = key
	noise.frequency = scale / SIDE
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.55
	return noise.get_seamless_image(SIDE, SIDE, false, false, 0.26).get_data()


func _initialize() -> void:
	var fold_axis := _field(595, 2.9, 3)
	var broad := _field(201, 3.1, 5)
	var fold := _field(343, 8.8, 6)
	var flake := _field(45, 37.0, 5)
	var face := _field(520, 13.0, 3)
	var height := PackedFloat32Array()
	var mineral := PackedFloat32Array()
	height.resize(SIDE * SIDE)
	mineral.resize(SIDE * SIDE)
	for y in SIDE:
		for x in SIDE:
			var i := y * SIDE + x
			var u := float(x) / SIDE
			var v := float(y) / SIDE
			var twist := fold_axis[i] / 255.0 - 0.5
			var regional := broad[i] / 255.0 - 0.5
			var dent := fold[i] / 255.0 - 0.5
			var chip := flake[i] / 255.0 - 0.5
			var pocket := face[i] / 255.0 - 0.5
			# The cross-joints offset the beds in one direction along the
			# tilted seam. Some seams die out within an intact rock face.
			var seam := 9.0 * u + 2.0 * v + regional * 1.32 + dent * 0.39 + twist * 2.1 + chip * 0.12
			var split := seam - floorf(seam)
			var stress := smoothstep(-0.23, 0.17, dent - pocket + 0.35 * chip)
			var shift := _fault(split, 0.18 + regional * .27) * stress
			var bed := 7.0 * v + regional * 0.81 - twist * 1.65 + pocket * 0.24 + shift * 0.17 + chip * 0.084
			var layer := bed - floorf(bed)
			var crack := _fault(layer, 0.13 + dent * 0.16) * smoothstep(-0.31, 0.13, regional + pocket)
			var vein := 23.0 * v - 3.0 * u + 1.66 * regional + 1.21 * pocket + 0.15 * chip - shift * 0.35
			var fracture := _fault(vein - floorf(vein), 0.22) * smoothstep(-0.1, 0.19, -dent)
			var chips := absf(pocket + chip * 0.21) + absf(chip) * 0.25
			height[i] = 28.0 * regional + 18.0 * dent - 16.0 * shift - 10.0 * crack \
					- 4.0 * fracture + 7.5 * chips
			mineral[i] = 0.5 + regional * 0.69 - dent * 0.43 + (chips - 0.16) * 0.58 \
					+ shift * 0.16 + (layer - 0.5) * 0.24
	var result := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for y in SIDE:
		for x in SIDE:
			var i := y * SIDE + x
			var dx := height[y * SIDE + ((x - 1) & MASK)] - height[y * SIDE + ((x + 1) & MASK)]
			var dy := height[((y - 1) & MASK) * SIDE + x] - height[((y + 1) & MASK) * SIDE + x]
			var normal := Vector3(dx, dy, 2.0).normalized()
			# Estimate ambient visibility with the mean positive curvature
			# over several radii. Flat and inclined planes both stay bright.
			var cavity := 0.0
			for r: int in [2, 8, 21, 48]:
				var around := height[y * SIDE + ((x - r) & MASK)] + height[y * SIDE + ((x + r) & MASK)] \
						+ height[((y - r) & MASK) * SIDE + x] + height[((y + r) & MASK) * SIDE + x]
				cavity += maxf(around * 0.25 - height[i], 0.0) / r
			result.set_pixel(x, y, Color(0.5 + normal.x * 0.5, 0.5 + normal.y * 0.5,
					exp(-0.64 * cavity), clampf(mineral[i], 0.01, 1.0)))
	quit(result.save_png(OUTPUT))


## Distinct worn and abrupt sides of a parting plane.
func _fault(phase: float, width: float) -> float:
	var lip := minf(phase, (1.0 - phase) * 1.67)
	return 1.0 - 0.64 * smoothstep(0, width, lip) - 0.36 * smoothstep(0, 0.25 * width, lip)
