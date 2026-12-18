extends SceneTree
## godot --headless -s res://tests/water_material.gd
## Validate the imported data that reaches both the lake and ocean material.

const WATER := preload("res://assets/shaders/water_material.tres")
var _failed := false


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _initialize() -> void:
	var names := []
	for field in WATER.shader.get_shader_uniform_list():
		names.append(field.name)
	for uniform_name in ["wind", "swimmer", "swim_direction", "sea_depths", "lake_depths"]:
		_check(uniform_name in names, "Missing water parameter " + uniform_name)
	var wind: Texture2D = WATER.get_shader_parameter("wind")
	var image := wind.get_image()
	_check(image.has_mipmaps(), "Wind ripples need mipmaps at grazing angles")
	_check(image.get_size() == Vector2i(512, 512) and image.get_format() == Image.FORMAT_RGBA8,
			"Keep slopes, height and foam as uncompressed RGBA data")
	var mean := Color(0, 0, 0, 0)
	var squares := mean
	var seam := 0.0
	var interior := 0.0
	for i in image.get_width():
		var d := image.get_width() - 1
		seam += _difference(image.get_pixel(i, 0), image.get_pixel(i, d))
		seam += _difference(image.get_pixel(0, i), image.get_pixel(d, i))
		interior += _difference(image.get_pixel(i, 128), image.get_pixel(i, 129))
		interior += _difference(image.get_pixel(128, i), image.get_pixel(129, i))
		for j in range(0, image.get_height(), 4):
			var packed := image.get_pixel(i, j)
			mean += packed
			squares += packed * packed
	mean /= image.get_width() * image.get_height() / 4
	squares /= image.get_width() * image.get_height() / 4
	var variance := squares - mean * mean
	_check(Vector2(mean.r, mean.g).distance_to(Vector2(0.5, 0.5)) < 0.01,
			"Water slopes introduce a permanent tilt")
	_check(minf(variance.r, variance.g) > 0.005 and variance.b > 0.006, "Lost wind ripple detail")
	_check(variance.a > 0.05 and mean.a < 0.45, "Lost the open cells in the foam mask")
	_check(seam < interior * 1.35, "Wind texture jumps at tile edges")
	print("Water texture mean ", mean, ", variance ", variance, ", seam / interior ", seam / interior)
	quit(1 if _failed else 0)


func _difference(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a)
