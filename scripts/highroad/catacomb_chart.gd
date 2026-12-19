extends RefCounted
## North-up survey, rasterised once from the same doors as the masonry.
## This chart is specific to the eastward Highroad descent.

const SCALE := 10
const INK := Color("261f1b")
const EDGE := Color("bd9861")
const PATH := Color("ead39e")
const KEY := {
	"Hall": PATH, "Crypt": Color("b8ae90"), "Ossuary": Color("b49070"),
	"Lab": Color("86ab9a"), "Archive": Color("92a8be"), "Chapel": Color("bb8d88"),
	"Treasury": Color("eab359"), "Sanctum": Color("b596c2"),
}

var texture: ImageTexture
var bounds: Rect2


func _init(plan: CatacombPlan) -> void:
	var frame := CatacombMouth.frame()
	bounds = Rect2(_xz(frame.origin) + Vector2(-6, -46), Vector2(128, 92))
	var image := Image.create(128 * SCALE, 92 * SCALE, false, Image.FORMAT_RGBA8)
	var halls: Array[Rect2i] = []
	var rooms: Array[Rect2i] = []
	var colours: Array[Color] = []
	for room in plan.rooms.values():
		var p := Vector2i(((_xz(frame * room.center) - bounds.position) * SCALE).round())
		rooms.append(Rect2i(p - Vector2i(60, 60), Vector2i(120, 120)))
		colours.append(KEY.get(String(room.kind).capitalize(), PATH))
		for i in 2:
			if room.doors & (1 << i):
				var step := Vector2i.RIGHT if i == 0 else Vector2i.DOWN
				var start := p + step * 56 - Vector2i(17, 17)
				halls.append(Rect2i(start, step * 58 + Vector2i(34, 34)))
	var stair := Rect2i(60, 443, 366, 34)
	halls.append(stair)
	for border in [11, 8, 4, 0]:
		var shade := INK if border == 11 or border == 4 else EDGE
		for rect in rooms + halls:
			image.fill_rect(rect.grow(border), PATH if not border else shade)
	for i in rooms.size():
		var rect := rooms[i]
		image.fill_rect(rect, colours[i])
		for x in [-1, 1]:
			for y in [-1, 1]:
				var corner := rect.get_center() + Vector2i(x, y) * 48
				image.fill_rect(Rect2i(corner - Vector2i.ONE * 9, Vector2i.ONE * 18), INK)
				image.fill_rect(Rect2i(corner - Vector2i.ONE * 6, Vector2i.ONE * 12), EDGE)
	for i in 36:
		image.fill_rect(Rect2i(stair.position + Vector2i(i * 10, 2), Vector2i(3, 30)), INK)
	image.generate_mipmaps()
	texture = ImageTexture.create_from_image(image)


static func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
