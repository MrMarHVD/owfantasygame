extends SceneTree
## Original woodland leaf atlas. Run godot --headless -s res://tools/bake_forest_flora.gd
## then reimport. Frond on the left, sorrel, oak and birch down the right.

const OUTPUT := "res://assets/textures/vegetation/forest_flora.png"
var _atlas := Image.create_empty(512, 1024, false, Image.FORMAT_RGBA8)
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()


func _init() -> void:
	_rng.seed = 171
	_noise.frequency = 0.075
	_frond()
	_leaf(0, 256, "sorrel", Color("538237"))
	_leaf(256, 512, "oak", Color("895833"))
	_leaf(768, 256, "birch", Color("a47134"))
	quit(_atlas.save_png(OUTPUT))


## Alternate pinnae. The small lobes either side of each vein become
## progressively tighter and less distinct towards the tip.
func _frond() -> void:
	for side: int in [-1, 1]:
		for i in 23:
			var t := (i + (0.32 if side == 1 else 0.0)) / 23.0
			var y := 839.0 - 787.0 * t - sin(t * PI) * 55.0
			var length := (57.0 + 62.0 * smoothstep(0.0, 0.25, t)) * (1.0 - 0.91 * pow(t, 2.4))
			length *= _rng.randf_range(0.9, 1.0)
			var lift := _rng.randf_range(32, 54) * (1.0 - t) + 35.0 * t
			var tint := Color("365627").lerp(Color("749638"), _rng.randf_range(0.0, 0.35) + t * 0.48)
			for x in ceili(length):
				var u := x / length
				var center := y - lift * (u + 0.1 * sin(PI * u))
				var lobes := TAU * (x * 0.091 + 2.2 * u)
				var width := (1.0 - pow(u, 2.3)) * (1.0 - 0.6 * pow(t, 5))
				for offset in range(-23, 24):
					var d := absf(offset)
					var wave := cos(lobes - d * 0.33 + signf(offset) * 0.65)
					var edge := width * (14.0 + 3.2 * wave) + 1.0
					if d > edge:
						continue
					var vein := pow(maxf(0.0, wave), 7.0) * 0.16
					var light := 0.86 + d / edge * 0.19 + vein + 0.04 * signf(offset)
					if d < 1:
						light = 1.36
					_paint(128 + side * x, roundi(center) + offset, tint, light)
	for y in range(12, 1024):
		var radius := 0.7 + 3.8 * (y / 1024.0)
		for x in range(-floori(radius), floori(radius) + 1):
			_paint(128 + x, y, Color("7c8841"), (1.0 - x * 0.1) * (1.15 - y * 0.0004))


## u runs across each leaf from the midrib, t runs from the base to the tip.
func _leaf(top: int, height: int, species: String, tint: Color) -> void:
	for row in height:
		var t := 1.0 - row / float(height)
		for column in range(256):
			var u := (column - 128) / 128.0
			var x := absf(u)
			var grain := _noise.get_noise_2d(column * 1.7, row * 1.7)
			var rib := 0.0
			var light := 1.0
			if species == "sorrel":
				# The two rounded lobes meet at a notch in the outer edge.
				var r := (x - 0.456) / 0.463
				var edge := 0.573 + 0.39 * sqrt(maxf(0.0, 1.0 - r * r))
				if x > 0.919 or t > edge or (x > sin(t * 2.63) * 0.92 and t < 0.573):
					continue
				rib = atan2(x, t) * 7.0 + 0.2 * sin(t * 6.0)
				light = 0.66 + 0.4 * t + 0.08 * sin(t * 16.0 - x * 3.0)
			else:
				var oak := species == "oak"
				rib = (t - x * (0.11 if oak else 0.32)) * (6.0 if oak else 9.0) + signf(u) * 0.18
				var width := pow(maxf(0.0, sin(PI * t)), 0.56) * (0.76 + 0.35 * t if oak else 1.27 - t)
				var lobes := 0.74 + 0.19 * cos(rib * TAU) if oak else 0.91 + 0.04 * sin(rib * TAU * 3.0)
				if grain < -0.78 and x > 0.16:
					continue
				if x > width * lobes + grain * 0.053 or t < 0.07 or t > 0.98:
					if x > 0.015 or t > 0.97:
						continue
				light = 0.78 + x * 0.27 + grain * 0.21 + 0.24 * _noise.get_noise_2d(column * 0.3, row * 0.3)
			var vein := pow(maxf(0.0, cos(rib * TAU)), 11.0) * 0.24
			light += 0.32 * (1.0 - smoothstep(0.0, 0.026, x)) + vein
			_paint(column + 256, top + row, tint, light)


func _paint(x: int, y: int, tint: Color, brightness: float) -> void:
	var grain := _noise.get_noise_2d(x, y) * 0.14 + _rng.randf_range(-0.09, 0.09)
	_atlas.set_pixel(x, y, Color(tint * (brightness + grain), 1.0))
