extends "res://scripts/ui/map/map_atlas.gd"
## Paint the finite district once. The minimap and full map sample the same chart.

const KEY := {
	"House": Color("496985"), "Street": Color("ffe4ac"), "Tree": Color("436044"),
	"Tower": Color("e3a43c"), "Fountain": Color("5dbdd3"), "Garden": Color("bda869"),
}
const EXTENT := 72
const RESOLUTION := 6
const ORIGIN := Vector2.ONE * EXTENT
const BOUNDS := Rect2(-ORIGIN, ORIGIN * 2.0)
const OUTLINE := Color("322e23")
const CURB := Color("6a492e")
const SUN := Vector2(0.7071, 0.7071)

var _texture: ImageTexture


func _init(plan: Dictionary) -> void:
	landmarks.append(Survey.Site.new(&"tower", _xz(plan.tower), "Tower"))
	landmarks.append(Survey.Site.new(&"fountain", _xz(plan.plaza), "Fountain"))
	var side := EXTENT * 2 * RESOLUTION
	var chart := Image.create(side, side, false, Image.FORMAT_RGBA8)
	# A circular gilt border encloses the district while leaving the
	# surrounding terrain visible at the corners.
	_disc(chart, Vector2.ZERO, 60.5, OUTLINE)
	_disc(chart, Vector2.ZERO, 59.6, KEY.Street)
	_disc(chart, Vector2.ZERO, 57.5, CURB)
	_disc(chart, Vector2.ZERO, 56.8, KEY.Garden)
	for index in 112:
		var radius := Vector2.UP.rotated(index * TAU / 112)
		_disc(chart, radius * 58.7, .43, CURB)
	# Draw all the curbs first so they disappear inside junctions.
	for border: float in [0.5, 0.0]:
		var stone: Color = CURB if border else KEY.Street
		for street: PackedVector3Array in plan.streets:
			for i in range(1, street.size()):
				var a := _xz(street[i - 1])
				var b := _xz(street[i])
				var steps := maxi(1, ceili(a.distance_to(b) * 2))
				for j in steps + 1:
					_disc(chart, a.lerp(b, float(j) / steps), plan.street_width * 0.5 + border, stone)
		_disc(chart, _xz(plan.plaza), plan.plaza_radius + border, stone)
	_disc(chart, _xz(plan.plaza), 2.2, OUTLINE)
	_disc(chart, _xz(plan.plaza), 1.8, KEY.Fountain)
	_disc(chart, _xz(plan.plaza), 0.7, Color("c4fff1"))
	for point: Vector3 in plan.trees:
		_disc(chart, _xz(point), 1.7, KEY.Tree)
		_disc(chart, _xz(point) + SUN * 0.42, 1.12, Color("50855a"))
	for lot: Dictionary in plan.houses:
		_roof(chart, lot.frame, Vector2(lot.width, lot.depth))
	_disc(chart, _xz(plan.tower), 3.6, OUTLINE)
	_disc(chart, _xz(plan.tower), 3.0, KEY.Tower)
	_disc(chart, _xz(plan.tower) + SUN * 0.6, 1.8, Color("ffe49e"))
	# Give the polished stone and ink a little of the grain of the paper.
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.seed
	for i in 22000:
		var pos := Vector2i(rng.randi_range(0, side - 1), rng.randi_range(0, side - 1))
		var pigment := chart.get_pixelv(pos)
		if pigment.a > 0:
			var speck := pigment.lerp(OUTLINE if i % 2 else KEY.Street, .23)
			chart.fill_rect(Rect2i(pos, Vector2i(2, 2)), speck)
	chart.generate_mipmaps()
	_texture = ImageTexture.create_from_image(chart)


static func _xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


static func _disc(chart: Image, point: Vector2, radius: float, color: Color) -> void:
	var center := Vector2i(((point + ORIGIN) * RESOLUTION).round())
	var r := roundi(radius * RESOLUTION)
	for row in range(-r, r + 1):
		var span := floori(sqrt(r * r - row * row))
		chart.fill_rect(Rect2i(center.x - span, center.y + row, 2 * span + 1, 1), color)


## Project each pixel into local lot coordinates so even the angled houses
## around bends preserve their actual footprint and front edge.
static func _roof(chart: Image, frame: Transform3D, footprint: Vector2) -> void:
	var half := footprint * 0.5
	var right := _xz(frame.basis.x)
	var front := _xz(frame.basis.z)
	var center := _xz(frame.origin) - front * half.y
	var colors: Array[Color] = []
	for normal: Vector2 in [right, -right, front, -front]:
		colors.append(KEY.House.lightened(0.09 - SUN.dot(normal) * 0.32))
	var extent := right.abs() * half.x + front.abs() * half.y
	var start := Vector2i(((center - extent + ORIGIN) * RESOLUTION).floor())
	var end := Vector2i(((center + extent + ORIGIN) * RESOLUTION).ceil())
	for y in range(start.y, end.y):
		for x in range(start.x, end.x):
			var delta := (Vector2(x, y) + Vector2.ONE * 0.5) / RESOLUTION - ORIGIN - center
			var local := Vector2(delta.dot(right), delta.dot(front))
			var margin := half - local.abs()
			var edge := minf(margin.x, margin.y)
			if edge < 0.0:
				continue
			var facet := 0 if local.x > 0 else 1
			if margin.y < margin.x:
				facet = 2 if local.y > 0 else 3
			chart.set_pixel(x, y, OUTLINE if edge < 0.45 else colors[facet])


func request(_center: Vector2, _span: Vector2, _metres_per_pixel: float) -> void:
	# All locations and zoom levels are available immediately.
	pass


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, _metres_per_pixel: float) -> void:
	var view := Rect2(center - span * 0.5, span)
	var visible := view.intersection(BOUNDS)
	if not visible.has_area():
		return
	var scale := rect.size / span
	var destination := Rect2(rect.position + (visible.position - view.position) * scale, visible.size * scale)
	var source := Rect2((visible.position + ORIGIN) * RESOLUTION, visible.size * RESOLUTION)
	control.draw_texture_rect_region(_texture, destination, source)
