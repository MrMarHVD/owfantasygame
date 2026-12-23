extends "res://scripts/ui/components/surface.gd"
## Spectator controls for the dragon flight and the Aptyne encounter.

const FLIGHT := [["DRAG", "Orbit"], ["SCROLL", "Zoom"], ["SPACE", "Auto camera"], ["H", "Hide UI"], ["R", "Restart"]]
const INTRO := [["SPACE", "Skip intro"], ["R", "Restart"]]
const BATTLE := [["R", "Restart"]]
const GAP := 64.0

@export var dragon := false
var report := "":
	set(value):
		if report != value:
			report = value
			queue_redraw()

var _shade_corner := GradientTexture2D.new()


func _ready() -> void:
	_shade_corner.gradient = Gradient.new()
	_shade_corner.gradient.colors = PackedColorArray([Color("060a10aa"), Color("060a1000")])
	_shade_corner.fill = GradientTexture2D.FILL_RADIAL
	_shade_corner.fill_from = Vector2(0.22, 0.04)
	_shade_corner.fill_to = Vector2(1.0, 0.04)


func _draw() -> void:
	var view := _begin_layout()
	var fade := 180.0 if dragon else 245.0
	var bottom := Rect2(0, view.y - 66, view.x, 66)
	var shade := Color("060b0ed1")
	_shade(Rect2(0, view.y - fade, view.x, fade - bottom.size.y), shade, true, true)
	draw_rect(bottom, shade)
	_shade(bottom, Color("03080ce8"), true, true)
	_shade(Rect2(0, 0, view.x, 144), Color("070c1044"), true)
	draw_texture_rect(_shade_corner, Rect2(0, 0, 568, 328), false)
	_sun(Vector2(72, 61), 17)
	_serif("Red Dragon" if dragon else "Oreum Aptyne", 103, 72, 410, 34, PAPER)
	var hints := FLIGHT if dragon else INTRO
	if not report.is_empty():
		hints = BATTLE
	_footer(Vector2(view.x * 0.5, view.y - 58), hints)


func _footer(center: Vector2, hints: Array) -> void:
	var width := GAP * (hints.size() - 1)
	for hint in hints:
		width += _key_hint_width(hint[0], hint[1])
	var report_width := _measure(report, BODY)
	if not report.is_empty():
		width += report_width + GAP
	var x := center.x - width * 0.5
	_shade(Rect2(x - 116, center.y, 83, 1), Color(GOLD, 0.58), false, true)
	_shade(Rect2(x + width + 33, center.y, 83, 1), Color(GOLD, 0.58))
	if not report.is_empty():
		_text(report, x, center.y + 5.5, report_width + 1, BODY, PAPER)
		x += report_width + GAP
	for i in hints.size():
		if i > 0 or not report.is_empty():
			_diamond(Vector2(x - GAP * 0.5, center.y), 2.4, Color(GOLD, 0.67))
		x += _key_hint(hints[i][0], hints[i][1], Vector2(x, center.y)) + GAP
