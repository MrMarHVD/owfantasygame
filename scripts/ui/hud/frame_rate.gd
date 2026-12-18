extends "res://scripts/ui/components/surface.gd"
## Separate from the combat display so a new sample only redraws this text.
## In encounters the counter shares the opponent's title row.

const WIDTH := 92.0
var _fps := -1


func _process(_delta: float) -> void:
	var fps := Engine.get_frames_per_second()
	if fps != _fps:
		_fps = fps
		queue_redraw()


func _readout_rect(view: Vector2) -> Rect2:
	return Rect2(view.x - MARGIN - 14 - WIDTH, MARGIN, WIDTH, 32)


func _draw() -> void:
	var rect := _readout_rect(_begin_layout())
	var value := "%d FPS" % _fps if _fps > 0 else "— FPS"
	var baseline := rect.position + Vector2(0, 24)
	draw_string_outline(ThemeDB.fallback_font, baseline, value, HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, BODY, 4, INK)
	_text(value, baseline.x, baseline.y, WIDTH, BODY, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
