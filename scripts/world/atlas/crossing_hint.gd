extends "res://scripts/ui/components/surface.gd"
## A boarding prompt only while the player is within walking reach of a post.

const KEYS := [KEY_J, KEY_K, KEY_L]
var destinations: Array = []


func present(options: Array) -> void:
	if destinations == options:
		return
	destinations = options
	queue_redraw()


func _draw() -> void:
	if destinations.is_empty():
		return
	var view := _begin_layout()
	var x := view.x * .5
	var width := _measure("Ferry", BODY) + 38.0
	for destination: String in destinations:
		width += 66 + _measure(destination, BODY)
	var y := view.y - 164
	x -= width * .5
	_box(Rect2(x, y - 22, width, 44), INK, RULE)
	_text("Ferry", x + 16, y + 6, 55, BODY, GOLD)
	x += _measure("Ferry", BODY) + 38
	for i in destinations.size():
		_key_hint(OS.get_keycode_string(KEYS[i]), destinations[i], Vector2(x, y))
		x += 66 + _measure(destinations[i], BODY)
