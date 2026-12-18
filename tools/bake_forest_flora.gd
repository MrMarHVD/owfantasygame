extends SceneTree
## Original woodland leaf atlas. Run godot --headless -s res://tools/bake_forest_flora.gd
## then reimport. Left half contains fern, sorrel and litter. Right contains
## two plantain leaves and a bramble cane with compound leaves.

const OUTPUT := "res://assets/textures/vegetation/forest_flora.png"
var _atlas := Image.create_empty(1024, 1024, false, Image.FORMAT_RGBA8)
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()


func _init() -> void:
	_rng.seed = 171
	_noise.frequency = 0.075
	_frond()
	_leaf(0, 256, "sorrel", Color("538237"))
	_leaf(256, 512, "oak", Color("895833"))
	_leaf(768, 256, "birch", Color("a47134"))
	_plantain(512, Color("55852d"), 0.4)
	_plantain(768, Color("427039"), -0.5)
	_bramble()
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


## Ribbed, slightly torn blades with longitudinal pleats.
func _plantain(left: int, tint: Color, curve: float) -> void:
	for y in range(8, 512):
		var t := 1.0 - (y - 8) / 504.0
		var petiole := smoothstep(0.06, 0.25, t)
		var width := 0.037 * (1.0 - t) + pow(maxf(sin(PI * t), 0.0), 0.69) * (0.65 + 0.4 * t) * petiole
		for x in 256:
			var u := (x - 128) / 128.0 + curve * sin(TAU * t) * 0.13
			var edge := absf(u) / width
			var noise := _noise.get_noise_2d(x * 0.48, y * 0.65)
			if edge > 1.0 + noise * 0.067 or (edge > 0.83 and noise < -0.72):
				continue
			var ribs := (edge + noise * 0.04) * 3.1 * TAU
			var light := 0.74 + t * 0.35 + sin(ribs) * 0.12 + noise * 0.14
			var vein := pow(maxf(0.0, cos(ribs)), 12.0)
			light += 0.16 * vein + 0.43 * (1.0 - smoothstep(0.01, 0.04, absf(u)))
			_paint(left + x, y, tint, light)


## An arching cane with alternating three-leaf sprays. Multiple angled
## cards overlap to form a thicket without modelling each leaflet.
func _bramble() -> void:
	var stem := Color("755334")
	for y in 402:
		var x := 256 + roundi(sin(y * 0.016) * 12.0)
		var radius := 3 if y < 150 else 2
		for d in range(-radius, radius + 1):
			_paint(512 + x + d, 1023 - y, stem, 1.2 - d * 0.1)
	for i in 7:
		var side := 1 if i % 2 == 0 else -1
		var origin := Vector2(256, 406 - i * 39)
		origin.x += sin((511 - origin.y) * 0.016) * 12.0
		var axis := Vector2(side, -0.42 - i * 0.1).normalized() if i < 6 else Vector2.UP
		var tint := Color("305e2c").lerp(Color("618932"), i / 6.0)
		var head := origin + axis * (66.0 if i < 6 else 19.0)
		for j in 70:
			var at := origin.lerp(head, j / 69.0)
			for d in range(-2, 3):
				_paint(512 + roundi(at.x) + d, 512 + roundi(at.y), stem, 1.12 - d * 0.1)
		for j: int in [-1, 1, 0]:
			var length := _rng.randf_range(94, 108) if j else 130.0
			var dir := axis.rotated(j * 1.13 + _rng.randf_range(-0.15, 0.15))
			_leaflet(head, dir, length, tint * _rng.randf_range(0.85, 1.13))


func _leaflet(base: Vector2, axis: Vector2, length: float, tint: Color) -> void:
	var half_width := length * 0.37
	var mid := base + axis * length * 0.5
	var side := axis.orthogonal()
	for y in range(maxi(6, floori(mid.y - length)), mini(506, ceili(mid.y + length))):
		for x in range(maxi(6, floori(mid.x - length)), mini(506, ceili(mid.x + length))):
			var delta := Vector2(x, y) - base
			var t := delta.dot(axis) / length
			if t < 0 or t > 1:
				continue
			var u := delta.dot(side) / half_width + 0.17 * sin(PI * t)
			var rib := t * 7.0 - absf(u) * 1.45
			var serration := 0.09 * fposmod(rib * 2.0, 1.0)
			var edge := pow(sin(PI * t), 0.83) * (1.25 - 0.72 * t + serration)
			if absf(u) > edge + 0.012:
				continue
			var vein := pow(maxf(0.0, cos(TAU * rib)), 9.0)
			var light := 0.71 + t * 0.35 + 0.17 * vein + absf(u) * 0.18 + signf(u) * 0.1
			light += 0.38 * (1.0 - smoothstep(0.0, 0.043, absf(u)))
			_paint(512 + x, 512 + y, tint, light)
