extends RefCounted
## Linear 12.5 cm texels. Red darkens the join to the ground, green reveals
## needle mould under a tree, blue reveals mineral soil beneath a rock.

const SIZE := Vector2i(256, 320)
const OFFSET := Vector2(128, 184)
const SCALE := 8
var _soil: Image
var _offset := OFFSET


func bake(land: RefCounted) -> ImageTexture:
	return ImageTexture.create_from_image(paint(land, Rect2i(-Vector2i(OFFSET), SIZE)))


func paint(land: RefCounted, area: Rect2i) -> Image:
	_offset = -Vector2(area.position)
	_soil = Image.create(area.size.x * SCALE, area.size.y * SCALE, false, Image.FORMAT_RGBA8)
	for foot: Vector4 in land.tree_feet:
		_stamp(foot, true)
	for foot: Vector4 in land.wood_feet:
		_stamp(foot, true)
	for foot: Vector4 in land.rock_feet:
		_stamp(foot, false)
	_soil.generate_mipmaps()
	return _soil


func _stamp(p: Vector4, organic: bool) -> void:
	var center := (Vector2(p.x, p.z) + _offset) * SCALE - Vector2.ONE * 0.5
	var core := p.w * SCALE * (1.26 if organic else 0.73)
	var rim := core + SCALE * clampf(p.w * (3.6 if organic else 0.67), 0.18, 1.9)
	if center.x < -rim or center.x > _soil.get_width() + rim:
		return
	var left := maxi(0, floori(center.x - rim))
	var right := mini(_soil.get_width(), ceili(center.x + rim))
	for j in range(maxi(0, floori(center.y - rim)), mini(_soil.get_height(), ceili(center.y + rim))):
		var dz := j - center.y
		for i in range(left, right):
			var dx := i - center.x
			var d2 := dx * dx + dz * dz
			if d2 >= rim * rim:
				continue
			var distance := sqrt(d2)
			var c := _soil.get_pixel(i, j)
			c.r = maxf(c.r, smoothstep(lerpf(core, rim, 0.52), core * .78, distance))
			var channel := 1 if organic else 2
			c[channel] = maxf(c[channel], smoothstep(rim, core, distance))
			_soil.set_pixel(i, j, c)
